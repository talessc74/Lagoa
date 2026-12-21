import SwiftUI

/// Batalha dos Sapos: esconder os sapinhos, seguir as pistas e achar os do outro.
enum BattlePreview: GamePreviewScene {
    static let steps = [
        GameStep(caption: "Esconda seus sapinhos!", duration: 3.4, still: 2.8),
        GameStep(caption: "Folha balançou? Tem sapinho perto!", duration: 4.2, still: 3.1),
        GameStep(caption: "Ache todos os do outro para ganhar!", duration: 3.6, still: 2.6),
    ]

    /// Lagoa pequena só para a simulação; as regras são as mesmas do jogo.
    static let rules = BattleRules(size: 4, frogCount: 2)
    static let myFrogs = [GridPoint(0, 1), GridPoint(2, 3)]
    static let hiddenFrogs: Set<GridPoint> = [GridPoint(1, 2), GridPoint(3, 0)]
    static let shots: [(at: TimeInterval, point: GridPoint)] = [
        (4.6, GridPoint(0, 0)),
        (6.1, GridPoint(2, 3)),
        (8.2, GridPoint(1, 2)),
        (9.5, GridPoint(3, 0)),
    ]

    private static let mine = FrogColor.esmeralda.hex
    private static let theirs = FrogColor.ciano.hex
    private static let cell: CGFloat = 19.5
    private static let origin = CGPoint(x: 41, y: 20)

    private static func center(_ point: GridPoint) -> CGPoint {
        CGPoint(x: origin.x + (CGFloat(point.col) + 0.5) * cell, y: origin.y + (CGFloat(point.row) + 0.5) * cell)
    }

    static func draw(_ brush: PreviewBrush, at time: TimeInterval) {
        let turnover = start(of: 1)
        if time < turnover {
            drawHiding(brush.faded((turnover - time) / 0.25), at: time)
        } else {
            drawSearch(brush.faded((time - turnover) / 0.25), at: time)
        }
    }

    // MARK: Esconder

    private static func drawHiding(_ brush: PreviewBrush, at time: TimeInterval) {
        brush.pill("Sua lagoa", at: CGPoint(x: 80, y: 10), size: 8, color: Palette.ink, frogs: [mine])
        for point in rules.allPoints { drawPad(brush, point) }
        for (index, point) in myFrogs.enumerated() {
            let action = 0.8 + Double(index) * 1.2
            brush.tap(at: center(point), action: action, now: time)
            guard time >= action else { continue }
            // O sapinho cai na folha e se encolhe embaixo dela.
            let drop = min(1, (time - action) / 0.35)
            let tuck = PreviewMath.ramp(time, from: action + 0.45, duration: 0.3)
            let spot = center(point)
            brush.faded(1 - 0.35 * tuck)
                .frog(at: CGPoint(x: spot.x, y: spot.y + 2), size: 15 - 3 * CGFloat(tuck), hex: mine, lift: 1 - drop)
            brush.rings(at: spot, start: action + 0.35, now: time, radius: 11)
        }
    }

    // MARK: Procurar

    private static func drawSearch(_ brush: PreviewBrush, at time: TimeInterval) {
        brush.pill("Lagoa do outro", at: CGPoint(x: 80, y: 10), size: 8, color: Palette.ink, frogs: [theirs])
        for point in rules.allPoints {
            guard let shot = shots.first(where: { $0.point == point }), time >= shot.at else {
                drawPad(brush, point)
                continue
            }
            drawResult(brush, point, age: time - shot.at)
        }
        for shot in shots {
            brush.tap(at: center(shot.point), action: shot.at, now: time)
            if rules.result(of: shot.point, frogs: hiddenFrogs) == .frog {
                brush.sparkles(at: center(shot.point), start: shot.at + 0.1, now: time)
            }
        }
        drawFoundCounter(brush, at: time)
    }

    private static func drawPad(_ brush: PreviewBrush, _ point: GridPoint) {
        brush.leaf(at: center(point), radius: cell * 0.43, turn: Double((point.row * 4 + point.col) * 47 % 360))
    }

    private static func drawResult(_ brush: PreviewBrush, _ point: GridPoint, age: TimeInterval) {
        let spot = center(point)
        let grow = CGFloat(PreviewMath.pop(age, from: 0))
        switch rules.result(of: point, frogs: hiddenFrogs) {
        case .splash:
            for (scale, alpha) in [(0.95, 0.4), (0.6, 0.65), (0.28, 0.9)] {
                let r = cell * 0.42 * scale * grow
                brush.context.stroke(PreviewBrush.ellipse(spot.x, spot.y, r, r * 0.6), with: .color(.white.opacity(alpha)), lineWidth: 1)
            }
        case .ripple:
            // Balança forte e vai parando.
            let wobble = sin(age * 16) * 16 * max(0.15, 1 - age / 1.4)
            brush.leaf(at: spot, radius: cell * 0.43, type: .unstable, turn: wobble)
            for side in [-1.0, 1.0] {
                for k in 0..<2 {
                    let x = spot.x + CGFloat(side) * cell * (0.46 + CGFloat(k) * 0.09)
                    var arc = Path()
                    arc.move(to: CGPoint(x: x, y: spot.y - 4))
                    arc.addQuadCurve(to: CGPoint(x: x, y: spot.y + 4), control: CGPoint(x: x + CGFloat(side) * 2, y: spot.y))
                    brush.context.stroke(arc, with: .color(.white.opacity(0.9 - Double(k) * 0.35)), style: StrokeStyle(lineWidth: 1, lineCap: .round))
                }
            }
        case .frog:
            brush.leaf(at: spot, radius: cell * 0.45, type: .golden)
            brush.frog(at: CGPoint(x: spot.x, y: spot.y + 2), size: 16 * max(0.1, grow), hex: theirs, lift: max(0, 1 - age / 0.4) * 0.5, surprised: true)
        }
    }

    /// Ao lado da lagoa: quantos sapinhos do outro já apareceram.
    private static func drawFoundCounter(_ brush: PreviewBrush, at time: TimeInterval) {
        let found = shots.filter { $0.at <= time && hiddenFrogs.contains($0.point) }.count
        for index in 0..<hiddenFrogs.count {
            let spot = CGPoint(x: 140, y: 48 + CGFloat(index) * 24)
            brush.context.fill(PreviewBrush.circle(spot, 10), with: .color(Palette.cream.opacity(index < found ? 1 : 0.35)))
            if index < found {
                brush.frog(at: CGPoint(x: spot.x, y: spot.y + 2), size: 14, hex: theirs)
            } else {
                brush.context.draw(
                    Text("?").font(AppFont.displayFixed(12)).foregroundColor(Palette.waterDeep),
                    at: spot
                )
            }
        }
    }
}
