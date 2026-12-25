import SwiftUI

/// Onde fica cada coisa na tela de boas-vindas: título à esquerda, sapo à direita.
struct WelcomeLayout {
    /// Parte da largura reservada ao título e ao botão.
    static let textShare: CGFloat = 0.47

    let size: CGSize

    var horizon: CGFloat { size.height * 0.56 }
    var frogWidth: CGFloat { min(size.height * 0.62, size.width * 0.37) }
    /// Centro da folha do sapo principal.
    var padCenter: CGPoint { CGPoint(x: size.width * 0.70, y: size.height * 0.81) }
    var padRadius: CGFloat { frogWidth * 0.72 }

    /// Corpo do sapo parado, sem o braço que acena.
    var frogFrame: CGRect {
        let height = frogWidth * 0.84
        return CGRect(x: padCenter.x - frogWidth / 2, y: padCenter.y + frogWidth * 0.05 - height, width: frogWidth, height: height)
    }
}

/// A lagoa das boas-vindas no fim de tarde, desenhada a partir do tempo.
struct WelcomeScene {
    /// Duração do pulo do sapo ao entrar.
    static let hopDuration: TimeInterval = 0.5
    /// Quadro mostrado com Reduzir Movimento ligado.
    static let stillTime: TimeInterval = 1.2

    let layout: WelcomeLayout
    let time: TimeInterval
    /// Tempo desde o toque para entrar (`nil` = ainda não tocou).
    let hop: TimeInterval?
    let frogColor: FrogColor
    var accessory: FrogAccessory?

    private var size: CGSize { layout.size }
    /// Medida que acompanha o tamanho da tela (1 = iPhone deitado).
    private var unit: CGFloat { size.height / 390 }

    /// Altura do pulo, de 0 (na folha) a 1 (no alto).
    static func lift(at hop: TimeInterval?) -> Double {
        guard let hop, hop > 0, hop < hopDuration else { return 0 }
        return sin(hop / hopDuration * .pi)
    }

    /// Olhos fechados por um instante, de tempos em tempos.
    static func isBlinking(at time: TimeInterval) -> Bool {
        time.truncatingRemainder(dividingBy: 3.8) > 3.64
    }

    func draw(in context: GraphicsContext) {
        sky(context)
        hills(context)
        water(context)
        smallPads(context)
        friends(context)
        hero(context)
        reeds(context)
        fireflies(context)
    }

    // MARK: Fundo

    private func sky(_ context: GraphicsContext) {
        let area = CGRect(x: 0, y: 0, width: size.width, height: layout.horizon + 2)
        context.fill(Path(area), with: .linearGradient(
            Gradient(colors: [Palette.sun, Palette.creamDeep, Palette.cream]),
            startPoint: .zero, endPoint: CGPoint(x: 0, y: layout.horizon)
        ))
        let center = CGPoint(x: layout.padCenter.x, y: layout.horizon - size.height * 0.16)
        let radius = size.height * 0.30
        context.fill(PreviewBrush.circle(center, radius * 2), with: .radialGradient(
            Gradient(colors: [Palette.pollen.opacity(0.7), Palette.pollen.opacity(0)]),
            center: center, startRadius: radius * 0.8, endRadius: radius * 2
        ))
        context.fill(PreviewBrush.circle(center, radius), with: .linearGradient(
            Gradient(colors: [Palette.leafGoldenLight, Palette.pollen]),
            startPoint: CGPoint(x: center.x, y: center.y - radius), endPoint: CGPoint(x: center.x, y: center.y + radius)
        ))
        cloud(context, x: 0.43, y: 0.10, scale: 0.9, speed: 3)
        cloud(context, x: 0.93, y: 0.17, scale: 1.2, speed: 2)
    }

    private func cloud(_ context: GraphicsContext, x: CGFloat, y: CGFloat, scale: CGFloat, speed: Double) {
        // Vai e volta devagar, sem sumir da tela.
        let drift = CGFloat(sin(time * 0.05 * speed)) * 14 * unit
        let center = CGPoint(x: size.width * x + drift, y: size.height * y)
        let s = unit * scale
        var shape = Path()
        shape.addPath(PreviewBrush.ellipse(center.x, center.y + 6 * s, 40 * s, 9 * s))
        shape.addPath(PreviewBrush.ellipse(center.x - 13 * s, center.y, 16 * s, 12 * s))
        shape.addPath(PreviewBrush.ellipse(center.x + 9 * s, center.y - 5 * s, 20 * s, 16 * s))
        context.fill(shape, with: .color(.white.opacity(0.75)))
    }

    private func hills(_ context: GraphicsContext) {
        let w = size.width
        let y = layout.horizon
        let h = size.height
        var back = Path()
        back.move(to: CGPoint(x: 0, y: y - h * 0.10))
        back.addCurve(to: CGPoint(x: w * 0.42, y: y - h * 0.05), control: CGPoint(x: w * 0.20, y: y - h * 0.19))
        back.addCurve(to: CGPoint(x: w, y: y - h * 0.13), control: CGPoint(x: w * 0.74, y: y + h * 0.02))
        back.addLine(to: CGPoint(x: w, y: y + 2))
        back.addLine(to: CGPoint(x: 0, y: y + 2))
        back.closeSubpath()
        context.fill(back, with: .color(Palette.leafLight))

        var front = Path()
        front.move(to: CGPoint(x: 0, y: y - h * 0.03))
        front.addCurve(to: CGPoint(x: w * 0.55, y: y - h * 0.015), control: CGPoint(x: w * 0.30, y: y - h * 0.10))
        front.addCurve(to: CGPoint(x: w, y: y - h * 0.06), control: CGPoint(x: w * 0.82, y: y + h * 0.01))
        front.addLine(to: CGPoint(x: w, y: y + 2))
        front.addLine(to: CGPoint(x: 0, y: y + 2))
        front.closeSubpath()
        context.fill(front, with: .color(Palette.leafDark))
    }

    private func water(_ context: GraphicsContext) {
        let y = layout.horizon
        context.fill(Path(CGRect(x: 0, y: y, width: size.width, height: size.height - y)), with: .linearGradient(
            Gradient(colors: [Palette.waterLight, Palette.water, Palette.waterDeep]),
            startPoint: CGPoint(x: 0, y: y), endPoint: CGPoint(x: 0, y: size.height)
        ))
        // Reflexo do sol: faixas que respiram.
        for index in 0..<6 {
            let row = CGFloat(index)
            let breath = CGFloat(1 + 0.12 * sin(time * 1.3 + Double(index) * 1.7))
            let width = size.height * (0.50 - row * 0.05) * breath
            let height = (3 + row * 0.8) * unit
            let rect = CGRect(x: layout.padCenter.x - width / 2, y: y + (6 + row * 11) * unit, width: width, height: height)
            context.fill(Path(roundedRect: rect, cornerRadius: height / 2), with: .color(Palette.leafGoldenLight.opacity(0.6 - Double(index) * 0.07)))
        }
        // Ondinhas espalhadas.
        for (index, spot) in Self.ripples.enumerated() {
            let sway = CGFloat(sin(time * 0.8 + Double(index) * 2.1)) * 5 * unit
            let center = CGPoint(x: size.width * spot.x + sway, y: y + (size.height - y) * spot.y)
            let half = (10 + 10 * spot.y) * unit
            var wave = Path()
            wave.move(to: CGPoint(x: center.x - half, y: center.y))
            wave.addCurve(to: CGPoint(x: center.x + half, y: center.y), control: CGPoint(x: center.x, y: center.y - half * 0.4))
            context.stroke(wave, with: .color(Palette.cream.opacity(0.4)), style: StrokeStyle(lineWidth: 2 * unit, lineCap: .round))
        }
    }

    private static let ripples: [CGPoint] = [
        CGPoint(x: 0.06, y: 0.20), CGPoint(x: 0.22, y: 0.12), CGPoint(x: 0.38, y: 0.62), CGPoint(x: 0.47, y: 0.90),
        CGPoint(x: 0.90, y: 0.45), CGPoint(x: 0.96, y: 0.80), CGPoint(x: 0.30, y: 0.94),
    ]

    // MARK: Folhas e flores

    /// Folha deitada na água, com espessura embaixo.
    private func pad(_ context: GraphicsContext, at center: CGPoint, radius: CGFloat, turn: Double, type: PadType = .normal) {
        let flat: CGFloat = 0.40
        context.fill(PreviewBrush.ellipse(center.x, center.y + radius * 0.14, radius * 1.05, radius * flat * 1.05), with: .color(Palette.waterDeep.opacity(0.45)))
        context.fill(PreviewBrush.ellipse(center.x, center.y + radius * 0.05, radius * 1.03, radius * flat * 1.03), with: .color(Palette.padRim))
        var layer = context
        layer.translateBy(x: center.x, y: center.y)
        layer.scaleBy(x: 1, y: flat)
        layer.rotate(by: .degrees(turn))
        PadDrawing.draw(type, radius: radius, in: &layer)
        for angle in stride(from: 60.0, through: 300.0, by: 40.0) {
            let direction = CGPoint(x: cos(angle * .pi / 180), y: sin(angle * .pi / 180))
            var vein = Path()
            vein.move(to: CGPoint(x: direction.x * radius * 0.12, y: direction.y * radius * 0.12))
            vein.addLine(to: CGPoint(x: direction.x * radius * 0.84, y: direction.y * radius * 0.84))
            layer.stroke(vein, with: .color(Palette.padRim.opacity(0.45)), style: StrokeStyle(lineWidth: max(1, radius * 0.03), lineCap: .round))
        }
    }

    /// Flor de lótus vista de lado, com a base em `base`.
    private func lotus(_ context: GraphicsContext, at base: CGPoint, height: CGFloat) {
        // De trás para a frente: as pétalas de fora primeiro.
        for angle in [-72.0, 72, -46, 46, -22, 22, 0] {
            var layer = context
            layer.translateBy(x: base.x, y: base.y)
            layer.rotate(by: .degrees(angle))
            let length = height * (1 - abs(angle) / 72 * 0.22)
            var petal = Path()
            petal.move(to: .zero)
            petal.addCurve(to: CGPoint(x: 0, y: -length), control: CGPoint(x: -height * 0.34, y: -length * 0.55))
            petal.addCurve(to: .zero, control: CGPoint(x: height * 0.34, y: -length * 0.55))
            petal.closeSubpath()
            layer.fill(petal, with: .color(Palette.petal))
            // Miolo claro, perto da base.
            layer.fill(PreviewBrush.ellipse(0, -length * 0.32, height * 0.075, length * 0.24), with: .color(Palette.cream.opacity(0.6)))
            layer.stroke(petal, with: .color(Palette.petalEdge), lineWidth: max(1, height * 0.035))
        }
    }

    private func bob(_ phase: Double) -> CGFloat { CGFloat(sin(time * 1.1 + phase)) * 1.8 * unit }

    /// Os sapos das outras cores.
    private var others: [FrogColor] { FrogColor.allCases.filter { $0 != frogColor } }

    /// Folhas do fundo: um amigo descansando de um lado, uma flor do outro.
    private func smallPads(_ context: GraphicsContext) {
        let w = size.width
        let h = size.height
        let left = CGPoint(x: w * 0.13, y: h * 0.655 + bob(2))
        pad(context, at: left, radius: 34 * unit, turn: 200)
        friend(others[1], in: context, at: left, width: 40 * unit)
        let right = CGPoint(x: w * 0.915, y: h * 0.665 + bob(3))
        pad(context, at: right, radius: 34 * unit, turn: 330)
        lotus(context, at: CGPoint(x: right.x + 4 * unit, y: right.y + 2 * unit), height: 26 * unit)
        pad(context, at: CGPoint(x: w * 0.035, y: h * 0.80 + bob(4)), radius: 30 * unit, turn: 60)
    }

    // MARK: Sapos

    /// Folhas entre as quais o amigo pula.
    private var friendSpots: (CGPoint, CGPoint) {
        (CGPoint(x: size.width * 0.30, y: size.height * 0.645), CGPoint(x: size.width * 0.425, y: size.height * 0.70))
    }

    private func friends(_ context: GraphicsContext) {
        let (first, second) = friendSpots
        let radius = 33 * unit
        pad(context, at: CGPoint(x: first.x, y: first.y + bob(0)), radius: radius, turn: 150)
        pad(context, at: CGPoint(x: second.x, y: second.y + bob(1)), radius: radius, turn: 20)

        // Vai e volta: um pulo a cada 2,6 segundos.
        let beat = 2.6
        let cycle = time.truncatingRemainder(dividingBy: beat * 2)
        let goes = cycle < beat
        let (from, to) = goes ? (first, second) : (second, first)
        let progress = min(1, max(0, (cycle.truncatingRemainder(dividingBy: beat) - 1.8) / 0.6))
        let t = CGFloat(progress)
        let arc = CGFloat(sin(progress * .pi)) * 34 * unit
        friend(others[0], in: context, at: CGPoint(
            x: from.x + (to.x - from.x) * t,
            y: from.y + (to.y - from.y) * t - arc + bob((progress < 0.5) == goes ? 0 : 1)
        ), width: 40 * unit)
    }

    private func friend(_ color: FrogColor, in context: GraphicsContext, at base: CGPoint, width: CGFloat) {
        var layer = context
        layer.translateBy(x: base.x - width / 2, y: base.y - width * 0.80)
        layer.scaleBy(x: width / 100, y: width / 100)
        FrogDrawing.draw(in: &layer, tint: Color(hex: color.hex), showsBelly: true)
    }

    private func hero(_ context: GraphicsContext) {
        let lift = Self.lift(at: hop)
        let radius = layout.padRadius
        // A folha afunda um pouco quando o sapo pula e volta.
        let center = CGPoint(x: layout.padCenter.x, y: layout.padCenter.y + bob(5) + CGFloat(lift) * 4 * unit)
        if let hop {
            for index in 0..<3 {
                let t = hop / Self.hopDuration - Double(index) * 0.15
                guard t > 0, t < 1 else { continue }
                let reach = radius * (1 + 0.45 * CGFloat(t))
                context.stroke(PreviewBrush.ellipse(center.x, center.y, reach, reach * 0.4), with: .color(.white.opacity(0.7 * (1 - t))), lineWidth: 3 * unit)
            }
        }
        pad(context, at: center, radius: radius, turn: 75)
        lotus(context, at: CGPoint(x: center.x - radius * 0.80, y: center.y + radius * 0.06), height: radius * 0.34)

        let shade = 1 - 0.3 * CGFloat(lift)
        context.fill(
            PreviewBrush.ellipse(center.x, center.y + radius * 0.02, layout.frogWidth * 0.46 * shade, layout.frogWidth * 0.13 * shade),
            with: .color(Palette.vein.opacity(0.4))
        )
        var layer = context
        let scale = layout.frogWidth / WelcomeFrog.width
        // Respira devagar a partir do chão.
        let breath = CGFloat(sin(time * 2)) * 0.012
        layer.translateBy(x: center.x, y: center.y + layout.frogWidth * 0.05 - CGFloat(lift) * layout.frogWidth * 0.22)
        layer.scaleBy(x: scale * (1 - breath), y: scale * (1 + breath))
        WelcomeFrog.draw(
            in: layer,
            tint: Color(hex: frogColor.hex),
            accessory: accessory,
            wave: sin(time * 5) * 14,
            eyesClosed: Self.isBlinking(at: time)
        )
    }

    // MARK: Frente

    /// Taboas nos cantos, balançando com o vento.
    private func reeds(_ context: GraphicsContext) {
        let stalks: [(x: CGFloat, height: CGFloat, phase: Double)] = [
            (0.965, 0.44, 0.4), (0.990, 0.60, 1.1), (0.940, 0.22, 2.0),
        ]
        for stalk in stalks {
            let base = CGPoint(x: size.width * stalk.x, y: size.height + 4)
            let height = size.height * stalk.height
            let sway = CGFloat(sin(time * 0.9 + stalk.phase)) * 5 * unit
            let tip = CGPoint(x: base.x + sway, y: base.y - height)
            var stem = Path()
            stem.move(to: base)
            stem.addCurve(to: tip, control: CGPoint(x: base.x, y: base.y - height * 0.5))
            context.stroke(stem, with: .color(Palette.goShadow), style: StrokeStyle(lineWidth: 4 * unit, lineCap: .round))
            var blade = Path()
            blade.move(to: CGPoint(x: base.x - 5 * unit, y: base.y))
            blade.addCurve(to: CGPoint(x: base.x - 24 * unit + sway, y: base.y - height * 0.62), control: CGPoint(x: base.x - 4 * unit, y: base.y - height * 0.4))
            blade.addCurve(to: CGPoint(x: base.x + 5 * unit, y: base.y), control: CGPoint(x: base.x + 5 * unit, y: base.y - height * 0.3))
            context.fill(blade, with: .color(Palette.go))
            let head = CGRect(x: tip.x - 6 * unit, y: tip.y - 4 * unit, width: 12 * unit, height: 36 * unit)
            context.fill(Path(roundedRect: head, cornerRadius: 6 * unit), with: .color(Palette.woodDark))
            let shine = CGRect(x: tip.x - 3.5 * unit, y: tip.y + 2 * unit, width: 3 * unit, height: 20 * unit)
            context.fill(Path(roundedRect: shine, cornerRadius: 1.5 * unit), with: .color(Palette.woodLight))
        }
    }

    private func fireflies(_ context: GraphicsContext) {
        for (index, home) in Self.fireflyHomes.enumerated() {
            let phase = Double(index) * 1.9
            let point = CGPoint(
                x: size.width * home.x + CGFloat(sin(time * 0.55 + phase)) * 20 * unit,
                y: size.height * home.y + CGFloat(sin(time * 0.8 + phase * 1.6)) * 12 * unit
            )
            let blink = 0.65 + 0.35 * sin(time * 2.4 + phase)
            let glow = 17 * unit
            context.fill(PreviewBrush.circle(point, glow), with: .radialGradient(
                Gradient(colors: [Palette.glow.opacity(0.95 * blink), Palette.glow.opacity(0)]),
                center: point, startRadius: 0, endRadius: glow
            ))
            for side in [CGFloat(-1), 1] {
                context.fill(PreviewBrush.ellipse(point.x + side * 4 * unit, point.y - 2.5 * unit, 3.4 * unit, 2 * unit), with: .color(.white.opacity(0.85)))
            }
            context.fill(PreviewBrush.circle(point, 3 * unit), with: .color(Palette.firefly))
            context.stroke(PreviewBrush.circle(point, 3 * unit), with: .color(Palette.fireflyEdge), lineWidth: 0.9 * unit)
        }
    }

    /// Longe do título e do botão, perto do verde e da água, onde o brilho aparece.
    private static let fireflyHomes: [CGPoint] = [
        CGPoint(x: 0.07, y: 0.53), CGPoint(x: 0.21, y: 0.56), CGPoint(x: 0.40, y: 0.55), CGPoint(x: 0.49, y: 0.68),
        CGPoint(x: 0.52, y: 0.46), CGPoint(x: 0.90, y: 0.70), CGPoint(x: 0.95, y: 0.36), CGPoint(x: 0.44, y: 0.86),
    ]
}

/// O sapinho do ícone do app em vetor, na cor de quem joga e com um braço acenando.
enum WelcomeFrog {
    /// Largura do corpo com as pernas, na escala do `Design/AppIcon.svg`.
    static let width: CGFloat = 610

    /// Desenha com o meio dos pés na origem.
    static func draw(in context: GraphicsContext, tint: Color, accessory: FrogAccessory?, wave: Double, eyesClosed: Bool) {
        var frog = context
        frog.translateBy(x: -512, y: -790)

        // Pernas de trás.
        for x in [CGFloat(318), 706] {
            part(PreviewBrush.ellipse(x, 700, 110, 70), in: frog, tint: tint, shade: 0.28)
        }
        arm(in: frog, tint: tint, wave: wave)

        // Corpo e olhos numa silhueta só: contorno primeiro, preenchimento por cima.
        let body = PreviewBrush.ellipse(512, 560, 250, 205)
        let bumps = [CGFloat(382), 642].map { PreviewBrush.circle(CGPoint(x: $0, y: 380), 104) }
        for shape in [body] + bumps { outline(shape, in: frog, tint: tint) }
        for shape in bumps + [body] { frog.fill(shape, with: .color(tint)) }
        frog.fill(body, with: .radialGradient(
            Gradient(colors: [.white.opacity(0.28), .white.opacity(0)]),
            center: CGPoint(x: 430, y: 440), startRadius: 0, endRadius: 260
        ))
        frog.fill(body, with: .linearGradient(
            Gradient(colors: [.black.opacity(0), .black.opacity(0.18)]),
            startPoint: CGPoint(x: 512, y: 580), endPoint: CGPoint(x: 512, y: 765)
        ))
        frog.fill(PreviewBrush.ellipse(512, 640, 150, 112), with: .color(Palette.cream.opacity(0.75)))

        face(in: frog, eyesClosed: eyesClosed)
        switch accessory {
        case .bow: AccessoryDrawing.draw(.bow, at: CGPoint(x: 336, y: 308), width: 244, in: frog)
        case .bowTie: AccessoryDrawing.draw(.bowTie, at: CGPoint(x: 512, y: 668), width: 210, in: frog)
        case nil: break
        }

        // Pés da frente.
        for x in [CGFloat(420), 604] {
            for toe in [CGFloat(-38), 0, 38] {
                part(PreviewBrush.ellipse(x + toe, 768, 26, 20), in: frog, tint: tint, shade: 0)
            }
            frog.fill(PreviewBrush.ellipse(x, 752, 54, 24), with: .color(tint))
        }
    }

    private static func face(in frog: GraphicsContext, eyesClosed: Bool) {
        for x in [CGFloat(382), 642] {
            if eyesClosed {
                var lid = Path()
                lid.move(to: CGPoint(x: x - 56, y: 380))
                lid.addCurve(to: CGPoint(x: x + 56, y: 380), control: CGPoint(x: x, y: 424))
                frog.stroke(lid, with: .color(Palette.ink), style: StrokeStyle(lineWidth: 16, lineCap: .round))
            } else {
                let inward: CGFloat = x < 512 ? 10 : -10
                frog.fill(PreviewBrush.circle(CGPoint(x: x, y: 372), 74), with: .color(.white))
                frog.fill(PreviewBrush.circle(CGPoint(x: x + inward, y: 382), 44), with: .color(Palette.ink))
                frog.fill(PreviewBrush.circle(CGPoint(x: x + inward + 15, y: 365), 15), with: .color(.white))
            }
        }
        for x in [CGFloat(330), 694] {
            frog.fill(PreviewBrush.ellipse(x, 530, 46, 28), with: .color(Palette.cheek.opacity(0.75)))
        }
        // Sorriso aberto.
        var smile = Path()
        smile.move(to: CGPoint(x: 410, y: 508))
        smile.addCurve(to: CGPoint(x: 614, y: 508), control: CGPoint(x: 512, y: 532))
        smile.addCurve(to: CGPoint(x: 410, y: 508), control: CGPoint(x: 512, y: 660))
        smile.closeSubpath()
        frog.fill(smile, with: .color(Palette.ink))
        frog.stroke(smile, with: .color(Palette.ink), style: StrokeStyle(lineWidth: 14, lineJoin: .round))
        frog.fill(PreviewBrush.ellipse(512, 566, 44, 16), with: .color(Palette.cheek))
    }

    /// Braço da direita, girando no ombro.
    private static func arm(in frog: GraphicsContext, tint: Color, wave: Double) {
        var layer = frog
        layer.translateBy(x: 726, y: 590)
        layer.rotate(by: .degrees(38 + wave))
        let forearm = Path(roundedRect: CGRect(x: -34, y: -170, width: 68, height: 200), cornerRadius: 34)
        let fingers = [CGPoint(x: -46, y: -196), CGPoint(x: 0, y: -222), CGPoint(x: 46, y: -196)].map { PreviewBrush.circle($0, 28) }
        let palm = PreviewBrush.ellipse(0, -172, 52, 44)
        for shape in [forearm, palm] + fingers { outline(shape, in: layer, tint: tint) }
        for shape in [forearm, palm] + fingers { layer.fill(shape, with: .color(tint)) }
    }

    private static func part(_ shape: Path, in frog: GraphicsContext, tint: Color, shade: Double) {
        outline(shape, in: frog, tint: tint)
        frog.fill(shape, with: .color(tint))
        frog.fill(shape, with: .color(.black.opacity(shade)))
    }

    /// Contorno na cor do sapo, escurecida (token `border.toy`).
    private static func outline(_ shape: Path, in frog: GraphicsContext, tint: Color) {
        frog.stroke(shape, with: .color(tint), lineWidth: 20)
        frog.stroke(shape, with: .color(Palette.ink.opacity(0.55)), lineWidth: 20)
    }
}

private extension Path {
    /// A mesma curva de `addQuadCurve`, escrita como cúbica: no simulador (iOS 18.0),
    /// o preenchimento de formas com `addQuadCurve` no Canvas sai vazado.
    mutating func addCurve(to end: CGPoint, control: CGPoint) {
        let start = currentPoint ?? end
        addCurve(
            to: end,
            control1: CGPoint(x: start.x + (control.x - start.x) * 2 / 3, y: start.y + (control.y - start.y) * 2 / 3),
            control2: CGPoint(x: end.x + (control.x - end.x) * 2 / 3, y: end.y + (control.y - end.y) * 2 / 3)
        )
    }
}
