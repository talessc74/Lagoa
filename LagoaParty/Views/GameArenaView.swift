import SwiftUI

/// Tela 2: lagoa com moldura de madeira, placar por cima e, quando há sala,
/// o chat à direita (73% / 27%).
struct GameArenaView: View {
    @Environment(MultipeerManager.self) private var multipeer
    let engine: GameEngine
    let localPlayerId: String
    /// "Jogar de novo". Sem ela, o motor recomeça sozinho (treino).
    /// No cliente (motor espelho) quem recomeça é o host.
    var onRestart: (() -> Void)? = nil
    let onExit: () -> Void

    var body: some View {
        GeometryReader { geo in
            HStack(spacing: 0) {
                pond
                    .padding(12)
                    .frame(width: multipeer.isInRoom ? geo.size.width * 0.73 : geo.size.width)
                if multipeer.isInRoom {
                    ChatSidebarView()
                        .frame(width: geo.size.width * 0.27)
                }
            }
        }
        .background(Palette.cream.ignoresSafeArea())
        .onAppear {
            if !engine.isMirror, engine.phase != .playing { engine.start() }
        }
        .statusBarHidden()
        .persistentSystemOverlays(.hidden)
    }

    private var pond: some View {
        ZStack {
            PondCanvasView(engine: engine, localPlayerId: localPlayerId)

            VStack {
                TopHUDView(engine: engine, localPlayerId: localPlayerId, onExit: onExit)
                    .padding(10)
                Spacer()
                if let hint {
                    Text(hint)
                        .font(.system(size: 15, weight: .bold, design: .rounded))
                        .foregroundStyle(Palette.cream)
                        .padding(.horizontal, 18)
                        .padding(.vertical, 8)
                        .background(Palette.ink.opacity(0.82), in: Capsule())
                        .padding(.bottom, 14)
                        .transition(.opacity)
                        .allowsHitTesting(false)
                }
            }
            .animation(.easeOut(duration: 0.3), value: hint)

            if engine.isPaused { pauseOverlay }
            if engine.phase == .finished { finishedOverlay }
        }
        .clipShape(RoundedRectangle(cornerRadius: 26))
        .overlay(RoundedRectangle(cornerRadius: 26).stroke(Palette.wood, lineWidth: 12))
        .shadow(color: Palette.woodDark, radius: 0, y: 5)
    }

    /// A dica some no primeiro pulo. Quem entrou com a rodada andando só assiste.
    private var hint: String? {
        guard engine.phase == .playing, !engine.isPaused else { return nil }
        guard engine.player(localPlayerId) != nil else {
            return "Você está assistindo. Entra na próxima rodada!"
        }
        return (engine.stats[localPlayerId]?.jumps ?? 0) == 0 ? "Toque numa folha dentro do círculo para pular" : nil
    }

    // MARK: Pausa e fim

    private var pauseOverlay: some View {
        OverlayCard(title: engine.isMirror ? "Pausado pelo host" : "Pausado") {
            if !engine.isMirror {
                Button("Continuar") { engine.togglePause() }
                    .buttonStyle(ArenaButtonStyle(prominent: true))
            }
            Button("Sair da partida", action: onExit)
                .buttonStyle(ArenaButtonStyle(prominent: false))
        }
    }

    private var finishedOverlay: some View {
        let ranking = engine.players.sorted { $0.score > $1.score }
        let stats = engine.stats[localPlayerId] ?? PlayerStats()
        return OverlayCard(title: "Fim de partida!") {
            VStack(spacing: 6) {
                ForEach(ranking) { player in
                    HStack {
                        Circle().fill(Color(hex: player.colorHex)).frame(width: 16, height: 16)
                        Text(player.name).font(.system(size: 17, weight: .bold, design: .rounded))
                        Spacer()
                        Text("\(player.score) pts").font(.system(size: 17, weight: .heavy, design: .rounded)).monospacedDigit()
                    }
                }
                Text("Maior combo x\(stats.bestCombo) · \(stats.centerLandings) no centro · \(stats.fireflies) vaga-lumes")
                    .font(.system(size: 14, weight: .semibold, design: .rounded))
                    .foregroundStyle(Palette.ink.opacity(0.75))
                    .padding(.top, 4)
            }
            .frame(width: 300)
            if engine.isMirror {
                Text("Esperando o host começar outra rodada…")
                    .font(.system(size: 15, weight: .bold, design: .rounded))
                    .foregroundStyle(Palette.ink.opacity(0.75))
            }
            HStack(spacing: 12) {
                if !engine.isMirror {
                    Button("Jogar de novo") {
                        if let onRestart { onRestart() } else { engine.start() }
                    }
                    .buttonStyle(ArenaButtonStyle(prominent: true))
                }
                Button("Voltar ao lobby", action: onExit)
                    .buttonStyle(ArenaButtonStyle(prominent: false))
            }
        }
    }
}

private struct OverlayCard<Content: View>: View {
    let title: String
    @ViewBuilder let content: Content

    var body: some View {
        ZStack {
            Color.black.opacity(0.35)
            VStack(spacing: 16) {
                Text(title)
                    .font(.system(size: 32, weight: .heavy, design: .rounded))
                    .foregroundStyle(Palette.ink)
                content
            }
            .padding(28)
            .background(Palette.cream, in: RoundedRectangle(cornerRadius: 28))
            .overlay(RoundedRectangle(cornerRadius: 28).stroke(Palette.wood, lineWidth: 4))
        }
        .transition(.opacity)
    }
}

private struct ArenaButtonStyle: ButtonStyle {
    let prominent: Bool

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(size: 17, weight: .heavy, design: .rounded))
            .foregroundStyle(prominent ? .white : Palette.ink)
            .padding(.horizontal, 22)
            .frame(minHeight: 48)
            .background(prominent ? Palette.action : .white, in: RoundedRectangle(cornerRadius: 14))
            .overlay(RoundedRectangle(cornerRadius: 14).stroke(prominent ? .clear : Color(hex: "#D9BC98"), lineWidth: 2))
            .opacity(configuration.isPressed ? 0.8 : 1)
    }
}

#Preview(traits: .landscapeLeft) {
    GameArenaView(
        engine: GameEngine(players: [PlayerState(id: "local", name: "Lucas", colorHex: FrogColor.esmeralda.hex)]),
        localPlayerId: "local",
        onExit: {}
    )
    .environment(MultipeerManager())
}
