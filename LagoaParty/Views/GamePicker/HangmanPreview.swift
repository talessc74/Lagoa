import SwiftUI

/// Forca da Lagoa: a palavra aparece em tracinhos, as letras certas entram no
/// lugar e a letra errada afunda uma folha da ponte.
enum HangmanPreview: GamePreviewScene {
    static let steps = [
        GameStep(caption: "Um escolhe a palavra secreta", duration: 2.6, still: 1.9),
        GameStep(caption: "Letra certa: +2 e joga de novo", duration: 3.4, still: 2.4),
        GameStep(caption: "Errou? Uma folha afunda!", duration: 3.0, still: 1.6),
        GameStep(caption: "Descubra a palavra: +5!", duration: 3.0, still: 2.2),
    ]

    static let word = "SAPO"
    static let hint = "Bicho"
    /// As teclas da simulação, na ordem em que aparecem.
    static let keys = ["A", "S", "E", "P", "O"]
    static let guesses: [(at: TimeInterval, key: String)] = [(3.1, "A"), (4.6, "S"), (6.6, "E"), (9.4, "P"), (10.4, "O")]
    /// Folhas da ponte (a Brisa).
    static let chances = HangmanRules.chances(for: .breeze)

    private static let frogHex = FrogColor.solar.hex

    /// Quando a palavra ficou inteira.
    static var solvedAt: TimeInterval { guesses.last?.at ?? 0 }

    static func isHit(_ key: String) -> Bool { HangmanWord.count(of: key, in: word) > 0 }

    /// Letras erradas até este instante.
    static func misses(at time: TimeInterval) -> Int {
        guesses.filter { $0.at <= time && !isHit($0.key) }.count
    }

    /// Pontos de quem chuta até este instante (letras certas e o bônus de completar).
    static func score(at time: TimeInterval) -> Int {
        let done = guesses.filter { $0.at <= time }
        let letters = done.reduce(0) { $0 + HangmanWord.count(of: $1.key, in: word) * HangmanScoring.letter }
        return letters + (time >= solvedAt ? HangmanScoring.solved : 0)
    }

    private static func slot(_ index: Int) -> CGPoint { CGPoint(x: 56 + CGFloat(index) * 16, y: 24) }
    private static func keySpot(_ index: Int) -> CGPoint { CGPoint(x: 44 + CGFloat(index) * 18, y: 50) }
    private static func leafSpot(_ index: Int) -> CGPoint { CGPoint(x: 32 + CGFloat(index) * 19, y: 80) }

    static func draw(_ brush: PreviewBrush, at time: TimeInterval) {
        drawSlots(brush, at: time)
        if time >= 2.0 {
            brush.faded(PreviewMath.ramp(time, from: 2.0, duration: 0.3)).pill("Dica: \(hint)", at: CGPoint(x: 80, y: 8), size: 7)
        }
        drawKeys(brush, at: time)
        drawBridge(brush, at: time)
        for guess in guesses { brush.tap(at: keySpot(keys.firstIndex(of: guess.key) ?? 0), action: guess.at, now: time) }
        for guess in guesses where isHit(guess.key) && guess.at != solvedAt {
            brush.points("+\(HangmanWord.count(of: guess.key, in: word) * HangmanScoring.letter)", above: slot(firstIndex(of: guess.key)), start: guess.at + 0.1, now: time)
        }
        brush.sparkles(at: CGPoint(x: 80, y: 24), start: solvedAt + 0.1, now: time, radius: 30)
        brush.points("+\(HangmanScoring.letter + HangmanScoring.solved)", above: CGPoint(x: 80, y: 28), start: solvedAt + 0.2, now: time)
    }

    private static func firstIndex(of key: String) -> Int {
        Array(word).firstIndex { HangmanWord.key(of: $0) == key } ?? 0
    }

    /// Tracinhos que surgem um a um e as letras que entram com um pulinho.
    private static func drawSlots(_ brush: PreviewBrush, at time: TimeInterval) {
        for (index, character) in word.enumerated() {
            let center = slot(index)
            let shown = PreviewMath.ramp(time, from: 0.5 + Double(index) * 0.3, duration: 0.3)
            guard shown > 0 else { continue }
            var line = Path()
            line.move(to: CGPoint(x: center.x - 6, y: center.y + 7))
            line.addLine(to: CGPoint(x: center.x + 6, y: center.y + 7))
            brush.context.stroke(line, with: .color(Palette.cream.opacity(shown)), style: StrokeStyle(lineWidth: 2, lineCap: .round))

            let key = HangmanWord.key(of: character) ?? ""
            guard let found = guesses.first(where: { $0.key == key })?.at, time >= found else { continue }
            let pop = PreviewMath.pop(time, from: found)
            var layer = brush.context
            layer.translateBy(x: center.x, y: center.y)
            layer.scaleBy(x: CGFloat(pop), y: CGFloat(pop))
            let text = layer.resolve(Text(String(character)).font(AppFont.displayFixed(13)).foregroundColor(Palette.cream))
            layer.draw(text, at: .zero)
        }
    }

    /// Teclas: creme antes do toque, verde se a letra estava na palavra, cinza se não.
    private static func drawKeys(_ brush: PreviewBrush, at time: TimeInterval) {
        for (index, key) in keys.enumerated() {
            let center = keySpot(index)
            let tapped = guesses.first { $0.key == key }.map { time >= $0.at } ?? false
            let fill: Color = tapped ? (isHit(key) ? Palette.go : Palette.lineStrong) : Palette.cream
            let rect = CGRect(x: center.x - 6.5, y: center.y - 6.5, width: 13, height: 13)
            brush.context.fill(Path(roundedRect: rect, cornerRadius: 3.5), with: .color(fill))
            brush.context.stroke(Path(roundedRect: rect, cornerRadius: 3.5), with: .color(Palette.wood), lineWidth: 0.8)
            let ink: Color = tapped && isHit(key) ? .white : Palette.ink
            let text = brush.context.resolve(Text(key).font(AppFont.displayFixed(8)).foregroundColor(ink))
            brush.context.draw(text, at: center)
        }
    }

    /// Ponte de folhas: a primeira afunda com o erro, e o sapo espera na última.
    private static func drawBridge(_ brush: PreviewBrush, at time: TimeInterval) {
        let sunk = misses(at: time)
        let sinkAt = guesses.first { !isHit($0.key) }?.at ?? .infinity
        for index in 0..<chances {
            let center = leafSpot(index)
            if index < sunk {
                let fade = 1 - PreviewMath.ramp(time, from: sinkAt + 0.1, duration: 0.5)
                brush.faded(fade).leaf(at: center, radius: 8.5 * CGFloat(0.6 + 0.4 * fade), turn: Double(index * 47 % 360))
                brush.rings(at: center, start: sinkAt + 0.15, now: time, radius: 12)
            } else {
                brush.leaf(at: center, radius: 8.5, turn: Double(index * 47 % 360))
            }
        }
        // Pulinho de alegria quando a palavra fica inteira.
        let progress = (time - solvedAt) / HopTrack.hopDuration
        let lift = progress > 0 && progress < 1 ? sin(progress * .pi) : 0
        brush.frog(at: leafSpot(chances - 1), size: 15, hex: frogHex, lift: lift)
    }
}
