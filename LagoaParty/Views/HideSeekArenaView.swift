import SwiftUI

/// Esconde-esconde de Vaga-lume: a lagoa à noite. Quem se esconde toca numa
/// folha; quem procura pula nas folhas vizinhas e segue o brilho.
/// Mesma moldura do jogo da memória, com o chat à direita quando há sala.
struct HideSeekArenaView: View {
    @Environment(MultipeerManager.self) private var multipeer
    let engine: HideSeekEngine
    let localPlayerId: String
    /// "Jogar de novo". Sem ela, o motor recomeça sozinho (treino).
    var onRestart: (() -> Void)? = nil
    let onExit: () -> Void

    @State private var confirmingExit = false

    var body: some View {
        GeometryReader { geo in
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
        .background(Palette.cream.ignoresSafeArea())
        .overlay {
            if engine.phase == .finished {
                results.transition(.opacity)
            }
        }
        .animation(.easeOut(duration: 0.3), value: engine.phase)
        .task {
            if !engine.isMirror, engine.phase != .playing { engine.start() }
            Haptics.prepare()
            SoundManager.shared.setAmbient(engine.phase == .playing)
            SoundManager.shared.play(.start)
            while !Task.isCancelled {
                engine.tick(now: Date.timeIntervalSinceReferenceDate)
                try? await Task.sleep(for: .milliseconds(33))
            }
        }
        .onDisappear { SoundManager.shared.setAmbient(false) }
        .onChange(of: localFrog?.hopTo) { _, target in
            guard target != nil else { return }
            SoundManager.shared.play(.jump)
            Haptics.play(.hop)
        }
        .onChange(of: localFrog?.leaf) { _, leaf in
            // O som também conta se está perto: sobe a cada degrau do brilho.
            guard leaf != nil, let glow = localGlow else { return }
            SoundManager.shared.play(.land(combo: glow.rawValue * 2))
            Haptics.play(.land(combo: glow.rawValue * 2))
            AccessibilityNotification.Announcement(glow.title).post()
        }
        .onChange(of: engine.stage) { _, stage in
            if stage == .seeking { SoundManager.shared.play(.twinkle) }
        }
        .onChange(of: engine.lastResult?.serial) { _, _ in
            guard let result = engine.lastResult else { return }
            let mine = (result.finderId ?? result.hiderId) == localPlayerId
            SoundManager.shared.play(result.finderId == nil ? .stageChime : .firefly)
            if mine { Haptics.play(.perfect) }
            AccessibilityNotification.Announcement(resultText(result)).post()
        }
        .onChange(of: engine.phase) { _, phase in
            SoundManager.shared.setAmbient(phase == .playing)
            guard phase == .finished else { return }
            SoundManager.shared.play(.fanfare)
            let best = engine.players.map(\.score).max() ?? 0
            Haptics.play(best > 0 && engine.player(localPlayerId)?.score == best ? .win : .finish)
        }
        .statusBarHidden()
        .persistentSystemOverlays(.hidden)
    }

    private var isLocalHider: Bool { engine.hiderId == localPlayerId }
    private var localFrog: HideSeekFrog? { engine.frogs[localPlayerId] }
    private var localGlow: HideSeekGlow? { engine.glow(for: localPlayerId) }

    // MARK: Lagoa

    private var pond: some View {
        ZStack {
            NightWater()
            HideSeekPondView(engine: engine, localPlayerId: localPlayerId)
                .padding(.top, 76)
                .padding(.horizontal, 14)
                .padding(.bottom, 58)

            VStack(spacing: 0) {
                HideSeekHUDView(engine: engine, localPlayerId: localPlayerId) { confirmingExit = true }
                    .padding(10)
                    // A sombra da moldura desce 5 pt a mais em cima.
                    .padding(.top, 4)
                Spacer()
                footer
                    .padding(.bottom, 12)
            }

            if engine.phase == .playing, engine.stage == .reveal, let result = engine.lastResult {
                Text(resultText(result))
                    .font(AppFont.display(30))
                    .foregroundStyle(.white)
                    .lineLimit(1)
                    .minimumScaleFactor(0.6)
                    .padding(.horizontal, 26)
                    .padding(.vertical, 10)
                    .background(result.finderId == nil ? Palette.actionStrong : Palette.goShadow, in: Capsule())
                    .overlay(Capsule().stroke(Palette.cream, lineWidth: 4))
                    .padding(.top, 76)
                    .frame(maxHeight: .infinity, alignment: .top)
                    .transition(.scale(scale: 0.6).combined(with: .opacity))
                    .allowsHitTesting(false)
            }

            if confirmingExit { exitOverlay }
        }
        .animation(.spring(duration: 0.3), value: engine.stage)
        .clipShape(RoundedRectangle(cornerRadius: 26))
        .overlay(RoundedRectangle(cornerRadius: 26).stroke(Palette.wood, lineWidth: 12))
        .shadow(color: Palette.woodDark, radius: 0, y: 5)
    }

    @ViewBuilder
    private var footer: some View {
        if let localGlow {
            HStack(spacing: 8) {
                GlowMeter(glow: localGlow)
                HopCounter(hops: engine.hops(of: localPlayerId), prize: engine.prize(for: localPlayerId))
            }
        } else if let hint {
            Pill(text: hint)
        }
    }

    private var hint: String? {
        guard engine.phase == .playing else { return nil }
        guard engine.player(localPlayerId) != nil else {
            return "Você está assistindo. Entra na próxima partida!"
        }
        switch engine.stage {
        case .hiding:
            if isLocalHider { return "Você é o vaga-lume! Toque numa folha para se esconder" }
            guard let hider = engine.hider else { return "O vaga-lume está se escondendo…" }
            return "\(hider.name) está se escondendo. Não vale olhar!"
        case .seeking:
            return isLocalHider ? "Fique quietinho! Se ninguém achar, você ganha +\(HideSeekScoring.escape)" : "Entre por uma folha perto da margem. Menos saltos, mais pontos!"
        case .reveal:
            return nil
        }
    }

    private func resultText(_ result: HideSeekResult) -> String {
        if let finderId = result.finderId {
            let who = finderId == localPlayerId ? "Você" : name(finderId)
            guard let hops = result.hops else { return "\(who) achou! +\(result.points)" }
            return "\(who) achou em \(HopCounter.text(hops))! +\(result.points)"
        }
        guard let hiderId = result.hiderId else { return "O vaga-lume escapou!" }
        return hiderId == localPlayerId ? "Ninguém te achou! +\(result.points)" : "\(name(hiderId)) escapou! +\(result.points)"
    }

    private func name(_ playerId: String) -> String {
        engine.player(playerId)?.name ?? "Alguém"
    }

    private var exitOverlay: some View {
        ZStack {
            Color.black.opacity(0.35)
            VStack(spacing: 16) {
                Text("Sair da partida?")
                    .font(AppFont.display(32))
                    .foregroundStyle(Palette.ink)
                FeedbackToggles()
                Button("Continuar jogando") { confirmingExit = false }
                    .buttonStyle(ToyButtonStyle(kind: .primary))
                Button("Sair da partida", action: onExit)
                    .buttonStyle(ToyButtonStyle(kind: .secondary))
            }
            .frame(maxWidth: 380)
            .padding(28)
            .background(Palette.cream, in: RoundedRectangle(cornerRadius: 28))
            .overlay(RoundedRectangle(cornerRadius: 28).stroke(Palette.wood, lineWidth: 4))
        }
        .transition(.opacity)
    }

    // MARK: Fim

    private var results: some View {
        let playAgain: (() -> Void)? = engine.isMirror ? nil : {
            if let onRestart { onRestart() } else { engine.start() }
        }
        let count = engine.players.count
        let note: String
        if engine.isMirror {
            note = "Esperando o anfitrião começar outra partida…"
        } else if count > 1 {
            note = "Na próxima, outro jogador começa se escondendo."
        } else {
            note = "O computador esconde o vaga-lume em outras folhas."
        }
        return ResultsView(
            summary: RoundSummary(hideSeekPlayers: engine.players, finds: engine.finds),
            subtitle: "Esconde-esconde · \(count > 1 ? "\(count) jogadores" : "treino") · \(HideSeekBoard.title(for: engine.difficulty))",
            localPlayerId: localPlayerId,
            onPlayAgain: playAgain,
            playAgainNote: note,
            onBackToLobby: onExit
        )
    }
}

// MARK: - Folhas, sapos e vaga-lume

struct HideSeekPondView: View {
    let engine: HideSeekEngine
    let localPlayerId: String

    var body: some View {
        GeometryReader { geo in
            let layout = HideSeekLayout(size: geo.size, board: engine.board)
            ZStack(alignment: .topLeading) {
                BankStone()
                    .frame(width: layout.bankWidth * 0.8, height: min(geo.size.height * 0.8, layout.bankWidth * 2.2))
                    .position(layout.bank)

                ForEach(0..<engine.board.leafCount, id: \.self) { leaf in
                    leafButton(leaf, layout: layout)
                }

                if let glow = engine.glow(for: localPlayerId), let leaf = engine.frogs[localPlayerId]?.leaf {
                    GlowLight(glow: glow)
                        .frame(width: layout.cell * 2.4, height: layout.cell * 2.4)
                        .position(layout.center(of: leaf))
                        .allowsHitTesting(false)
                }

                ForEach(engine.players) { player in
                    if let frog = engine.frogs[player.id] {
                        let spot = position(of: player.id, frog: frog, layout: layout)
                        HoppingFrog(look: player.look, hopSerial: frog.hopSerial, size: layout.padSize * 0.55)
                            .position(spot)
                            .animation(.easeInOut(duration: HideSeekEngine.hopDuration), value: spot)
                            .allowsHitTesting(false)
                    }
                }

                if let hidden = engine.hiddenLeaf(for: localPlayerId) {
                    FireflyView()
                        .frame(width: layout.padSize, height: layout.padSize)
                        .position(layout.center(of: hidden))
                        .transition(.scale.combined(with: .opacity))
                        .allowsHitTesting(false)
                }

                // O vaga-lume escondido não está em `frogs`: ele fala do canto, sem mostrar a folha.
                ReactionLayer(corner: .topLeading, follow: .easeInOut(duration: HideSeekEngine.hopDuration)) { id in
                    guard let frog = engine.frogs[id] else { return nil }
                    let spot = position(of: id, frog: frog, layout: layout)
                    let size = layout.padSize * 0.55
                    return FrogAnchor(head: CGPoint(x: spot.x, y: spot.y - size * 0.35), height: size * 0.8)
                }
            }
        }
    }

    private func leafButton(_ leaf: Int, layout: HideSeekLayout) -> some View {
        let refusal = engine.refusal(leaf, by: localPlayerId)
        let searched = engine.searched.contains(leaf)
        return Button {
            if engine.tap(leaf, by: localPlayerId) == .tooFar {
                SoundManager.shared.play(.blocked)
                Haptics.play(.blocked)
            }
        } label: {
            PadSwatch(type: .normal)
                .rotationEffect(.degrees(Double((leaf * 47) % 360)))
                .saturation(searched ? 0.35 : 0.8)
                .brightness(searched ? -0.28 : -0.1)
                .overlay {
                    if refusal == nil {
                        Circle()
                            .strokeBorder(Palette.cream.opacity(0.9), style: StrokeStyle(lineWidth: 3, dash: [7, 5]))
                    }
                }
                .frame(width: layout.padSize, height: layout.padSize)
                .contentShape(Circle())
        }
        .buttonStyle(PadPressStyle())
        // Longe demais continua tocável, para o toque responder.
        .disabled(refusal == .notNow)
        .position(layout.center(of: leaf))
        .accessibilityLabel("Folha \(leaf + 1), fileira \(engine.board.row(of: leaf) + 1), coluna \(engine.board.column(of: leaf) + 1)")
        .accessibilityValue(searched ? "já procuraram aqui" : "")
        .accessibilityHint(refusal == nil ? (engine.stage == .hiding ? "Esconde o vaga-lume" : "Pula para cá") : "")
    }

    /// Sapos na mesma folha (ou na margem) ficam lado a lado.
    private func position(of playerId: String, frog: HideSeekFrog, layout: HideSeekLayout) -> CGPoint {
        let spot = frog.hopTo ?? frog.leaf
        let together = engine.players.filter { player in
            guard let other = engine.frogs[player.id] else { return false }
            return (other.hopTo ?? other.leaf) == spot
        }
        let index = CGFloat(together.firstIndex { $0.id == playerId } ?? 0)
        let shift = (index - CGFloat(together.count - 1) / 2) * layout.padSize * 0.36
        guard let spot else { return CGPoint(x: layout.bank.x, y: layout.bank.y + shift * 1.3) }
        let center = layout.center(of: spot)
        return CGPoint(x: center.x + shift, y: center.y)
    }
}

/// Onde fica cada folha: margem à esquerda e a grade no resto.
struct HideSeekLayout {
    let board: HideSeekBoard
    let cell: CGFloat
    let origin: CGPoint
    let bank: CGPoint
    let bankWidth: CGFloat

    init(size: CGSize, board: HideSeekBoard) {
        self.board = board
        bankWidth = min(size.width * 0.14, 110)
        let gridWidth = size.width - bankWidth
        cell = max(1, min(gridWidth / CGFloat(board.columns), size.height / CGFloat(board.rows)))
        origin = CGPoint(
            x: bankWidth + (gridWidth - cell * CGFloat(board.columns)) / 2,
            y: (size.height - cell * CGFloat(board.rows)) / 2
        )
        bank = CGPoint(x: bankWidth * 0.5, y: size.height * 0.5)
    }

    var padSize: CGFloat { cell * 0.9 }

    func center(of leaf: Int) -> CGPoint {
        // Desalinho fixo por folha, para parecer lagoa e não planilha.
        let jx = CGFloat(((leaf * 37) % 9) - 4) / 4 * cell * 0.03
        let jy = CGFloat(((leaf * 53) % 7) - 3) / 3 * cell * 0.03
        return CGPoint(
            x: origin.x + (CGFloat(board.column(of: leaf)) + 0.5) * cell + jx,
            y: origin.y + (CGFloat(board.row(of: leaf)) + 0.5) * cell + jy
        )
    }
}

/// Luz que pisca em volta do seu sapo: mais forte e mais rápida perto do vaga-lume.
private struct GlowLight: View {
    let glow: HideSeekGlow
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        TimelineView(.animation(minimumInterval: 1.0 / 30.0, paused: reduceMotion)) { timeline in
            let time = timeline.date.timeIntervalSinceReferenceDate
            let turn = time.truncatingRemainder(dividingBy: glow.blinkPeriod) / glow.blinkPeriod
            let pulse = reduceMotion ? 1 : 0.5 + 0.5 * cos(turn * 2 * .pi)
            GeometryReader { geo in
                RadialGradient(
                    colors: [Palette.glow, Palette.glow.opacity(0.45), Palette.glow.opacity(0)],
                    center: .center,
                    startRadius: 0,
                    endRadius: geo.size.width / 2 * (0.5 + 0.5 * glow.strength)
                )
            }
            .opacity(glow.strength * (0.3 + 0.7 * pulse))
        }
        .accessibilityHidden(true)
    }
}

/// Dica em palavras e em luzinhas, para não depender só do brilho.
private struct GlowMeter: View {
    let glow: HideSeekGlow

    var body: some View {
        HStack(spacing: 12) {
            HStack(spacing: 6) {
                ForEach(HideSeekGlow.allCases, id: \.rawValue) { level in
                    let lit = level.rawValue <= glow.rawValue
                    Circle()
                        .fill(lit ? Palette.glow : Palette.cream.opacity(0.25))
                        .frame(width: 16, height: 16)
                }
            }
            Text(glow.title)
                .font(AppFont.display(22))
                .foregroundStyle(Palette.cream)
        }
        .padding(.horizontal, 20)
        .padding(.vertical, 5)
        .background(Palette.ink.opacity(0.85), in: Capsule())
        .allowsHitTesting(false)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Brilho do vaga-lume")
        .accessibilityValue(glow.title)
    }
}

/// Quantos saltos você já deu e quanto vale achar agora.
private struct HopCounter: View {
    let hops: Int
    let prize: Int

    static func text(_ hops: Int) -> String { hops == 1 ? "1 salto" : "\(hops) saltos" }

    var body: some View {
        Text("\(Self.text(hops)) · vale +\(prize)")
            .font(AppFont.display(18))
            .monospacedDigit()
            .foregroundStyle(Palette.cream)
            .lineLimit(1)
            .padding(.horizontal, 16)
            .padding(.vertical, 8)
            .background(Palette.ink.opacity(0.85), in: Capsule())
            .allowsHitTesting(false)
            .accessibilityLabel("\(Self.text(hops)). Achar agora vale \(prize) \(prize == 1 ? "ponto" : "pontos")")
    }
}

// MARK: - Vaga-lume

/// Vaga-lume de frente, na caixa de 100 × 100.
enum FireflyDrawing {
    static func draw(in context: inout GraphicsContext) {
        let center = CGPoint(x: 50, y: 56)
        context.fill(
            Path(ellipseIn: CGRect(x: 4, y: 10, width: 92, height: 92)),
            with: .radialGradient(Gradient(colors: [Palette.glow.opacity(0.95), Palette.glow.opacity(0)]), center: center, startRadius: 0, endRadius: 46)
        )
        for x in [18.0, 52.0] {
            context.fill(Path(ellipseIn: CGRect(x: x, y: 30, width: 30, height: 20)), with: .color(.white.opacity(0.9)))
        }
        let body = Path(ellipseIn: CGRect(x: 32, y: 36, width: 36, height: 40))
        context.fill(body, with: .color(Palette.firefly))
        context.stroke(body, with: .color(Palette.fireflyEdge), lineWidth: 3)
        for x in [42.0, 58.0] {
            context.fill(Path(ellipseIn: CGRect(x: x - 3.5, y: 47, width: 7, height: 8)), with: .color(Palette.ink))
        }
        var smile = Path()
        smile.move(to: CGPoint(x: 44, y: 61))
        smile.addQuadCurve(to: CGPoint(x: 56, y: 61), control: CGPoint(x: 50, y: 68))
        context.stroke(smile, with: .color(Palette.ink), style: StrokeStyle(lineWidth: 2.5, lineCap: .round))
    }
}

struct FireflyView: View {
    var body: some View {
        Canvas { context, size in
            let scale = min(size.width, size.height) / 100
            context.translateBy(x: (size.width - 100 * scale) / 2, y: (size.height - 100 * scale) / 2)
            context.scaleBy(x: scale, y: scale)
            FireflyDrawing.draw(in: &context)
        }
        .accessibilityLabel("Vaga-lume")
    }
}

/// Figura do jogo na lista: vaga-lume espiando atrás da folha, de noite.
struct HiddenFireflyEmblem: View {
    var body: some View {
        GeometryReader { geo in
            let side = min(geo.size.width, geo.size.height)
            ZStack {
                Circle().fill(NightPalette.deep)
                FireflyView()
                    .frame(width: side * 0.72, height: side * 0.72)
                    .offset(y: -side * 0.12)
                PadSwatch(type: .normal)
                    .frame(width: side * 0.66, height: side * 0.66)
                    .offset(y: side * 0.34)
            }
            .frame(width: side, height: side)
            .clipShape(Circle())
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .accessibilityHidden(true)
    }
}

/// Água da lagoa de noite.
enum NightPalette {
    static let light = Color(hex: "#2C5F7C")
    static let deep = Color(hex: "#122B45")
}

struct NightWater: View {
    var body: some View {
        RadialGradient(
            colors: [NightPalette.light, NightPalette.deep],
            center: UnitPoint(x: 0.5, y: 0.35),
            startRadius: 0,
            endRadius: 700
        )
        .accessibilityHidden(true)
    }
}

// MARK: - Placar

struct HideSeekHUDView: View {
    let engine: HideSeekEngine
    let localPlayerId: String
    let onExit: () -> Void

    @Environment(\.verticalSizeClass) private var verticalSizeClass
    /// iPhone com 3 ou mais jogadores e o chat ao lado, ou iPad com 5: só cabem nomes curtos e números.
    private var isTight: Bool { engine.players.count > (verticalSizeClass == .compact ? 2 : 4) }
    private var isCrowded: Bool { verticalSizeClass == .compact && engine.players.count > 4 }

    var body: some View {
        HStack(spacing: isTight ? 6 : 8) {
            Button(action: onExit) {
                Image(systemName: "pause.fill")
                    .font(.system(size: 20, weight: .bold))
                    .foregroundStyle(Palette.ink)
                    .frame(width: 48, height: 48)
                    .background(Palette.cream.opacity(0.92), in: Circle())
                    .overlay(Circle().stroke(.white, lineWidth: 3))
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Menu da partida")

            ForEach(engine.players) { player in
                HideSeekScoreCard(
                    player: player,
                    isLocal: player.id == localPlayerId,
                    isHider: player.id == engine.hiderId,
                    isTight: isTight,
                    crowded: isCrowded
                )
            }
            Spacer(minLength: 0)
            badge(isTight ? "\(engine.round)/\(engine.roundCount)" : "\(engine.round) de \(engine.roundCount)", icon: isCrowded ? nil : "moon.stars.fill")
                .accessibilityLabel("Rodada \(engine.round) de \(engine.roundCount)")
            if engine.stage == .seeking || (engine.stage == .hiding && engine.hiderId != nil) {
                badge("\(engine.secondsLeft)", icon: "timer")
                    .accessibilityLabel("Faltam \(engine.secondsLeft) segundos")
            }
        }
    }

    private func badge(_ text: String, icon: String?) -> some View {
        HStack(spacing: isTight ? 4 : 6) {
            if let icon { Image(systemName: icon) }
            Text(text)
        }
        .font(AppFont.bodyFixed(15, weight: 800))
        .monospacedDigit()
        .foregroundStyle(.white)
        .lineLimit(1)
        .fixedSize()
        .padding(.horizontal, isTight ? 8 : 12)
        .frame(height: 40)
        .background(Palette.stagePill.opacity(0.88), in: Capsule())
    }
}

private struct HideSeekScoreCard: View {
    let player: PlayerState
    let isLocal: Bool
    let isHider: Bool
    let isTight: Bool
    /// iPhone com 5: o nome ocupa a largura toda, e o sapo desce para o lado dos pontos.
    let crowded: Bool

    private var label: String {
        guard isLocal else { return player.name }
        return isTight ? "Você" : "\(player.name) (você)"
    }

    var body: some View {
        Group {
            if crowded {
                VStack(alignment: .leading, spacing: 0) {
                    name
                    HStack(spacing: 3) {
                        icon.frame(width: 18, height: 18)
                        score
                    }
                }
                .trimsBelowDigits(20)
            } else {
                HStack(spacing: isTight ? 4 : 8) {
                    icon.frame(width: isTight ? 22 : 30, height: 30)
                    VStack(alignment: .leading, spacing: 0) {
                        name
                        score
                    }
                    .trimsBelowDigits(20)
                }
            }
        }
        .padding(.horizontal, crowded ? 7 : (isTight ? 7 : 10))
        .frame(maxWidth: isTight ? 120 : nil, minHeight: 52, alignment: .leading)
        .background(Palette.cream, in: RoundedRectangle(cornerRadius: crowded ? 12 : 16))
        .overlay(RoundedRectangle(cornerRadius: crowded ? 12 : 16).stroke(isHider ? Palette.gold : Color(hex: player.colorHex), lineWidth: isHider ? 5 : 3))
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(player.name), \(player.score) \(player.score == 1 ? "ponto" : "pontos")" + (isHider ? ", é o vaga-lume" : ""))
    }

    @ViewBuilder
    private var icon: some View {
        if isHider {
            FireflyView()
        } else {
            FrogView(look: player.look, showsBelly: false)
        }
    }

    private var name: some View {
        Text(label)
            .font(AppFont.bodyFixed(13, weight: 800))
            .foregroundStyle(Palette.ink.opacity(0.8))
            .lineLimit(1)
            .minimumScaleFactor(crowded ? 0.6 : 0.7)
    }

    private var score: some View {
        Text("\(player.score)")
            .font(AppFont.displayFixed(20))
            .monospacedDigit()
            .foregroundStyle(Palette.ink)
            .lineLimit(1)
            .minimumScaleFactor(0.7)
            .contentTransition(.numericText())
            .animation(.snappy, value: player.score)
    }
}

#Preview(traits: .landscapeLeft) {
    HideSeekArenaView(
        engine: HideSeekEngine(players: [PlayerState(id: "local", name: "Lucas", colorHex: FrogColor.esmeralda.hex)]),
        localPlayerId: "local",
        onExit: {}
    )
    .environment(MultipeerManager())
}
