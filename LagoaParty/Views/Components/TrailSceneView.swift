import SwiftUI

/// Desenho da Trilha do Sapo: fim de tarde, morros redondos, terra e madeira.
/// Só lê a corrida; tudo que balança sai do relógio dela.
///
/// As curvas preenchidas são cúbicas de propósito (ver `AccessoryDrawing`).
struct TrailScene {
    let run: TrailRun
    let look: FrogLook
    let camera: TrailCamera
    var puffs: [TrailPuff] = []
    /// Reduzir Movimento: sem amassar o sapo nem correr as nuvens.
    var calmMotion = false

    private var level: TrailLevel { run.level }
    private var time: Double { run.clock }
    private static let outline = Palette.ink.opacity(0.55)

    /// Quantos pontos da tela valem uma unidade da fase: a largura mostra sempre o mesmo trecho.
    static func zoom(for size: CGSize) -> CGFloat {
        max(0.1, size.width / (size.height > size.width * 0.6 ? 690 : 650))
    }

    /// `size` em pontos do contexto.
    func draw(in context: GraphicsContext, size: CGSize, zoom: CGFloat) {
        var world = context
        world.scaleBy(x: zoom, y: zoom)
        let view = CGSize(width: size.width / zoom, height: size.height / zoom)
        drawBackdrop(in: world, view: view)
        world.translateBy(x: -camera.x, y: -camera.y)
        let seen = (camera.x - 90)...(camera.x + view.width + 90)
        for flower in level.flowers where seen.contains(flower) { drawFlower(at: flower, in: world) }
        for index in level.leaves.indices where level.leaves[index].kind == .stalk && seen.contains(level.leaves[index].x) {
            drawLeaf(index, in: world)
        }
        for water in level.waters where water.x < seen.upperBound && water.x + water.width > seen.lowerBound {
            drawWater(water, in: world)
        }
        // O enfeite sai do lugar de cada coisa, não da ordem na lista: a lista encolhe a cada flor.
        for ground in level.grounds { drawGround(ground, seed: Int(ground.first?.x ?? 0) % 997, seen: seen, in: world) }
        for index in level.leaves.indices where level.leaves[index].kind != .stalk && seen.contains(level.leaves[index].x) {
            drawLeaf(index, in: world)
        }
        for log in level.logs where seen.contains(log.x) { drawLog(log, in: world) }
        for lotus in level.lotuses where seen.contains(lotus) { drawLotus(at: lotus, in: world) }
        for index in level.snails.indices where seen.contains(level.snails[index].x) { drawSnail(index, in: world) }
        for (index, firefly) in level.fireflies.enumerated() where seen.contains(firefly.x) && !run.caught.contains(index) {
            drawFirefly(firefly, seed: firefly.x.truncatingRemainder(dividingBy: 97), in: world)
        }
        drawFrog(in: world)
        for puff in puffs { puff.draw(in: world, at: time) }
    }

    // MARK: Fundo

    /// Camadas que andam mais devagar quanto mais longe estão.
    private func drawBackdrop(in context: GraphicsContext, view: CGSize) {
        let lift = -(camera.y - 40) * 0.25
        let horizon = view.height * 0.62 + lift
        context.fill(
            Path(CGRect(origin: .zero, size: view)),
            with: .linearGradient(
                Gradient(colors: [Palette.cream, Palette.creamDeep, Palette.sun]),
                startPoint: .zero, endPoint: CGPoint(x: 0, y: view.height)
            )
        )
        let sun = CGPoint(x: view.width * 0.72 - camera.x * 0.02, y: horizon - 92)
        glow(at: sun, radius: 170, color: .white, opacity: 0.85, in: context)
        context.fill(PreviewBrush.circle(sun, 34), with: .color(Palette.pollen.opacity(0.75)))
        context.stroke(PreviewBrush.circle(sun, 34), with: .color(Palette.cream), lineWidth: 4)

        let drift = calmMotion ? 0 : time * 3
        for index in 0..<6 {
            let x = Self.wrap(Double(index) * 190 - camera.x * 0.06 + drift, 1_140) - 120
            let y = 34 + Self.hash(Double(index)) * 60 + lift * 0.4
            for (dx, dy, radius) in [(0.0, 0.0, 26.0), (22, 5, 19), (-22, 6, 17)] {
                context.fill(PreviewBrush.ellipse(x + dx, y + dy, radius, radius * 0.6), with: .color(.white.opacity(0.75)))
            }
        }
        let layers: [(pace: Double, down: Double, height: Double, length: Double, color: Color)] = [
            (0.1, 20, 30, 150, Palette.padLight.opacity(0.55)), (0.22, 52, 26, 105, Palette.leafLight), (0.4, 92, 20, 80, Palette.leaf),
        ]
        for (index, layer) in layers.enumerated() {
            let offset = camera.x * layer.pace, base = horizon + layer.down, seed = Double(index) * 2
            func ridge(_ x: Double) -> Double {
                let u = (x + offset) / layer.length + seed
                return base - layer.height * (0.55 * sin(u) + 0.3 * sin(u * 2.3 + seed) + 0.15 * sin(u * 4.1))
            }
            if index > 0 {
                let gap = 150 - Double(index) * 12
                let first = Int(((offset - 90) / gap).rounded(.down)), last = Int(((offset + view.width + 90) / gap).rounded(.up))
                for n in first...last where Self.hash(Double(n + index * 31)) > 0.35 {
                    let x = Double(n) * gap + Self.hash(Double(n * 3 + index)) * 60 - offset
                    drawTree(
                        at: CGPoint(x: x, y: ridge(x) + 5), scale: 0.55 + 0.25 * Double(index) + Self.hash(Double(n)) * 0.2,
                        color: index == 1 ? Palette.leafLight : Palette.leaf, in: context
                    )
                }
            }
            var hill = Path()
            hill.move(to: CGPoint(x: -10, y: view.height + 10))
            for x in stride(from: -10, through: view.width + 12, by: 10) { hill.addLine(to: CGPoint(x: x, y: ridge(x))) }
            hill.addLine(to: CGPoint(x: view.width + 12, y: view.height + 10))
            hill.closeSubpath()
            context.fill(hill, with: .color(layer.color))
        }
        // Luz quente por cima do fundo, para o sapo e a trilha saltarem aos olhos.
        context.fill(Path(CGRect(origin: .zero, size: view)), with: .color(Palette.sun.opacity(0.22)))
    }

    private func drawTree(at point: CGPoint, scale: Double, color: Color, in context: GraphicsContext) {
        var layer = context
        layer.translateBy(x: point.x, y: point.y)
        layer.scaleBy(x: scale, y: scale)
        layer.fill(Path(roundedRect: CGRect(x: -6, y: -34, width: 12, height: 40), cornerRadius: 5), with: .color(Palette.wood))
        for (x, y, radius) in [(0.0, -58.0, 30.0), (-19, -40, 21), (20, -41, 22)] {
            layer.fill(PreviewBrush.ellipse(x, y, radius, radius), with: .color(color))
        }
        layer.fill(PreviewBrush.ellipse(-9, -70, 10, 6), with: .color(.white.opacity(0.25)))
    }

    // MARK: Terra e água

    private func drawWater(_ water: TrailLevel.Water, in context: GraphicsContext) {
        let left = water.x - 30, right = water.x + water.width + 30
        func wave(_ x: Double) -> CGPoint { CGPoint(x: x, y: water.y + 3 + sin(x * 0.07 + time * 1.8) * 1.8) }
        var surface = Path()
        surface.move(to: wave(left))
        for x in stride(from: left, through: right, by: 8) { surface.addLine(to: wave(x)) }
        var body = surface
        body.addLine(to: CGPoint(x: right, y: 900))
        body.addLine(to: CGPoint(x: left, y: 900))
        body.closeSubpath()
        context.fill(body, with: .linearGradient(
            Gradient(colors: [Palette.waterLight, Palette.water, Palette.waterDeep]),
            startPoint: CGPoint(x: 0, y: water.y), endPoint: CGPoint(x: 0, y: 470)
        ))
        context.stroke(surface, with: .color(.white.opacity(0.6)), lineWidth: 2)
        for index in 0..<Int(water.width / 26) {
            let seed = Double(index)
            let x = water.x + Self.hash(seed) * water.width, y = water.y + 20 + Self.hash(seed + 7) * 70
            var ripple = Path()
            ripple.move(to: CGPoint(x: x - 9, y: y))
            ripple.addQuadCurve(to: CGPoint(x: x + 9, y: y), control: CGPoint(x: x, y: y - 4))
            context.stroke(ripple, with: .color(.white.opacity(0.2 + 0.16 * sin(time * 2 + seed))), lineWidth: 1.5)
        }
    }

    private func drawGround(_ points: [TrailPoint], seed: Int, seen: ClosedRange<Double>, in context: GraphicsContext) {
        guard let first = points.first, let last = points.last, first.x < seen.upperBound, last.x > seen.lowerBound else { return }
        // Só o pedaço que aparece. As pontas ficam redondas quando são de verdade.
        let left = max(first.x, seen.lowerBound), right = min(last.x, seen.upperBound)
        func height(_ x: Double) -> Double {
            x <= first.x ? first.y : x >= last.x ? last.y : level.groundY(at: x) ?? last.y
        }
        let corner = 11.0
        var top: [CGPoint] = [CGPoint(x: left + corner, y: height(left + corner))]
        for x in stride(from: ((left + corner) / 8).rounded(.up) * 8, to: right - corner, by: 8) { top.append(CGPoint(x: x, y: height(x))) }
        top.append(CGPoint(x: right - corner, y: height(right - corner)))

        var body = Path()
        body.move(to: CGPoint(x: left, y: 900))
        body.addLine(to: CGPoint(x: left, y: height(left) + corner))
        body.addCurve(to: top[0], control1: CGPoint(x: left, y: height(left) + 4), control2: CGPoint(x: left + 4, y: height(left)))
        for point in top.dropFirst() { body.addLine(to: point) }
        body.addCurve(
            to: CGPoint(x: right, y: height(right) + corner),
            control1: CGPoint(x: right - 4, y: height(right)), control2: CGPoint(x: right, y: height(right) + 4)
        )
        body.addLine(to: CGPoint(x: right, y: 900))
        body.closeSubpath()
        context.fill(body, with: .linearGradient(
            Gradient(colors: [Palette.wood, Palette.woodDark]), startPoint: CGPoint(x: 0, y: 220), endPoint: CGPoint(x: 0, y: 480)
        ))

        var inside = context
        inside.clip(to: body)
        for n in 0..<Int((last.x - first.x) / 20) {
            // Cada pedra tem o seu lugar fixo: o trecho cresce quando nasce a próxima tela.
            let x = first.x + (Double(n) + Self.hash(Double(n + seed * 17))) * 20
            guard seen.contains(x) else { continue }
            let y = height(x) + 34 + Self.hash(Double(n + seed * 5 + 3)) * 130, size = Self.hash(Double(n))
            inside.fill(PreviewBrush.ellipse(x, y, 5 + size * 7, 3 + size * 4), with: .color(Palette.creamDeep.opacity(0.22)))
        }
        func grass(_ depth: Double, wavy: Bool) -> Path {
            var strip = Path()
            strip.move(to: CGPoint(x: left - 4, y: height(left) - 6))
            for point in top { strip.addLine(to: CGPoint(x: point.x, y: point.y - 6)) }
            strip.addLine(to: CGPoint(x: right + 4, y: height(right) - 6))
            let edge = [CGPoint(x: right + 4, y: height(right))] + top.reversed() + [CGPoint(x: left - 4, y: height(left))]
            for point in edge {
                strip.addLine(to: CGPoint(x: point.x, y: point.y + depth + (wavy ? sin(point.x * 0.35) * 3 + sin(point.x * 0.13) * 2 : 0)))
            }
            strip.closeSubpath()
            return strip
        }
        let fringe = grass(17, wavy: true)
        inside.fill(fringe, with: .color(Palette.leafDark))
        inside.stroke(fringe, with: .color(Palette.padRim), lineWidth: 2)
        inside.fill(grass(6, wavy: false), with: .color(Palette.padBase))
        context.stroke(body, with: .color(Self.outline), style: StrokeStyle(lineWidth: 2.5, lineJoin: .round))
        drawPlants(from: first.x, to: last.x, seed: seed, seen: seen, height: height, in: context)
    }

    private func drawPlants(
        from left: Double, to right: Double, seed: Int, seen: ClosedRange<Double>, height: (Double) -> Double, in context: GraphicsContext
    ) {
        for n in 0..<Int((right - left) / 46) {
            let x = left + 18 + (Double(n) + Self.hash(Double(n * 7 + seed)) * 0.8) * 46
            guard x < right - 14 else { continue }
            guard seen.contains(x) else { continue }
            let y = height(x), tall = 8 + Self.hash(Double(n)) * 9
            var stems = Path()
            if Self.hash(Double(n + seed)) > 0.6 {
                let flower = CGPoint(x: x + 1, y: y - tall - 6)
                stems.move(to: CGPoint(x: x, y: y))
                stems.addLine(to: flower)
                context.stroke(stems, with: .color(Palette.padRim), lineWidth: 2)
                for k in 0..<5 {
                    let angle = Double(k) * 2 * .pi / 5
                    context.fill(
                        PreviewBrush.ellipse(flower.x + cos(angle) * 4, flower.y + sin(angle) * 4, 3, 3),
                        with: .color(n.isMultiple(of: 2) ? Palette.petal : .white)
                    )
                }
                context.fill(PreviewBrush.circle(flower, 2.4), with: .color(Palette.pollen))
            } else {
                for lean in [-4.0, 0, 4] {
                    stems.move(to: CGPoint(x: x + lean * 0.5, y: y + 1))
                    stems.addLine(to: CGPoint(x: x + lean * 1.4, y: y - tall))
                }
                context.stroke(stems, with: .color(Palette.padRim), style: StrokeStyle(lineWidth: 2.2, lineCap: .round))
            }
        }
    }

    // MARK: Folhas, troncos e bichos

    private func drawLeaf(_ index: Int, in context: GraphicsContext) {
        let leaf = level.leaves[index]
        let x = run.leafX(index), y = leaf.y + run.leafDrop(index), half = leaf.width / 2 + 4
        let cracked = leaf.kind == .cracked
        if leaf.kind == .stalk {
            var stalk = Path()
            stalk.move(to: CGPoint(x: x, y: y + 6))
            stalk.addQuadCurve(to: CGPoint(x: x - 6, y: 900), control: CGPoint(x: x + 14, y: y + 120))
            context.stroke(stalk, with: .color(Palette.padRim), lineWidth: 8)
        }
        context.fill(PreviewBrush.ellipse(x, y + 9, half, 9), with: .color(cracked ? Palette.leafUnstableRim : Palette.leafGiantRim))
        context.fill(PreviewBrush.ellipse(x, y + 4, half, 9), with: .color(cracked ? Palette.leafUnstable : Palette.padBase))
        context.stroke(PreviewBrush.ellipse(x, y + 4, half, 9), with: .color(cracked ? Palette.leafUnstableRim : Palette.padRim), lineWidth: 2.5)
        context.fill(PreviewBrush.ellipse(x - 2, y + 2, half * 0.72, 5), with: .color(cracked ? Palette.leafGoldenLight : Palette.padLight))
        if cracked {
            var crack = Path()
            crack.addLines([(-14.0, -1.0), (-5, 4), (3, 0), (13, 6)].map { CGPoint(x: x + $0.0, y: y + $0.1) })
            context.stroke(crack, with: .color(Palette.crack), lineWidth: 2)
        }
    }

    private func drawLog(_ log: TrailLevel.Log, in context: GraphicsContext) {
        let shape = Path(roundedRect: CGRect(x: log.x, y: log.top, width: log.width, height: log.height + 5), cornerRadius: 9)
        context.fill(shape, with: .color(Palette.wood))
        context.stroke(shape, with: .color(Self.outline), lineWidth: 2.5)
        context.fill(Path(roundedRect: CGRect(x: log.x + 4, y: log.top + 3, width: log.width - 8, height: 6), cornerRadius: 3), with: .color(Palette.woodLight))
        let center = CGPoint(x: log.x + log.width / 2, y: log.top + log.height * 0.58), radius = log.height * 0.36
        context.fill(PreviewBrush.circle(center, radius), with: .color(Palette.creamDeep))
        context.stroke(PreviewBrush.circle(center, radius), with: .color(Palette.woodDark), lineWidth: 2)
        context.stroke(PreviewBrush.circle(center, radius * 0.5), with: .color(Palette.woodLight), lineWidth: 1.6)
    }

    private func drawSnail(_ index: Int, in context: GraphicsContext) {
        let x = run.snailX(index)
        var layer = context
        let ground = level.groundY(at: x) ?? 0
        layer.translateBy(x: x, y: ground)
        // Na ladeira, o caracol acompanha a inclinação do chão.
        let ahead = level.groundY(at: x + 16) ?? ground, behind = level.groundY(at: x - 16) ?? ground
        layer.rotate(by: .radians(atan2(ahead - behind, 32)))
        layer.scaleBy(x: run.snailFacing(index), y: 1)
        Self.drawSnail(in: layer)
    }

    /// Caracol de frente para a direita, com o pé na origem.
    static func drawSnail(in layer: GraphicsContext) {
        var horns = Path()
        for (from, to) in [(20.0, 18.0), (24, 27)] {
            horns.move(to: CGPoint(x: from, y: -19))
            horns.addLine(to: CGPoint(x: to, y: -27))
        }
        layer.stroke(horns, with: .color(Palette.woodLight), lineWidth: 2)
        for tip in [18.0, 27] { layer.fill(PreviewBrush.ellipse(tip, -28, 2.2, 2.2), with: .color(Palette.ink)) }
        var body = Path(roundedRect: CGRect(x: -20, y: -8, width: 44, height: 9), cornerRadius: 4.5)
        body.addPath(Path(roundedRect: CGRect(x: 14, y: -21, width: 13, height: 21), cornerRadius: 6.5))
        layer.stroke(body, with: .color(outline), lineWidth: 3.5)
        layer.fill(body, with: .color(Palette.sun))
        layer.fill(PreviewBrush.ellipse(23.5, -15, 1.6, 2), with: .color(Palette.ink))
        layer.fill(PreviewBrush.ellipse(-3, -14, 15, 14), with: .color(Palette.cheek))
        layer.stroke(PreviewBrush.ellipse(-3, -14, 15, 14), with: .color(outline), lineWidth: 2.4)
        var spiral = Path()
        for step in 0...26 {
            let turn = Double(step) / 26 * 3.4 * .pi, radius = 1.5 + Double(step) * 0.34
            let point = CGPoint(x: -3 + cos(turn) * radius, y: -14 + sin(turn) * radius)
            if step == 0 { spiral.move(to: point) } else { spiral.addLine(to: point) }
        }
        layer.stroke(spiral, with: .color(Palette.cream), style: StrokeStyle(lineWidth: 2.4, lineCap: .round))
    }

    private func drawLotus(at x: Double, in context: GraphicsContext) {
        var layer = context
        layer.translateBy(x: x, y: level.groundY(at: x) ?? 0)
        let justSprung = abs(run.x - x) < 60 && run.vy < -300
        layer.scaleBy(x: 1, y: justSprung && !calmMotion ? 1.3 : 1)
        for (angle, color) in [(-66.0, Palette.petalEdge), (66, Palette.petalEdge), (-34, Palette.petal), (34, Palette.petal), (0, Palette.petal)] {
            var petal = layer
            petal.rotate(by: .degrees(angle))
            var shape = Path()
            shape.move(to: CGPoint(x: 0, y: 2))
            shape.addCurve(to: CGPoint(x: 0, y: -27), control1: CGPoint(x: -11, y: -10), control2: CGPoint(x: -8, y: -22))
            shape.addCurve(to: CGPoint(x: 0, y: 2), control1: CGPoint(x: 8, y: -22), control2: CGPoint(x: 11, y: -10))
            petal.fill(shape, with: .color(color))
            petal.stroke(shape, with: .color(Palette.ink.opacity(0.35)), lineWidth: 1.8)
        }
    }

    private func drawFirefly(_ firefly: TrailPoint, seed: Double, in context: GraphicsContext) {
        let float = calmMotion ? 0 : 1.0
        let point = CGPoint(x: firefly.x + cos(time * 1.7 + seed) * 2 * float, y: firefly.y + sin(time * 2.4 + seed) * 4 * float)
        glow(at: point, radius: 21, color: Palette.glow, opacity: 0.8 + 0.2 * sin(time * 6 + seed) * float, in: context)
        let flap = calmMotion ? 1 : 0.5 + 0.5 * abs(sin(time * 14 + seed))
        for side in [-1.0, 1] {
            let wing = PreviewBrush.ellipse(point.x + side * 5.5, point.y - 5, 5.5, 3.6 * flap + 0.6)
            context.fill(wing, with: .color(.white.opacity(0.9)))
            context.stroke(wing, with: .color(Palette.ink.opacity(0.3)), lineWidth: 1)
        }
        let body = PreviewBrush.ellipse(point.x, point.y, 5, 6)
        context.fill(body, with: .color(Palette.firefly))
        context.stroke(body, with: .color(Palette.fireflyEdge), lineWidth: 1.8)
        context.fill(PreviewBrush.ellipse(point.x, point.y - 5, 3.4, 3), with: .color(Palette.ink))
    }

    private func drawFlower(at goal: Double, in context: GraphicsContext) {
        let x = goal + 24, y = level.groundY(at: goal + 24) ?? 0
        var stem = Path()
        stem.move(to: CGPoint(x: x, y: y))
        stem.addQuadCurve(to: CGPoint(x: x, y: y - 88), control: CGPoint(x: x + 10, y: y - 50))
        context.stroke(stem, with: .color(Palette.padRim), lineWidth: 9)
        context.fill(PreviewBrush.ellipse(x + 20, y - 26, 18, 7), with: .color(Palette.leaf))
        var flower = context
        flower.translateBy(x: x, y: y - 102)
        if !calmMotion { flower.rotate(by: .radians(sin(time) * 0.05)) }
        for index in 0..<10 {
            flower.rotate(by: .degrees(36))
            flower.fill(PreviewBrush.ellipse(0, -28, 11, 19), with: .color(index.isMultiple(of: 2) ? Palette.ribbon.opacity(0.75) : Palette.petal))
            flower.stroke(PreviewBrush.ellipse(0, -28, 11, 19), with: .color(Palette.petalEdge), lineWidth: 2)
        }
        flower.fill(PreviewBrush.ellipse(0, 0, 17, 17), with: .color(Palette.pollen))
        flower.stroke(PreviewBrush.ellipse(0, 0, 17, 17), with: .color(Palette.leafGoldenRim), lineWidth: 2.5)
    }

    // MARK: Sapo

    private func drawFrog(in context: GraphicsContext) {
        let isAirborne = !run.isGrounded && run.rescue == nil
        let isWalking = run.isGrounded && abs(run.vx) > 20
        let stride = run.x * 0.085
        var layer = context
        layer.translateBy(x: run.x, y: run.y - (isWalking ? abs(sin(stride)) * 4 : 0))
        if run.rescue != nil {
            let bubble = PreviewBrush.ellipse(0, -18, 29, 29)
            layer.fill(bubble, with: .color(.white.opacity(0.35)))
            layer.stroke(bubble, with: .color(.white.opacity(0.9)), lineWidth: 2)
            layer.translateBy(x: 0, y: -2)
        }
        var squash = 0.0
        if !calmMotion {
            if isAirborne { squash = min(0.16, max(-0.14, -run.vy / 2_600)) } else if isWalking { squash = sin(stride * 2) * 0.05 }
        }
        layer.scaleBy(x: run.facing * 0.5 * (1 - squash), y: 0.5 * (1 + squash))
        FrogSideDrawing.draw(
            look: look, pose: isAirborne ? (run.vy < 0 ? .rising : .falling) : .standing(step: isWalking ? sin(stride * 2) : 0),
            isSurprised: run.rescue != nil || (isAirborne && run.vy > 320),
            isBlinking: time.truncatingRemainder(dividingBy: 3.4) > 3.28, in: layer
        )
    }

    // MARK: Contas

    private func glow(at point: CGPoint, radius: CGFloat, color: Color, opacity: Double, in context: GraphicsContext) {
        context.fill(PreviewBrush.circle(point, radius), with: .radialGradient(
            Gradient(colors: [color.opacity(opacity), color.opacity(0)]), center: point, startRadius: 0, endRadius: radius
        ))
    }

    /// "Sorteio" sempre igual para o mesmo número: o cenário não muda de um quadro para o outro.
    private static func hash(_ n: Double) -> Double {
        let v = sin(n * 127.1) * 43_758.5453
        return v - v.rounded(.down)
    }

    private static func wrap(_ x: Double, _ length: Double) -> Double { x - (x / length).rounded(.down) * length }
}

/// O sapo do app, virado de lado e com pernas. Pés em (0, 0), uns 100 de altura por 90.
enum FrogSideDrawing {
    enum Pose: Equatable {
        /// `step` de -1 a 1: a passada.
        case standing(step: Double)
        case rising, falling
    }

    static func draw(look: FrogLook, pose: Pose, isSurprised: Bool, isBlinking: Bool, in context: GraphicsContext) {
        let tint = Color(hex: look.colorHex), outline = Palette.ink.opacity(0.6)
        func paint(_ shape: Path, shaded: Bool = false, line: CGFloat = 4) {
            context.fill(shape, with: .color(tint))
            if shaded { context.fill(shape, with: .color(Palette.ink.opacity(0.22))) }
            context.stroke(shape, with: .color(outline), lineWidth: line)
        }
        switch pose {
        case .standing(let step):
            for (x, side) in [(-20.0, 1.0), (20, -1)] {
                let swing = step * side
                paint(PreviewBrush.ellipse(x + swing * 15, -5 - max(0, swing) * 6, 14, 6), shaded: true, line: 3)
            }
        case .rising, .falling:
            let up = pose == .rising
            for shift in [0.0, 9] {
                var leg = Path()
                leg.addLines([
                    CGPoint(x: -20 + shift, y: -18), CGPoint(x: -44 + shift, y: up ? -8 : -20),
                    CGPoint(x: (up ? -58 : -34) + shift, y: up ? 14 : 2),
                ])
                context.stroke(leg, with: .color(outline), style: StrokeStyle(lineWidth: 14, lineCap: .round, lineJoin: .round))
                context.stroke(leg, with: .color(tint), style: StrokeStyle(lineWidth: 9, lineCap: .round, lineJoin: .round))
                context.stroke(leg, with: .color(Palette.ink.opacity(0.22)), style: StrokeStyle(lineWidth: 9, lineCap: .round, lineJoin: .round))
            }
            paint(PreviewBrush.ellipse(26, up ? -12 : -4, 12, 6), shaded: true, line: 3)
        }
        let body = PreviewBrush.ellipse(0, -32, 41, 27)
        paint(body)
        for x in [-11.0, 25] { paint(PreviewBrush.ellipse(x, -58, 16, 16)) }
        // Cobre a emenda dos olhos com o corpo.
        context.fill(PreviewBrush.ellipse(0, -32, 38.5, 24.5), with: .color(tint))
        context.fill(PreviewBrush.ellipse(9, -23, 25, 14), with: .color(Palette.cream.opacity(0.5)))
        context.fill(PreviewBrush.ellipse(-24, -20, 15, 13), with: .color(tint))
        context.stroke(PreviewBrush.ellipse(-24, -20, 15, 13), with: .color(Palette.ink.opacity(0.3)), lineWidth: 3)
        for x in [-9.0, 27] {
            context.fill(PreviewBrush.ellipse(x, -60, 10, isBlinking ? 1.5 : 10), with: .color(.white))
            guard !isBlinking else { continue }
            context.fill(PreviewBrush.ellipse(x + 3, -59, 5, 5.5), with: .color(Palette.ink))
            context.fill(PreviewBrush.ellipse(x + 4.5, -61.5, 1.8, 1.8), with: .color(.white))
        }
        if isSurprised {
            context.fill(PreviewBrush.ellipse(14, -36, 6, 7), with: .color(Palette.ink))
        } else {
            var mouth = Path()
            mouth.move(to: CGPoint(x: 0, y: -40))
            mouth.addQuadCurve(to: CGPoint(x: 31, y: -41), control: CGPoint(x: 15, y: -27))
            context.stroke(mouth, with: .color(Palette.ink), style: StrokeStyle(lineWidth: 3.5, lineCap: .round))
        }
        context.fill(PreviewBrush.ellipse(-7, -41, 5, 4), with: .color(Palette.cheek.opacity(0.75)))
        context.fill(PreviewBrush.ellipse(33, -41, 4, 4), with: .color(Palette.cheek.opacity(0.75)))
        switch look.accessory {
        case .bow: AccessoryDrawing.draw(.bow, at: CGPoint(x: -25, y: -75), width: 30, in: context)
        case .bowTie: AccessoryDrawing.draw(.bowTie, at: CGPoint(x: 16, y: -19), width: 32, in: context)
        case nil: break
        }
    }
}

/// Bolinhas que saltam de um pouso, de um vaga-lume pego ou da água.
struct TrailPuff: Equatable {
    static let duration = 0.6

    let point: CGPoint
    let start: Double
    let color: Color
    /// Respingo: sobe e cai.
    let isSplash: Bool

    init?(_ event: TrailEvent, run: TrailRun) {
        switch event {
        case .firefly: color = Palette.firefly
        case .land: color = Palette.cream.opacity(0.8)
        case .splash: color = .white.opacity(0.85)
        case .bounce: color = Palette.petal
        case .bump: color = Palette.cream
        case .arrived: color = Palette.pollen
        case .jump, .fall: return nil
        }
        point = CGPoint(x: run.x, y: run.y - (event == .firefly ? 24 : 0))
        start = run.clock
        isSplash = event == .splash || event == .arrived
    }

    func draw(in context: GraphicsContext, at clock: Double) {
        let t = (clock - start) / Self.duration
        guard (0..<1).contains(t) else { return }
        for index in 0..<8 {
            let angle = isSplash ? -Double.pi * (Double(index) + 0.5) / 8 : Double(index) * .pi / 4
            let distance = 8 + 34 * t
            let x = point.x + cos(angle) * distance
            let y = point.y + sin(angle) * distance * (isSplash ? 1.3 : 1) + (isSplash ? 50 * t * t : 0)
            context.fill(PreviewBrush.ellipse(x, y, 4 * (1 - t), 4 * (1 - t)), with: .color(color))
        }
    }
}

/// Setas de madeira e o botão laranja de pular. Afundam ao toque.
enum TrailControlsDrawing {
    static func draw(_ controls: TrailControls, input: TrailInput, in context: GraphicsContext) {
        button(controls.left, isDown: input.direction < 0, color: Palette.wood, side: Palette.inkMid, in: context) { arrow(-1, in: $0) }
        button(controls.right, isDown: input.direction > 0, color: Palette.wood, side: Palette.inkMid, in: context) { arrow(1, in: $0) }
        button(controls.jump, isDown: input.jump, color: Palette.action, side: Palette.actionShadow, in: context) { layer in
            var chevron = Path()
            chevron.addLines([CGPoint(x: -15, y: 0), CGPoint(x: 0, y: -17), CGPoint(x: 15, y: 0)])
            layer.stroke(chevron, with: .color(Palette.cream), style: StrokeStyle(lineWidth: 7, lineCap: .round, lineJoin: .round))
            layer.draw(Text("Pular").font(AppFont.displayFixed(19)).foregroundColor(Palette.cream), at: CGPoint(x: 0, y: 20))
        }
    }

    private static func button(
        _ button: TrailControls.Button, isDown: Bool, color: Color, side: Color, in context: GraphicsContext,
        symbol: (GraphicsContext) -> Void
    ) {
        // Deixa ver o que vem atrás: no iPhone o botão fica em cima da beirada do próximo vale.
        var glass = context
        glass.opacity *= isDown ? 0.85 : 0.65
        glass.drawLayer { layer in
            layer.translateBy(x: button.center.x, y: button.center.y)
            layer.fill(PreviewBrush.circle(CGPoint(x: 0, y: 6), button.radius), with: .color(side))
            layer.translateBy(x: 0, y: isDown ? 5 : 0)
            layer.fill(PreviewBrush.circle(.zero, button.radius), with: .color(color))
            layer.stroke(PreviewBrush.circle(.zero, button.radius - 2), with: .color(Palette.cream), lineWidth: 4)
            symbol(layer)
        }
    }

    private static func arrow(_ side: CGFloat, in context: GraphicsContext) {
        var head = Path()
        head.addLines([CGPoint(x: -9 * side, y: -13), CGPoint(x: 12 * side, y: 0), CGPoint(x: -9 * side, y: 13)])
        head.closeSubpath()
        context.fill(head, with: .color(Palette.cream))
        context.stroke(head, with: .color(Palette.cream), style: StrokeStyle(lineWidth: 6, lineJoin: .round))
    }
}

/// Caracol parado, para as regras em "Como jogar".
struct SnailIcon: View {
    var body: some View {
        Canvas { context, size in
            let scale = min(size.width, size.height) / 58
            context.translateBy(x: size.width / 2 - 2 * scale, y: size.height / 2 + 14 * scale)
            context.scaleBy(x: scale, y: scale)
            TrailScene.drawSnail(in: context)
        }
        .accessibilityHidden(true)
    }
}
