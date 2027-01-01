import SwiftUI

/// Sinal da conexão na sala: só o desenho, com o nome para o VoiceOver.
struct SignalMark: View {
    let signal: LinkSignal

    var body: some View {
        Image(systemName: signal == .good ? "wifi" : "wifi.exclamationmark")
            .font(.system(size: 16, weight: .bold))
            .foregroundStyle(signal == .good ? Palette.goText : Palette.actionDark)
            .accessibilityLabel(signal == .good ? "Conexão boa" : "Conexão fraca")
    }
}

/// Sobre o jogo em rede: avisa quando o sinal enfraquece e, se ele cair no convidado,
/// cobre o jogo parado até a conexão voltar.
struct ArenaSignal: View {
    @Environment(MultipeerManager.self) private var multipeer
    /// O aviso fica um tempo mínimo na tela, para não piscar.
    @State private var showsWeak = false

    var body: some View {
        ZStack(alignment: .bottom) {
            if multipeer.isHoldingMatch {
                returning
            } else if showsWeak {
                // Embaixo, longe dos nomes e dos contadores do alto.
                Label("Sinal fraco", systemImage: "wifi.exclamationmark")
                    .font(AppFont.body(13, weight: 800))
                    .foregroundStyle(.white)
                    .padding(.horizontal, 10)
                    .padding(.vertical, 4)
                    .background(Palette.actionDark, in: Capsule())
                    .padding(.bottom, 4)
                    .accessibilityHint("Cheguem mais perto um do outro.")
                    .allowsHitTesting(false)
                    .transition(.opacity)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottom)
        .animation(.easeOut(duration: 0.25), value: showsWeak)
        .animation(.easeOut(duration: 0.25), value: multipeer.isHoldingMatch)
        .task(id: multipeer.signal) {
            if multipeer.signal == .weak {
                showsWeak = true
            } else if showsWeak {
                // Embaixo, longe dos nomes e dos contadores do alto.
                try? await Task.sleep(for: .seconds(2))
                if !Task.isCancelled { showsWeak = false }
            }
        }
    }

    private var returning: some View {
        ZStack {
            // Nada do jogo parado recebe toque.
            Palette.ink.opacity(0.55).ignoresSafeArea().contentShape(Rectangle())
            VStack(spacing: 14) {
                ProgressView().controlSize(.large).tint(Palette.ink)
                Text("O sinal caiu. Voltando para o jogo…")
                    .font(AppFont.display(24, relativeTo: .title2))
                    .multilineTextAlignment(.center)
                    .accessibilityAddTraits(.isHeader)
                Text("Seu lugar está guardado. Cheguem mais perto um do outro.")
                    .font(AppFont.body(16, weight: 700))
                    .foregroundStyle(Palette.inkMid)
                    .multilineTextAlignment(.center)
                Button("Sair da sala") { multipeer.leave() }
                    .buttonStyle(ToyButtonStyle(kind: .secondary, height: 48, fontSize: 17))
            }
            .foregroundStyle(Palette.ink)
            .frame(width: 340)
            .toyCard()
        }
        .accessibilityAddTraits(.isModal)
    }
}
