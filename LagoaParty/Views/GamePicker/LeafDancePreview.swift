import SwiftUI

/// Dança das Folhas: todos pulam com a música, ela para, e um sapo fica sem folha.
enum LeafDancePreview: GamePreviewScene {
    static let steps = [
        GameStep(caption: "Com música, pule à vontade!", duration: 4, still: 1.7),
        GameStep(caption: "Parou? Corra para uma folha!", duration: 3.6, still: 1.2),
        GameStep(caption: "Ficou sem folha? Sai da dança!", duration: 3.4, still: 1.4),
    ]

    static let leaves = [
        CGPoint(x: 28, y: 36), CGPoint(x: 80, y: 32), CGPoint(x: 132, y: 36),
        CGPoint(x: 28, y: 78), CGPoint(x: 80, y: 80), CGPoint(x: 132, y: 78),
    ]
    /// As que sobram: uma a menos do que os três sapos.
    static let kept = [1, 5]
    static let musicStops: TimeInterval = 4

    struct Dancer {
        let hex: String
        let track: HopTrack
        /// Folha que ele pega (`nil`: fica sem).
        let leaf: Int?
    }

    static let dancers = [
        Dancer(hex: FrogColor.esmeralda.hex, track: track(from: leaves[3], [(0.5, 54, 58), (1.9, 28, 38), (3.1, 52, 56), (4.8, 80, 32)]), leaf: 1),
        Dancer(hex: FrogColor.solar.hex, track: track(from: leaves[2], [(0.9, 106, 56), (2.3, 80, 80), (3.3, 106, 60), (4.9, 132, 78)]), leaf: 5),
        Dancer(hex: FrogColor.neon.hex, track: track(from: leaves[0], [(0.7, 54, 36), (2.0, 30, 76), (5.5, 66, 54)]), leaf: nil),
    ]

    private static func track(from start: CGPoint, _ hops: [(TimeInterval, CGFloat, CGFloat)]) -> HopTrack {
        HopTrack(start: start, hops: hops.map { HopTrack.Hop(at: $0.0, to: CGPoint(x: $0.1, y: $0.2)) })
    }

    static func draw(_ brush: PreviewBrush, at time: TimeInterval) {
        for index in leaves.indices { drawLeaf(brush, index, at: time) }
        brush.tap(at: leaves[1], action: 4.8, now: time)

        let outStart = start(of: 2)
        for dancer in dancers.sorted(by: { $0.track.pose(at: time).point.y < $1.track.pose(at: time).point.y }) {
            let pose = dancer.track.pose(at: time)
            let isLoser = dancer.leaf == nil && time >= outStart
            // Quem ficou sem folha se despede, some, e os outros continuam.
            let painter = isLoser ? brush.faded(1 - PreviewMath.ramp(time, from: outStart + 1.8, duration: 0.8)) : brush
            painter.frog(at: pose.point, size: 20, hex: dancer.hex, lift: pose.lift, surprised: isLoser)
        }
        for index in kept { brush.sparkles(at: leaves[index], start: outStart, now: time, radius: 24) }

        if time < musicStops {
            drawNotes(brush, at: time)
        } else if time < outStart {
            brush.pill("Parou!", at: CGPoint(x: 80, y: 10), size: 9)
        }
    }

    private static func drawLeaf(_ brush: PreviewBrush, _ index: Int, at time: TimeInterval) {
        guard !kept.contains(index) else {
            if time >= musicStops {
                brush.context.fill(PreviewBrush.circle(leaves[index], 18), with: .color(Palette.glow.opacity(0.5)))
            }
            brush.leaf(at: leaves[index], radius: 15, turn: Double(index * 47))
            return
        }
        let sunk = PreviewMath.ramp(time, from: musicStops, duration: 0.8)
        guard sunk < 1 else { return }
        brush.faded(1 - sunk).leaf(at: leaves[index], radius: 15 * CGFloat(1 - 0.45 * sunk), turn: Double(index * 47))
    }

    private static func drawNotes(_ brush: PreviewBrush, at time: TimeInterval) {
        for index in 0..<5 {
            let cycle = (time * 0.35 + Double(index) * 0.23).truncatingRemainder(dividingBy: 1)
            let point = CGPoint(x: 18 + Double(index) * 31 + sin(time * 3 + Double(index)) * 2, y: 70 - cycle * 62)
            var layer = brush.context
            layer.opacity = min(1, (1 - cycle) * 2.5)
            layer.draw(
                Text(index.isMultiple(of: 2) ? "♪" : "♫").font(.system(size: 13, weight: .heavy)).foregroundColor(Palette.gold),
                at: point
            )
        }
    }
}

/// Emblema na lista de jogos: uma folha com uma nota de música.
struct LeafDanceEmblem: View {
    var body: some View {
        GeometryReader { geo in
            ZStack {
                PadSwatch(type: .normal)
                Image(systemName: "music.note")
                    .font(.system(size: min(geo.size.width, geo.size.height) * 0.5, weight: .heavy))
                    .foregroundStyle(Palette.ink)
            }
        }
        .accessibilityHidden(true)
    }
}
