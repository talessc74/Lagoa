import SwiftUI

/// Converte a raia (colunas e fileiras) em pontos da tela, com a câmera na
/// coluna do sapo.
struct RaceLayout {
    let size: CGSize
    /// Coluna que a câmera segue.
    let camera: Double

    /// Distância entre duas colunas, em pontos.
    var cell: CGFloat { max(1, min(size.width / 4.6, size.height / 2.1)) }
    var leafRadius: CGFloat { cell * 0.32 }

    func point(x: Double, y: Double) -> CGPoint {
        CGPoint(
            x: cell * 0.95 + CGFloat(x - camera) * cell,
            y: size.height / 2 + CGFloat(y - 0.5) * cell
        )
    }

    /// Colunas que aparecem na tela.
    func visibleColumns(in course: RaceCourse) -> ClosedRange<Int> {
        let first = max(0, Int(camera) - 2)
        let last = Int(camera + Double(size.width / cell)) + 1
        return first...max(first, min(course.finish.col, last))
    }

    /// Folha mais perto do dedo, entre as que estão à frente de `base`.
    func target(at location: CGPoint, from base: RaceSpot, on course: RaceCourse, clock: TimeInterval) -> RaceSpot? {
        let options = course.ahead(of: base).map { spot -> (spot: RaceSpot, distance: CGFloat) in
            let center = point(x: course.x(of: spot, at: clock), y: course.y(of: spot))
            let isFinish = spot == course.finish
            let distance = hypot(center.x - location.x, center.y - location.y)
            // A flor é bem maior que as folhas.
            return (spot, isFinish ? distance * 0.6 : distance)
        }
        guard let nearest = options.min(by: { $0.distance < $1.distance }), nearest.distance < cell * 0.6 else { return nil }
        return nearest.spot
    }
}

/// Desenho da raia num quadro. Só guarda valores: o Canvas desenha fora do MainActor.
struct RaceTrackRenderer {
    let game: RaceGame
    let racer: Racer
    let look: FrogLook
    let clock: TimeInterval
    /// Folhas onde dá para pular agora.
    let targets: Set<RaceSpot>
    let calmMotion: Bool

    private var course: RaceCourse { game.course }

    func draw(in context: inout GraphicsContext, size: CGSize) {
        let pose = game.pose(of: racer, at: clock)
        let layout = RaceLayout(size: size, camera: pose.progress)
        PreviewBrush.water(in: context, size: size)
        let columns = layout.visibleColumns(in: course)
        for col in columns { drawCurrent(col, layout: layout, in: &context) }
        if columns.contains(0) { drawBank(layout: layout, in: &context) }
        for col in columns {
            if col == course.finish.col {
                drawFinish(layout: layout, in: &context)
            } else if col > 0 {
                for row in 0..<RaceCourse.rows { drawLeaf(RaceSpot(col, row), layout: layout, in: &context) }
            }
        }
        drawFrog(pose, layout: layout, in: &context)
    }

    // MARK: Água

    /// Faixa clara com ondinhas que balançam junto com as folhas.
    private func drawCurrent(_ col: Int, layout: RaceLayout, in context: inout GraphicsContext) {
        guard course.leaf(at: RaceSpot(col, 0)) == .drifting else { return }
        let left = layout.point(x: Double(col) - 0.5, y: 0).x
        let rect = CGRect(x: left, y: 0, width: layout.cell, height: layout.size.height)
        context.fill(Path(rect), with: .color(.white.opacity(0.16)))
        for index in 0..<5 {
            let y = layout.size.height * (CGFloat(index) + 0.5) / 5
            let sway = calmMotion ? 0 : sin(clock / course.rules.driftPeriod * 2 * .pi + Double(col) * 0.9 + Double(index) * 0.8)
            let x = rect.midX + CGFloat(sway) * layout.cell * 0.15
            var wave = Path()
            wave.move(to: CGPoint(x: x - layout.cell * 0.22, y: y))
            wave.addQuadCurve(to: CGPoint(x: x, y: y), control: CGPoint(x: x - layout.cell * 0.11, y: y - layout.cell * 0.07))
            wave.addQuadCurve(to: CGPoint(x: x + layout.cell * 0.22, y: y), control: CGPoint(x: x + layout.cell * 0.11, y: y + layout.cell * 0.07))
            context.stroke(wave, with: .color(.white.opacity(0.45)), style: StrokeStyle(lineWidth: 3, lineCap: .round))
        }
    }

    private func drawBank(layout: RaceLayout, in context: inout GraphicsContext) {
        let edge = layout.point(x: 0.4, y: 0).x
        guard edge > 0 else { return }
        var bank = Path()
        bank.move(to: CGPoint(x: -20, y: -20))
        bank.addLine(to: CGPoint(x: edge - layout.cell * 0.1, y: -20))
        bank.addQuadCurve(
            to: CGPoint(x: edge - layout.cell * 0.1, y: layout.size.height + 20),
            control: CGPoint(x: edge + layout.cell * 0.1, y: layout.size.height / 2)
        )
        bank.addLine(to: CGPoint(x: -20, y: layout.size.height + 20))
        bank.closeSubpath()
        context.fill(bank, with: .color(Palette.creamDeep))
        context.stroke(bank, with: .color(Palette.woodLight), lineWidth: 6)
    }

    // MARK: Folhas

    private func drawLeaf(_ spot: RaceSpot, layout: RaceLayout, in context: inout GraphicsContext) {
        guard let leaf = course.leaf(at: spot) else { return }
        let center = layout.point(x: course.x(of: spot, at: clock), y: course.y(of: spot))
        var radius = layout.leafRadius
        var opacity = 1.0
        if racer.spot == spot, racer.jump == nil {
            if let sinksAt = racer.sinksAt {
                // Vai encolhendo, para dar para ver que está afundando.
                let left = min(1, max(0, (sinksAt - clock) / course.rules.sinkDelay))
                radius *= CGFloat(0.7 + 0.3 * left)
            } else if racer.swimsUntil != nil {
                opacity = 0.25
                radius *= 0.7
            }
        }
        if targets.contains(spot) { drawGlow(center: center, radius: radius, in: &context) }
        var layer = context
        layer.opacity *= opacity
        layer.fill(PreviewBrush.circle(CGPoint(x: center.x, y: center.y + radius * 0.14), radius), with: .color(.black.opacity(0.12)))
        layer.translateBy(x: center.x, y: center.y)
        layer.rotate(by: .degrees(Double((spot.col * 67 + spot.row * 131) % 360)))
        PadDrawing.draw(leaf.padType, radius: radius, in: &layer)
    }

    private func drawFinish(layout: RaceLayout, in context: inout GraphicsContext) {
        let center = layout.point(x: Double(course.finish.col), y: 0.5)
        let radius = layout.cell * 0.62
        if targets.contains(course.finish) { drawGlow(center: center, radius: radius, in: &context) }
        var layer = context
        layer.fill(PreviewBrush.circle(CGPoint(x: center.x, y: center.y + radius * 0.1), radius), with: .color(.black.opacity(0.12)))
        layer.translateBy(x: center.x, y: center.y)
        layer.rotate(by: .degrees(180))
        PadDrawing.draw(.giant, radius: radius, in: &layer)
    }

    private func drawGlow(center: CGPoint, radius: CGFloat, in context: inout GraphicsContext) {
        let pulse = calmMotion ? 0.5 : 0.5 + 0.5 * sin(clock * 6)
        let ring = PreviewBrush.circle(center, radius + 7 + 3 * CGFloat(pulse))
        context.fill(ring, with: .color(Palette.cream.opacity(0.35)))
        context.stroke(ring, with: .color(Palette.cream), lineWidth: 4)
    }

    // MARK: Sapo

    func frogAnchor(layout: RaceLayout) -> FrogAnchor {
        let pose = game.pose(of: racer, at: clock)
        let ground = layout.point(x: pose.x, y: pose.y)
        let size = layout.cell * 0.5
        return FrogAnchor(
            head: CGPoint(x: ground.x, y: ground.y - size * 0.5 - CGFloat(pose.lift) * layout.cell * 0.3), height: size * 0.85
        )
    }

    private func drawFrog(_ pose: RacePose, layout: RaceLayout, in context: inout GraphicsContext) {
        let ground = layout.point(x: pose.x, y: pose.y)
        let size = layout.cell * 0.5 * CGFloat(1 + 0.15 * pose.lift)
        if pose.inWater {
            for scale in [0.45, 0.7] {
                context.stroke(
                    PreviewBrush.ellipse(ground.x, ground.y + size * 0.2, size * scale, size * scale * 0.45),
                    with: .color(.white.opacity(0.8 - scale * 0.6)), lineWidth: 4
                )
            }
        } else {
            let shadow = size * CGFloat(0.42 - 0.12 * pose.lift)
            context.fill(PreviewBrush.ellipse(ground.x, ground.y + size * 0.22, shadow, shadow * 0.3), with: .color(.black.opacity(0.22)))
        }
        var layer = context
        layer.translateBy(x: ground.x - size / 2, y: ground.y - size * 0.6 - CGFloat(pose.lift) * layout.cell * 0.3)
        layer.scaleBy(x: size / 100, y: size / 100)
        // Na água, só os olhos e a cabeça aparecem.
        if pose.inWater { layer.clip(to: Path(CGRect(x: 0, y: 0, width: 100, height: 62))) }
        FrogDrawing.draw(in: &layer, look: look, showsBelly: !pose.inWater)
    }
}

extension RaceLeaf {
    var padType: PadType {
        switch self {
        case .firm, .drifting: return .normal
        case .cracked: return .unstable
        case .lotus: return .elastic
        }
    }

    var spokenName: String {
        switch self {
        case .firm: return "Folha firme"
        case .cracked: return "Folha rachada"
        case .lotus: return "Flor-de-lótus"
        case .drifting: return "Folha na correnteza"
        }
    }
}

/// Mapa da corrida: uma raia fininha por sapo, da margem até a flor.
struct RaceLanesView: View {
    let game: RaceGame
    let players: [PlayerState]
    let localPlayerId: String
    let clock: TimeInterval
    let compact: Bool

    /// Com cinco raias no iPhone elas afinam, para o mapa não roubar altura da pista.
    private var laneHeight: CGFloat {
        guard compact else { return 32 }
        return game.racers.count > 4 ? 17 : 20
    }

    var body: some View {
        VStack(spacing: compact ? 2 : 5) {
            ForEach(game.racers) { racer in
                let player = players.first { $0.id == racer.id }
                let isLocal = racer.id == localPlayerId
                HStack(spacing: 8) {
                    Text(isLocal ? "Você" : player?.name ?? "Sapo")
                        .font(AppFont.bodyFixed(compact ? min(14, laneHeight * 0.72) : 18, weight: 800))
                        .lineLimit(1)
                        .minimumScaleFactor(0.7)
                        .frame(width: compact ? 72 : 110, alignment: .leading)
                    lane(racer, look: player?.look ?? .standard, isLocal: isLocal)
                }
                .frame(height: laneHeight)
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(isLocal ? "Você" : player?.name ?? "Sapo")
                .accessibilityValue(value(for: racer))
            }
        }
        .foregroundStyle(Palette.ink)
    }

    private func value(for racer: Racer) -> String {
        racer.finishedAt != nil ? "chegou na flor" : "folha \(racer.spot.col) de \(game.course.finish.col - 1)"
    }

    private func lane(_ racer: Racer, look: FrogLook, isLocal: Bool) -> some View {
        let course = game.course
        let progress = game.pose(of: racer, at: clock).progress / Double(max(1, course.finish.col))
        return Canvas { context, size in
            let h = size.height
            let bar = CGRect(x: 0, y: h * 0.18, width: size.width, height: h * 0.64)
            let shape = Path(roundedRect: bar, cornerRadius: bar.height / 2)
            context.fill(shape, with: .color(Palette.water))
            if isLocal { context.stroke(shape, with: .color(Palette.gold), lineWidth: 3) }
            let start = h * 0.6
            let end = size.width - h * 0.6
            var flower = context
            flower.translateBy(x: end, y: h / 2)
            PadDrawing.draw(.giant, radius: h * 0.48, in: &flower)
            let frog = h * 1.05
            var layer = context
            layer.translateBy(x: start + (end - start) * CGFloat(progress) - frog / 2, y: h / 2 - frog * 0.5)
            layer.scaleBy(x: frog / 100, y: frog / 100)
            FrogDrawing.draw(in: &layer, look: look, showsBelly: false)
        }
    }
}
