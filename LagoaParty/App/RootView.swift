import SwiftUI

/// Boas-vindas primeiro, uma vez a cada abertura do app; depois, a escolha dos jogos.
struct RootView: View {
    @Environment(MultipeerManager.self) private var multipeer
    @State private var showsWelcome = true

    var body: some View {
        ZStack {
            if showsWelcome {
                WelcomeView {
                    withAnimation(.easeOut(duration: 0.35)) { showsWelcome = false }
                }
                .transition(.opacity)
                .zIndex(1)
            } else {
                LobbyView()
                    .transition(.identity)
            }
        }
        .modifier(RoomPresence())
        // Quem abre o app por um convite vai direto para a sala.
        .onChange(of: multipeer.hasInvite, initial: true) { _, invited in
            if invited { showsWelcome = false }
        }
    }
}
