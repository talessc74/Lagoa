import SwiftUI

/// Converte entre a lagoa normalizada (proporção fixa 4:3) e os pontos da tela.
/// A água preenche a área toda; as folhas ficam no retângulo 4:3 centralizado,
/// assim iPad e iPhone mostram a mesma lagoa.
struct PondLayout {
    let size: CGSize
    let pond: CGRect

    init(size: CGSize) {
        self.size = size
        let aspect = PondGeometry.aspect
        var width = size.width
        var height = width / aspect
        if height > size.height {
            height = size.height
            width = height * aspect
        }
        pond = CGRect(x: (size.width - width) / 2, y: (size.height - height) / 2, width: width, height: height)
    }

    /// Tamanho de uma "altura da lagoa" em pontos.
    var unit: CGFloat { pond.height }

    func point(_ normalized: CGPoint) -> CGPoint {
        CGPoint(x: pond.minX + normalized.x * pond.width, y: pond.minY + normalized.y * pond.height)
    }

    func normalized(_ point: CGPoint) -> CGPoint {
        guard pond.width > 0, pond.height > 0 else { return .zero }
        return CGPoint(x: (point.x - pond.minX) / pond.width, y: (point.y - pond.minY) / pond.height)
    }

    func length(_ units: CGFloat) -> CGFloat { units * unit }
}

/// Lagoa interativa: água, folhas, sapos e efeitos, desenhados num Canvas a 60 fps.
struct PondCanvasView: View {
    let engine: GameEngine
    let localPlayerId: String
    /// Depois de cada quadro (sons e vibração olham o estado aqui).
    var onFrame: () -> Void = {}
    /// Resultado do toque do próprio jogador.
    var onTap: (TapOutcome) -> Void = { _ in }
    @Environment(\.verticalSizeClass) private var verticalSizeClass

    var body: some View {
        GeometryReader { geo in
            TimelineView(.animation(paused: engine.phase != .playing)) { timeline in
                // O Canvas desenha fora do MainActor: copia o estado do motor antes.
                let snapshot = PondSnapshot(engine: engine, localPlayerId: localPlayerId)
                Canvas { context, size in
                    PondRenderer(
                        engine: snapshot,
                        localPlayerId: localPlayerId,
                        layout: PondLayout(size: size),
                        time: timeline.date.timeIntervalSinceReferenceDate
                    )
                    .draw(in: &context)
                }
                .overlay {
                    // No iPad o placar cobre o alto da lagoa.
                    ReactionLayer(topInset: verticalSizeClass == .compact ? 6 : 72) { id in
                        snapshot.frogAnchor(id, layout: PondLayout(size: geo.size))
                    }
                }
                .onChange(of: timeline.date) { _, date in
                    engine.tick(now: date.timeIntervalSinceReferenceDate)
                    onFrame()
                }
            }
            .contentShape(Rectangle())
            .gesture(
                SpatialTapGesture().onEnded { value in
                    let point = PondLayout(size: geo.size).normalized(value.location)
                    onTap(engine.handleTap(playerId: localPlayerId, at: point))
                }
            )
            .accessibilityElement()
            .accessibilityLabel("Lagoa")
            .accessibilityValue(accessibilitySummary)
        }
    }

    private var accessibilitySummary: String {
        let free = engine.pads.filter { !engine.isOccupied($0.id) }.count
        return "\(engine.pads.count) folhas, \(free) livres"
    }
}

// MARK: - Desenho

/// Cópia do estado do motor para um quadro, segura para usar no Canvas.
private struct PondSnapshot: Sendable {
    let clock: TimeInterval
    let phase: GamePhase
    let pads: [LilyPad]
    let players: [PlayerState]
    let padBirth: [Int: TimeInterval]
    let sinkDeadlines: [Int: TimeInterval]
    let effects: [PondEffect]
    let jumpProgress: [String: Double]
    let localReach: CGFloat
    let localId: String
    let effectLifetime: TimeInterval
    /// Sapos que saíram de uma flor-de-lótus: o arco do pulo é mais alto.
    let elasticJumpers: Set<String>
    /// Vaga-lumes no ar (os pousados são desenhados na folha).
    let flyingFireflies: [(id: Int, position: CGPoint)]

    @MainActor
    init(engine: GameEngine, localPlayerId: String) {
        clock = engine.clock
        phase = engine.phase
        localId = localPlayerId
        pads = engine.pads
        players = engine.players
        padBirth = engine.padBirth
        sinkDeadlines = engine.sinkDeadlines
        effects = engine.effects
        var progress: [String: Double] = [:]
        for player in engine.players {
            progress[player.id] = engine.jumpProgress(for: player.id)
        }
        jumpProgress = progress
        localReach = engine.reach(for: localPlayerId)
        effectLifetime = engine.config.effectLifetime
        elasticJumpers = Set(engine.jumps.compactMap { playerId, jump in
            engine.pad(jump.fromPadId)?.type == .elastic ? playerId : nil
        })
        flyingFireflies = engine.fireflies.filter { !$0.isPerched }.map { ($0.id, engine.position(of: $0)) }
    }

    func player(_ id: String) -> PlayerState? { players.first { $0.id == id } }

    /// Altura do pulo neste quadro, em pontos, e quanto do arco já foi (0 a 1).
    func jump(of playerId: String, layout: PondLayout) -> (lift: CGFloat, height: CGFloat) {
        let lift = CGFloat(sin((jumpProgress[playerId] ?? 0) * .pi))
        let arc: CGFloat = elasticJumpers.contains(playerId) ? 0.14 : 0.09
        return (lift, lift * layout.length(arc))
    }

    func frogAnchor(_ playerId: String, layout: PondLayout) -> FrogAnchor? {
        guard let player = player(playerId) else { return nil }
        let size = layout.length(PondRenderer.frogSize)
        var head = layout.point(player.position)
        if player.isInWater {
            head.y -= size * 0.13
        } else {
            head.y -= size * 0.55 + jump(of: playerId, layout: layout).height
        }
        // O seu sapo tem "você" escrito em cima: o balão fica acima da palavra.
        let labelRoom = playerId == localId && players.count > 1 && !player.isInWater ? size * 0.3 : 0
        head.y -= labelRoom
        return FrogAnchor(head: head, height: size + labelRoom)
    }
}

private struct PondRenderer {
    let engine: PondSnapshot
    let localPlayerId: String
    let layout: PondLayout
    /// Relógio de parede, só para animações decorativas (algas, vaga-lume).
    let time: TimeInterval
    /// Largura do sapo, em alturas de lagoa.
    static let frogSize: CGFloat = 0.085

    private var clock: TimeInterval { engine.clock }

    func draw(in context: inout GraphicsContext) {
        drawWater(in: &context)
        drawEffects(in: &context, kinds: .water)
        drawReach(in: &context)
        for pad in engine.pads { drawPad(pad, in: &context) }
        for player in engine.players { drawFrog(player, in: &context) }
        for firefly in engine.flyingFireflies { drawFlyingFirefly(firefly.id, at: firefly.position, in: &context) }
        drawEffects(in: &context, kinds: .labels)
    }

    // MARK: Água

    private func drawWater(in context: inout GraphicsContext) {
        let full = CGRect(origin: .zero, size: layout.size)
        context.fill(
            Path(full),
            with: .radialGradient(
                Gradient(colors: [Palette.waterLight, Palette.water, Palette.waterDeep]),
                center: CGPoint(x: full.width * 0.45, y: full.height * 0.4),
                startRadius: 0,
                endRadius: max(full.width, full.height) * 0.75
            )
        )
        // Pedrinhas no fundo.
        for pebble in Self.pebbles {
            let center = layout.point(pebble.center)
            let rect = CGRect(
                x: center.x - layout.length(pebble.size.width),
                y: center.y - layout.length(pebble.size.height),
                width: layout.length(pebble.size.width) * 2,
                height: layout.length(pebble.size.height) * 2
            )
            context.fill(Path(ellipseIn: rect), with: .color(Palette.waterDeep.opacity(0.55)))
        }
        // Algas balançando devagar nos cantos de baixo.
        let sway = CGFloat(sin(time * 0.8)) * layout.length(0.012)
        for base in [CGPoint(x: 0.03, y: 1.0), CGPoint(x: 0.06, y: 1.0), CGPoint(x: 0.97, y: 1.0), CGPoint(x: 0.94, y: 1.0)] {
            let start = layout.point(base)
            var path = Path()
            path.move(to: start)
            path.addQuadCurve(
                to: CGPoint(x: start.x + sway, y: start.y - layout.length(0.14)),
                control: CGPoint(x: start.x - layout.length(0.03) + sway, y: start.y - layout.length(0.07))
            )
            context.stroke(path, with: .color(Palette.algae.opacity(0.7)), style: StrokeStyle(lineWidth: layout.length(0.008), lineCap: .round))
        }
    }

    // MARK: Alcance

    private func drawReach(in context: inout GraphicsContext) {
        guard engine.phase == .playing,
              let player = engine.player(localPlayerId),
              !player.isJumping, !player.isInWater else { return }
        let center = layout.point(player.position)
        let radius = layout.length(engine.localReach)
        let circle = Path(ellipseIn: CGRect(x: center.x - radius, y: center.y - radius, width: radius * 2, height: radius * 2))
        context.fill(circle, with: .color(.white.opacity(0.05)))
        context.stroke(circle, with: .color(.white.opacity(0.55)), style: StrokeStyle(lineWidth: 2.5, dash: [10, 10]))
    }

    // MARK: Folhas

    private func drawPad(_ pad: LilyPad, in context: inout GraphicsContext) {
        var center = layout.point(pad.position)
        var radius = layout.length(pad.radius)

        // Nascendo: cresce de 0 até o tamanho cheio.
        if let birth = engine.padBirth[pad.id], clock - birth < 0.4, clock > 0 {
            radius *= CGFloat(max(0.05, (clock - birth) / 0.4))
        }
        // Afundando: treme e encolhe.
        var opacity = 1.0
        if let deadline = engine.sinkDeadlines[pad.id] {
            let left = max(0, deadline - clock)
            center.x += CGFloat(sin(time * 45)) * layout.length(0.004)
            if left < 0.4 {
                radius *= CGFloat(0.6 + left)
                opacity = 0.5 + left
            }
        }

        // Flor-de-lótus "respira" para mostrar que é de mola.
        if pad.type == .elastic {
            radius *= 1 + CGFloat(sin(time * 3 + Double(pad.id))) * 0.035
        }

        var layer = context
        layer.opacity = opacity
        layer.translateBy(x: center.x, y: center.y)
        layer.rotate(by: .degrees(Double(pad.id * 47 % 360)))

        // Sombra na água.
        layer.fill(
            Path(ellipseIn: CGRect(x: -radius, y: -radius * 0.9, width: radius * 2, height: radius * 2)),
            with: .color(.black.opacity(0.12))
        )
        let colors = colors(for: pad)
        let leaf = Self.leafPath(radius: radius)
        layer.fill(leaf, with: .radialGradient(
            Gradient(colors: [colors.light, colors.base]),
            center: CGPoint(x: -radius * 0.25, y: -radius * 0.25), startRadius: 0, endRadius: radius * 1.1
        ))
        layer.stroke(leaf, with: .color(colors.rim), lineWidth: max(1.5, radius * 0.07))
        // Nervuras.
        var veins = Path()
        for angle in stride(from: 40.0, through: 320.0, by: 56.0) {
            let radians = CGFloat(angle) * .pi / 180
            veins.move(to: .zero)
            veins.addLine(to: CGPoint(x: cos(radians) * radius * 0.85, y: sin(radians) * radius * 0.85))
        }
        layer.stroke(veins, with: .color(Palette.vein.opacity(0.22)), lineWidth: max(1, radius * 0.05))

        switch pad.type {
        case .unstable:
            var crack = Path()
            crack.move(to: CGPoint(x: -radius * 0.2, y: -radius * 0.2))
            crack.addLine(to: CGPoint(x: radius * 0.15, y: 0))
            crack.addLine(to: CGPoint(x: -radius * 0.05, y: radius * 0.3))
            crack.addLine(to: CGPoint(x: radius * 0.3, y: radius * 0.5))
            crack.move(to: CGPoint(x: radius * 0.15, y: 0))
            crack.addLine(to: CGPoint(x: radius * 0.5, y: -radius * 0.15))
            layer.stroke(crack, with: .color(Palette.crack), style: StrokeStyle(lineWidth: max(1.5, radius * 0.06), lineCap: .round))
        case .elastic:
            drawLotus(radius: radius * 0.55, in: &layer)
        case .golden:
            drawGlint(radius: radius, in: &layer)
        case .giant:
            drawGiantFlower(radius: radius, in: &layer)
        case .normal:
            break
        }

        if let deadline = engine.sinkDeadlines[pad.id] {
            drawBubbles(around: center, radius: radius, left: deadline - clock, padId: pad.id, in: &context)
        }
        if pad.hasFirefly {
            drawFirefly(at: center, radius: radius, in: &context)
        }
    }

    private static func leafPath(radius: CGFloat) -> Path {
        var path = Path()
        path.move(to: .zero)
        path.addArc(center: .zero, radius: radius, startAngle: .degrees(20), endAngle: .degrees(-20), clockwise: false)
        path.closeSubpath()
        return path
    }

    private func colors(for pad: LilyPad) -> (light: Color, base: Color, rim: Color) {
        switch pad.type {
        case .normal:
            return (Palette.padLight, pad.id.isMultiple(of: 2) ? Palette.padBase : Palette.leaf, Palette.padRim)
        case .unstable: return (Color(hex: "#F2E38A"), Palette.leafUnstable, Palette.leafUnstableRim)
        case .elastic: return (Color(hex: "#D6F2A6"), Palette.leafLight, Palette.padRim)
        case .golden: return (Palette.leafGoldenLight, Palette.leafGolden, Palette.leafGoldenRim)
        case .giant: return (Palette.leafGiantLight, Palette.leafGiant, Palette.leafGiantRim)
        }
    }

    /// Flor gigante: anel pontilhado que pulsa (cabem dois) e uma lótus grande no meio.
    private func drawGiantFlower(radius: CGFloat, in context: inout GraphicsContext) {
        let pulse = 1 + 0.04 * CGFloat(sin(time * 2.4))
        let ring = radius * 0.78 * pulse
        context.stroke(
            Path(ellipseIn: CGRect(x: -ring, y: -ring, width: ring * 2, height: ring * 2)),
            with: .color(.white.opacity(0.7)),
            style: StrokeStyle(lineWidth: max(1.5, radius * 0.05), lineCap: .round, dash: [radius * 0.12, radius * 0.1])
        )
        drawLotus(radius: radius * 0.42, in: &context)
    }

    /// Brilho que passa pela folha dourada.
    private func drawGlint(radius: CGFloat, in context: inout GraphicsContext) {
        let phase = (time * 0.6).truncatingRemainder(dividingBy: 1)
        let x = -radius + CGFloat(phase) * radius * 2.6
        var glint = Path()
        glint.move(to: CGPoint(x: x, y: -radius))
        glint.addLine(to: CGPoint(x: x + radius * 0.25, y: -radius))
        glint.addLine(to: CGPoint(x: x - radius * 0.15, y: radius))
        glint.addLine(to: CGPoint(x: x - radius * 0.4, y: radius))
        glint.closeSubpath()
        var clipped = context
        clipped.clip(to: Self.leafPath(radius: radius))
        clipped.fill(glint, with: .color(.white.opacity(0.35)))
    }

    /// Bolhinhas subindo em volta da folha que vai afundar.
    private func drawBubbles(around center: CGPoint, radius: CGFloat, left: TimeInterval, padId: Int, in context: inout GraphicsContext) {
        for index in 0..<4 {
            let cycle = (time * 1.6 + Double(index) * 0.27 + Double(padId) * 0.13).truncatingRemainder(dividingBy: 1)
            let angle = Double(index) * 1.7 + Double(padId)
            let distance = radius * (1.05 + 0.15 * CGFloat(cycle))
            let point = CGPoint(x: center.x + CGFloat(cos(angle)) * distance, y: center.y + CGFloat(sin(angle)) * distance * 0.7 - radius * 0.3 * CGFloat(cycle))
            let size = radius * (0.08 + 0.05 * CGFloat(cycle))
            let bubble = circle(point, size)
            context.stroke(bubble, with: .color(.white.opacity(0.8 * (1 - cycle))), lineWidth: 1.5)
        }
    }

    private func drawLotus(radius: CGFloat, in context: inout GraphicsContext) {
        for index in 0..<6 {
            var petal = context
            petal.rotate(by: .degrees(Double(index) * 60))
            let rect = CGRect(x: -radius * 0.32, y: -radius, width: radius * 0.64, height: radius)
            petal.fill(Path(ellipseIn: rect), with: .color(Palette.petal))
            petal.stroke(Path(ellipseIn: rect), with: .color(Palette.petalEdge), lineWidth: 1.5)
        }
        let core = CGRect(x: -radius * 0.3, y: -radius * 0.3, width: radius * 0.6, height: radius * 0.6)
        context.fill(Path(ellipseIn: core), with: .color(Palette.pollen))
    }

    /// No ar: o mesmo bichinho, piscando, com um rastro de brilho.
    private func drawFlyingFirefly(_ id: Int, at position: CGPoint, in context: inout GraphicsContext) {
        let point = layout.point(position)
        let radius = layout.length(0.065)
        let blink = 0.55 + 0.45 * sin(time * 9 + Double(id))
        let halo = radius * 1.3
        context.fill(
            Path(ellipseIn: CGRect(x: point.x - halo, y: point.y - halo, width: halo * 2, height: halo * 2)),
            with: .radialGradient(
                Gradient(colors: [Palette.glow.opacity(0.5 * blink), Palette.glow.opacity(0)]),
                center: point, startRadius: 0, endRadius: halo
            )
        )
        drawFirefly(at: CGPoint(x: point.x, y: point.y + radius * 0.8), radius: radius, in: &context)
    }

    private func drawFirefly(at padCenter: CGPoint, radius: CGFloat, in context: inout GraphicsContext) {
        let bob = CGFloat(sin(time * 3)) * radius * 0.12
        let center = CGPoint(x: padCenter.x, y: padCenter.y - radius * 0.8 + bob)
        let glow = radius * 0.8
        context.fill(
            Path(ellipseIn: CGRect(x: center.x - glow, y: center.y - glow, width: glow * 2, height: glow * 2)),
            with: .radialGradient(
                Gradient(colors: [Palette.glow.opacity(0.95), Palette.glow.opacity(0)]),
                center: center, startRadius: 0, endRadius: glow
            )
        )
        let wing = CGSize(width: radius * 0.28, height: radius * 0.16)
        for side in [-1.0, 1.0] {
            let rect = CGRect(x: center.x + CGFloat(side) * wing.width * 0.9 - wing.width / 2,
                              y: center.y - wing.height * 1.2, width: wing.width, height: wing.height)
            context.fill(Path(ellipseIn: rect), with: .color(.white.opacity(0.8)))
        }
        let body = radius * 0.13
        let bodyRect = CGRect(x: center.x - body, y: center.y - body, width: body * 2, height: body * 2)
        context.fill(Path(ellipseIn: bodyRect), with: .color(Palette.firefly))
        context.stroke(Path(ellipseIn: bodyRect), with: .color(Palette.fireflyEdge), lineWidth: 1.5)
    }

    // MARK: Sapos

    private func drawFrog(_ player: PlayerState, in context: inout GraphicsContext) {
        let ground = layout.point(player.position)
        let size = layout.length(Self.frogSize)
        let tint = Color(hex: player.colorHex)

        if player.isInWater {
            drawSubmergedFrog(at: ground, size: size, look: player.look, in: &context)
            return
        }

        let (lift, height) = engine.jump(of: player.id, layout: layout)
        var shake: CGFloat = 0
        if let effect = engine.effects.last(where: { $0.kind == .shake(playerId: player.id) }) {
            let age = clock - effect.start
            if age < 0.35 {
                shake = CGFloat(sin(age * 60) * (1 - age / 0.35)) * layout.length(0.01)
            }
        }

        // Sombra: fica na água e se separa do corpo durante o pulo.
        let shadowWidth = size * (0.85 - 0.3 * lift)
        context.fill(
            Path(ellipseIn: CGRect(x: ground.x - shadowWidth / 2, y: ground.y + size * 0.18, width: shadowWidth, height: size * 0.24)),
            with: .color(.black.opacity(0.22 - 0.08 * Double(lift)))
        )

        var frog = context
        frog.translateBy(x: ground.x + shake, y: ground.y - height)
        frog.scaleBy(x: 1 + 0.12 * lift, y: 1 + 0.12 * lift)

        let outline = Color(hex: "#3A2416").opacity(0.35)
        let body = CGRect(x: -size / 2, y: -size * 0.28, width: size, height: size * 0.62)
        let eyeRadius = size * 0.19
        let eyes = [CGPoint(x: -size * 0.25, y: -size * 0.32), CGPoint(x: size * 0.25, y: -size * 0.32)]

        for path in [Path(ellipseIn: body)] + eyes.map({ circle($0, eyeRadius) }) {
            frog.fill(path, with: .color(tint))
            frog.stroke(path, with: .color(outline), lineWidth: max(1, size * 0.035))
        }
        frog.fill(Path(ellipseIn: CGRect(x: -size * 0.3, y: 0, width: size * 0.6, height: size * 0.3)), with: .color(Palette.cream.opacity(0.5)))
        for eye in eyes {
            frog.fill(circle(eye, eyeRadius * 0.58), with: .color(.white))
            frog.fill(circle(CGPoint(x: eye.x + size * 0.02, y: eye.y + size * 0.01), eyeRadius * 0.3), with: .color(Palette.ink))
        }
        var mouth = Path()
        mouth.move(to: CGPoint(x: -size * 0.15, y: size * 0.04))
        mouth.addQuadCurve(to: CGPoint(x: size * 0.15, y: size * 0.04), control: CGPoint(x: 0, y: size * 0.16))
        frog.stroke(mouth, with: .color(Palette.ink), style: StrokeStyle(lineWidth: max(1.2, size * 0.035), lineCap: .round))
        for x in [-size * 0.33, size * 0.33] {
            frog.fill(circle(CGPoint(x: x, y: size * 0.05), size * 0.05), with: .color(Palette.cheek.opacity(0.7)))
        }

        switch player.accessory {
        case .bow: AccessoryDrawing.draw(.bow, at: CGPoint(x: -size * 0.42, y: -size * 0.54), width: size * 0.3, in: frog)
        case .bowTie: AccessoryDrawing.draw(.bowTie, at: CGPoint(x: 0, y: size * 0.2), width: size * 0.36, in: frog)
        case nil: break
        }

        if player.id == localPlayerId, engine.players.count > 1 {
            frog.draw(Text("você").font(AppFont.displayFixed(max(11, size * 0.22))).foregroundColor(.white),
                      at: CGPoint(x: 0, y: -size * 0.68))
        }
    }

    private func drawSubmergedFrog(at point: CGPoint, size: CGFloat, look: FrogLook, in context: inout GraphicsContext) {
        let tint = Color(hex: look.colorHex)
        let bob = CGFloat(sin(time * 6)) * size * 0.03
        for x in [-size * 0.18, size * 0.18] {
            let eye = CGPoint(x: point.x + x, y: point.y + bob)
            context.fill(circle(eye, size * 0.13), with: .color(tint))
            context.fill(circle(eye, size * 0.07), with: .color(.white))
            context.fill(circle(CGPoint(x: eye.x, y: eye.y + size * 0.01), size * 0.035), with: .color(Palette.ink))
        }
        // Só a cabeça fica fora da água: o lacinho aparece, a gravata não.
        if look.accessory == .bow {
            AccessoryDrawing.draw(.bow, at: CGPoint(x: point.x - size * 0.3, y: point.y + bob - size * 0.16), width: size * 0.24, in: context)
        }
    }

    // MARK: Efeitos

    private enum EffectLayer { case water, labels }

    private func drawEffects(in context: inout GraphicsContext, kinds: EffectLayer) {
        for effect in engine.effects {
            let age = clock - effect.start
            let center = layout.point(effect.position)
            switch (effect.kind, kinds) {
            case (.ripple, .water):
                drawRings(at: center, age: age, count: 3, maxRadius: layout.length(0.11), in: &context)
            case (.splash, .water):
                drawRings(at: center, age: age, count: 4, maxRadius: layout.length(0.16), in: &context)
            case (.score(let text, let big), .labels):
                drawLabel(text, big: big, at: center, age: age, in: &context)
            default:
                break
            }
        }
    }

    private func drawRings(at center: CGPoint, age: TimeInterval, count: Int, maxRadius: CGFloat, in context: inout GraphicsContext) {
        let lifetime = engine.effectLifetime
        for ring in 0..<count {
            let t = age / lifetime - Double(ring) * 0.15
            guard t > 0, t < 1 else { continue }
            let radius = maxRadius * CGFloat(t)
            context.stroke(circle(center, radius), with: .color(.white.opacity(0.75 * (1 - t))), lineWidth: 3)
        }
    }

    private func drawLabel(_ text: String, big: Bool, at anchor: CGPoint, age: TimeInterval, in context: inout GraphicsContext) {
        let t = min(1, age / engine.effectLifetime)
        let point = CGPoint(x: anchor.x, y: anchor.y - layout.length(0.12) - layout.length(0.06) * CGFloat(t))
        let fontSize = max(13, layout.length(big ? 0.042 : 0.034))
        let resolved = context.resolve(
            Text(text).font(AppFont.displayFixed(fontSize)).foregroundColor(Palette.actionDark)
        )
        let textSize = resolved.measure(in: CGSize(width: 400, height: 100))
        let pill = CGRect(
            x: point.x - textSize.width / 2 - 12,
            y: point.y - textSize.height / 2 - 5,
            width: textSize.width + 24,
            height: textSize.height + 10
        )
        var layer = context
        layer.opacity = t < 0.7 ? 1 : (1 - t) / 0.3
        let shape = Path(roundedRect: pill, cornerRadius: pill.height / 2)
        layer.fill(shape, with: .color(Palette.cream))
        layer.stroke(shape, with: .color(Palette.action), lineWidth: 3)
        layer.draw(resolved, at: point)
    }

    private func circle(_ center: CGPoint, _ radius: CGFloat) -> Path {
        Path(ellipseIn: CGRect(x: center.x - radius, y: center.y - radius, width: radius * 2, height: radius * 2))
    }

    private static let pebbles: [(center: CGPoint, size: CGSize)] = [
        (CGPoint(x: 0.07, y: 0.18), CGSize(width: 0.03, height: 0.016)),
        (CGPoint(x: 0.11, y: 0.21), CGSize(width: 0.016, height: 0.009)),
        (CGPoint(x: 0.92, y: 0.2), CGSize(width: 0.024, height: 0.013)),
        (CGPoint(x: 0.37, y: 0.74), CGSize(width: 0.021, height: 0.012)),
        (CGPoint(x: 0.7, y: 0.91), CGSize(width: 0.032, height: 0.016)),
        (CGPoint(x: 0.05, y: 0.62), CGSize(width: 0.018, height: 0.01)),
    ]
}
