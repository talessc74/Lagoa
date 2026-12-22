import SwiftUI

/// Pega-pega do Jacaré: fugir, juntar moedas e trocar de papel.
enum TagPreview: GamePreviewScene {
    static let steps = [
        GameStep(caption: "Pule para longe do jacaré!", duration: 3.6, still: 1.6),
        GameStep(caption: "Junte as moedas das folhas!", duration: 3.6, still: 2.4),
        GameStep(caption: "Depois, o jacaré é você!", duration: 4, still: 3),
    ]

    private static let green = FrogColor.esmeralda.hex
    private static let blue = FrogColor.ciano.hex
    private static let pads = [
        CGPoint(x: 26, y: 50), CGPoint(x: 64, y: 46), CGPoint(x: 102, y: 50), CGPoint(x: 138, y: 46),
        CGPoint(x: 28, y: 84), CGPoint(x: 66, y: 81), CGPoint(x: 104, y: 85), CGPoint(x: 138, y: 81),
    ]

    static let greenHops = [
        HopTrack.Hop(at: 1.4, to: pads[1]),
        HopTrack.Hop(at: 4.3, to: pads[2]),
        HopTrack.Hop(at: 5.6, to: pads[3]),
    ]
    static let coins = [(point: pads[2], takenBy: greenHops[1]), (point: pads[3], takenBy: greenHops[2])]
    /// No último passo, o jacaré pega o sapo azul nesta hora.
    static let catchTime: TimeInterval = 9.6

    static func score(at time: TimeInterval) -> Int {
        coins.filter { HopTrack.landing($0.takenBy) <= time }.count * TagRules.coinPoints
            + (time >= catchTime ? TagRules.catchPoints : 0)
    }

    static func draw(_ brush: PreviewBrush, at time: TimeInterval) {
        for (index, pad) in pads.enumerated() {
            brush.leaf(at: pad, radius: 14, turn: Double(index * 47 % 360))
        }
        let swap = start(of: 2)
        if time < swap {
            drawEscape(brush.faded((swap - time) / 0.25), at: time)
        } else {
            drawSwap(brush.faded((time - swap) / 0.25), at: time)
        }
        brush.pill("\(score(at: time))", at: CGPoint(x: 80, y: 10), size: 9, color: Palette.ink, frogs: [green])
    }

    // MARK: Sapo foge e junta moedas

    private static func drawEscape(_ brush: PreviewBrush, at time: TimeInterval) {
        for coin in coins where time < HopTrack.landing(coin.takenBy) {
            var context = brush.context
            CoinDrawing.draw(at: CGPoint(x: coin.point.x, y: coin.point.y - 2), radius: 5.5, turn: cos(brush.time * 2.5), in: &context)
        }
        for hop in greenHops { brush.tap(at: hop.to, action: hop.at, now: time) }

        // Chega na folha do sapo bem na hora em que ele pula fora.
        let near = CGPoint(x: 30, y: 56)
        let first = CGFloat(PreviewMath.ramp(time, from: 0.2, duration: 1.7))
        let second = CGFloat(PreviewMath.ramp(time, from: 2.6, duration: 3.2))
        let from = CGPoint(x: -8, y: 96)
        var croc = CGPoint(x: from.x + (near.x - from.x) * first, y: from.y + (near.y - from.y) * first)
        croc.x += 48 * second
        croc.y += 12 * second
        let angle = -0.83 + 1.07 * PreviewMath.ramp(time, from: 2.4, duration: 0.6)
        drawCroc(brush, at: croc, angle: angle, laughing: false)

        let frog = HopTrack(start: pads[0], hops: greenHops).pose(at: time)
        brush.frog(at: frog.point, size: 19, hex: green, lift: frog.lift)
        for coin in coins {
            let landing = HopTrack.landing(coin.takenBy)
            brush.sparkles(at: coin.point, start: landing, now: time)
            brush.points("+\(TagRules.coinPoints)", above: coin.point, start: landing, now: time)
        }
    }

    // MARK: Troca de papel

    private static func drawSwap(_ brush: PreviewBrush, at time: TimeInterval) {
        let begin = start(of: 2)
        let prey = pads[2]
        let from = CGPoint(x: 40, y: 68)
        let stop = CGPoint(x: prey.x - 13, y: prey.y + 7)
        let t = CGFloat(PreviewMath.ramp(time, from: begin + 0.9, duration: catchTime - begin - 0.9))
        let croc = CGPoint(x: from.x + (stop.x - from.x) * t, y: from.y + (stop.y - from.y) * t)
        brush.tap(at: prey, action: begin + 0.9, now: time)

        let caught = time >= catchTime
        if caught {
            brush.rings(at: prey, start: catchTime, now: time, radius: 18)
        } else {
            brush.frog(at: prey, size: 19, hex: blue, surprised: time > catchTime - 0.7)
        }
        drawCroc(brush, at: croc, angle: -0.22, laughing: caught)
        // O sapinho verde vai de carona: é ele quem manda no jacaré agora.
        brush.pill("Você!", at: CGPoint(x: croc.x - 14, y: croc.y + 17), size: 7, frogs: [green])
        brush.points("+\(TagRules.catchPoints)", above: prey, start: catchTime, now: time)
    }

    private static func drawCroc(_ brush: PreviewBrush, at point: CGPoint, angle: Double, laughing: Bool) {
        var layer = brush.context
        layer.translateBy(x: point.x, y: point.y)
        layer.rotate(by: .radians(angle))
        CrocDrawing.drawSwimming(in: &layer, size: 15, sway: sin(brush.time * 7), laughing: laughing)
    }
}
