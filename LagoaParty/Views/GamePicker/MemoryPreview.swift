import SwiftUI

/// Jogo da Memória: virar duas folhas, errar um par e depois acertar.
enum MemoryPreview: GamePreviewScene {
    static let steps = [
        GameStep(caption: "Vire duas folhas!", duration: 3.2, still: 2.8),
        GameStep(caption: "Diferentes? Elas se escondem!", duration: 2.4, still: 0.5),
        GameStep(caption: "Iguais? O par é seu!", duration: 5, still: 3.4),
    ]

    /// Tabuleiro de 4 × 2 da simulação.
    static let board: [MemoryFigure] = [
        .flor, .joaninha, .peixinho, .borboleta,
        .peixinho, .borboleta, .flor, .joaninha,
    ]

    /// Folha virada: quando mostra a figura e quando se esconde (`nil` = par achado).
    struct Flip {
        let tile: Int
        let shows: TimeInterval
        let hides: TimeInterval?
    }

    static let hops: [(at: TimeInterval, tile: Int)] = [(0.6, 0), (1.9, 5), (6.0, 0), (7.4, 6)]
    static let flips = [
        Flip(tile: 0, shows: 0.6 + HopTrack.hopDuration, hides: 4.4),
        Flip(tile: 5, shows: 1.9 + HopTrack.hopDuration, hides: 4.4),
        Flip(tile: 0, shows: 6.0 + HopTrack.hopDuration, hides: nil),
        Flip(tile: 6, shows: 7.4 + HopTrack.hopDuration, hides: nil),
    ]
    private static let matchTime = 7.4 + HopTrack.hopDuration + 0.35

    private static let frogHex = FrogColor.neon.hex
    private static let bank = CGPoint(x: 18, y: 66)
    private static let radius: CGFloat = 14

    private static func center(_ tile: Int) -> CGPoint {
        CGPoint(x: 47 + CGFloat(tile % 4) * 30, y: 38 + CGFloat(tile / 4) * 36)
    }

    static func draw(_ brush: PreviewBrush, at time: TimeInterval) {
        for tile in board.indices { drawTile(brush, tile, at: time) }

        // Senta um pouco abaixo do centro, para a figura aparecer.
        let track = HopTrack(start: bank, hops: hops.map { hop in
            let spot = center(hop.tile)
            return HopTrack.Hop(at: hop.at, to: CGPoint(x: spot.x + 9, y: spot.y + 11))
        })
        for hop in hops { brush.tap(at: center(hop.tile), action: hop.at, now: time) }
        let pose = track.pose(at: time)
        brush.frog(at: pose.point, size: 15, hex: frogHex, lift: pose.lift)
        for tile in [0, 6] { brush.sparkles(at: center(tile), start: matchTime, now: time, radius: 21) }

        let pairs = time >= matchTime ? 1 : 0
        brush.pill(pairs == 1 ? "1 par" : "0 pares", at: CGPoint(x: 80, y: 10), size: 8, color: Palette.ink, frogs: [frogHex])
    }

    /// 0 = folha fechada, 1 = figura à mostra.
    static func openness(of tile: Int, at time: TimeInterval) -> Double {
        let half = 0.35
        guard let flip = flips.last(where: { $0.tile == tile && $0.shows <= time }) else { return 0 }
        let opening = PreviewMath.ramp(time, from: flip.shows, duration: half)
        guard let hides = flip.hides, time > hides else { return opening }
        return 1 - PreviewMath.ramp(time, from: hides, duration: half)
    }

    private static func drawTile(_ brush: PreviewBrush, _ tile: Int, at time: TimeInterval) {
        let open = openness(of: tile, at: time)
        let spot = center(tile)
        // Gira de lado: afina até o meio e abre com a outra face.
        let stretch = CGFloat(abs(1 - 2 * open))
        guard open > 0.5 else {
            brush.leaf(at: spot, radius: radius, turn: 0, stretch: stretch)
            return
        }
        let matched = time >= matchTime && board[tile] == .flor
        var layer = brush.context
        layer.translateBy(x: spot.x, y: spot.y)
        layer.scaleBy(x: max(0.02, stretch), y: 1)
        let disc = PreviewBrush.circle(.zero, radius)
        layer.fill(disc, with: .color(Palette.cream))
        layer.stroke(disc, with: .color(matched ? Color(hex: frogHex) : Palette.padRim), lineWidth: matched ? 2.6 : 1.6)
        layer.translateBy(x: -radius * 0.7, y: -radius * 0.7)
        layer.scaleBy(x: radius * 1.4 / 100, y: radius * 1.4 / 100)
        MemoryFigureDrawing.draw(board[tile], in: &layer)
    }
}
