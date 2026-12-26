import SwiftUI

/// Pesca de Libélulas: a lagoa com as libélulas voando e os sapos na margem de baixo.
/// Mesma moldura da arena da lagoa: no iPad, placar em cima e chat à direita;
/// no iPhone deitado, placar em coluna e chat recolhido.
struct DragonflyArenaView: View {
    @Environment(MultipeerManager.self) private var multipeer
    @Environment(\.verticalSizeClass) private var verticalSizeClass
    let engine: DragonflyEngine
    let localPlayerId: String
    /// "Jogar de novo". Sem ela, o motor recomeça sozinho (treino).
    let onRestart: (() -> Void)?
    let onExit: () -> Void

    @State private var feedback: DragonflyFeedback
    @State private var isMenuOpen = false
    @State private var isShowingRules = false
    @State private var isChatPanelOpen = false
    @State private var hasPlayed = false

    init(engine: DragonflyEngine, localPlayerId: String, onRestart: (() -> Void)? = nil, onExit: @escaping () -> Void) {
        self.engine = engine
        self.localPlayerId = localPlayerId
        self.onRestart = onRestart
        self.onExit = onExit
        _feedback = State(initialValue: DragonflyFeedback(localPlayerId: localPlayerId))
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
        .sheet(isPresented: $isShowingRules) { HowToPlaySheet(info: GameMode.dragonfly.info) }
        .onAppear {
            if !engine.isMirror, engine.phase != .playing { engine.start() }
            Haptics.prepare()
            SoundManager.shared.setAmbient(engine.phase == .playing)
            SoundManager.shared.play(.start)
        }
        .onDisappear { SoundManager.shared.setAmbient(false) }
        .onChange(of: engine.isPaused) { _, paused in
            SoundManager.shared.setAmbient(!paused && engine.phase == .playing)
        }
        .onChange(of: engine.stats[localPlayerId]) { _, mine in
            if let mine, mine.caught + mine.misses > 0 { hasPlayed = true }
        }
        .onChange(of: engine.phase) { _, phase in
            SoundManager.shared.setAmbient(phase == .playing)
            isMenuOpen = false
            switch phase {
            case .playing:
                SoundManager.shared.play(.start)
            case .finished:
                isShowingRules = false
                SoundManager.shared.play(.fanfare)
                let best = engine.players.map(\.score).max() ?? 0
                Haptics.play(best > 0 && engine.player(localPlayerId)?.score == best ? .win : .finish)
            case .lobby:
                break
            }
        }
        .statusBarHidden()
        .persistentSystemOverlays(.hidden)
    }

    // MARK: Molduras

    /// iPhone deitado: placar | lagoa na altura toda | chat recolhido.
    private func compactLayout(in size: CGSize) -> some View {
        HStack(spacing: 10) {
            RailWithEmojis {
                HStack(spacing: 6) {
                    menuButton(size: 44)
                    TimerBadge(seconds: engine.secondsRemaining, compact: true)
                }
                ForEach(engine.players) { card($0, compact: true) }
            } footer: {
                EmptyView()
            }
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

    private func card(_ player: PlayerState, compact: Bool) -> some View {
        ScoreCard(
            player: player, isLocal: player.id == localPlayerId, compact: compact,
            crowded: ScoreCard.isCrowded(engine.players.count)
        )
    }

    private var frameWidth: CGFloat { isCompact ? 8 : 12 }
    private var frameRadius: CGFloat { isCompact ? 20 : 26 }

    private var pond: some View {
        ZStack {
            DragonflyPondView(engine: engine, localPlayerId: localPlayerId, feedback: feedback)

            VStack(spacing: 10) {
                if !isCompact {
                    HStack(spacing: 8) {
                        menuButton(size: 48)
                        ForEach(engine.players) { card($0, compact: false) }
                        Spacer(minLength: 0)
                        TimerBadge(seconds: engine.secondsRemaining)
                    }
                    .padding(10)
                    // A sombra da moldura desce 5 pt a mais em cima.
                    .padding(.top, 4)
                }
                Spacer()
            }

            GeometryReader { geo in
                if let hint {
                    Text(hint)
                        .font(AppFont.body(isCompact ? 16 : 20, weight: 700))
                        .foregroundStyle(Palette.cream)
                        .padding(.horizontal, 18)
                        .padding(.vertical, isCompact ? 5 : 8)
                        .background(Palette.ink.opacity(0.82), in: Capsule())
                        .transition(.opacity)
                        // Entre a faixa onde as libélulas voam e os sapos.
                        .position(PondLayout(size: geo.size).point(CGPoint(x: 0.5, y: 0.7)))
                }
            }
            .allowsHitTesting(false)
            .animation(.easeOut(duration: 0.3), value: hint)

            if engine.phase == .playing, isMenuOpen || engine.isPaused { menu }
        }
        .clipShape(RoundedRectangle(cornerRadius: frameRadius))
        .overlay(RoundedRectangle(cornerRadius: frameRadius).stroke(Palette.wood, lineWidth: frameWidth))
        .shadow(color: Palette.woodDark, radius: 0, y: isCompact ? 3 : 5)
    }

    /// Some depois da primeira língua. Quem entrou com a rodada andando só assiste.
    private var hint: String? {
        guard engine.phase == .playing, !engine.isPaused, !isMenuOpen else { return nil }
        guard engine.player(localPlayerId) != nil else {
            return "Você está assistindo. Entra na próxima rodada!"
        }
        return hasPlayed ? nil : "Arraste para mirar e solte a língua!"
    }

    // MARK: Menu

    private func menuButton(size: CGFloat) -> some View {
        Button {
            isMenuOpen = true
            engine.setPaused(true)
        } label: {
            Image(systemName: engine.isMirror ? "line.3.horizontal" : "pause.fill")
                .font(.system(size: size * 0.42, weight: .bold))
                .foregroundStyle(Palette.ink)
                .frame(width: size, height: size)
                .background(Palette.cream.opacity(0.92), in: Circle())
                .overlay(Circle().stroke(.white, lineWidth: 3))
                .contentShape(Circle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Menu da partida")
    }

    private var menuTitle: String {
        guard engine.isMirror else { return "Pausado" }
        return engine.isPaused ? "Pausado pelo anfitrião" : "Menu"
    }

    /// Host e treino pausam a pesca; no cliente ela continua por baixo.
    private var menu: some View {
        ZStack {
            Color.black.opacity(0.35)
            VStack(spacing: isCompact ? 10 : 16) {
                Text(menuTitle)
                    .font(AppFont.display(isCompact ? 24 : 32))
                    .foregroundStyle(Palette.ink)
                FeedbackToggles()
                if !(engine.isMirror && engine.isPaused) {
                    Button("Continuar") {
                        isMenuOpen = false
                        engine.setPaused(false)
                    }
                    .buttonStyle(ToyButtonStyle(kind: .primary))
                }
                Button("Como jogar") { isShowingRules = true }
                    .buttonStyle(ToyButtonStyle(kind: .secondary))
                Button("Sair da partida", action: onExit)
                    .buttonStyle(ToyButtonStyle(kind: .secondary))
            }
            .frame(maxWidth: 380)
            .padding(isCompact ? 16 : 28)
            .background(Palette.cream, in: RoundedRectangle(cornerRadius: 28))
            .overlay(RoundedRectangle(cornerRadius: 28).stroke(Palette.wood, lineWidth: 4))
        }
        .transition(.opacity)
    }

    // MARK: Fim

    private var results: some View {
        let isTraining = !engine.isMirror && onRestart == nil
        let playAgain: (() -> Void)? = engine.isMirror ? nil : {
            if let onRestart { onRestart() } else { engine.start() }
        }
        let note: String
        if engine.isMirror {
            note = "Esperando o anfitrião começar outra rodada…"
        } else if isTraining {
            note = "Vêm libélulas novas!"
        } else {
            note = "Todo mundo continua na sala e o placar volta a zero."
        }
        let minutes = Int(engine.duration) / 60
        let time = "\(minutes) \(minutes == 1 ? "minuto" : "minutos")"
        let count = engine.players.count
        return ResultsView(
            summary: RoundSummary(dragonflyPlayers: engine.players, stats: engine.stats),
            subtitle: isTraining
                ? "Pesca de Libélulas · treino · \(time)"
                : "Pesca de Libélulas · \(count) \(count == 1 ? "jogador" : "jogadores") · \(time)",
            localPlayerId: localPlayerId,
            onPlayAgain: playAgain,
            playAgainNote: note,
            onBackToLobby: onExit
        )
    }
}

#Preview(traits: .landscapeLeft) {
    DragonflyArenaView(
        engine: DragonflyEngine(players: [
            PlayerState(id: "local", name: "Lucas", colorHex: FrogColor.esmeralda.hex),
            PlayerState(id: "b", name: "Bia", colorHex: FrogColor.solar.hex),
        ]),
        localPlayerId: "local",
        onExit: {}
    )
    .environment(MultipeerManager())
}
