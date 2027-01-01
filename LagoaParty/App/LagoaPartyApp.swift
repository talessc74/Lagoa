import SwiftUI

@main
struct LagoaPartyApp: App {
    @State private var multipeer: MultipeerManager
    @State private var match: MatchController

    init() {
        let multipeer = MultipeerManager(online: FeatureFlags.onlinePlay ? GameCenterTransport() : nil)
        multipeer.diary = ConnectionDiary(defaults: .standard)
        _multipeer = State(initialValue: multipeer)
        _match = State(initialValue: MatchController(multipeer: multipeer))
    }

    var body: some Scene {
        WindowGroup {
            RootView()
                .environment(multipeer)
                .environment(match)
        }
    }
}
