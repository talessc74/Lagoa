import SwiftUI

/// Quiz do Brejo: a placa com a pergunta, as folhas com as respostas e os
/// sapinhos na margem. Mesma moldura da arena da lagoa: no iPad o placar fica
/// em cima e o chat à direita; no iPhone, placar em coluna e chat recolhido.
struct QuizArenaView: View {
    @Environment(MultipeerManager.self) private var multipeer
    @Environment(\.verticalSizeClass) private var verticalSizeClass
    let engine: QuizEngine
    /// "Jogar de novo". Sem ela, o motor recomeça sozinho (treino).
    var onRestart: (() -> Void)? = nil
    let onExit: () -> Void

    @State private var isMenuOpen = false
    @State private var isChatPanelOpen = false

    private var isCompact: Bool { verticalSizeClass == .compact }
    private var isTraining: Bool { !engine.isMirror && onRestart == nil }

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
            if engine.view.phase == .finished {
                results.transition(.opacity)
            }
        }
        .animation(.easeOut(duration: 0.3), value: engine.view.phase)
        .task {
            if !engine.isMirror, engine.view.phase != .playing { engine.start() }
            Haptics.prepare()
            SoundManager.shared.setAmbient(engine.view.phase == .playing)
            SoundManager.shared.play(.start)
            while !Task.isCancelled {
                engine.tick(now: Date.timeIntervalSinceReferenceDate)
                try? await Task.sleep(for: .milliseconds(33))
            }
        }
        .onDisappear { SoundManager.shared.setAmbient(false) }
        // No treino, abrir o menu para o relógio.
        .onChange(of: isMenuOpen) { if isTraining { engine.setPaused(isMenuOpen) } }
        .modifier(QuizFeedback(engine: engine))
        .statusBarHidden()
        .persistentSystemOverlays(.hidden)
    }

    private func compactLayout(in size: CGSize) -> some View {
        HStack(spacing: 10) {
            QuizHUDView(engine: engine, isRail: true) { isMenuOpen = true }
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
                    .padding([.vertical, .trailing], 6)
                    .transition(.move(edge: .trailing).combined(with: .opacity))
            }
        }
        .animation(.spring(duration: 0.3), value: isChatPanelOpen)
    }

    // MARK: Lagoa

    private var pond: some View {
        let radius: CGFloat = isCompact ? 20 : 26
        return ZStack {
            RadialGradient(
                colors: [Palette.waterLight, Palette.water, Palette.waterDeep],
                center: UnitPoint(x: 0.45, y: 0.4), startRadius: 0, endRadius: 700
            )
            .accessibilityHidden(true)

            VStack(spacing: isCompact ? 6 : 14) {
                if !isCompact {
                    QuizHUDView(engine: engine, isRail: false) { isMenuOpen = true }
                }
                QuizSign(engine: engine, compact: isCompact)
                QuizPondView(engine: engine, hint: hint)
            }
            .padding(isCompact ? 12 : 20)

            if isMenuOpen { menu }
        }
        .clipShape(RoundedRectangle(cornerRadius: radius))
        .overlay(RoundedRectangle(cornerRadius: radius).stroke(Palette.wood, lineWidth: isCompact ? 8 : 12))
        .shadow(color: Palette.woodDark, radius: 0, y: isCompact ? 3 : 5)
    }

    private var hint: String {
        let view = engine.view
        if view.step == .reveal, let leaf = view.correctLeaf, view.options.indices.contains(leaf) {
            return "Resposta: \(QuizOptionLabel(view.options[leaf]).words)"
        }
        guard engine.isPlaying else { return "Você está assistindo. Entra na próxima partida!" }
        if view.isWaiting == true { return "Esperando a pergunta chegar para todos…" }
        if view.step == .reading { return "Preste atenção na pergunta…" }
        switch engine.localJump?.isCorrect {
        case true?: return "Isso! Você acertou!"
        case false?: return "Ops, a folha afundou! Você volta na próxima."
        case nil: return engine.localJump == nil ? "Toque na folha da resposta!" : "Lá vai o sapinho…"
        }
    }

    private var menu: some View {
        ZStack {
            Color.black.opacity(0.35)
            VStack(spacing: isCompact ? 10 : 16) {
                Text(isTraining ? "Pausado" : "Sair da partida?")
                    .font(AppFont.display(isCompact ? 26 : 32))
                    .foregroundStyle(Palette.ink)
                FeedbackToggles()
                Button("Continuar jogando") { isMenuOpen = false }
                    .buttonStyle(ToyButtonStyle(kind: .primary))
                Button("Sair da partida", action: onExit)
                    .buttonStyle(ToyButtonStyle(kind: .secondary))
            }
            .frame(maxWidth: 380)
            .padding(isCompact ? 18 : 28)
            .background(Palette.cream, in: RoundedRectangle(cornerRadius: 28))
            .overlay(RoundedRectangle(cornerRadius: 28).stroke(Palette.wood, lineWidth: 4))
        }
        .transition(.opacity)
    }

    // MARK: Fim

    private var results: some View {
        let view = engine.view
        let playAgain: (() -> Void)? = engine.isMirror ? nil : {
            isMenuOpen = false
            if let onRestart { onRestart() } else { engine.start() }
        }
        let note: String
        if engine.isMirror {
            note = "Esperando o anfitrião começar outra rodada…"
        } else if isTraining {
            note = "Vêm perguntas novas."
        } else {
            note = "Todo mundo continua na sala, com perguntas novas."
        }
        let count = view.players.count
        let who = isTraining ? "treino" : "\(count) \(count == 1 ? "jogador" : "jogadores")"
        return ResultsView(
            summary: RoundSummary(quizPlayers: view.players, stats: view.stats),
            subtitle: "Quiz · \(who) · \(view.questionCount) perguntas",
            localPlayerId: engine.localPlayerId,
            onPlayAgain: playAgain,
            playAgainNote: note,
            onBackToLobby: onExit
        )
    }
}

/// Sons e vibração, a partir do que mudou na tela (igual no host e no cliente).
private struct QuizFeedback: ViewModifier {
    let engine: QuizEngine

    func body(content: Content) -> some View {
        content
            .onChange(of: engine.view.questionNumber) { _, number in
                if number > 1 { SoundManager.shared.play(.stageChime) }
            }
            .onChange(of: engine.view.step) { _, step in
                switch step {
                case .reading: break
                case .answering: SoundManager.shared.play(.drip)
                case .reveal: SoundManager.shared.play(.twinkle)
                }
            }
            .onChange(of: engine.localJump != nil) { _, jumped in
                guard jumped else { return }
                SoundManager.shared.play(.jump)
                Haptics.play(.hop)
            }
            .onChange(of: engine.localJump?.isCorrect) { _, isCorrect in
                guard let isCorrect else { return }
                SoundManager.shared.play(isCorrect ? .firefly : .splash)
                Haptics.play(isCorrect ? .perfect : .splash)
            }
            .onChange(of: engine.secondsLeft) { _, seconds in
                guard engine.view.step == .answering, engine.refusal(for: engine.localPlayerId) == nil,
                      (1...3).contains(seconds) else { return }
                SoundManager.shared.play(.tick(final: seconds == 1))
                Haptics.play(.countdown)
            }
            .onChange(of: engine.view.phase) { _, phase in
                SoundManager.shared.setAmbient(phase == .playing)
                guard phase == .finished else { return }
                SoundManager.shared.play(.fanfare)
                let best = engine.view.players.map(\.score).max() ?? 0
                let mine = engine.player(engine.localPlayerId)?.score ?? -1
                Haptics.play(best > 0 && mine == best ? .win : .finish)
            }
    }
}

// MARK: - Placa da pergunta

private struct QuizSign: View {
    let engine: QuizEngine
    let compact: Bool

    var body: some View {
        let view = engine.view
        VStack(spacing: compact ? 2 : 8) {
            HStack {
                Text(view.topic.title)
                    .foregroundStyle(Palette.goText)
                Spacer(minLength: 8)
                if view.step == .answering {
                    Label("\(engine.secondsLeft)", systemImage: "timer")
                        .monospacedDigit()
                        .foregroundStyle(engine.secondsLeft <= 3 ? Palette.actionDark : Palette.inkMid)
                        .accessibilityLabel("Faltam \(engine.secondsLeft) segundos")
                }
            }
            .font(AppFont.bodyFixed(compact ? 14 : 18, weight: 800))
            Text(view.text)
                .font(AppFont.displayFixed(compact ? 22 : 36))
                .foregroundStyle(Palette.ink)
                .multilineTextAlignment(.center)
                .lineLimit(2)
                .minimumScaleFactor(0.6)
                .frame(maxWidth: .infinity, minHeight: compact ? 34 : 58)
                .accessibilityAddTraits(.isHeader)
            timeBar(fraction: view.step == .answering ? CGFloat(engine.secondsLeft) / CGFloat(engine.rules.answerTime) : (view.step == .reading ? 1 : 0))
        }
        .padding(.horizontal, compact ? 14 : 24)
        .padding(.vertical, compact ? 6 : 14)
        .background(Palette.cream, in: RoundedRectangle(cornerRadius: compact ? 16 : 24))
        .overlay(RoundedRectangle(cornerRadius: compact ? 16 : 24).strokeBorder(Palette.woodLight, lineWidth: compact ? 3 : 5))
        .fixedSize(horizontal: false, vertical: true)
    }

    private func timeBar(fraction: CGFloat) -> some View {
        GeometryReader { geo in
            ZStack(alignment: .leading) {
                Capsule().fill(Palette.line)
                Capsule()
                    .fill(engine.secondsLeft <= 3 ? Palette.timerWarning : Palette.go)
                    .frame(width: geo.size.width * min(1, max(0, fraction)))
                    .animation(.linear(duration: 0.9), value: fraction)
            }
        }
        .frame(height: compact ? 6 : 10)
        .accessibilityHidden(true)
    }
}

// MARK: - Placar

/// Menu, sapinhos com pontos e em que pergunta está. Faixa no iPad, coluna no iPhone.
private struct QuizHUDView: View {
    let engine: QuizEngine
    let isRail: Bool
    let onMenu: () -> Void

    var body: some View {
        if isRail {
            RailWithEmojis { items } footer: { EmptyView() }
        } else {
            HStack(spacing: 8) {
                items
                Spacer(minLength: 0)
            }
        }
    }

    @ViewBuilder
    private var items: some View {
        Button(action: onMenu) {
            Image(systemName: "pause.fill")
                .font(.system(size: 20, weight: .bold))
                .foregroundStyle(Palette.ink)
                .frame(width: 48, height: 48)
                .background(Palette.cream.opacity(0.92), in: Circle())
                .overlay(Circle().stroke(isRail ? Palette.lineStrong : .white, lineWidth: 3))
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Menu da partida")
        Text("\(engine.view.questionNumber) de \(engine.view.questionCount)")
            .font(AppFont.bodyFixed(15, weight: 800))
            .foregroundStyle(.white)
            .padding(.horizontal, 14)
            .frame(height: isRail ? 28 : 40)
            .background(Palette.stagePill.opacity(0.88), in: Capsule())
            .accessibilityLabel("Pergunta \(engine.view.questionNumber) de \(engine.view.questionCount)")
        ForEach(engine.view.players) { player in
            card(player)
        }
    }

    private var answeredMark: some View {
        Image(systemName: "checkmark.circle.fill")
            .font(.system(size: 18, weight: .bold))
            .foregroundStyle(Palette.goText)
            .transition(.scale)
    }

    private func card(_ player: PlayerState) -> some View {
        let jumped = engine.view.step == .answering && engine.view.answered.contains(player.id)
        let isLocal = player.id == engine.localPlayerId
        let crowded = ScoreCard.isCrowded(engine.view.players.count)
        // Cinco sapos no iPhone: nome e pontos na mesma linha, para caber na altura.
        let isRow = isRail && crowded
        let text = isRow ? AnyLayout(HStackLayout(spacing: 6)) : AnyLayout(VStackLayout(alignment: .leading, spacing: 0))
        return HStack(spacing: 6) {
            FrogView(look: player.look, showsBelly: false)
                .frame(width: isRail || crowded ? 24 : 30)
            text {
                Text(isLocal ? "Você" : player.name)
                    .font(AppFont.bodyFixed(13, weight: 800))
                    .foregroundStyle(Palette.inkMid)
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
                Text("\(player.score)")
                    .font(AppFont.displayFixed(isRail ? 17 : 20))
                    .foregroundStyle(Palette.ink)
                    .monospacedDigit()
                    .lineLimit(1)
                    .layoutPriority(1)
                    .contentTransition(.numericText())
                    .animation(.snappy, value: player.score)
            }
            .trimsBelowDigits(isRow ? 0 : (isRail ? 17 : 20))
            Spacer(minLength: 0)
            if jumped, !crowded { answeredMark }
        }
        .padding(.horizontal, 8)
        .frame(maxWidth: isRail ? .infinity : 160, minHeight: isRow ? 32 : (isRail ? 44 : 52), maxHeight: isRow ? 32 : nil)
        .background(Palette.cream.opacity(0.94), in: RoundedRectangle(cornerRadius: 14))
        .overlay(RoundedRectangle(cornerRadius: 14).stroke(Color(hex: player.colorHex), lineWidth: isLocal ? 4 : 2))
        // Sem largura sobrando, o "já pulou" vai no canto do cartão.
        .overlay(alignment: .topTrailing) {
            if jumped, crowded {
                answeredMark
                    .background(Palette.cream, in: Circle())
                    .offset(x: 4, y: -6)
            }
        }
        .animation(.spring(duration: 0.3), value: jumped)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(isLocal ? "Você" : player.name), \(player.score) pontos" + (jumped ? ", já pulou" : ""))
    }
}

#Preview(traits: .landscapeLeft) {
    QuizArenaView(
        engine: QuizEngine(
            players: [
                PlayerState(id: "local", name: "Lucas", colorHex: FrogColor.esmeralda.hex),
                PlayerState(id: "b", name: "Bia", colorHex: FrogColor.solar.hex),
            ],
            localPlayerId: "local", difficulty: .calm
        ),
        onExit: {}
    )
    .environment(MultipeerManager())
}
