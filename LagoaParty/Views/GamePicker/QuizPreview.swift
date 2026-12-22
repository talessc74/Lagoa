import SwiftUI

/// Quiz do Brejo: ler a pergunta, um sapinho acerta primeiro e o outro afunda.
enum QuizPreview: GamePreviewScene {
    static let steps = [
        GameStep(caption: "Leia a pergunta!", duration: 2.6, still: 1.2),
        GameStep(caption: "Pule primeiro na folha certa!", duration: 3, still: 1.8),
        GameStep(caption: "Folha errada afunda!", duration: 3.4, still: 1.4),
    ]

    static let question = "2 + 1 = ?"
    static let answers = ["2", "3", "4"]
    static let correctLeaf = 1
    static let greenLeaf = 1
    static let blueLeaf = 2

    private static let leavesUp = 1.8
    private static let greenHop = 3.3
    private static let blueHop = 5.9
    private static let greenLanding = greenHop + HopTrack.hopDuration
    private static let blueLanding = blueHop + HopTrack.hopDuration

    private static let greenHex = FrogColor.esmeralda.hex
    private static let blueHex = FrogColor.ciano.hex
    private static let radius: CGFloat = 19

    private static func center(_ leaf: Int) -> CGPoint {
        CGPoint(x: 34 + CGFloat(leaf) * 46, y: 52)
    }

    /// Sentado na beirada de baixo, para a resposta aparecer.
    private static func seat(_ leaf: Int) -> CGPoint {
        CGPoint(x: center(leaf).x, y: center(leaf).y + 16)
    }

    static func draw(_ brush: PreviewBrush, at time: TimeInterval) {
        brush.pill(question, at: CGPoint(x: 80, y: 13), size: 12, color: Palette.ink)

        let sinking = PreviewMath.ramp(time, from: blueLanding, duration: 0.8)
        for leaf in answers.indices {
            let sunk = leaf == blueLeaf ? sinking : 0
            let size = PreviewMath.pop(time, from: leavesUp + Double(leaf) * 0.12) * (1 - 0.5 * sunk)
            guard size > 0.02 else { continue }
            let isRight = leaf == correctLeaf && time >= greenLanding
            let layer = brush.faded(1 - 0.75 * sunk)
            layer.leaf(at: center(leaf), radius: radius * CGFloat(size), type: isRight ? .golden : .normal, turn: -90)
            let text = layer.context.resolve(
                Text(answers[leaf]).font(AppFont.displayFixed(17 * CGFloat(size))).foregroundStyle(Palette.ink)
            )
            layer.context.draw(text, at: center(leaf))
        }

        brush.tap(at: center(greenLeaf), action: greenHop, now: time)
        brush.tap(at: center(blueLeaf), action: blueHop, now: time)

        let green = HopTrack(start: CGPoint(x: 62, y: 91), hops: [.init(at: greenHop, to: seat(greenLeaf))]).pose(at: time)
        let blue = HopTrack(start: CGPoint(x: 98, y: 91), hops: [.init(at: blueHop, to: seat(blueLeaf))]).pose(at: time)
        brush.frog(at: green.point, size: 17, hex: greenHex, lift: green.lift)
        brush.faded(1 - 0.6 * sinking).frog(
            at: CGPoint(x: blue.point.x, y: blue.point.y + 5 * CGFloat(sinking)),
            size: 17, hex: blueHex, lift: blue.lift, surprised: time >= blueLanding
        )

        brush.sparkles(at: center(correctLeaf), start: greenLanding, now: time, radius: 26)
        brush.points("+\(QuizRules.points(order: 0))", above: center(greenLeaf), start: greenLanding, now: time)
        brush.rings(at: seat(blueLeaf), start: blueLanding, now: time, radius: 22)
    }
}

/// Emblema do quiz: uma folha com um ponto de interrogação.
struct QuestionLeaf: View {
    var body: some View {
        Canvas { context, size in
            let radius = min(size.width, size.height) / 2 * 0.92
            context.translateBy(x: size.width / 2, y: size.height / 2)
            var leaf = context
            leaf.rotate(by: .degrees(-90))
            PadDrawing.draw(.normal, radius: radius, in: &leaf)
            context.draw(
                Text("?").font(AppFont.displayFixed(radius * 1.35)).foregroundStyle(Palette.ink),
                at: CGPoint(x: 0, y: radius * 0.08)
            )
        }
        .accessibilityHidden(true)
    }
}
