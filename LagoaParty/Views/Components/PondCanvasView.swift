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
                .onChange(of: timeline.date) { _, date in
                    engine.tick(now: date.timeIntervalSinceReferenceDate)
                }
            }
            .contentShape(Rectangle())
            .gesture(
                SpatialTapGesture().onEnded { value in
                    let point = PondLayout(size: geo.size).normalized(value.location)
                    engine.handleTap(playerId: localPlayerId, at: point)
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
    let effectLifetime: TimeInterval

    @MainActor
    init(engine: GameEngine, localPlayerId: String) {
        clock = engine.clock
        phase = engine.phase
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
    }

    func player(_ id: String) -> PlayerState? { players.first { $0.id == id } }
}

private struct PondRenderer {
    let engine: PondSnapshot
    let localPlayerId: String
    let layout: PondLayout
    /// Relógio de parede, só para animações decorativas (algas, vaga-lume).
    let time: TimeInterval

    private var clock: TimeInterval { engine.clock }

    func draw(in context: inout GraphicsContext) {
        drawWater(in: &context)
        drawEffects(in: &context, kinds: .water)
        drawReach(in: &context)
        for pad in engine.pads { drawPad(pad, in: &context) }
        for player in engine.players { drawFrog(player, in: &context) }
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

        var layer = context
        layer.opacity = opacity
        layer.translateBy(x: center.x, y: center.y)
        layer.rotate(by: .degrees(Double(pad.id * 47 % 360)))

        // Sombra na água.
        layer.fill(
            Path(ellipseIn: CGRect(x: -radius, y: -radius * 0.9, width: radius * 2, height: radius * 2)),
            with: .color(.black.opacity(0.12))
        )
        layer.fill(Self.leafPath(radius: radius), with: .color(color(for: pad)))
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
        case .golden, .normal:
            break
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

    private func color(for pad: LilyPad) -> Color {
        switch pad.type {
        case .normal: return pad.id.isMultiple(of: 2) ? Palette.leaf : Palette.leafDark
        case .unstable: return Palette.leafUnstable
        case .elastic: return Palette.leafLight
        case .golden: return Palette.leafGolden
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
        let size = layout.length(0.085)
        let tint = Color(hex: player.colorHex)

        if player.isInWater {
            drawSubmergedFrog(at: ground, size: size, tint: tint, in: &context)
            return
        }

        let progress = engine.jumpProgress[player.id] ?? 0
        let lift = CGFloat(sin(progress * .pi))
        let height = lift * layout.length(0.09)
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

        if player.id == localPlayerId, engine.players.count > 1 {
            frog.draw(Text("você").font(.system(size: max(10, size * 0.2), weight: .heavy, design: .rounded)).foregroundColor(.white),
                      at: CGPoint(x: 0, y: -size * 0.68))
        }
    }

    private func drawSubmergedFrog(at point: CGPoint, size: CGFloat, tint: Color, in context: inout GraphicsContext) {
        let bob = CGFloat(sin(time * 6)) * size * 0.03
        for x in [-size * 0.18, size * 0.18] {
            let eye = CGPoint(x: point.x + x, y: point.y + bob)
            context.fill(circle(eye, size * 0.13), with: .color(tint))
            context.fill(circle(eye, size * 0.07), with: .color(.white))
            context.fill(circle(CGPoint(x: eye.x, y: eye.y + size * 0.01), size * 0.035), with: .color(Palette.ink))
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
            Text(text).font(.system(size: fontSize, weight: .heavy, design: .rounded)).foregroundColor(Palette.actionDark)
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

// MARK: - Paleta (mockup aprovado)

enum Palette {
    static let cream = Color(hex: "#FFF4E2")
    static let ink = Color(hex: "#3A2416")
    static let wood = Color(hex: "#A86B43")
    static let woodDark = Color(hex: "#7A4A2A")
    static let action = Color(hex: "#C9511C")
    static let actionDark = Color(hex: "#A8410F")
    static let waterLight = Color(hex: "#5DB3A3")
    static let water = Color(hex: "#2E837C")
    static let waterDeep = Color(hex: "#1E5F63")
    static let algae = Color(hex: "#3F9E6B")
    static let leaf = Color(hex: "#5BAA4A")
    static let leafDark = Color(hex: "#4E9E43")
    static let leafLight = Color(hex: "#7BC46A")
    static let leafUnstable = Color(hex: "#D9C24A")
    static let leafGolden = Color(hex: "#E9B730")
    static let vein = Color(hex: "#1F4D1A")
    static let crack = Color(hex: "#6B5A12")
    static let petal = Color(hex: "#F49AB8")
    static let petalEdge = Color(hex: "#D9668E")
    static let pollen = Color(hex: "#FFD25C")
    static let glow = Color(hex: "#FFE066")
    static let firefly = Color(hex: "#FFD84A")
    static let fireflyEdge = Color(hex: "#C98A12")
    static let cheek = Color(hex: "#F28B7B")
    static let timerWarning = Color(hex: "#E0892B")
}
