import PokerCore
import SwiftUI

/// The seats as rows that grow with the text size, in place of the round table (#129).
/// Same order as the round table (the viewer first, then the order of play) and the same showdown picking.
struct SeatList: View {
    let state: GameState
    let viewer: PlayerID?
    var seatState: (Seat) -> SeatMark = { _ in .normal }
    var onTapSeat: ((PlayerID) -> Void)?
    @Environment(\.theme) private var theme
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        VStack(spacing: 6) {
            ForEach(state.tableOrder(viewer: viewer), id: \.id) { row($0) }
        }
        .animation(.easeInOut(duration: 0.4), value: state.version)
    }

    private func row(_ seat: Seat) -> some View {
        let mark = seatState(seat)
        let look = state.wonWithHand(seat) ? SeatMark.selected : mark
        let acting = state.toActIndex.map { state.seats[$0].id } == seat.id
        // At accessibility sizes the numbers move under the name, so neither is cut.
        let layout = typeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: 2))
            : AnyLayout(HStackLayout(alignment: .firstTextBaseline, spacing: 6))
        return VStack(alignment: .leading, spacing: 2) {
            layout {
                markers(seat, acting: acting)
                Text(seat.name).fontWeight(seat.id == viewer ? .heavy : .regular)
                    .frame(maxWidth: .infinity, alignment: .leading)
                numbers(seat, picked: mark == .selected)
            }
            status(seat)
        }
        // Full ink on the opaque fill: a translucent row fails the contrast audit, so a folded row says so instead.
        .foregroundStyle(theme.seatText)
        .padding(8)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(theme.seat, in: .rect(cornerRadius: 8))
        .overlay {
            RoundedRectangle(cornerRadius: 8).strokeBorder(
                acting ? theme.accent : look.borderColor(in: theme),
                lineWidth: acting || look == .selected ? 2 : 1)
        }
        .contentShape(.rect)
        .onTapGesture { if mark != .dimmed { onTapSeat?(seat.id) } }
        .allowsHitTesting(onTapSeat != nil)
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(onTapSeat != nil && mark != .dimmed ? .isButton : [])
        .accessibilityAddTraits(mark == .selected ? .isSelected : [])
        .accessibilityValue(state.showsCards(of: seat) ? seat.holeCards.spokenNames : "")
        .accessibilityIdentifier("seatRow")
    }

    /// Button, blinds and turn as text tags, so they read without color and VoiceOver speaks them.
    /// Nothing without a tag: an empty stack still takes the row's spacing and indents the name.
    @ViewBuilder private func markers(_ seat: Seat, acting: Bool) -> some View {
        let blinds = state.blindIDs
        let tags = [
            seat.id == state.dealerID ? ("D", "Dealer") : nil,
            seat.id == blinds?.small ? ("SB", "Small blind") : nil,
            seat.id == blinds?.big ? ("BB", "Big blind") : nil,
            acting ? ("To act", "To act") : nil,
        ].compactMap { $0 }
        if !tags.isEmpty {
            HStack(spacing: 4) {
                ForEach(tags, id: \.0) { tag($0.0, spoken: $0.1) }
            }
        }
    }

    /// The stack, or at hand end the hand's result like the seat label; the bet while betting.
    private func numbers(_ seat: Seat, picked: Bool) -> some View {
        let delta = seat.stack - seat.stackAtHandStart
        let showsDelta = state.phase == .handComplete && delta != 0
        let amount: Text
        if showsDelta {
            let gain = delta > 0
            amount = Text(gain ? "+\(delta)" : "−\(-delta)").foregroundStyle(gain ? theme.green : theme.red)
        } else {
            amount = Text("\(seat.stack)")
        }
        return HStack(spacing: 6) {
            amount.monospacedDigit() + Text(picked ? " ✓" : "")
            if state.phase == .betting, seat.roundBet > 0 {
                HStack(spacing: 2) {
                    Circle().fill(theme.chips[0]).frame(width: 12, height: 12).accessibilityHidden(true)
                    Text("\(seat.roundBet)").monospacedDigit()
                }
                .font(.footnote.bold())
                .accessibilityElement(children: .combine)
                .accessibilityLabel("Bet \(seat.roundBet)")
            }
        }
        .bold()
    }

    @ViewBuilder private func status(_ seat: Seat) -> some View {
        switch SeatList.status(allIn: seat.allIn, folded: seat.folded, handComplete: state.phase == .handComplete) {
        case "All-in"?: Text("All-in").font(.footnote.bold())
        case let line?: Text(line).font(.footnote)
        case nil: EmptyView()
        }
        if state.showsCards(of: seat) {
            // The row speaks them as its value (#153).
            CardsText(cards: seat.holeCards, spoken: false).font(.footnote).accessibilityHidden(true)
        }
    }

    /// The row's status line. Folded comes first: the host can remove a player who is all-in, which folds them.
    static func status(allIn: Bool, folded: Bool, handComplete: Bool) -> String? {
        if folded { return "Folded" }
        return allIn && !handComplete ? "All-in" : nil
    }

    private func tag(_ text: String, spoken: String) -> some View {
        Text(text).font(.caption2.weight(.heavy)).foregroundStyle(theme.onAccent)
            .padding(.horizontal, 4).background(theme.accent, in: .rect(cornerRadius: 4))
            .accessibilityLabel(spoken)
    }
}

/// The board and the pot on one plate above the list; after the payout, the winning hands and the winners.
struct BoardAndPot: View {
    let state: GameState
    @Environment(\.theme) private var theme

    var body: some View {
        let showsBoard = state.config.digitalCards && !state.board.isEmpty
        let winners = state.winnerLines
        if showsBoard || state.potTotal > 0 || !winners.names.isEmpty {
            VStack(spacing: 4) {
                if showsBoard { CardsText(cards: state.board).font(.title2) }
                if state.potTotal > 0 {
                    Text("Pot \(state.potTotal)").font(.headline).monospacedDigit().accessibilityIdentifier("pot")
                }
                if state.pots.count > 1 { Text(state.potsLine).font(.footnote) }
                if !winners.names.isEmpty {
                    Text(winners.hands).font(.subheadline)
                    Text(winners.names).font(.subheadline.bold())
                }
            }
            .frame(maxWidth: .infinity)
            .padding(6)
            .seatPlate(theme)
        }
    }
}

#if DEBUG
extension SeatList {
    /// Self-check for `status(allIn:folded:handComplete:)`, run at launch: the app target has no test target.
    static func checkStatus() {
        assert(status(allIn: true, folded: false, handComplete: false) == "All-in")
        assert(status(allIn: true, folded: false, handComplete: true) == nil)
        assert(status(allIn: false, folded: true, handComplete: false) == "Folded")
        // The host removed a player who was all-in: removal folds them (review of #129).
        assert(status(allIn: true, folded: true, handComplete: false) == "Folded")
    }
}
#endif
