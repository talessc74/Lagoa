import SwiftUI

@main
struct LagoaPartyApp: App {
    @State private var multipeer = MultipeerManager()

    var body: some Scene {
        WindowGroup {
            LobbyView()
                .environment(multipeer)
        }
    }
}
