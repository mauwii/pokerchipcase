import PokerSession
import SwiftUI

@main
struct PokerChipCaseApp: App {
    @State private var session: TableSession?
    /// Browses for the whole app life, also at the table: iOS tears down an AWDL link about 30 s
    /// after the last browser on the device stops, which drops a table without a shared Wi-Fi (#39).
    @State private var nearby = NearbyTables()
    @Environment(\.scenePhase) private var scenePhase
    @AppStorage("appearance") private var appearance = Appearance.system

    init() {
        Appearance.migrate(in: .standard)
        #if DEBUG
        // Seed persisted preferences before StartView reads them; launch arguments override later writes.
        if let name = ProcessInfo.processInfo.environment["POKERCHIPCASE_STORED_PLAYER_NAME"] {
            UserDefaults.standard.set(name, forKey: "playerName")
        }
        Appearance.checkMigration()
        CardBackPattern.checkMonogram()
        ThemeName.checkCardInks()
        NameField.checkEdits()
        SeatList.checkStatus()
        #endif
    }

    var body: some Scene {
        WindowGroup {
            Group {
                if let session {
                    TableScreen(session: session, nearby: nearby, onLeave: { self.session = nil })
                        .id(ObjectIdentifier(session))
                } else {
                    StartView(onSession: { session = $0 }, nearby: nearby)
                }
            }
            .onChange(of: session?.successor.map(ObjectIdentifier.init)) { if let next = session?.successor { session = next } }
            // preferredColorScheme forces the window's scheme; themed() picks the theme from it.
            .task { await nearby.run() }
            .themed()
            .preferredColorScheme(appearance.colorScheme)
            .onChange(of: session == nil, initial: true) { UIApplication.shared.isIdleTimerDisabled = session != nil }
            .onChange(of: scenePhase) { _, phase in
                if phase == .active { Task { await session?.appBecameActive() } }
            }
        }
    }
}
