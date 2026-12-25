import SwiftUI

/// Disputa: dois sapinhos pulando, um vaga-lume e quem fez mais pontos.
enum VersusPreview: GamePreviewScene {
    static let steps = [
        GameStep(caption: "Toque numa folha e pule!", duration: 3.2, still: 1.5),
        GameStep(caption: "Pegue o vaga-lume!", duration: 3, still: 2.3),
        GameStep(caption: "Quem faz mais pontos ganha!", duration: 2.8, still: 1.2),
    ]

    private static let green = FrogColor.esmeralda.hex
    private static let blue = FrogColor.ciano.hex
    private static let pads = [
        CGPoint(x: 24, y: 78), CGPoint(x: 54, y: 58), CGPoint(x: 88, y: 78), CGPoint(x: 118, y: 52),
        CGPoint(x: 142, y: 82), CGPoint(x: 86, y: 46), CGPoint(x: 26, y: 40),
    ]
    private static let fireflyPad = 3
    private static let fireflyArrives = 4.2

    struct ScoredHop {
        let hop: HopTrack.Hop
        let points: Int

        init(at time: TimeInterval, pad: Int, points: Int) {
            hop = HopTrack.Hop(at: time, to: VersusPreview.pads[pad])
            self.points = points
        }
    }

    static let greenHops = [
        ScoredHop(at: 0.7, pad: 1, points: Scoring.landing),
        ScoredHop(at: 2.1, pad: 2, points: Scoring.landing),
        ScoredHop(at: 4.7, pad: fireflyPad, points: Scoring.landing + Scoring.firefly),
    ]
    static let blueHops = [
        ScoredHop(at: 1.4, pad: 5, points: Scoring.landing),
        ScoredHop(at: 5.3, pad: 1, points: Scoring.landing),
    ]

    static func score(_ hops: [ScoredHop], at time: TimeInterval) -> Int {
        hops.filter { HopTrack.landing($0.hop) <= time }.reduce(0) { $0 + $1.points }
    }

    static func draw(_ brush: PreviewBrush, at time: TimeInterval) {
        for (index, pad) in pads.enumerated() {
            brush.leaf(at: pad, radius: 13, turn: Double(index * 47 % 360))
        }
        let caught = HopTrack.landing(greenHops[2].hop)
        for scored in greenHops {
            brush.tap(at: scored.hop.to, action: scored.hop.at, now: time)
        }
        if time < caught { drawFirefly(brush, at: time) }

        drawFrog(brush, hex: blue, start: pads[6], hops: blueHops, at: time)
        let winner = drawFrog(brush, hex: green, start: pads[0], hops: greenHops, at: time)
        brush.sparkles(at: pads[fireflyPad], start: caught, now: time)

        let finale = start(of: 2)
        if time >= finale {
            let drop = PreviewMath.pop(time, from: finale + 0.1)
            brush.faded(drop).crown(above: CGPoint(x: winner.x, y: winner.y - 22 * CGFloat(drop)), width: 15)
        }
        brush.pill("\(score(greenHops, at: time))", at: CGPoint(x: 52, y: 11), size: 9, color: Palette.ink, frogs: [green])
        brush.pill("\(score(blueHops, at: time))", at: CGPoint(x: 108, y: 11), size: 9, color: Palette.ink, frogs: [blue])
    }

    /// Entra voando pela direita e pousa na folha.
    private static func drawFirefly(_ brush: PreviewBrush, at time: TimeInterval) {
        let begin = start(of: 1)
        guard time > begin else { return }
        let t = CGFloat(PreviewMath.ramp(time, from: begin, duration: fireflyArrives - begin))
        let from = CGPoint(x: 170, y: 20)
        let pad = pads[fireflyPad]
        let to = CGPoint(x: pad.x, y: pad.y - 5)
        let wave = CGFloat(sin(Double(t) * .pi * 2)) * 7
        brush.firefly(at: CGPoint(x: from.x + (to.x - from.x) * t, y: from.y + (to.y - from.y) * t + wave))
    }

    @discardableResult
    private static func drawFrog(_ brush: PreviewBrush, hex: String, start: CGPoint, hops: [ScoredHop], at time: TimeInterval) -> CGPoint {
        for scored in hops {
            brush.rings(at: scored.hop.to, start: HopTrack.landing(scored.hop), now: time)
        }
        let pose = HopTrack(start: start, hops: hops.map(\.hop)).pose(at: time)
        brush.frog(at: pose.point, size: 19, hex: hex, lift: pose.lift)
        for scored in hops {
            brush.points("+\(scored.points)", above: scored.hop.to, start: HopTrack.landing(scored.hop), now: time)
        }
        return pose.point
    }
}

/// Equipe: os pontos dos dois caem no mesmo placar e a flor gigante pede dupla.
enum TeamPreview: GamePreviewScene {
    static let steps = [
        GameStep(caption: "Um placar só para todo mundo!", duration: 3.2, still: 1.6),
        GameStep(caption: "Pulem juntos na flor gigante!", duration: 3.2, still: 1.9),
        GameStep(caption: "Juntos vocês fazem mais pontos!", duration: 2.6, still: 1),
    ]

    private static let green = FrogColor.esmeralda.hex
    private static let yellow = FrogColor.solar.hex
    private static let pads = [
        CGPoint(x: 20, y: 80), CGPoint(x: 42, y: 48), CGPoint(x: 140, y: 80), CGPoint(x: 118, y: 48),
    ]
    private static let flower = CGPoint(x: 80, y: 68)

    static let greenHops = [
        HopTrack.Hop(at: 0.6, to: pads[1]),
        HopTrack.Hop(at: 4.5, to: CGPoint(x: 70, y: 68)),
    ]
    static let yellowHops = [
        HopTrack.Hop(at: 1.7, to: pads[3]),
        HopTrack.Hop(at: 4.5, to: CGPoint(x: 90, y: 68)),
    ]
    /// Pouso comum; na flor gigante com dupla, o pouso mais a assistência para cada um.
    private static let hopPoints = [Scoring.landing, Scoring.landing + Scoring.assist]

    static func score(at time: TimeInterval) -> Int {
        [greenHops, yellowHops].reduce(0) { total, hops in
            total + zip(hops, hopPoints).filter { HopTrack.landing($0.0) <= time }.reduce(0) { $0 + $1.1 }
        }
    }

    static func draw(_ brush: PreviewBrush, at time: TimeInterval) {
        for (index, pad) in pads.enumerated() {
            brush.leaf(at: pad, radius: 13, turn: Double(index * 47 % 360))
        }
        let bloom = PreviewMath.pop(time, from: start(of: 1) + 0.1, duration: 0.6)
        brush.leaf(at: flower, radius: 25 * CGFloat(bloom), type: .giant, turn: 90)

        let landing = HopTrack.landing(greenHops[1])
        brush.tap(at: greenHops[0].to, action: greenHops[0].at, now: time)
        brush.tap(at: yellowHops[0].to, action: yellowHops[0].at, now: time)
        brush.tap(at: flower, action: greenHops[1].at, now: time)
        brush.sparkles(at: flower, start: landing, now: time, radius: 32)

        let finale = start(of: 2)
        for (hex, begin, hops) in [(green, pads[0], greenHops), (yellow, pads[2], yellowHops)] {
            for hop in hops { brush.rings(at: hop.to, start: HopTrack.landing(hop), now: time) }
            var pose = HopTrack(start: begin, hops: hops).pose(at: time)
            // No fim, os dois pulam de alegria no lugar.
            if time > finale { pose.lift = abs(sin((time - finale) * .pi * 1.4)) * 0.5 }
            brush.frog(at: pose.point, size: 19, hex: hex, lift: pose.lift)
            for (hop, points) in zip(hops, hopPoints) {
                brush.points("+\(points)", above: hop.to, start: HopTrack.landing(hop), now: time)
            }
        }
        // O placar dá um pulinho no fim.
        let size = 9 + 3 * CGFloat(PreviewMath.pop(time, from: finale))
        brush.pill("\(score(at: time))", at: CGPoint(x: 80, y: 13), size: size, color: Palette.ink, frogs: [green, yellow])
    }
}
