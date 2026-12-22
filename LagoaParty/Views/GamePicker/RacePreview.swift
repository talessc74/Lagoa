import SwiftUI

/// Corrida da Lagoa: dois sapos, cada um na sua raia. O verde espera a folha da
/// correnteza e usa a flor-de-lótus; o azul demora na folha rachada e cai.
enum RacePreview: GamePreviewScene {
    static let steps = [
        GameStep(caption: "Pule de folha em folha!", duration: 2.4, still: 1.1),
        GameStep(caption: "Espere a folha chegar perto!", duration: 3.2, still: 1.7),
        GameStep(caption: "A flor-de-lótus dá um pulão!", duration: 3, still: 1.5),
        GameStep(caption: "Chegou primeiro? Ganhou!", duration: 2.6, still: 1.8),
    ]

    /// Raia da simulação, com uma fileira só: margem, cinco folhas e a flor.
    static let greenLeaves: [RaceLeaf] = [.firm, .drifting, .lotus, .cracked, .firm]
    static let blueLeaves: [RaceLeaf] = [.firm, .firm, .cracked, .firm, .firm]

    struct LaneHop {
        let at: TimeInterval
        let col: Int
    }

    static let greenHops = [
        LaneHop(at: 0.9, col: 1), LaneHop(at: 4.1, col: 2), LaneHop(at: 5.1, col: 3),
        LaneHop(at: 6.6, col: 5), LaneHop(at: 8.9, col: 6),
    ]
    static let blueHops = [LaneHop(at: 1.4, col: 1), LaneHop(at: 3.0, col: 2), LaneHop(at: 5.0, col: 3)]
    /// O azul ficou parado na folha rachada: ela afunda e ele volta uma folha.
    static let blueSinks: TimeInterval = 7.4
    private static let blueBack: TimeInterval = 8.5

    private static let green = FrogColor.esmeralda.hex
    private static let blue = FrogColor.ciano.hex
    private static let greenY: CGFloat = 72
    private static let blueY: CGFloat = 32
    private static let finish = CGPoint(x: 142, y: 53)

    /// Balanço da folha da correnteza, em colunas: longe no começo do passo 2, perto na hora do pulo.
    static func drift(at time: TimeInterval) -> Double {
        0.28 * cos((time - start(of: 1)) / 3.4 * 2 * .pi)
    }

    /// Posição de uma coluna do verde, com o balanço, em colunas.
    static func greenX(_ col: Int, at time: TimeInterval) -> Double {
        let drifts = greenLeaves.indices.contains(col - 1) && greenLeaves[col - 1] == .drifting
        return Double(col) + (drifts ? drift(at: time) : 0)
    }

    private static func point(_ x: Double, lane: CGFloat) -> CGPoint {
        x >= 6 ? CGPoint(x: finish.x, y: finish.y) : CGPoint(x: 11 + CGFloat(x) * 21, y: lane)
    }

    static func draw(_ brush: PreviewBrush, at time: TimeInterval) {
        // Correnteza: ondinhas em volta da folha que vai e vem.
        let current = point(2, lane: greenY)
        for index in 0..<3 {
            let y = current.y - 15 + CGFloat(index) * 15
            let x = current.x + CGFloat(drift(at: time)) * 21
            var wave = Path()
            wave.move(to: CGPoint(x: x - 8, y: y))
            wave.addQuadCurve(to: CGPoint(x: x, y: y), control: CGPoint(x: x - 4, y: y - 3))
            wave.addQuadCurve(to: CGPoint(x: x + 8, y: y), control: CGPoint(x: x + 4, y: y + 3))
            brush.context.stroke(wave, with: .color(.white.opacity(0.55)), style: StrokeStyle(lineWidth: 1.2, lineCap: .round))
        }
        brush.leaf(at: finish, radius: 17, type: .giant, turn: 180)
        for (index, leaf) in greenLeaves.enumerated() {
            brush.leaf(at: point(greenX(index + 1, at: time), lane: greenY), radius: 8, type: leaf.padType, turn: Double(index * 67 % 360))
        }
        for (index, leaf) in blueLeaves.enumerated() {
            let sunk = index == 2 ? PreviewMath.ramp(time, from: blueSinks - 0.9, duration: 0.9) : 0
            brush.faded(1 - 0.8 * sunk)
                .leaf(at: point(Double(index + 1), lane: blueY), radius: 8 * CGFloat(1 - 0.3 * sunk), type: leaf.padType, turn: Double(index * 97 % 360))
        }

        drawBlue(brush, at: time)
        drawGreen(brush, at: time)
    }

    private static func drawGreen(_ brush: PreviewBrush, at time: TimeInterval) {
        for hop in greenHops {
            brush.tap(at: point(greenX(hop.col, at: hop.at), lane: greenY), action: hop.at, now: time)
        }
        // Pousado na correnteza, o sapo balança junto com a folha.
        let track = HopTrack(start: point(0, lane: greenY), hops: greenHops.map {
            HopTrack.Hop(at: $0.at, to: point(greenX($0.col, at: time), lane: greenY))
        })
        let pose = track.pose(at: time)
        brush.frog(at: pose.point, size: 15, hex: green, lift: pose.lift)
        let arrival = HopTrack.landing(HopTrack.Hop(at: greenHops[4].at, to: finish))
        brush.sparkles(at: finish, start: arrival, now: time, radius: 26)
        if time > arrival {
            let drop = PreviewMath.pop(time, from: arrival)
            brush.faded(drop).crown(above: CGPoint(x: finish.x, y: finish.y - 19 * CGFloat(drop)), width: 13)
        }
    }

    private static func drawBlue(_ brush: PreviewBrush, at time: TimeInterval) {
        let track = HopTrack(start: point(0, lane: blueY), hops: blueHops.map {
            HopTrack.Hop(at: $0.at, to: point(Double($0.col), lane: blueY))
        })
        var pose = track.pose(at: time)
        brush.rings(at: point(3, lane: blueY), start: blueSinks, now: time)
        if time > blueSinks {
            // Nada de volta para a folha anterior.
            let back = CGFloat(PreviewMath.ramp(time, from: blueSinks + 0.4, duration: blueBack - blueSinks - 0.4))
            let from = point(3, lane: blueY)
            let to = point(2, lane: blueY)
            pose.point = CGPoint(x: from.x + (to.x - from.x) * back, y: from.y)
            brush.faded(time < blueBack ? 0.75 : 1)
                .frog(at: pose.point, size: 15, hex: blue, surprised: time < blueBack)
            return
        }
        brush.frog(at: pose.point, size: 15, hex: blue, lift: pose.lift)
    }
}
