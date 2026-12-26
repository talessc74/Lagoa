import SwiftUI

/// Lagoa da Dança das Folhas: água, folhas, sapos e notas de música num Canvas.
struct LeafDancePondView: View {
    let engine: LeafDanceEngine
    let localPlayerId: String
    /// Treino com o menu aberto: o relógio espera.
    let isPaused: Bool
    let onTap: (DanceTapOutcome) -> Void

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        GeometryReader { geo in
            TimelineView(.animation(paused: isPaused || engine.stage == .finished)) { timeline in
                // O Canvas desenha fora do MainActor: copia o estado do motor antes.
                let scene = LeafDanceScene(engine: engine, localPlayerId: localPlayerId, reduceMotion: reduceMotion)
                let time = timeline.date.timeIntervalSinceReferenceDate
                Canvas { context, size in
                    scene.draw(in: context, layout: PondLayout(size: size), time: time)
                }
                .overlay {
                    ReactionLayer(topInset: 72) { scene.frogAnchor($0, layout: PondLayout(size: geo.size)) }
                }
                .onChange(of: timeline.date) { _, date in
                    engine.tick(now: date.timeIntervalSinceReferenceDate)
                }
            }
            .contentShape(Rectangle())
            .gesture(
                SpatialTapGesture().onEnded { value in
                    let point = PondLayout(size: geo.size).normalized(value.location)
                    onTap(engine.tap(at: point, by: localPlayerId))
                }
            )
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("Lagoa")
            .accessibilityValue(accessibilitySummary)
            .accessibilityActions {
                // Com o VoiceOver, cada folha livre vira uma ação.
                if engine.stage == .scramble {
                    ForEach(engine.floatingLeaves.filter { $0.ownerId == nil }) { leaf in
                        Button("Pular na folha \(leaf.id + 1)") {
                            onTap(engine.tap(at: leaf.position, by: localPlayerId))
                        }
                    }
                }
            }
        }
    }

    private var accessibilitySummary: String {
        let free = engine.floatingLeaves.filter { $0.ownerId == nil }.count
        return "\(engine.dancing.count) sapos na dança, \(free) \(free == 1 ? "folha livre" : "folhas livres")"
    }
}

/// Cópia do estado do motor para um quadro, segura para usar no Canvas.
private struct LeafDanceScene: Sendable {
    private let clock: TimeInterval
    private let danceStartedAt: TimeInterval
    private let stage: DanceStage
    private let leaves: [DanceLeaf]
    private let frogs: [DanceFrog]
    private let players: [String: PlayerState]
    private let localPlayerId: String
    private let reduceMotion: Bool

    @MainActor
    init(engine: LeafDanceEngine, localPlayerId: String, reduceMotion: Bool) {
        clock = engine.clock
        danceStartedAt = engine.danceStartedAt
        stage = engine.stage
        leaves = engine.leaves
        // Quem acabou de sair ainda aparece, surpreso, enquanto o jogo mostra o resultado.
        let justOut = engine.stage == .reveal ? Set(engine.lastOut) : []
        frogs = engine.frogs.filter { !$0.isOut || justOut.contains($0.id) }
        players = Dictionary(engine.players.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        self.localPlayerId = localPlayerId
        self.reduceMotion = reduceMotion
    }

    func draw(in context: GraphicsContext, layout: PondLayout, time: TimeInterval) {
        PreviewBrush.water(in: context, size: layout.size)
        for leaf in leaves { drawLeaf(leaf, in: context, layout: layout, time: time) }
        let ordered = frogs.sorted { $0.position(at: clock).y < $1.position(at: clock).y }
        for frog in ordered { drawFrog(frog, in: context, layout: layout) }
        if stage == .music { drawNotes(in: context, layout: layout, time: time) }
    }

    func frogAnchor(_ playerId: String, layout: PondLayout) -> FrogAnchor? {
        guard let frog = frogs.first(where: { $0.id == playerId }) else { return nil }
        let spot = layout.point(frog.position(at: clock))
        let lift = reduceMotion ? 0 : CGFloat(sin((frog.hop?.progress(at: clock) ?? 0) * .pi))
        let size = layout.length(0.155)
        // Embaixo do sapo vem o nome: o balão virado para baixo começa depois dele.
        return FrogAnchor(
            head: CGPoint(x: spot.x, y: spot.y - size * 0.45 - lift * layout.length(0.12)), height: size * 1.1
        )
    }

    // MARK: Folhas

    private func drawLeaf(_ leaf: DanceLeaf, in context: GraphicsContext, layout: PondLayout, time: TimeInterval) {
        let sinkTime = 0.9
        var scale = PreviewMath.pop(clock, from: danceStartedAt + Double(leaf.id) * 0.06)
        var opacity = 1.0
        var center = layout.point(leaf.position)
        if let sankAt = leaf.sankAt {
            let t = PreviewMath.ramp(clock, from: sankAt, duration: sinkTime)
            guard t < 1 else { return }
            scale *= 1 - 0.45 * t
            opacity = 1 - t
            if !reduceMotion { center.x += CGFloat(sin(clock * 45)) * layout.length(0.005) }
        }
        let radius = layout.length(DanceLeaf.radius) * CGFloat(scale)
        guard radius > 1 else { return }

        var layer = context
        layer.opacity = opacity
        layer.translateBy(x: center.x, y: center.y)
        if stage == .scramble || stage == .reveal, leaf.sankAt == nil {
            // Folha que sobrou: anel dourado (livre) ou da cor de quem pegou.
            let owner = leaf.ownerId.flatMap { players[$0] }
            let pulse = owner == nil && !reduceMotion ? 1 + 0.06 * CGFloat(sin(time * 8)) : 1
            // Com 5 sapos as folhas ficam mais juntas, e o anel encolhe para não subir no vizinho.
            let ring = radius * (leaves.count > 8 ? 1.03 : 1.16) * pulse
            layer.fill(PreviewBrush.circle(.zero, ring), with: .color(Palette.glow.opacity(owner == nil ? 0.45 : 0.15)))
            layer.stroke(
                PreviewBrush.circle(.zero, ring),
                with: .color(owner.map { Color(hex: $0.colorHex) } ?? Palette.gold),
                lineWidth: max(3, radius * 0.09)
            )
        }
        layer.fill(
            Path(ellipseIn: CGRect(x: -radius, y: -radius * 0.88, width: radius * 2, height: radius * 2)),
            with: .color(.black.opacity(0.14))
        )
        layer.rotate(by: .degrees(Double(leaf.id * 47 % 360)))
        PadDrawing.draw(.normal, radius: radius, in: &layer)
    }

    // MARK: Sapos

    private func isOnLeaf(_ point: CGPoint) -> Bool {
        leaves.contains { $0.sankAt == nil && PondGeometry.distance($0.position, point) < DanceLeaf.radius }
    }

    private func drawFrog(_ frog: DanceFrog, in context: GraphicsContext, layout: PondLayout) {
        guard let player = players[frog.id] else { return }
        let isLocal = frog.id == localPlayerId
        let normalized = frog.position(at: clock)
        let spot = layout.point(normalized)
        let progress = frog.hop?.progress(at: clock) ?? 0
        let lift = reduceMotion ? 0 : CGFloat(sin(progress * .pi))
        let isResting = frog.hop == nil
        let size = layout.length(0.155) * (1 + 0.15 * lift)
        let tint = Color(hex: player.colorHex)

        // Sombra, e um aro branco para a criança achar o próprio sapo.
        let shadow = CGRect(x: spot.x - size * 0.42, y: spot.y + size * 0.14, width: size * 0.84, height: size * 0.24)
        context.fill(Path(ellipseIn: shadow), with: .color(.black.opacity(0.22 - 0.1 * Double(lift))))
        if isLocal {
            context.stroke(Path(ellipseIn: shadow.insetBy(dx: -size * 0.09, dy: -size * 0.06)), with: .color(.white), lineWidth: max(2.5, size * 0.045))
        }

        // Dançando no ritmo enquanto a música toca.
        var squash: CGFloat = 1
        if stage == .music, isResting, !reduceMotion {
            squash = 1 + 0.07 * CGFloat(sin((clock - danceStartedAt) * 2 * .pi * LeafDanceTune.beatsPerMinute / 60))
        }
        var layer = context
        layer.translateBy(x: spot.x, y: spot.y + size * 0.3 - lift * layout.length(0.12))
        layer.scaleBy(x: size / 100 / squash, y: size / 100 * squash)
        layer.translateBy(x: -50, y: -88)
        FrogDrawing.draw(in: &layer, look: player.look, showsBelly: true)
        if frog.isOut {
            // Boca em "O", como na Batalha.
            layer.fill(PreviewBrush.ellipse(50, 56, 17, 9), with: .color(tint))
            layer.fill(PreviewBrush.ellipse(50, 57, 7, 7), with: .color(Palette.ink))
        }
        // Na água: a parte de baixo fica molhada.
        if isResting, !isOnLeaf(normalized) {
            let wet = CGRect(x: spot.x - size * 0.52, y: spot.y + size * 0.08, width: size * 1.04, height: size * 0.32)
            context.fill(Path(ellipseIn: wet), with: .color(Palette.water.opacity(0.75)))
            context.stroke(Path(ellipseIn: wet), with: .color(.white.opacity(0.6)), lineWidth: max(1.5, size * 0.025))
        }

        let name = Text(isLocal ? "Você" : player.name)
            .font(AppFont.displayFixed(max(14, layout.length(0.034))))
            .foregroundColor(Palette.cream)
        let label = context.resolve(name)
        let labelSize = label.measure(in: CGSize(width: 240, height: 60))
        let labelCenter = CGPoint(x: spot.x, y: spot.y + size * 0.42 + labelSize.height * 0.42)
        let plate = CGRect(
            x: labelCenter.x - labelSize.width / 2 - 8, y: labelCenter.y - labelSize.height * 0.42,
            width: labelSize.width + 16, height: labelSize.height * 0.84
        )
        context.fill(Path(roundedRect: plate, cornerRadius: plate.height / 2), with: .color(Palette.ink.opacity(isLocal ? 0.85 : 0.6)))
        context.draw(label, at: labelCenter)
    }

    // MARK: Música

    /// Notas subindo: quem está sem som também vê que a música toca (e para).
    private func drawNotes(in context: GraphicsContext, layout: PondLayout, time: TimeInterval) {
        let colors = [Palette.gold, Palette.petal, Palette.cream]
        for index in 0..<9 {
            let cycle = reduceMotion ? 0.4 : (time * 0.22 + Double(index) * 0.37).truncatingRemainder(dividingBy: 1)
            let sway = reduceMotion ? 0 : sin(time * 2 + Double(index)) * 0.015
            let point = layout.point(CGPoint(x: 0.06 + Double(index) * 0.11 + sway, y: 0.95 - cycle * 0.75))
            var layer = context
            layer.opacity = min(1, (1 - cycle) * 2) * 0.85
            let note = Text(index.isMultiple(of: 2) ? "♪" : "♫")
                .font(.system(size: max(18, layout.length(0.06)), weight: .heavy))
                .foregroundColor(colors[index % colors.count])
            layer.draw(note, at: point)
        }
    }
}
