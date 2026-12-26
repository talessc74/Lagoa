import SwiftUI

/// Tela 2: lagoa com moldura de madeira, placar por cima e, quando há sala,
/// o chat à direita (73% / 27%).
/// No iPhone deitado (altura compacta) a lagoa é limitada pela altura: o placar
/// vai para uma coluna à esquerda e o chat vira uma coluna estreita à direita,
/// que abre o painel completo por cima só quando o jogador pede.
struct GameArenaView: View {
    @Environment(MultipeerManager.self) private var multipeer
    @Environment(\.verticalSizeClass) private var verticalSizeClass
    @State private var isChatPanelOpen = false
    let engine: GameEngine
    let localPlayerId: String
    /// "Jogar de novo". Sem ela, o motor recomeça sozinho (treino).
    /// No cliente (motor espelho) quem recomeça é o host.
    var onRestart: (() -> Void)? = nil
    let onExit: () -> Void

    @State private var feedback: GameFeedback

    init(engine: GameEngine, localPlayerId: String, onRestart: (() -> Void)? = nil, onExit: @escaping () -> Void) {
        self.engine = engine
        self.localPlayerId = localPlayerId
        self.onRestart = onRestart
        self.onExit = onExit
        _feedback = State(initialValue: GameFeedback(localPlayerId: localPlayerId))
    }

    private var isCompact: Bool { verticalSizeClass == .compact }

    var body: some View {
        GeometryReader { geo in
            if isCompact {
                compactLayout(in: geo.size)
            } else {
                // No topo: se a coluna ao lado passar da altura (teclado aberto), o campo do chat não desce junto.
                HStack(alignment: .top, spacing: 0) {
                    pond
                        .padding(12)
                        .frame(width: multipeer.isInRoom ? geo.size.width * 0.73 : geo.size.width)
                    if multipeer.isInRoom {
                        ChatSidebarView()
                            .frame(width: geo.size.width * 0.27)
                    }
                }
            }
        }
        .background(Palette.cream.ignoresSafeArea())
        .overlay {
            if engine.phase == .finished {
                results.transition(.opacity)
            }
        }
        .animation(.easeOut(duration: 0.3), value: engine.phase)
        .onAppear {
            if !engine.isMirror, engine.phase != .playing { engine.start() }
            Haptics.prepare()
            feedback.update(with: engine)
        }
        .onDisappear { feedback.stop() }
        // O cliente recebe fim e pausa por foto do host, às vezes com o relógio parado.
        .onChange(of: engine.phase) { feedback.update(with: engine) }
        .onChange(of: engine.isPaused) { feedback.update(with: engine) }
        .statusBarHidden()
        .persistentSystemOverlays(.hidden)
    }

    /// iPhone deitado: placar | lagoa na altura toda | chat recolhido.
    private func compactLayout(in size: CGSize) -> some View {
        HStack(spacing: 10) {
            TopHUDView(engine: engine, localPlayerId: localPlayerId, layout: .rail, onExit: onExit)
                .frame(width: EmojiRail.width(multipeer))
            pond
            if multipeer.isInRoom {
                ChatDockView(isPanelOpen: $isChatPanelOpen, showsEmojiButton: false)
            }
        }
        .padding(.vertical, 8)
        .padding(.horizontal, 6)
        // Teclado aberto: o placar pode passar da altura que sobra. Presa a ela,
        // a conversa fica inteira acima do teclado.
        .frame(width: size.width, height: size.height, alignment: .top)
        .overlay(alignment: .trailing) {
            if isChatPanelOpen, multipeer.isInRoom {
                ChatSidebarView(onClose: { isChatPanelOpen = false })
                    .frame(width: min(320, size.width * 0.44))
                    .frame(maxHeight: .infinity)
                    .background(Palette.cream, in: RoundedRectangle(cornerRadius: 24))
                    .overlay(RoundedRectangle(cornerRadius: 24).strokeBorder(Palette.wood, lineWidth: 4))
                    .clipShape(RoundedRectangle(cornerRadius: 24))
                    .shadow(color: Palette.ink.opacity(0.25), radius: 16, x: -4)
                    .padding([.vertical, .trailing], 6)
                    .transition(.move(edge: .trailing).combined(with: .opacity))
            }
        }
        .animation(.spring(duration: 0.3), value: isChatPanelOpen)
    }

    /// Moldura mais fina no iPhone: cada ponto conta.
    private var frameWidth: CGFloat { isCompact ? 8 : 12 }
    private var frameRadius: CGFloat { isCompact ? 20 : 26 }

    private var pond: some View {
        ZStack {
            PondCanvasView(
                engine: engine,
                localPlayerId: localPlayerId,
                onFrame: { feedback.update(with: engine) },
                onTap: { feedback.tapped($0) }
            )

            VStack {
                if !isCompact {
                    TopHUDView(engine: engine, localPlayerId: localPlayerId, onExit: onExit)
                        .padding(10)
                        // A sombra da moldura desce 5 pt a mais em cima.
                        .padding(.top, 4)
                }
                Spacer()
                if let hint {
                    Text(hint)
                        .font(AppFont.body(15, weight: 700))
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

            if engine.isPaused, engine.phase == .playing { pauseOverlay }
        }
        .clipShape(RoundedRectangle(cornerRadius: frameRadius))
        .overlay(RoundedRectangle(cornerRadius: frameRadius).stroke(Palette.wood, lineWidth: frameWidth))
        .shadow(color: Palette.woodDark, radius: 0, y: isCompact ? 3 : 5)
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
        OverlayCard(title: engine.isMirror ? "Pausado pelo anfitrião" : "Pausado") {
            FeedbackToggles()
            if !engine.isMirror {
                Button("Continuar") { engine.togglePause() }
                    .buttonStyle(ToyButtonStyle(kind: .primary))
            }
            Button("Sair da partida", action: onExit)
                .buttonStyle(ToyButtonStyle(kind: .secondary))
        }
    }

    private var results: some View {
        let summary = RoundSummary(players: engine.players, stats: engine.stats, mode: engine.config.mode)
        let isTraining = !engine.isMirror && onRestart == nil
        let playAgain: (() -> Void)? = engine.isMirror ? nil : {
            if let onRestart { onRestart() } else { engine.start() }
        }
        let note: String
        if engine.isMirror {
            note = "Esperando o anfitrião começar outra rodada…"
        } else if isTraining {
            note = "A lagoa recomeça do zero."
        } else {
            note = "Todo mundo continua na sala e o placar volta a zero."
        }
        return ResultsView(
            summary: summary,
            subtitle: subtitle(isTraining: isTraining),
            localPlayerId: localPlayerId,
            onPlayAgain: playAgain,
            playAgainNote: note,
            onBackToLobby: onExit
        )
    }

    private func subtitle(isTraining: Bool) -> String {
        let seconds = Int(engine.config.duration.rounded())
        let duration = seconds % 60 == 0
            ? (seconds == 60 ? "1 minuto" : "\(seconds / 60) minutos")
            : "\(seconds) segundos"
        if isTraining { return "Treino · \(duration)" }
        let count = engine.players.count
        let players = "\(count) \(count == 1 ? "jogador" : "jogadores") · \(duration)"
        return engine.config.mode == .team ? "Equipe · \(players)" : players
    }
}

/// Liga e desliga som e vibração (fica guardado no aparelho).
struct FeedbackToggles: View {
    @AppStorage(AppSettings.soundKey) private var soundOn = true
    @AppStorage(AppSettings.hapticsKey) private var hapticsOn = true

    var body: some View {
        ViewThatFits {
            HStack(spacing: 10) { toggles }
            VStack(spacing: 8) { toggles }
        }
        .onChange(of: soundOn) { SoundManager.shared.soundSettingChanged() }
    }

    @ViewBuilder
    private var toggles: some View {
        toggle(soundOn ? "Som ligado" : "Som desligado", icon: soundOn ? "speaker.wave.2.fill" : "speaker.slash.fill", isOn: $soundOn)
        toggle(hapticsOn ? "Vibração ligada" : "Vibração desligada", icon: hapticsOn ? "iphone.radiowaves.left.and.right" : "iphone.slash", isOn: $hapticsOn)
    }

    private func toggle(_ title: String, icon: String, isOn: Binding<Bool>) -> some View {
        Button {
            isOn.wrappedValue.toggle()
        } label: {
            Label(title, systemImage: icon)
                .font(AppFont.body(15, weight: 800))
                .foregroundStyle(Palette.ink)
                .padding(.horizontal, 14)
                .frame(minHeight: 44)
                .background(isOn.wrappedValue ? .white : Palette.sand, in: RoundedRectangle(cornerRadius: 14))
                .overlay(RoundedRectangle(cornerRadius: 14).strokeBorder(Palette.lineStrong, lineWidth: 2))
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(isOn.wrappedValue ? .isSelected : [])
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
                    .font(AppFont.display(32))
                    .foregroundStyle(Palette.ink)
                content
            }
            .frame(maxWidth: 380)
            .padding(28)
            .background(Palette.cream, in: RoundedRectangle(cornerRadius: 28))
            .overlay(RoundedRectangle(cornerRadius: 28).stroke(Palette.wood, lineWidth: 4))
        }
        .transition(.opacity)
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
