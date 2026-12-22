import SwiftUI

@main
struct LagoaPartyApp: App {
    @State private var multipeer: MultipeerManager
    @State private var match: MatchController

    init() {
        let multipeer = MultipeerManager(online: FeatureFlags.onlinePlay ? GameCenterTransport() : nil)
        _multipeer = State(initialValue: multipeer)
        _match = State(initialValue: MatchController(multipeer: multipeer))
    }

    var body: some Scene {
        WindowGroup {
            LobbyView()
                .environment(multipeer)
                .environment(match)
        }
    }
}
