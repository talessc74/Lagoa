import SwiftUI

/// Tela do Pega-pega do Jacaré: placar em cima, a lagoa no meio e, na sala,
/// o chat à direita.
struct TagArenaView: View {
    @Environment(MultipeerManager.self) private var multipeer
    @Environment(\.verticalSizeClass) private var verticalSizeClass
    let engine: TagEngine
    /// `nil` no cliente: quem recomeça é o anfitrião.
    var onRestart: (() -> Void)?
    let onExit: () -> Void

    @State private var feedback: TagFeedback
    @State private var showsMenu = false
    @State private var isChatPanelOpen = false

    init(engine: TagEngine, onRestart: (() -> Void)? = nil, onExit: @escaping () -> Void) {
        self.engine = engine
        self.onRestart = onRestart
        self.onExit = onExit
        _feedback = State(initialValue: TagFeedback(localPlayerId: engine.localPlayerId))
    }

    private var state: TagState { engine.state }
    private var isCompact: Bool { verticalSizeClass == .compact }

    var body: some View {
        GeometryReader { geo in
            // No topo: se a coluna ao lado passar da altura (teclado aberto), o campo do chat não desce junto.
            HStack(alignment: .top, spacing: isCompact ? 8 : 0) {
                VStack(spacing: isCompact ? 6 : 10) {
                    hud
                    pond
                }
                .padding(isCompact ? 6 : 12)
                .frame(maxWidth: .infinity)
                if multipeer.isInRoom {
                    if isCompact {
                        ChatDockView(isPanelOpen: $isChatPanelOpen)
                            .padding(.vertical, 6)
                    } else {
                        ChatSidebarView()
                            .frame(width: geo.size.width * 0.27)
                    }
                }
            }
            // Teclado aberto: o placar pode passar da altura que sobra. Presa a ela,
            // a conversa fica inteira acima do teclado.
            .frame(width: geo.size.width, height: geo.size.height, alignment: .top)
            .overlay(alignment: .trailing) {
                if isChatPanelOpen, isCompact, multipeer.isInRoom {
                    ChatSidebarView(onClose: { isChatPanelOpen = false })
                        .frame(width: min(320, geo.size.width * 0.44))
                        .frame(maxHeight: .infinity)
                        .background(Palette.cream, in: RoundedRectangle(cornerRadius: 24))
                        .overlay(RoundedRectangle(cornerRadius: 24).strokeBorder(Palette.wood, lineWidth: 4))
                        .clipShape(RoundedRectangle(cornerRadius: 24))
                        .padding([.vertical, .trailing], 6)
                        .transition(.move(edge: .trailing).combined(with: .opacity))
                }
            }
            .animation(.spring(duration: 0.3), value: isChatPanelOpen)
        }
        .background(Palette.cream.ignoresSafeArea())
        .overlay {
            if state.phase == .finished {
                results.transition(.opacity)
            }
        }
        .animation(.easeOut(duration: 0.3), value: state.phase)
        .onAppear {
            Haptics.prepare()
            feedback.update(with: state)
        }
        .onDisappear { feedback.stop() }
        // O fim pode chegar com a lagoa já parada (alguém saiu da sala).
        .onChange(of: state.phase) { feedback.update(with: state) }
        .onChange(of: showsMenu) { engine.setPaused(showsMenu) }
        .statusBarHidden()
        .persistentSystemOverlays(.hidden)
    }

    // MARK: Placar

    private var hud: some View {
        HStack(spacing: isCompact ? 6 : 10) {
            Button {
                showsMenu = true
            } label: {
                Image(systemName: engine.mode == .practice ? "pause.fill" : "xmark")
                    .font(.system(size: 20, weight: .bold))
                    .foregroundStyle(Palette.ink)
                    .frame(width: 48, height: 48)
                    .background(.white, in: Circle())
                    .overlay(Circle().strokeBorder(Palette.line, lineWidth: 3))
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Menu da partida")
            ForEach(state.players) { player in
                TagScoreCard(
                    player: player,
                    isLocal: player.id == engine.localPlayerId,
                    isCroc: state.isCroc(player.id),
                    compact: isCompact,
                    crowded: ScoreCard.isCrowded(state.players.count)
                )
            }
            Spacer(minLength: 0)
            timer
        }
    }

    private var timer: some View {
        let seconds = state.stage == .chase ? state.secondsLeft : (state.stage == .ready ? Int(state.rules.turnDuration) : 0)
        let ending = state.stage == .chase && seconds <= 5
        return VStack(spacing: isCompact ? -4 : -2) {
            Text("\(seconds)")
                .font(AppFont.displayFixed(isCompact ? 22 : 30))
                .monospacedDigit()
            Text("rodada \(min(state.turnIndex + 1, state.crocOrder.count)) de \(state.crocOrder.count)")
                .font(AppFont.bodyFixed(isCompact ? 11 : 13, weight: 800))
        }
        .foregroundStyle(Palette.cream)
        .lineLimit(1)
        .minimumScaleFactor(0.7)
        .padding(.horizontal, 8)
        .frame(width: isCompact ? 92 : 116, height: isCompact ? 48 : 58)
        .background(ending ? Palette.actionStrong : Palette.ink, in: RoundedRectangle(cornerRadius: 16))
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Faltam \(seconds) segundos. Rodada \(state.turnIndex + 1) de \(state.crocOrder.count)")
    }

    // MARK: Lagoa

    private var pond: some View {
        ZStack {
            TagPondView(
                engine: engine,
                onFrame: { feedback.update(with: engine.state) },
                onTap: { feedback.tapped($0) }
            )
            if state.phase == .playing {
                switch state.stage {
                case .ready: readyCard.transition(.scale(scale: 0.8).combined(with: .opacity))
                case .recap: recapCard.transition(.scale(scale: 0.8).combined(with: .opacity))
                case .chase: hintBar
                }
            }
            if showsMenu { menu }
        }
        .animation(.spring(duration: 0.3), value: state.stage)
        .clipShape(RoundedRectangle(cornerRadius: isCompact ? 20 : 26))
        .overlay(RoundedRectangle(cornerRadius: isCompact ? 20 : 26).strokeBorder(Palette.wood, lineWidth: isCompact ? 5 : 8))
    }

    private var crocName: String { state.player(state.croc.playerId)?.name ?? "" }

    /// Antes de cada rodada: quem é quem e o que fazer com o dedo.
    private var readyCard: some View {
        TagCard(compact: isCompact) {
            Group {
                if engine.isLocalCroc {
                    CrocFaceView()
                } else if let me = state.player(engine.localPlayerId) {
                    FrogView(look: me.look)
                } else {
                    CrocFaceView()
                }
            }
            .frame(width: isCompact ? 72 : 120)
        } text: {
            Text(engine.isLocalCroc ? "Você é o jacaré!" : "\(crocName) é o jacaré!")
                .font(AppFont.display(isCompact ? 26 : 38, relativeTo: .title))
                .accessibilityAddTraits(.isHeader)
            Text(readyHelp)
                .font(AppFont.body(isCompact ? 16 : 21, weight: 700))
                .foregroundStyle(Palette.inkMid)
            Text("Começa em \(max(1, state.secondsLeft))")
                .font(AppFont.display(isCompact ? 20 : 28, relativeTo: .title2))
                .monospacedDigit()
                .foregroundStyle(Palette.actionDark)
        }
    }

    private var readyHelp: String {
        if engine.isWatching { return "Você está assistindo. Entra na próxima partida!" }
        return engine.isLocalCroc
            ? "Arraste o dedo na água e pegue os sapos."
            : "Toque nas folhas para fugir e juntar moedas."
    }

    private var recapCard: some View {
        let catches = state.frogs.reduce(0) { $0 + $1.timesCaught }
        let escaped = state.frogs.filter { $0.timesCaught == 0 }.compactMap { state.player($0.playerId)?.name }
        return TagCard(compact: isCompact) {
            CrocFaceView().frame(width: isCompact ? 72 : 120)
        } text: {
            Text("Fim da rodada!")
                .font(AppFont.display(isCompact ? 26 : 38, relativeTo: .title))
                .accessibilityAddTraits(.isHeader)
            Text(catches == 0 ? "O jacaré ficou só com cócegas." : "O jacaré pegou \(catches) \(catches == 1 ? "vez" : "vezes").")
                .font(AppFont.body(isCompact ? 16 : 21, weight: 700))
                .foregroundStyle(Palette.inkMid)
            if !escaped.isEmpty {
                Text("\(escaped.formatted(.list(type: .and).locale(Locale(identifier: "pt_BR")))) \(escaped.count == 1 ? "escapou" : "escaparam")! +\(TagRules.escapePoints)")
                    .font(AppFont.display(isCompact ? 19 : 26, relativeTo: .title3))
                    .foregroundStyle(Palette.goText)
            }
        }
    }

    @ViewBuilder
    private var hintBar: some View {
        if let hint {
            Text(hint)
                .font(AppFont.body(isCompact ? 15 : 19, weight: 800))
                .foregroundStyle(Palette.cream)
                .padding(.horizontal, 18)
                .padding(.vertical, 8)
                .background(Palette.ink.opacity(0.82), in: Capsule())
                .padding(.bottom, isCompact ? 10 : 16)
                .frame(maxHeight: .infinity, alignment: .bottom)
                .allowsHitTesting(false)
        }
    }

    private var hint: String? {
        if engine.isWatching { return "Você está assistindo. Entra na próxima partida!" }
        if state.frog(engine.localPlayerId)?.isCaught == true { return "Ops, o jacaré pegou! Você já volta." }
        return nil
    }

    // MARK: Menu e fim

    private var menu: some View {
        ZStack {
            Color.black.opacity(0.35)
            VStack(spacing: isCompact ? 10 : 16) {
                Text(engine.mode == .practice ? "Pausado" : "Sair da partida?")
                    .font(AppFont.display(isCompact ? 24 : 32))
                    .foregroundStyle(Palette.ink)
                FeedbackToggles()
                Button("Continuar jogando") { showsMenu = false }
                    .buttonStyle(ToyButtonStyle(kind: .primary))
                Button("Sair da partida", action: onExit)
                    .buttonStyle(ToyButtonStyle(kind: .secondary))
            }
            .frame(maxWidth: 380)
            .padding(isCompact ? 16 : 28)
            .background(Palette.cream, in: RoundedRectangle(cornerRadius: 28))
            .overlay(RoundedRectangle(cornerRadius: 28).strokeBorder(Palette.wood, lineWidth: 4))
        }
        .transition(.opacity)
    }

    private var results: some View {
        let count = state.players.count
        let note: String
        switch engine.mode {
        case .mirror: note = "Esperando o anfitrião começar outra partida…"
        case .practice: note = "A lagoa muda de lugar e o placar volta a zero."
        case .host: note = "Todo mundo continua na sala e outro começa de jacaré."
        }
        return ResultsView(
            summary: RoundSummary(tagPlayers: state.players, stats: state.stats),
            subtitle: engine.mode == .practice ? "Pega-pega · treino" : "Pega-pega · \(count) \(count == 1 ? "jogador" : "jogadores")",
            localPlayerId: engine.localPlayerId,
            onPlayAgain: engine.mode == .mirror ? nil : onRestart,
            playAgainNote: note,
            onBackToLobby: onExit
        )
    }
}

/// Aviso grande no meio da lagoa: figura à esquerda, texto à direita.
private struct TagCard<Figure: View, Message: View>: View {
    let compact: Bool
    let figure: Figure
    let text: Message

    init(compact: Bool, @ViewBuilder figure: () -> Figure, @ViewBuilder text: () -> Message) {
        self.compact = compact
        self.figure = figure()
        self.text = text()
    }

    var body: some View {
        HStack(spacing: compact ? 14 : 24) {
            figure
            VStack(alignment: .leading, spacing: compact ? 2 : 6) { text }
        }
        .foregroundStyle(Palette.ink)
        .padding(.horizontal, compact ? 20 : 32)
        .padding(.vertical, compact ? 12 : 24)
        .background(Palette.cream, in: RoundedRectangle(cornerRadius: 28))
        .overlay(RoundedRectangle(cornerRadius: 28).strokeBorder(Palette.wood, lineWidth: 4))
        .padding(12)
        .allowsHitTesting(false)
        .accessibilityElement(children: .combine)
    }
}

private struct TagScoreCard: View {
    let player: PlayerState
    let isLocal: Bool
    let isCroc: Bool
    let compact: Bool
    /// Mais de quatro na sala: a figura encolhe para o nome caber.
    let crowded: Bool

    private var figureWidth: CGFloat {
        if crowded { return compact ? 24 : 30 }
        return compact ? 30 : 42
    }

    var body: some View {
        let tint = Color(hex: player.colorHex)
        HStack(spacing: compact ? 5 : 8) {
            Group {
                if isCroc { CrocFaceView() } else { FrogView(look: player.look, showsBelly: false) }
            }
            .frame(width: figureWidth)
            VStack(alignment: .leading, spacing: compact ? -4 : -1) {
                Text(isLocal ? "Você" : player.name)
                    .font(AppFont.bodyFixed(compact ? 13 : 15, weight: 800))
                    .foregroundStyle(Palette.inkMid)
                    .lineLimit(1)
                    .minimumScaleFactor(crowded ? 0.6 : 0.8)
                Text("\(player.score)")
                    .font(AppFont.displayFixed(compact ? 19 : 24))
                    .monospacedDigit()
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
                    .contentTransition(.numericText())
                    .animation(.snappy, value: player.score)
            }
            .trimsBelowDigits(compact ? 19 : 24)
        }
        .foregroundStyle(Palette.ink)
        .padding(.horizontal, crowded ? 10 : (compact ? 8 : 12))
        .frame(maxWidth: compact ? 130 : 180, minHeight: compact ? 48 : 58, alignment: .leading)
        .background(isCroc ? Color(hex: "#E6F4D7") : .white, in: RoundedRectangle(cornerRadius: 16))
        .overlay(RoundedRectangle(cornerRadius: 16).strokeBorder(tint, lineWidth: isLocal ? 5 : 3))
        .animation(.spring(duration: 0.3), value: isCroc)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(isLocal ? "Você" : player.name), \(player.score) pontos\(isCroc ? ", é o jacaré" : "")")
    }
}

/// Sons da lagoa inteira; vibração só para o que acontece com você.
@MainActor
final class TagFeedback {
    private let localPlayerId: String
    private var reader = TagEventReader()
    private var lastStage: TagStage?
    private var lastPhase: GamePhase?
    private var lastSecond = 0

    init(localPlayerId: String) {
        self.localPlayerId = localPlayerId
    }

    func update(with state: TagState) {
        reader.fresh(in: state).forEach(play)
        if state.phase != lastPhase {
            lastPhase = state.phase
            SoundManager.shared.setAmbient(state.phase == .playing)
            if state.phase == .finished { playEnd(state) }
        }
        guard state.phase == .playing else { return }
        if state.stage != lastStage {
            lastStage = state.stage
            switch state.stage {
            case .ready: SoundManager.shared.play(.stageChime)
            case .chase: SoundManager.shared.play(.start)
            case .recap: SoundManager.shared.play(.twinkle)
            }
        }
        let second = state.secondsLeft
        if state.stage == .chase, second != lastSecond, (1...3).contains(second) {
            SoundManager.shared.play(.tick(final: true))
            Haptics.play(.countdown)
        }
        lastSecond = second
    }

    /// Resposta na hora ao toque do próprio jogador.
    func tapped(_ outcome: TagTapOutcome) {
        switch outcome {
        case .tooFar, .taken:
            SoundManager.shared.play(.blocked)
            Haptics.play(.blocked)
        case .hopping, .queued, .swimming, .requested, .notNow:
            break
        }
    }

    func stop() {
        SoundManager.shared.setAmbient(false)
    }

    private func play(_ event: TagEvent) {
        let mine = event.playerId == localPlayerId
        switch event.kind {
        case .hop:
            SoundManager.shared.play(.jump)
            if mine { Haptics.play(.hop) }
        case .coin:
            SoundManager.shared.play(.centerLand(combo: 2))
            if mine { Haptics.play(.land(combo: 1)) }
        case .caught:
            // Boing de desenho animado: é cócega, não mordida.
            SoundManager.shared.play(.boing)
            SoundManager.shared.play(.splash)
            if mine { Haptics.play(.perfect) }
            if event.frogId == localPlayerId { Haptics.play(.splash) }
        case .escaped:
            if mine { Haptics.play(.perfect) }
        }
    }

    private func playEnd(_ state: TagState) {
        let best = state.players.map(\.score).max() ?? 0
        SoundManager.shared.play(.fanfare)
        Haptics.play(best > 0 && state.player(localPlayerId)?.score == best ? .win : .finish)
    }
}

#Preview("Treino", traits: .landscapeLeft) {
    TagArenaView(
        engine: TagEngine(
            players: [PlayerState(id: "local", name: "Lucas", colorHex: FrogColor.esmeralda.hex)],
            localPlayerId: "local", difficulty: .breeze, duration: 120, mode: .practice
        ),
        onRestart: {},
        onExit: {}
    )
    .environment(MultipeerManager())
}
