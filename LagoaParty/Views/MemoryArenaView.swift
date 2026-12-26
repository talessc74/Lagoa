import SwiftUI

/// Jogo da Memória: a lagoa vira tabuleiro de vitórias-régias viradas para
/// baixo. O sapinho da vez pula na folha tocada e revela a figura.
/// Mesma moldura da arena da lagoa, com o chat à direita quando há sala.
struct MemoryArenaView: View {
    @Environment(MultipeerManager.self) private var multipeer
    let engine: MemoryEngine
    let localPlayerId: String
    /// "Jogar de novo". Sem ela, o motor recomeça sozinho (treino).
    var onRestart: (() -> Void)? = nil
    let onExit: () -> Void

    /// A dica some depois de lida: ela cobre parte da última fileira de folhas, e a etiqueta "vez" continua no placar.
    @State private var isHintGone = false
    @State private var confirmingExit = false
    @State private var banner: Banner?

    var body: some View {
        GeometryReader { geo in
            // No topo: se a coluna ao lado passar da altura (teclado aberto), o campo do chat não desce junto.
            HStack(alignment: .top, spacing: 0) {
                board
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
        .onChange(of: engine.hop?.serial) { _, serial in
            guard serial != nil else { return }
            SoundManager.shared.play(.jump)
            if isLocalTurn { Haptics.play(.hop) }
        }
        .onChange(of: engine.revealed.count) { old, new in
            guard new > old else { return }
            SoundManager.shared.play(.land(combo: new))
            if isLocalTurn { Haptics.play(.land(combo: 0)) }
        }
        .onChange(of: engine.lastResult?.serial) { _, _ in
            guard let result = engine.lastResult else { return }
            let mine = result.playerId == localPlayerId
            switch result.kind {
            case .match:
                SoundManager.shared.play(.firefly)
                if mine { Haptics.play(.perfect) }
                let figure = result.figure?.displayName ?? ""
                show(Banner(text: mine ? "Par! \(figure)" : "\(name(result.playerId)) achou: \(figure)", good: true))
            case .miss:
                SoundManager.shared.play(.blocked)
                if mine { Haptics.play(.blocked) }
                if let next = engine.currentPlayerId, engine.players.count > 1 {
                    show(Banner(text: next == localPlayerId ? "Sua vez!" : "Vez de \(name(next))", good: next == localPlayerId))
                }
            }
        }
        .onChange(of: engine.phase) { _, phase in
            guard phase == .finished else { return }
            SoundManager.shared.setAmbient(false)
            SoundManager.shared.play(.fanfare)
            let best = engine.players.map(\.score).max() ?? 0
            Haptics.play(engine.player(localPlayerId)?.score == best ? .win : .finish)
        }
        .statusBarHidden()
        .persistentSystemOverlays(.hidden)
    }

    private var isLocalTurn: Bool { engine.currentPlayerId == localPlayerId }

    private func name(_ playerId: String) -> String {
        engine.player(playerId)?.name ?? "Alguém"
    }

    private func show(_ newBanner: Banner) {
        withAnimation(.spring(duration: 0.3)) { banner = newBanner }
        let id = newBanner.id
        Task {
            try? await Task.sleep(for: .seconds(1.6))
            if banner?.id == id { withAnimation(.easeOut(duration: 0.25)) { banner = nil } }
        }
    }

    // MARK: Tabuleiro

    private var board: some View {
        ZStack {
            MemoryWater()
            MemoryBoardView(engine: engine, localPlayerId: localPlayerId)
                .padding(.top, 76)
                .padding([.horizontal, .bottom], 14)

            VStack(spacing: 0) {
                MemoryHUDView(engine: engine, localPlayerId: localPlayerId) { confirmingExit = true }
                    .padding(10)
                    // A sombra da moldura desce 5 pt a mais em cima.
                    .padding(.top, 4)
                Spacer()
                if let hint, !isHintGone {
                    Pill(text: hint)
                        .padding(.bottom, 12)
                        .transition(.opacity)
                }
            }
            .animation(.easeOut(duration: 0.3), value: hint)
            .animation(.easeOut(duration: 0.3), value: isHintGone)
            .task(id: hint) {
                isHintGone = false
                try? await Task.sleep(for: .seconds(2.5))
                if !Task.isCancelled { isHintGone = true }
            }

            if let banner {
                Text(banner.text)
                    .font(AppFont.display(30))
                    .foregroundStyle(.white)
                    .padding(.horizontal, 26)
                    .padding(.vertical, 10)
                    .background(banner.good ? Palette.goShadow : Palette.actionStrong, in: Capsule())
                    .overlay(Capsule().stroke(Palette.cream, lineWidth: 4))
                    .shadow(color: Palette.ink.opacity(0.3), radius: 0, y: 4)
                    .transition(.scale(scale: 0.6).combined(with: .opacity))
                    .allowsHitTesting(false)
                    .id(banner.id)
            }

            if confirmingExit { exitOverlay }
        }
        .clipShape(RoundedRectangle(cornerRadius: 26))
        .overlay(RoundedRectangle(cornerRadius: 26).stroke(Palette.wood, lineWidth: 12))
        .shadow(color: Palette.woodDark, radius: 0, y: 5)
    }

    private var hint: String? {
        guard engine.phase == .playing, banner == nil else { return nil }
        guard engine.player(localPlayerId) != nil else {
            return "Você está assistindo. Entra na próxima rodada!"
        }
        guard isLocalTurn else {
            return engine.currentPlayer.map { "Vez de \($0.name). Preste atenção nas figuras!" }
        }
        if engine.isResolving || engine.isHopping { return nil }
        return engine.revealed.isEmpty ? "Sua vez! Toque numa vitória-régia" : "Agora ache o par"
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
        let summary = RoundSummary(memoryPlayers: engine.players, stats: engine.stats)
        let isTraining = !engine.isMirror && onRestart == nil
        let playAgain: (() -> Void)? = engine.isMirror ? nil : {
            if let onRestart { onRestart() } else { engine.start() }
        }
        let note: String
        if engine.isMirror {
            note = "Esperando o anfitrião começar outra rodada…"
        } else if isTraining {
            note = "As folhas são embaralhadas de novo."
        } else {
            note = "As folhas são embaralhadas e quem começa é o próximo da roda."
        }
        let pairs = "\(engine.pairCount) pares"
        let count = engine.players.count
        let subtitle = isTraining
            ? "Memória · treino · \(pairs)"
            : "Memória · \(count) \(count == 1 ? "jogador" : "jogadores") · \(pairs)"
        return ResultsView(
            summary: summary,
            subtitle: subtitle,
            localPlayerId: localPlayerId,
            onPlayAgain: playAgain,
            playAgainNote: note,
            onBackToLobby: onExit
        )
    }

    private struct Banner: Equatable {
        let id = UUID()
        let text: String
        let good: Bool
    }
}

struct Pill: View {
    let text: String

    var body: some View {
        Text(text)
            .font(AppFont.body(15, weight: 700))
            .foregroundStyle(Palette.cream)
            .padding(.horizontal, 18)
            .padding(.vertical, 8)
            .background(Palette.ink.opacity(0.82), in: Capsule())
            .allowsHitTesting(false)
    }
}

// MARK: - Tabuleiro

/// Grade de vitórias-régias (levemente fora de esquadro, como numa lagoa) e o
/// sapinho da vez, que espera na margem à esquerda.
struct MemoryBoardView: View {
    let engine: MemoryEngine
    let localPlayerId: String

    var body: some View {
        GeometryReader { geo in
            let layout = MemoryBoardLayout(size: geo.size, tileCount: engine.tiles.count)
            ZStack(alignment: .topLeading) {
                BankStone()
                    .frame(width: layout.padSize * 0.9, height: layout.padSize * 0.62)
                    .position(layout.bank)

                ForEach(engine.tiles) { tile in
                    let faceUp = tile.figure != nil
                    Button {
                        engine.flip(tile.id, by: localPlayerId)
                    } label: {
                        MemoryPadView(
                            tile: tile,
                            faceUp: faceUp,
                            matchTint: tile.matchedBy.flatMap { engine.player($0)?.colorHex }
                        )
                        .frame(width: layout.padSize, height: layout.padSize)
                    }
                    .buttonStyle(PadPressStyle())
                    .disabled(engine.canFlip(tile.id, by: localPlayerId) != nil)
                    .position(layout.center(of: tile.id))
                    .accessibilityLabel(label(for: tile))
                }

                if let player = engine.currentPlayer {
                    HoppingFrog(look: player.look, hopSerial: engine.hop?.serial ?? 0, size: layout.padSize * 0.6)
                        .position(frogPosition(in: layout))
                        .animation(.easeInOut(duration: MemoryEngine.hopDuration), value: frogPosition(in: layout))
                        .id(player.id)
                        .transition(.scale.combined(with: .opacity))
                        .allowsHitTesting(false)
                }

                // Só o sapinho da vez está no tabuleiro; os outros falam do canto.
                ReactionLayer(corner: .topTrailing, follow: .easeInOut(duration: MemoryEngine.hopDuration)) { id in
                    guard id == engine.currentPlayerId else { return nil }
                    let spot = frogPosition(in: layout)
                    let size = layout.padSize * 0.6
                    return FrogAnchor(head: CGPoint(x: spot.x, y: spot.y - size * 0.35), height: size * 0.8)
                }
            }
            .animation(.spring(duration: 0.35), value: engine.currentPlayerId)
        }
    }

    private func frogPosition(in layout: MemoryBoardLayout) -> CGPoint {
        let target: Int?
        if engine.isHopping, let hop = engine.hop {
            target = hop.tileId
        } else {
            target = engine.frogTileId
        }
        guard let target else { return layout.bank }
        let center = layout.center(of: target)
        // Sentado um pouco abaixo do centro, para a figura aparecer.
        return CGPoint(x: center.x + layout.padSize * 0.28, y: center.y + layout.padSize * 0.26)
    }

    private func label(for tile: MemoryTile) -> String {
        let number = "Folha \(tile.id + 1)"
        guard let figure = tile.figure else { return "\(number), virada para baixo" }
        if let owner = tile.matchedBy, let player = engine.player(owner) {
            return "\(number), \(figure.displayName), par de \(player.name)"
        }
        return "\(number), \(figure.displayName)"
    }
}

/// Onde fica cada folha: margem à esquerda e a grade no resto.
struct MemoryBoardLayout {
    let columns: Int
    let rows: Int
    let cell: CGFloat
    let origin: CGPoint
    let bank: CGPoint

    init(size: CGSize, tileCount: Int) {
        columns = MemoryBoard.columns(forTiles: max(tileCount, 1))
        rows = max(1, Int((Double(tileCount) / Double(columns)).rounded(.up)))
        let bankWidth = min(size.width * 0.16, 120)
        let gridWidth = size.width - bankWidth
        cell = max(1, min(gridWidth / CGFloat(columns), size.height / CGFloat(rows)))
        let usedWidth = cell * CGFloat(columns)
        let usedHeight = cell * CGFloat(rows)
        origin = CGPoint(x: bankWidth + (gridWidth - usedWidth) / 2, y: (size.height - usedHeight) / 2)
        bank = CGPoint(x: bankWidth * 0.5, y: size.height * 0.6)
    }

    var padSize: CGFloat { cell * 0.88 }

    func center(of index: Int) -> CGPoint {
        let column = index % columns
        let row = index / columns
        // Desalinho fixo por folha, para não parecer grade de planilha.
        let jx = CGFloat(((index * 37) % 9) - 4) / 4 * cell * 0.03
        let jy = CGFloat(((index * 53) % 7) - 3) / 3 * cell * 0.03
        return CGPoint(
            x: origin.x + (CGFloat(column) + 0.5) * cell + jx,
            y: origin.y + (CGFloat(row) + 0.5) * cell + jy
        )
    }
}

/// Afunda de leve ao tocar.
struct PadPressStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed ? 0.94 : 1)
            .animation(.spring(response: 0.2, dampingFraction: 0.6), value: configuration.isPressed)
    }
}

/// Uma folha: verso (vitória-régia fechada) e frente (flor aberta com a figura).
/// Vira em duas metades: o verso gira até ficar de lado e a frente aparece.
struct MemoryPadView: View {
    let tile: MemoryTile
    let faceUp: Bool
    let matchTint: String?

    var body: some View {
        ZStack {
            back
                .rotation3DEffect(.degrees(faceUp ? 90 : 0), axis: (x: 0, y: 1, z: 0))
                .animation(.easeIn(duration: 0.16).delay(faceUp ? 0 : 0.16), value: faceUp)
            front
                .rotation3DEffect(.degrees(faceUp ? 0 : -90), axis: (x: 0, y: 1, z: 0))
                .animation(.easeOut(duration: 0.16).delay(faceUp ? 0.16 : 0), value: faceUp)
        }
        .scaleEffect(tile.isMatched ? 0.9 : 1)
        .animation(.spring(duration: 0.4), value: tile.isMatched)
    }

    private var back: some View {
        Canvas { context, size in
            let radius = min(size.width, size.height) / 2 * 0.96
            context.translateBy(x: size.width / 2, y: size.height / 2)
            // Sombra na água.
            context.fill(Path(ellipseIn: CGRect(x: -radius, y: -radius * 0.9, width: radius * 2, height: radius * 2)), with: .color(Palette.waterDeep.opacity(0.35)))
            context.rotate(by: .degrees(Double((tile.id * 47) % 360)))
            var leaf = Path()
            leaf.move(to: .zero)
            leaf.addArc(center: .zero, radius: radius, startAngle: .degrees(16), endAngle: .degrees(-16), clockwise: false)
            leaf.closeSubpath()
            let base = tile.id.isMultiple(of: 2) ? Palette.padBase : Palette.leaf
            context.fill(leaf, with: .radialGradient(Gradient(colors: [Palette.padLight, base]), center: CGPoint(x: -radius * 0.3, y: -radius * 0.3), startRadius: 0, endRadius: radius * 1.1))
            context.stroke(leaf, with: .color(Palette.padRim), lineWidth: max(2, radius * 0.07))
            for index in 0..<7 {
                let angle = Angle.degrees(40 + Double(index) * 40).radians
                var vein = Path()
                vein.move(to: .zero)
                vein.addLine(to: CGPoint(x: cos(angle) * radius * 0.78, y: sin(angle) * radius * 0.78))
                context.stroke(vein, with: .color(Palette.vein.opacity(0.18)), lineWidth: max(1, radius * 0.03))
            }
        }
        .accessibilityHidden(true)
    }

    private var front: some View {
        ZStack {
            Circle()
                .fill(RadialGradient(colors: [.white, Palette.cream], center: .topLeading, startRadius: 0, endRadius: 120))
                .overlay(Circle().strokeBorder(matchTint.map { Color(hex: $0) } ?? Palette.padRim, lineWidth: matchTint == nil ? 4 : 6))
                .shadow(color: Palette.waterDeep.opacity(0.35), radius: 0, y: 4)
            if let figure = tile.figure {
                MemoryFigureView(figure: figure)
                    .padding(14)
            }
        }
        .padding(4)
        .opacity(tile.isMatched ? 0.85 : 1)
        .accessibilityHidden(true)
    }
}

/// Sapinho que dá um pulinho em arco a cada `hopSerial` novo.
struct HoppingFrog: View {
    let look: FrogLook
    let hopSerial: Int
    let size: CGFloat

    private struct Pose {
        var lift: CGFloat = 0
        var scale: CGFloat = 1
    }

    var body: some View {
        FrogView(look: look)
            .frame(width: size)
            .shadow(color: Palette.ink.opacity(0.35), radius: 0, y: 3)
            .keyframeAnimator(initialValue: Pose(), trigger: hopSerial) { content, pose in
                content
                    .scaleEffect(pose.scale)
                    .offset(y: -pose.lift)
            } keyframes: { _ in
                KeyframeTrack(\.lift) {
                    CubicKeyframe(size * 0.9, duration: MemoryEngine.hopDuration * 0.5)
                    CubicKeyframe(0, duration: MemoryEngine.hopDuration * 0.5)
                }
                KeyframeTrack(\.scale) {
                    CubicKeyframe(1.18, duration: MemoryEngine.hopDuration * 0.5)
                    SpringKeyframe(1, duration: MemoryEngine.hopDuration * 0.7, spring: .bouncy)
                }
            }
    }
}

/// Pedra na margem onde o sapinho da vez espera.
struct BankStone: View {
    var body: some View {
        Canvas { context, size in
            let rect = CGRect(origin: .zero, size: size)
            context.fill(Path(ellipseIn: rect.offsetBy(dx: 0, dy: size.height * 0.08)), with: .color(Palette.waterDeep.opacity(0.4)))
            context.fill(Path(ellipseIn: rect), with: .linearGradient(Gradient(colors: [Color(hex: "#C9B79C"), Color(hex: "#8F7B62")]), startPoint: .zero, endPoint: CGPoint(x: 0, y: size.height)))
            context.stroke(Path(ellipseIn: rect.insetBy(dx: 2, dy: 2)), with: .color(Color(hex: "#6E5C45")), lineWidth: 3)
        }
        .accessibilityHidden(true)
    }
}

/// Água da lagoa (mesmas cores da arena).
private struct MemoryWater: View {
    var body: some View {
        RadialGradient(
            colors: [Palette.waterLight, Palette.water, Palette.waterDeep],
            center: UnitPoint(x: 0.45, y: 0.4),
            startRadius: 0,
            endRadius: 700
        )
        .accessibilityHidden(true)
    }
}

// MARK: - Placar

/// Faixa superior: sair, placar de pares (com a vez marcada) e pares restantes.
struct MemoryHUDView: View {
    let engine: MemoryEngine
    let localPlayerId: String
    let onExit: () -> Void

    @Environment(\.verticalSizeClass) private var verticalSizeClass
    private var compact: Bool { verticalSizeClass == .compact }
    /// iPhone com 3 ou mais jogadores e o chat ao lado, ou iPad com 5: só cabem nomes curtos e números.
    private var isTight: Bool { engine.players.count > (compact ? 2 : 4) }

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
                PairsCard(
                    player: player,
                    isLocal: player.id == localPlayerId,
                    isTurn: player.id == engine.currentPlayerId && engine.phase == .playing,
                    compact: compact,
                    isTight: isTight,
                    crowded: compact && engine.players.count > 4
                )
            }
            Spacer(minLength: 0)
            Label(isTight ? "\(engine.pairsLeft)" : "\(engine.pairsLeft) \(engine.pairsLeft == 1 ? "par" : "pares")", systemImage: "leaf.fill")
                .font(AppFont.bodyFixed(14, weight: 800))
                .foregroundStyle(.white)
                .lineLimit(1)
                .minimumScaleFactor(0.7)
                .padding(.horizontal, isTight ? 10 : 14)
                .frame(height: 40)
                .fixedSize()
                .background(Palette.stagePill.opacity(0.88), in: Capsule())
                .accessibilityLabel("Faltam \(engine.pairsLeft) pares")
        }
    }
}

private struct PairsCard: View {
    let player: PlayerState
    let isLocal: Bool
    let isTurn: Bool
    let compact: Bool
    let isTight: Bool
    /// iPhone com 5: o nome ocupa a largura toda, e o sapo desce para o lado dos pontos.
    let crowded: Bool

    private var label: String { isLocal && !isTight ? "\(player.name) (você)" : player.name }
    private var score: String { isTight ? "\(player.score)" : "\(player.score) \(player.score == 1 ? "par" : "pares")" }

    var body: some View {
        let tint = Color(hex: player.colorHex)
        Group {
            if crowded {
                VStack(alignment: .leading, spacing: -4) {
                    name
                    HStack(spacing: 3) {
                        FrogView(look: player.look, showsBelly: false).frame(width: 16, height: 16)
                        points
                    }
                }
                .trimsBelowDigits(19)
            } else {
                HStack(spacing: isTight ? 5 : 8) {
                    FrogView(look: player.look, showsBelly: false)
                        .frame(width: isTight ? 22 : 28)
                    VStack(alignment: .leading, spacing: compact ? -4 : 0) {
                        name
                        points
                    }
                    .trimsBelowDigits(19)
                }
            }
        }
        .padding(.horizontal, crowded ? 6 : (isTight ? 7 : 10))
        .frame(minWidth: crowded ? nil : (isTight ? 60 : 112), maxWidth: isTight ? 120 : nil, minHeight: compact ? 44 : 52, alignment: .leading)
        .background(Palette.cream.opacity(isTurn ? 1 : 0.8), in: RoundedRectangle(cornerRadius: crowded ? 12 : 16))
        .overlay(RoundedRectangle(cornerRadius: crowded ? 12 : 16).stroke(tint, lineWidth: isTurn ? 5 : 2))
        // Embaixo do cartão: em cima, a moldura da lagoa cortava a etiqueta e ela cobria o nome.
        .overlay(alignment: .bottomTrailing) {
            if isTurn {
                Text("vez")
                    .font(AppFont.bodyFixed(13, weight: 800))
                    .foregroundStyle(.white)
                    .padding(.horizontal, 8)
                    .padding(.vertical, 2)
                    .background(Palette.goText, in: Capsule())
                    .overlay(Capsule().stroke(Palette.cream, lineWidth: 2))
                    // No iPhone o cartão é baixo: desce mais, para não cobrir o "pares".
                    .offset(x: 4, y: compact ? 18 : 14)
                    .transition(.scale.combined(with: .opacity))
            }
        }
        .scaleEffect(isTurn ? 1.04 : 1)
        .animation(.spring(duration: 0.3), value: isTurn)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(player.name), \(player.score) pares" + (isTurn ? ", é a vez" : ""))
    }

    private var name: some View {
        Text(label)
            .font(AppFont.bodyFixed(13, weight: 800))
            .foregroundStyle(Palette.ink.opacity(0.8))
            .lineLimit(1)
            .minimumScaleFactor(crowded ? 0.6 : 0.7)
    }

    private var points: some View {
        Text(score)
            .font(AppFont.displayFixed(19))
            .foregroundStyle(Palette.ink)
            .monospacedDigit()
            .lineLimit(1)
            .contentTransition(.numericText())
            .animation(.snappy, value: player.score)
    }
}

#Preview(traits: .landscapeLeft) {
    MemoryArenaView(
        engine: MemoryEngine(players: [
            PlayerState(id: "local", name: "Lucas", colorHex: FrogColor.esmeralda.hex),
            PlayerState(id: "b", name: "Bia", colorHex: FrogColor.solar.hex),
        ]),
        localPlayerId: "local",
        onExit: {}
    )
    .environment(MultipeerManager())
}
