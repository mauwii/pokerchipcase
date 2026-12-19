import PokerCore
import PokerSession
import SwiftUI

struct TableView: View {
    let session: TableSession
    let state: GameState
    @Environment(\.theme) private var theme
    /// Showdown winners per pot, picked on the table by the player running the hand.
    @State private var winners: [Set<PlayerID>] = []
    @State private var pot = 0

    private var picking: Bool { state.phase == .showdown && session.canRunHand && state.pots.indices.contains(pot) }

    private var mySeat: Seat? { session.me.flatMap { state.seat($0) } }
    private var myStack: Chips { mySeat?.stack ?? 0 }
    /// The hand is over and I won chips in it.
    private var iWon: Bool {
        state.phase == .handComplete && (session.me.flatMap { state.seat($0) }.map { $0.stack > $0.stackAtHandStart } ?? false)
    }
    private var nextLevel: BlindLevel? {
        state.config.levels.indices.contains(state.clock.levelIndex + 1) ? state.config.levels[state.clock.levelIndex + 1] : nil
    }

    /// The dealer's hint, shown only to the dealer.
    private var bannerHint: DealerHint? { session.me == state.dealerID ? state.dealerHint : nil }
    private var showsBanner: Bool { bannerHint != nil }

    @AppStorage("seatLayout") private var seatLayout = SeatLayout.auto
    @Environment(\.dynamicTypeSize) private var typeSize
    private var showsList: Bool { seatLayout.showsList(at: typeSize) }

    var body: some View {
        Group { if showsList { listBody } else { tableBody } }
        .foregroundStyle(theme.text)
        .background { RoomBackground() }
        .tint(theme.formTint)
        .toolbarBackground(theme.background, for: .navigationBar)
        // iOS 18 keeps the bar's background and hairline once the banner has been shown; the table does not
        // scroll, so it never needs them. The list scrolls under the bar, which needs a ground there.
        .toolbarBackground(showsList ? .visible : .hidden, for: .navigationBar)
        .sensoryFeedback(.success, trigger: iWon) { _, won in won }
        .onChange(of: state.pots, initial: true) { resetPicks() }
        .onChange(of: state.handNumber) { resetPicks() }
    }

    /// No side padding for the table: the seat labels use the full width.
    private var tableBody: some View {
        VStack(spacing: 10) {
            header
            dealerHint
            // One view for every phase, so it keeps its identity and animates into the showdown.
            RoundTable(state: state, viewer: session.me, seatState: seatState, onTapSeat: onTapSeat)
            myBlock
            // The table keeps its size, so the slack goes here and the bar stays at the bottom.
            Spacer(minLength: 0)
            bottom.padding(.horizontal)
        }
        // A fixed layout: the seats and the bar only fit up to this size. The list follows larger text (#153).
        .dynamicTypeSize(...DynamicTypeSize.large)
    }

    /// The seats as rows; everything scrolls but the bar, which stays pinned (#129). At accessibility sizes the
    /// stacked bar would cover most of the screen, so it scrolls at the end and the list scrolls to it on my turn.
    private var listBody: some View {
        let inline = typeSize.isAccessibilitySize
        return ScrollViewReader { proxy in
            VStack(spacing: 0) {
                ScrollView {
                    VStack(spacing: 10) {
                        header
                        dealerHint
                        BoardAndPot(state: state)
                        SeatList(state: state, viewer: session.me, seatState: seatState, onTapSeat: onTapSeat)
                        myBlock
                        if inline { bottom.id("bar") }
                    }
                    .padding([.horizontal, .bottom])
                }
                // Opens on the bar: a scroll in the first render runs before the layout and does nothing.
                .defaultScrollAnchor(inline ? .bottom : .top)
                .modifier(NoScrollEdgeEffect())
                // Below the list, not over it, so no row hides under the bar.
                if !inline { bottom.padding(.horizontal).padding(.top, 8) }
            }
            .onChange(of: session.legalActions != nil) { _, myTurn in
                if inline, myTurn { withAnimation { proxy.scrollTo("bar", anchor: .bottom) } }
            }
        }
    }

    @ViewBuilder private var dealerHint: some View {
        if let hint = bannerHint {
            // One compact line: the rest of the screen is tallest with this banner on an iPhone SE.
            Text(hint.message).font(.subheadline.bold()).frame(maxWidth: .infinity).padding(4)
                .background(theme.accent.opacity(0.25), in: .rect(cornerRadius: 8))
                .padding(.horizontal)
        }
    }

    /// The own cards and stack.
    private var myBlock: some View {
        HStack(spacing: 16) {
            // No taller than the stack block, so the table keeps its size.
            if let mySeat, mySeat.holeCards.count == 2 {
                HoleCardsView(cards: mySeat.holeCards, faceUp: state.isRevealed(mySeat), width: 50)
            }
            VStack(spacing: 0) {
                // With the dealer banner the label shares a line with the number: the rest of the screen
                // is tallest then and must still fit on an iPhone SE.
                // One layout that switches, so the number keeps its identity and its transition.
                let layout = showsBanner && !showsList
                    ? AnyLayout(HStackLayout(alignment: .firstTextBaseline, spacing: 8)) : AnyLayout(VStackLayout(spacing: 0))
                layout {
                    Text("Your stack").font(.subheadline).foregroundStyle(theme.muted).accessibilityIdentifier("stackLabel")
                    // The list scales the number with the text size; the table keeps its fixed sizes.
                    Text("\(myStack)")
                        .font(stackFont)
                        .monospacedDigit()
                        .contentTransition(.numericText()).animation(.default, value: myStack)
                }
                if let legal = session.legalActions, legal.callAmount > 0 {
                    Text("To call \(legal.callAmount)").foregroundStyle(theme.muted).accessibilityIdentifier("toCall")
                }
            }
        }
    }

    private var stackFont: Font {
        if showsList { return .largeTitle.bold() }
        return .system(size: showsBanner ? 28 : 40, weight: .bold, design: .rounded)
    }

    private func resetPicks() {
        winners = Array(repeating: [], count: state.pots.count)
        pot = 0
    }

    private var seatState: (Seat) -> SeatMark {
        guard picking else { return { _ in SeatMark.normal } }
        return { mark($0) }
    }

    private var onTapSeat: ((PlayerID) -> Void)? {
        guard picking else { return nil }
        return { toggle($0) }
    }

    private func mark(_ seat: Seat) -> SeatMark {
        if winners.indices.contains(pot), winners[pot].contains(seat.id) { return .selected }
        return state.pots[pot].eligible.contains(seat.id) ? .selectable : .dimmed
    }

    private func toggle(_ id: PlayerID) {
        guard state.pots.indices.contains(pot), winners.indices.contains(pot), state.pots[pot].eligible.contains(id) else { return }
        if winners[pot].contains(id) { winners[pot].remove(id) } else { winners[pot].insert(id) }
    }

    private var header: some View {
        VStack(spacing: 2) {
            let level = state.currentLevel
            Text("Level \(state.clock.levelIndex + 1) · \(level.smallBlind)/\(level.bigBlind)").font(.headline)
                .foregroundStyle(theme.formTint)
            TimelineView(.periodic(from: .now, by: 1)) { context in
                if state.clock.isPaused {
                    Text("Paused")
                } else {
                    let seconds = Int(max(0, state.clock.remaining(at: context.date)))
                    Text(String(format: "%02d:%02d", seconds / 60, seconds % 60)).monospacedDigit()
                    if seconds == 0, nextLevel != nil { Text("Next level starts with the next hand").font(.caption) }
                }
            }
            if let next = nextLevel {
                Text("Next: \(next.smallBlind)/\(next.bigBlind)").font(.caption).foregroundStyle(theme.muted)
                    .accessibilityIdentifier("nextLevel")
            }
        }
    }

    @ViewBuilder private var bottom: some View {
        switch state.phase {
        case .betting: ActionBar(session: session, state: state)
        case .showdown: ShowdownView(session: session, state: state, winners: $winners, pot: $pot)
        case .handComplete: NextHandBar(session: session, state: state)
        default: EmptyView()
        }
    }
}

/// No blur where the list meets the bars: the audit fails text under it whatever the pixels show (#129).
private struct NoScrollEdgeEffect: ViewModifier {
    func body(content: Content) -> some View {
        if #available(iOS 26.0, *) {
            content.scrollEdgeEffectHidden(true, for: .all)
        } else {
            content
        }
    }
}
