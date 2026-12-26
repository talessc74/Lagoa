import SwiftUI

/// Palavra do Sapo: um palpite ganha cores (no lugar, fora do lugar, não tem) e o
/// seguinte descobre a palavra.
enum FrogWordPreview: GamePreviewScene {
    static let steps = [
        GameStep(caption: "A palavra secreta é igual para todos", duration: 2.6, still: 1.6),
        GameStep(caption: "Escreva um palpite", duration: 2.6, still: 2.2),
        GameStep(caption: "Verde: no lugar. Amarelo: em outro", duration: 3.6, still: 2.4),
        GameStep(caption: "Descobriu em 2 palpites: +\(FrogWordScoring.points(attempt: 2))!", duration: 3.6, still: 2.8),
    ]

    static let word = "SAPO"
    /// Cada palpite: quando a primeira letra cai e quando as cores aparecem.
    static let guesses: [(letters: [String], typedAt: TimeInterval, checkedAt: TimeInterval)] = [
        (["P", "A", "T", "O"], 3.0, 5.4),
        (["S", "A", "P", "O"], 9.0, 10.4),
    ]

    private static let letterDelay = 0.3
    private static let side: CGFloat = 21
    private static let frogHex = FrogColor.esmeralda.hex
    private static let friends = [FrogColor.ciano.hex, FrogColor.solar.hex, FrogColor.neon.hex]
    private static let track = HopTrack(
        start: CGPoint(x: 24, y: 26),
        hops: [HopTrack.Hop(at: 8.2, to: CGPoint(x: 24, y: 52))]
    )

    static func marks(of index: Int) -> [LetterMark] {
        FrogWordGuess.check(guesses[index].letters, against: word).marks
    }

    private static func center(row: Int, column: Int) -> CGPoint {
        CGPoint(x: 50 + CGFloat(column) * 25, y: 22 + CGFloat(row) * 26)
    }

    static func draw(_ brush: PreviewBrush, at time: TimeInterval) {
        for row in guesses.indices {
            let marks = marks(of: row)
            for column in marks.indices {
                drawTile(brush, row: row, column: column, mark: marks[column], at: time)
            }
        }
        for (index, hex) in friends.enumerated() {
            let center = CGPoint(x: 55 + CGFloat(index) * 32, y: 84)
            brush.leaf(at: center, radius: 10, turn: Double(index * 70))
            brush.frog(at: center, size: 14, hex: hex)
        }
        let pose = track.pose(at: time)
        brush.leaf(at: CGPoint(x: 24, y: 26), radius: 11, turn: 20)
        brush.leaf(at: CGPoint(x: 24, y: 52), radius: 11, turn: 130)
        // Pulinho de alegria quando descobre.
        let joy = (time - solvedAt - 0.4) / HopTrack.hopDuration
        brush.frog(at: pose.point, size: 17, hex: frogHex, lift: joy > 0 && joy < 1 ? sin(joy * .pi) : pose.lift)
        brush.sparkles(at: CGPoint(x: 87, y: 48), start: solvedAt + 0.4, now: time, radius: 34)
        brush.points("+\(FrogWordScoring.points(attempt: guesses.count))", above: CGPoint(x: 87, y: 46), start: solvedAt + 0.5, now: time)
    }

    static var solvedAt: TimeInterval { guesses[guesses.count - 1].checkedAt }

    private static func drawTile(_ brush: PreviewBrush, row: Int, column: Int, mark: LetterMark, at time: TimeInterval) {
        let guess = guesses[row]
        let center = center(row: row, column: column)
        let typed = guess.typedAt + Double(column) * letterDelay
        let checked = guess.checkedAt + Double(column) * 0.12
        let isChecked = time >= checked
        // A casa vira de lado quando ganha a cor.
        let turn = PreviewMath.ramp(time, from: checked - 0.12, duration: 0.24)
        let squash = CGFloat(max(0.05, abs(2 * turn - 1)))
        let rect = CGRect(x: -side / 2, y: -side / 2 * squash, width: side, height: side * squash)
        let radius: CGFloat = isChecked && mark == .correct ? side / 2 : 5
        let shape = Path(roundedRect: rect, cornerRadius: min(radius, rect.height / 2))

        var layer = brush.context
        layer.translateBy(x: center.x, y: center.y)
        layer.fill(shape, with: .color(isChecked ? mark.fill : Palette.cream.opacity(time >= typed ? 1 : 0.35)))
        layer.stroke(shape, with: .color(isChecked ? mark.edge : Palette.cream), lineWidth: 1.2)
        guard time >= typed else { return }
        let pop = CGFloat(PreviewMath.pop(time, from: typed))
        layer.scaleBy(x: pop, y: pop * squash)
        let text = layer.resolve(
            Text(guess.letters[column]).font(AppFont.displayFixed(13)).foregroundColor(isChecked ? mark.ink : Palette.ink)
        )
        layer.draw(text, at: .zero)
    }
}
