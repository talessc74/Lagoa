import SwiftUI

/// O jacaré do Pega-pega: gordinho, bochechudo e com dois dentinhos só.
/// Desenho próprio do Lagoa Party.
enum CrocDrawing {
    static let skin = Color(hex: "#6FB23F")
    static let skinDark = Color(hex: "#4C8A2B")
    static let skinLight = Color(hex: "#A9D86E")

    /// Visto de cima, nadando para a direita. A cabeça fica na origem e o corpo
    /// vai para trás; de ponta a ponta mede uns 3 `size`.
    /// `sway` (-1…1) balança o rabo; `laughing` fecha os olhos de tanto rir.
    static func drawSwimming(in context: inout GraphicsContext, size: CGFloat, sway: Double, laughing: Bool) {
        context.scaleBy(x: size / 40, y: size / 40)
        let outline = Palette.ink.opacity(0.35)
        let wag = CGFloat(sway) * 10

        // Rabo
        var tail = Path()
        tail.move(to: CGPoint(x: -48, y: -13))
        tail.addQuadCurve(to: CGPoint(x: -96, y: wag), control: CGPoint(x: -74, y: -9 - wag * 0.3))
        tail.addQuadCurve(to: CGPoint(x: -48, y: 13), control: CGPoint(x: -74, y: 9 - wag * 0.3))
        tail.closeSubpath()
        fill(tail, skin, outline, in: &context)

        // Patinhas remando
        for (x, side) in [(-24.0, -1.0), (-24.0, 1.0), (-50.0, -1.0), (-50.0, 1.0)] {
            let paddle = CGFloat(sway * side) * 3
            fill(oval(CGFloat(x) + paddle, CGFloat(side) * 20, 8, 6), skinDark, outline, in: &context)
        }

        // Corpo e as bolinhas das costas
        fill(oval(-38, 0, 27, 19), skin, outline, in: &context)
        for (x, r) in [(-56.0, 3.5), (-46.0, 4.5), (-35.0, 5.0), (-24.0, 4.0)] {
            context.fill(oval(CGFloat(x), 0, CGFloat(r), CGFloat(r)), with: .color(skinLight))
        }

        // Focinho, com os dentinhos escapando dos lados
        for side in [CGFloat(-1), 1] {
            context.fill(oval(19, side * 13.5, 3, 4), with: .color(.white))
        }
        fill(Path(roundedRect: CGRect(x: -6, y: -13, width: 40, height: 26), cornerRadius: 13), skin, outline, in: &context)
        for side in [CGFloat(-1), 1] {
            context.fill(oval(28, side * 5, 2, 2.6), with: .color(Palette.ink.opacity(0.7)))
            context.fill(oval(9, side * 9, 4, 3), with: .color(Palette.cheek.opacity(0.75)))
        }

        // Cabeça e olhões
        fill(oval(-8, 0, 15, 17), skin, outline, in: &context)
        for side in [CGFloat(-1), 1] {
            let eye = CGPoint(x: -3, y: side * 10)
            fill(oval(eye.x, eye.y, 8, 8), laughing ? skinLight : .white, outline, in: &context)
            if laughing {
                var lid = Path()
                lid.move(to: CGPoint(x: eye.x - 2, y: eye.y - 4.5))
                lid.addQuadCurve(to: CGPoint(x: eye.x - 2, y: eye.y + 4.5), control: CGPoint(x: eye.x + 6, y: eye.y))
                context.stroke(lid, with: .color(Palette.ink), style: StrokeStyle(lineWidth: 2.4, lineCap: .round))
            } else {
                context.fill(oval(eye.x + 2.5, eye.y, 4, 4), with: .color(Palette.ink))
                context.fill(oval(eye.x + 3.8, eye.y - 1.4, 1.3, 1.3), with: .color(.white))
            }
        }
    }

    /// De frente, na mesma caixa do sapo (0…100 × 0…90): placar e emblema.
    static func drawFace(in context: inout GraphicsContext) {
        let outline = Palette.ink.opacity(0.35)
        for x in [30.0, 70.0] {
            fill(oval(CGFloat(x), 24, 15, 15), skin, outline, in: &context)
        }
        fill(oval(50, 42, 34, 24), skin, outline, in: &context)
        for x in [30.0, 70.0] {
            context.fill(oval(CGFloat(x), 23, 9.5, 9.5), with: .color(.white))
            context.fill(oval(CGFloat(x) + 1.5, 24, 5, 5), with: .color(Palette.ink))
        }
        fill(Path(roundedRect: CGRect(x: 9, y: 42, width: 82, height: 38), cornerRadius: 19), skin, outline, in: &context)
        context.fill(oval(50, 52, 26, 6), with: .color(skinLight.opacity(0.7)))
        for x in [42.0, 58.0] {
            context.fill(oval(CGFloat(x), 51, 3, 2.6), with: .color(Palette.ink.opacity(0.75)))
        }
        // Dois dentinhos saindo do sorriso
        for x in [34.0, 66.0] {
            let tooth = Path(roundedRect: CGRect(x: x - 4, y: 65, width: 8, height: 11), cornerRadius: 3.5)
            context.fill(tooth, with: .color(.white))
            context.stroke(tooth, with: .color(outline), lineWidth: 1.5)
        }
        var smile = Path()
        smile.move(to: CGPoint(x: 21, y: 64))
        smile.addQuadCurve(to: CGPoint(x: 79, y: 64), control: CGPoint(x: 50, y: 79))
        context.stroke(smile, with: .color(Palette.ink), style: StrokeStyle(lineWidth: 3, lineCap: .round))
        for x in [17.0, 83.0] {
            context.fill(oval(CGFloat(x), 58, 4.5, 4.5), with: .color(Palette.cheek.opacity(0.75)))
        }
    }

    private static func fill(_ path: Path, _ color: Color, _ outline: Color, in context: inout GraphicsContext) {
        context.fill(path, with: .color(color))
        context.stroke(path, with: .color(outline), lineWidth: 2.5)
    }

    private static func oval(_ x: CGFloat, _ y: CGFloat, _ rx: CGFloat, _ ry: CGFloat) -> Path {
        Path(ellipseIn: CGRect(x: x - rx, y: y - ry, width: rx * 2, height: ry * 2))
    }
}

/// Moeda dourada com uma folhinha no meio.
enum CoinDrawing {
    /// `turn` (-1…1) é a largura da moeda girando.
    static func draw(at center: CGPoint, radius: CGFloat, turn: Double = 1, in context: inout GraphicsContext) {
        let width = radius * CGFloat(max(0.18, abs(turn)))
        let coin = Path(ellipseIn: CGRect(x: center.x - width, y: center.y - radius, width: width * 2, height: radius * 2))
        context.fill(coin, with: .color(Palette.gold))
        context.stroke(coin, with: .color(Palette.goldEdge), lineWidth: max(1, radius * 0.18))
        let mark = Path(ellipseIn: CGRect(x: center.x - width * 0.3, y: center.y - radius * 0.5, width: width * 0.6, height: radius))
        context.fill(mark, with: .color(Palette.goldEdge.opacity(0.7)))
    }
}

/// Carinha do jacaré (placar, avisos e emblema do jogo).
struct CrocFaceView: View {
    var body: some View {
        Canvas { context, size in
            let scale = min(size.width / 100, size.height / 90)
            context.translateBy(x: (size.width - 100 * scale) / 2, y: (size.height - 90 * scale) / 2)
            context.scaleBy(x: scale, y: scale)
            CrocDrawing.drawFace(in: &context)
        }
        .aspectRatio(100 / 90, contentMode: .fit)
        .accessibilityHidden(true)
    }
}
