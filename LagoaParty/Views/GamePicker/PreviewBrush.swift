import SwiftUI

/// Pincel das simulações: desenha num palco virtual de 160 × 100, que é
/// ampliado para caber em qualquer tela. Os roteiros só falam em palco.
struct PreviewBrush {
    static let stage = CGSize(width: 160, height: 100)

    let context: GraphicsContext
    /// Relógio corrido, só para enfeites (piscar, balançar).
    let time: TimeInterval

    init(context: GraphicsContext, size: CGSize, time: TimeInterval) {
        var scaled = context
        let scale = min(size.width / Self.stage.width, size.height / Self.stage.height)
        scaled.translateBy(x: (size.width - Self.stage.width * scale) / 2, y: (size.height - Self.stage.height * scale) / 2)
        scaled.scaleBy(x: scale, y: scale)
        self.context = scaled
        self.time = time
    }

    private init(context: GraphicsContext, time: TimeInterval) {
        self.context = context
        self.time = time
    }

    /// O mesmo pincel, mais transparente.
    func faded(_ opacity: Double) -> PreviewBrush {
        var layer = context
        layer.opacity *= min(1, max(0, opacity))
        return PreviewBrush(context: layer, time: time)
    }

    /// Água na área toda (fora do palco também), em pontos da tela.
    static func water(in context: GraphicsContext, size: CGSize) {
        context.fill(
            Path(CGRect(origin: .zero, size: size)),
            with: .radialGradient(
                Gradient(colors: [Palette.waterLight, Palette.water, Palette.waterDeep]),
                center: CGPoint(x: size.width * 0.45, y: size.height * 0.4),
                startRadius: 0,
                endRadius: max(size.width, size.height) * 0.75
            )
        )
    }

    // MARK: Folhas

    func leaf(at center: CGPoint, radius: CGFloat, type: PadType = .normal, turn: Double = 0, stretch: CGFloat = 1) {
        guard radius > 0.1 else { return }
        context.fill(
            Path(ellipseIn: CGRect(x: center.x - radius * stretch, y: center.y - radius * 0.85, width: radius * 2 * stretch, height: radius * 2)),
            with: .color(.black.opacity(0.12))
        )
        var layer = context
        layer.translateBy(x: center.x, y: center.y)
        layer.scaleBy(x: max(0.02, stretch), y: 1)
        layer.rotate(by: .degrees(turn))
        PadDrawing.draw(type, radius: radius, in: &layer)
    }

    // MARK: Sapos

    /// Sapinho sentado em `point`. `lift` (0…1) é a altura do pulo.
    func frog(at point: CGPoint, size: CGFloat, hex: String, lift: Double = 0, surprised: Bool = false) {
        let up = CGFloat(lift)
        let shadow = size * (0.85 - 0.3 * up)
        context.fill(
            Path(ellipseIn: CGRect(x: point.x - shadow / 2, y: point.y + size * 0.12, width: shadow, height: size * 0.22)),
            with: .color(.black.opacity(0.22 - 0.08 * lift))
        )
        var layer = context
        let grown = size * (1 + 0.12 * up)
        layer.translateBy(x: point.x - grown / 2, y: point.y - grown * 0.62 - up * 14)
        layer.scaleBy(x: grown / 100, y: grown / 100)
        let tint = Color(hex: hex)
        FrogDrawing.draw(in: &layer, tint: tint, showsBelly: true)
        if surprised {
            // Boca em "O" por cima do sorriso, como na Batalha.
            layer.fill(Self.ellipse(50, 56, 17, 9), with: .color(tint))
            layer.fill(Self.ellipse(50, 57, 7, 7), with: .color(Palette.ink))
        }
    }

    // MARK: Bichinhos e enfeites

    func firefly(at point: CGPoint) {
        let blink = 0.7 + 0.3 * sin(time * 7)
        context.fill(
            Self.circle(point, 11),
            with: .radialGradient(
                Gradient(colors: [Palette.glow.opacity(0.95 * blink), Palette.glow.opacity(0)]),
                center: point, startRadius: 0, endRadius: 11
            )
        )
        for side in [CGFloat(-1), 1] {
            context.fill(Self.ellipse(point.x + side * 3, point.y - 1.8, 2.2, 1.3), with: .color(.white.opacity(0.85)))
        }
        context.fill(Self.circle(point, 2), with: .color(Palette.firefly))
        context.stroke(Self.circle(point, 2), with: .color(Palette.fireflyEdge), lineWidth: 0.6)
    }

    func crown(above point: CGPoint, width: CGFloat) {
        var layer = context
        layer.translateBy(x: point.x - width / 2, y: point.y)
        layer.scaleBy(x: width / 76, y: width / 76)
        var crown = Path()
        crown.move(to: CGPoint(x: 4, y: 42))
        for (x, y) in [(0.0, 8.0), (20.0, 26.0), (38.0, 0.0), (56.0, 26.0), (76.0, 8.0), (72.0, 42.0)] {
            crown.addLine(to: CGPoint(x: x, y: y))
        }
        crown.closeSubpath()
        layer.fill(crown, with: .color(Palette.gold))
        layer.stroke(crown, with: .color(Palette.goldEdge), style: StrokeStyle(lineWidth: 4, lineJoin: .round))
    }

    /// Onde o dedo toca: um alvo que fecha logo antes da ação.
    func tap(at point: CGPoint, action: TimeInterval, now: TimeInterval) {
        let lead = 0.45
        let t = (now - (action - lead)) / lead
        guard t > 0, t < 1.35 else { return }
        let closing = CGFloat(min(1, t))
        let fade = t < 1 ? 1 : max(0, 1 - (t - 1) / 0.35)
        context.stroke(Self.circle(point, 13 - 7 * closing), with: .color(.white.opacity(0.95 * fade)), lineWidth: 1.6)
        context.fill(Self.circle(point, 3.4), with: .color(.white.opacity(0.75 * fade)))
    }

    /// Anéis na água a partir do instante `start`.
    func rings(at point: CGPoint, start: TimeInterval, now: TimeInterval, radius: CGFloat = 16) {
        for index in 0..<3 {
            let t = (now - start) / 0.9 - Double(index) * 0.15
            guard t > 0, t < 1 else { continue }
            context.stroke(Self.circle(point, radius * CGFloat(t)), with: .color(.white.opacity(0.75 * (1 - t))), lineWidth: 1.2)
        }
    }

    /// Estrelinhas que saem de um acerto.
    func sparkles(at point: CGPoint, start: TimeInterval, now: TimeInterval, radius: CGFloat = 18) {
        let t = (now - start) / 0.9
        guard t > 0, t < 1 else { return }
        for index in 0..<8 {
            let angle = Double(index) * .pi / 4 + 0.3
            let distance = radius * CGFloat(0.4 + 0.6 * t)
            let spot = CGPoint(x: point.x + CGFloat(cos(angle)) * distance, y: point.y + CGFloat(sin(angle)) * distance)
            context.fill(Self.star(at: spot, radius: 2.6 * CGFloat(1 - t * 0.6)), with: .color(Palette.glow.opacity(1 - t)))
        }
    }

    // MARK: Textos

    /// Etiqueta creme ("+10") que sobe e some.
    func points(_ text: String, above point: CGPoint, start: TimeInterval, now: TimeInterval) {
        let t = (now - start) / 1.1
        guard t > 0, t < 1 else { return }
        faded(t < 0.7 ? 1 : (1 - t) / 0.3)
            .pill(text, at: CGPoint(x: point.x, y: point.y - 16 - 6 * CGFloat(t)), size: 7)
    }

    func pill(_ text: String, at center: CGPoint, size: CGFloat, color: Color = Palette.actionDark, frogs: [String] = []) {
        let resolved = context.resolve(Text(text).font(AppFont.displayFixed(size)).foregroundColor(color))
        let textSize = resolved.measure(in: CGSize(width: 200, height: 40))
        let frogSize = size * 1.25
        let frogsWidth = CGFloat(frogs.count) * (frogSize + 1)
        let width = textSize.width + frogsWidth + size * (frogs.isEmpty ? 1.1 : 1.4)
        let height = size * 1.55
        let rect = CGRect(x: center.x - width / 2, y: center.y - height / 2, width: width, height: height)
        let shape = Path(roundedRect: rect, cornerRadius: height / 2)
        context.fill(shape, with: .color(Palette.cream))
        context.stroke(shape, with: .color(Palette.wood), lineWidth: 0.9)
        for (index, hex) in frogs.enumerated() {
            var layer = context
            layer.translateBy(x: rect.minX + size * 0.4 + CGFloat(index) * (frogSize + 1), y: center.y - frogSize * 0.5)
            layer.scaleBy(x: frogSize / 100, y: frogSize / 100)
            FrogDrawing.draw(in: &layer, tint: Color(hex: hex), showsBelly: false)
        }
        let textX = rect.maxX - size * (frogs.isEmpty ? 0.55 : 0.6) - textSize.width / 2
        context.draw(resolved, at: CGPoint(x: textX, y: center.y))
    }

    // MARK: Formas

    static func circle(_ center: CGPoint, _ radius: CGFloat) -> Path {
        ellipse(center.x, center.y, radius, radius)
    }

    static func ellipse(_ x: CGFloat, _ y: CGFloat, _ rx: CGFloat, _ ry: CGFloat) -> Path {
        Path(ellipseIn: CGRect(x: x - rx, y: y - ry, width: rx * 2, height: ry * 2))
    }

    static func star(at center: CGPoint, radius: CGFloat) -> Path {
        var path = Path()
        for index in 0..<10 {
            let angle = Double(index) * .pi / 5 - .pi / 2
            let r = index.isMultiple(of: 2) ? radius : radius * 0.45
            let point = CGPoint(x: center.x + CGFloat(cos(angle)) * r, y: center.y + CGFloat(sin(angle)) * r)
            if index == 0 { path.move(to: point) } else { path.addLine(to: point) }
        }
        path.closeSubpath()
        return path
    }
}

/// Caminho de um sapinho no roteiro: de onde sai e quando pula para onde.
struct HopTrack {
    struct Hop {
        let at: TimeInterval
        let to: CGPoint
    }

    struct Pose: Equatable {
        var point: CGPoint
        var lift: Double
    }

    static let hopDuration: TimeInterval = 0.55

    let start: CGPoint
    let hops: [Hop]

    func pose(at time: TimeInterval) -> Pose {
        var from = start
        for hop in hops {
            guard time >= hop.at else { break }
            let progress = (time - hop.at) / Self.hopDuration
            if progress < 1 {
                let t = CGFloat(progress)
                let point = CGPoint(x: from.x + (hop.to.x - from.x) * t, y: from.y + (hop.to.y - from.y) * t)
                return Pose(point: point, lift: sin(progress * .pi))
            }
            from = hop.to
        }
        return Pose(point: from, lift: 0)
    }

    static func landing(_ hop: Hop) -> TimeInterval { hop.at + hopDuration }
}

/// Contas de tempo dos roteiros.
enum PreviewMath {
    /// 0 antes de `start`, 1 depois de `start + duration`, suave no meio.
    static func ramp(_ time: TimeInterval, from start: TimeInterval, duration: TimeInterval) -> Double {
        let t = min(1, max(0, (time - start) / duration))
        return t * t * (3 - 2 * t)
    }

    /// Cresce passando um pouco do tamanho e volta (cara de brinquedo).
    static func pop(_ time: TimeInterval, from start: TimeInterval, duration: TimeInterval = 0.4) -> Double {
        let t = min(1, max(0, (time - start) / duration))
        guard t > 0 else { return 0 }
        let c = 1.70158
        return 1 + (c + 1) * pow(t - 1, 3) + c * pow(t - 1, 2)
    }
}
