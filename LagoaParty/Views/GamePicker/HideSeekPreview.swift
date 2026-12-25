import SwiftUI

/// Esconde-esconde: o vaga-lume some numa folha e o sapo segue o brilho até ele.
enum HideSeekPreview: GamePreviewScene {
    static let steps = [
        GameStep(caption: "O vaga-lume se esconde!", duration: 2.6, still: 1.0),
        GameStep(caption: "Pule e siga o brilho!", duration: 4.6, still: 3.9),
        GameStep(caption: "Menos saltos, mais pontos!", duration: 3.4, still: 1.4),
    ]

    /// Lagoa de 4 × 3 da simulação, a mesma da Calmaria.
    static let board = HideSeekBoard(difficulty: .calm)
    static let hiddenLeaf = 7
    static let hidesAt: TimeInterval = 1.9
    static let hops: [(at: TimeInterval, leaf: Int)] = [(2.9, 8), (4.3, 9), (5.7, 6), (7.5, 7)]
    static let foundAt = 7.5 + HopTrack.hopDuration
    static let points = HideSeekScoring.find(hops: hops.count)

    private static let frogHex = FrogColor.ciano.hex
    private static let bank = CGPoint(x: 14, y: 62)
    private static let radius: CGFloat = 12.5

    private static func center(_ leaf: Int) -> CGPoint {
        CGPoint(x: 46 + CGFloat(board.column(of: leaf)) * 31, y: 29 + CGFloat(board.row(of: leaf)) * 28)
    }

    /// O brilho na folha onde o sapo está neste instante (`nil` na margem ou no ar).
    static func glow(at time: TimeInterval) -> HideSeekGlow? {
        guard let hop = hops.last(where: { $0.at <= time }), time >= hop.at + HopTrack.hopDuration else { return nil }
        return HideSeekGlow(distance: board.distance(from: hop.leaf, to: hiddenLeaf))
    }

    static func draw(_ brush: PreviewBrush, at time: TimeInterval) {
        // Noite por cima da água clara do palco.
        brush.context.fill(Path(CGRect(x: -400, y: -400, width: 960, height: 900)), with: .color(NightPalette.deep.opacity(0.78)))

        let visible = time < hidesAt || time >= foundAt
        for leaf in 0..<board.leafCount {
            brush.leaf(at: center(leaf), radius: radius, turn: Double((leaf * 47) % 360))
        }

        let track = HopTrack(start: bank, hops: hops.map { HopTrack.Hop(at: $0.at, to: center($0.leaf)) })
        for hop in hops { brush.tap(at: center(hop.leaf), action: hop.at, now: time) }
        let pose = track.pose(at: time)
        if let glow = glow(at: time) {
            let pulse = 0.5 + 0.5 * cos(brush.time / glow.blinkPeriod * 2 * .pi)
            let reach = 14 + 16 * CGFloat(glow.strength)
            brush.context.fill(
                PreviewBrush.circle(pose.point, reach),
                with: .radialGradient(
                    Gradient(colors: [Palette.glow.opacity(glow.strength * (0.35 + 0.65 * pulse)), Palette.glow.opacity(0)]),
                    center: pose.point, startRadius: 0, endRadius: reach
                )
            )
            brush.pill(glow.title, at: CGPoint(x: 80, y: 8), size: 8, color: Palette.ink)
        }
        let found = time >= foundAt
        let seat = found ? CGPoint(x: pose.point.x - 6, y: pose.point.y + 3) : pose.point
        brush.frog(at: seat, size: 16, hex: frogHex, lift: pose.lift)

        if visible {
            brush.firefly(at: fireflyPoint(at: time))
        }
        brush.sparkles(at: center(hiddenLeaf), start: foundAt, now: time, radius: 22)
        brush.points("+\(points)", above: center(hiddenLeaf), start: foundAt + 0.2, now: time)
    }

    /// Voa até a folha, some e só reaparece quando o sapo acha.
    private static func fireflyPoint(at time: TimeInterval) -> CGPoint {
        let target = center(hiddenLeaf)
        guard time < foundAt else { return CGPoint(x: target.x + 6, y: target.y - 5) }
        let t = CGFloat(PreviewMath.ramp(time, from: 0.2, duration: 1.3))
        let start = CGPoint(x: 70, y: 8)
        return CGPoint(x: start.x + (target.x - start.x) * t, y: start.y + (target.y - start.y) * t - 8 * sin(t * .pi))
    }
}
