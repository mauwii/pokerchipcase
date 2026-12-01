import Foundation
import Network

enum ChannelEvent: Equatable, Sendable {
    case ready
    case message(Data)
}

enum ChannelError: Error, Equatable {
    case handshakeFailed
    case closed
    case messageTooLarge
}

/// A connection as a message stream: each message is one line terminated by `\n`.
/// The stream ends with the connection.
/// ponytail: @unchecked Sendable, `connection`, `buffer` and the flags are only touched on `queue`
final class MessageChannel: @unchecked Sendable {
    static let maxMessageSize = 1_048_576
    static let closeTimeout: Duration = .seconds(5)
    /// Extra close time per MiB still queued, so a slow but live peer gets the whole handover (#164).
    static let closeTimeoutPerMiB: Duration = .seconds(4)
    private static let newline = UInt8(ascii: "\n")

    let events: AsyncThrowingStream<ChannelEvent, Error>
    private let continuation: AsyncThrowingStream<ChannelEvent, Error>.Continuation
    private var connection: NWConnection
    private let queue = DispatchQueue(label: "pokernet.channel")
    private var buffer = Data()
    /// Set while `connection` only resolves a Bonjour service; the TLS connection to its address uses these.
    private var tlsAfterResolving: NWParameters?
    private var isReady = false
    /// Bytes handed to `send` and not yet processed by the network stack.
    private var queuedBytes = 0
    private var isCancelled = false
    /// Set once a graceful close is queued; a Bonjour service that resolves afterwards gets no TLS connection (#163).
    private var isClosing = false

    init(connection: NWConnection) {
        self.connection = connection
        (events, continuation) = AsyncThrowingStream.makeStream()
    }

    /// A `.service` endpoint is resolved over plain TCP first: on a service endpoint Network.framework
    /// retries a failed TLS handshake forever instead of reporting it, so a wrong code would never fail.
    convenience init(to endpoint: NWEndpoint, code: TableCode) {
        let tls = PSK.parameters(code: code)
        if case .service = endpoint {
            let tcp = NWParameters.tcp
            tcp.includePeerToPeer = true
            self.init(connection: NWConnection(to: endpoint, using: tcp))
            tlsAfterResolving = tls
        } else {
            self.init(connection: NWConnection(to: endpoint, using: tls))
        }
    }

    func start() {
        continuation.onTermination = { [self] _ in cancel() }
        run(connection)
    }

    /// Sends one message (must not contain a newline); failures surface as the end of the stream.
    func send(_ data: Data) {
        queue.async { [self] in
            let content = data + [Self.newline]
            queuedBytes += content.count
            // Runs on `queue` for every outcome, so a failed send leaves nothing counted.
            connection.send(content: content, completion: .contentProcessed { [self] _ in queuedBytes -= content.count })
        }
    }

    /// Sends a last message, then closes the connection gracefully, or after `timeout` plus `perMiB` per MiB
    /// still queued at the latest (#164).
    func sendAndClose(_ data: Data, timeout: Duration = MessageChannel.closeTimeout,
                      perMiB: Duration = MessageChannel.closeTimeoutPerMiB) {
        finish(with: data + [Self.newline], timeout: timeout, perMiB: perMiB)
    }

    /// Closes once every message queued before it has been handed to the network stack, or after `timeout`
    /// plus `perMiB` per MiB still queued at the latest (#164).
    func close(timeout: Duration = MessageChannel.closeTimeout, perMiB: Duration = MessageChannel.closeTimeoutPerMiB) {
        finish(with: nil, timeout: timeout, perMiB: perMiB)
    }

    /// How long a close waits for the queued bytes to drain before it cancels the connection.
    static func closeDeadline(timeout: Duration, perMiB: Duration, queuedBytes: Int) -> Duration {
        timeout + perMiB * (Double(queuedBytes) / 1_048_576)
    }

    /// A peer that stops reading or stalls the handshake never lets the final send complete (#136).
    /// A close while the service resolves sends to the resolver and must keep the TLS connection from starting (#163).
    private func finish(with content: Data?, timeout: Duration, perMiB: Duration) {
        queue.async { [self] in
            isClosing = true
            let connection = connection  // the same one later, even if `run(_:)` replaces it
            connection.send(
                content: content, contentContext: .finalMessage, isComplete: true,
                completion: .contentProcessed { _ in connection.cancel() }
            )
            let deadline = Self.closeDeadline(timeout: timeout, perMiB: perMiB, queuedBytes: queuedBytes + (content?.count ?? 0))
            queue.asyncAfter(deadline: .now() + deadline / .seconds(1)) { connection.cancel() }
        }
    }

    func cancel() {
        queue.async { [self] in
            isCancelled = true
            connection.cancel()
        }
    }

    private func run(_ connection: NWConnection) {
        self.connection = connection
        connection.stateUpdateHandler = { [self, weak connection] state in
            guard connection === self.connection else { return }  // a finished resolver
            switch state {
            case .ready:
                if let tls = tlsAfterResolving { return connectResolved(using: tls) }
                isReady = true
                continuation.yield(.ready)
                receive()
            case let .waiting(error), let .failed(error):
                fail(error)
            case .cancelled:
                continuation.finish()
            default:
                break
            }
        }
        connection.start(queue: queue)
    }

    /// The service resolved: connect again, with TLS, to the address it resolved to.
    private func connectResolved(using tls: NWParameters) {
        guard !isCancelled, !isClosing else { return connection.cancel() }
        let resolver = connection
        guard let address = resolver.currentPath?.remoteEndpoint else { return fail(ChannelError.closed) }
        tlsAfterResolving = nil
        run(NWConnection(to: address, using: tls))
        resolver.cancel()
    }

    private func fail(_ error: Error) {
        continuation.finish(throwing: isHandshakeFailure(error) ? ChannelError.handshakeFailed : error)
        connection.cancel()
    }

    /// A wrong code: the host fails to verify our Finished and sends the bad_record_mac alert (-9820 here,
    /// -9846 on the host; probed over loopback). Every other failure, before `.ready` too, is a drop and
    /// retried: a host suspended or cancelled mid-handshake ends it with a reset or another TLS error (#36).
    private func isHandshakeFailure(_ error: Error) -> Bool {
        guard !isReady, case let .tls(status) = error as? NWError else { return false }
        return [errSSLPeerBadRecordMac, errSSLBadRecordMac].contains(status)
    }

    private func receive() {
        connection.receive(minimumIncompleteLength: 1, maximumLength: 65_536) { [self] data, _, isComplete, error in
            if let error { return fail(error) }
            if let data { buffer.append(data) }
            while let end = buffer.firstIndex(of: Self.newline) {
                let line = buffer[buffer.startIndex..<end]
                buffer = Data(buffer[(end + 1)...])
                if !line.isEmpty { continuation.yield(.message(Data(line))) }
            }
            if buffer.count > Self.maxMessageSize { return fail(ChannelError.messageTooLarge) }
            if isComplete { return fail(ChannelError.closed) }
            receive()
        }
    }
}
