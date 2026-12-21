import SwiftUI

/// Figura do jogo da memória, desenhada em vetor numa caixa de 100 × 100.
/// Cada uma tem cor e silhueta próprias para não confundir de longe.
struct MemoryFigureView: View {
    let figure: MemoryFigure

    var body: some View {
        Canvas { context, size in
            let scale = min(size.width, size.height) / 100
            context.translateBy(x: (size.width - 100 * scale) / 2, y: (size.height - 100 * scale) / 2)
            context.scaleBy(x: scale, y: scale)
            MemoryFigureDrawing.draw(figure, in: &context)
        }
        .aspectRatio(1, contentMode: .fit)
        .accessibilityLabel(figure.displayName)
    }
}

enum MemoryFigureDrawing {
    private static let outline = Color(hex: "#3A2416").opacity(0.55)

    static func draw(_ figure: MemoryFigure, in context: inout GraphicsContext) {
        switch figure {
        case .flor: flower(&context)
        case .peixinho: fish(&context)
        case .libelula: dragonfly(&context)
        case .joaninha: ladybug(&context)
        case .caracol: snail(&context)
        case .borboleta: butterfly(&context)
        case .cogumelo: mushroom(&context)
        case .girino: tadpole(&context)
        case .abelha: bee(&context)
        case .trevo: clover(&context)
        case .concha: shell(&context)
        case .lua: moon(&context)
        }
    }

    private static func ellipse(_ x: CGFloat, _ y: CGFloat, _ w: CGFloat, _ h: CGFloat) -> Path {
        Path(ellipseIn: CGRect(x: x, y: y, width: w, height: h))
    }

    private static func circle(_ cx: CGFloat, _ cy: CGFloat, _ r: CGFloat) -> Path {
        ellipse(cx - r, cy - r, r * 2, r * 2)
    }

    private static func fillStroke(_ path: Path, _ color: Color, _ context: inout GraphicsContext, width: CGFloat = 3) {
        context.fill(path, with: .color(color))
        context.stroke(path, with: .color(outline), style: StrokeStyle(lineWidth: width, lineJoin: .round))
    }

    private static func eye(_ cx: CGFloat, _ cy: CGFloat, _ r: CGFloat, _ context: inout GraphicsContext) {
        context.fill(circle(cx, cy, r), with: .color(.white))
        context.fill(circle(cx + r * 0.2, cy, r * 0.55), with: .color(Color(hex: "#2A1A10")))
    }

    // Flor rosa de cinco pétalas.
    private static func flower(_ context: inout GraphicsContext) {
        for index in 0..<5 {
            var layer = context
            layer.translateBy(x: 50, y: 50)
            layer.rotate(by: .degrees(Double(index) * 72))
            fillStroke(ellipse(-13, -44, 26, 36), Color(hex: "#F49AB8"), &layer)
        }
        fillStroke(circle(50, 50, 14), Color(hex: "#FFD25C"), &context)
        context.fill(circle(46, 46, 4), with: .color(.white.opacity(0.7)))
    }

    // Peixinho laranja.
    private static func fish(_ context: inout GraphicsContext) {
        var tail = Path()
        tail.move(to: CGPoint(x: 66, y: 50))
        tail.addLine(to: CGPoint(x: 94, y: 30))
        tail.addQuadCurve(to: CGPoint(x: 94, y: 70), control: CGPoint(x: 84, y: 50))
        tail.closeSubpath()
        fillStroke(tail, Color(hex: "#E0782B"), &context)
        fillStroke(ellipse(8, 28, 66, 44), Color(hex: "#F29A3A"), &context)
        var fin = Path()
        fin.move(to: CGPoint(x: 36, y: 30))
        fin.addQuadCurve(to: CGPoint(x: 56, y: 32), control: CGPoint(x: 48, y: 14))
        fillStroke(fin, Color(hex: "#E0782B"), &context, width: 2.5)
        context.stroke(Path { $0.move(to: CGPoint(x: 44, y: 36)); $0.addQuadCurve(to: CGPoint(x: 44, y: 64), control: CGPoint(x: 52, y: 50)) },
                       with: .color(outline), lineWidth: 2.5)
        eye(24, 46, 6, &context)
    }

    // Libélula azul com asas transparentes.
    private static func dragonfly(_ context: inout GraphicsContext) {
        let wing = Color(hex: "#BFE8F2").opacity(0.9)
        for (x, y, angle) in [(50.0, 38.0, -20.0), (50.0, 38.0, 200.0), (50.0, 48.0, 10.0), (50.0, 48.0, 170.0)] {
            var layer = context
            layer.translateBy(x: x, y: y)
            layer.rotate(by: .degrees(angle))
            fillStroke(ellipse(0, -7, 40, 14), wing, &layer, width: 2)
        }
        fillStroke(Path(roundedRect: CGRect(x: 45, y: 30, width: 10, height: 64), cornerRadius: 5), Color(hex: "#2BA6C4"), &context)
        fillStroke(circle(50, 24, 10), Color(hex: "#1F86A3"), &context)
        eye(45, 22, 4, &context)
        eye(55, 22, 4, &context)
    }

    // Joaninha vermelha de bolinhas.
    private static func ladybug(_ context: inout GraphicsContext) {
        fillStroke(circle(50, 22, 13), Color(hex: "#2A1A10"), &context)
        fillStroke(circle(50, 56, 34), Color(hex: "#E2402E"), &context)
        context.stroke(Path { $0.move(to: CGPoint(x: 50, y: 24)); $0.addLine(to: CGPoint(x: 50, y: 90)) },
                       with: .color(Color(hex: "#2A1A10")), lineWidth: 3)
        for (x, y, r) in [(36.0, 44.0, 6.0), (64.0, 44.0, 6.0), (32.0, 64.0, 5.5), (68.0, 64.0, 5.5), (42.0, 80.0, 4.5), (58.0, 80.0, 4.5)] {
            context.fill(circle(x, y, r), with: .color(Color(hex: "#2A1A10")))
        }
        context.fill(circle(44, 18, 3), with: .color(.white))
        context.fill(circle(56, 18, 3), with: .color(.white))
    }

    // Caracol com casca em espiral.
    private static func snail(_ context: inout GraphicsContext) {
        var body = Path()
        body.move(to: CGPoint(x: 8, y: 84))
        body.addLine(to: CGPoint(x: 80, y: 84))
        body.addQuadCurve(to: CGPoint(x: 86, y: 56), control: CGPoint(x: 94, y: 78))
        body.addLine(to: CGPoint(x: 78, y: 70))
        body.addLine(to: CGPoint(x: 14, y: 72))
        body.closeSubpath()
        fillStroke(body, Color(hex: "#E8C99A"), &context)
        for x in [80.0, 90.0] {
            context.stroke(Path { $0.move(to: CGPoint(x: 84, y: 60)); $0.addLine(to: CGPoint(x: x, y: 40)) }, with: .color(outline), lineWidth: 2.5)
            context.fill(circle(x, 40, 3.5), with: .color(Color(hex: "#2A1A10")))
        }
        fillStroke(circle(44, 50, 30), Color(hex: "#B5733F"), &context)
        var spiral = Path()
        let center = CGPoint(x: 46, y: 52)
        for step in 0...60 {
            let t = Double(step) / 60 * 2.6 * .pi
            let r = 3 + t * 3.2
            let point = CGPoint(x: center.x + cos(t) * r, y: center.y + sin(t) * r)
            if step == 0 { spiral.move(to: point) } else { spiral.addLine(to: point) }
        }
        context.stroke(spiral, with: .color(Color(hex: "#7A4A2A")), style: StrokeStyle(lineWidth: 4, lineCap: .round))
    }

    // Borboleta roxa.
    private static func butterfly(_ context: inout GraphicsContext) {
        let top = Color(hex: "#9B5DE5")
        let bottom = Color(hex: "#C79BF2")
        fillStroke(ellipse(8, 14, 42, 40), top, &context)
        fillStroke(ellipse(50, 14, 42, 40), top, &context)
        fillStroke(ellipse(16, 50, 34, 34), bottom, &context)
        fillStroke(ellipse(50, 50, 34, 34), bottom, &context)
        for (x, y) in [(28.0, 32.0), (72.0, 32.0)] {
            context.fill(circle(x, y, 7), with: .color(Color(hex: "#FFD25C")))
        }
        fillStroke(Path(roundedRect: CGRect(x: 45, y: 22, width: 10, height: 64), cornerRadius: 5), Color(hex: "#3A2416"), &context, width: 1.5)
        for x in [40.0, 60.0] {
            context.stroke(Path { $0.move(to: CGPoint(x: 50, y: 24)); $0.addQuadCurve(to: CGPoint(x: x, y: 6), control: CGPoint(x: 50, y: 10)) }, with: .color(Color(hex: "#3A2416")), lineWidth: 2.5)
        }
    }

    // Cogumelo de chapéu vermelho.
    private static func mushroom(_ context: inout GraphicsContext) {
        fillStroke(Path(roundedRect: CGRect(x: 36, y: 50, width: 28, height: 40), cornerRadius: 10), Color(hex: "#FFF1D6"), &context)
        var cap = Path()
        cap.move(to: CGPoint(x: 8, y: 58))
        cap.addQuadCurve(to: CGPoint(x: 92, y: 58), control: CGPoint(x: 50, y: -14))
        cap.addQuadCurve(to: CGPoint(x: 8, y: 58), control: CGPoint(x: 50, y: 66))
        fillStroke(cap, Color(hex: "#D9452B"), &context)
        for (x, y, r) in [(30.0, 38.0, 6.0), (52.0, 26.0, 7.0), (72.0, 40.0, 5.5), (50.0, 48.0, 4.0)] {
            context.fill(circle(x, y, r), with: .color(.white))
        }
    }

    // Girino de rabinho ondulado.
    private static func tadpole(_ context: inout GraphicsContext) {
        var tail = Path()
        tail.move(to: CGPoint(x: 52, y: 54))
        tail.addCurve(to: CGPoint(x: 92, y: 70), control1: CGPoint(x: 66, y: 36), control2: CGPoint(x: 78, y: 92))
        context.stroke(tail, with: .color(Color(hex: "#3C5A4A")), style: StrokeStyle(lineWidth: 12, lineCap: .round))
        context.stroke(tail, with: .color(Color(hex: "#5E8C70")), style: StrokeStyle(lineWidth: 6, lineCap: .round))
        fillStroke(ellipse(10, 26, 50, 44), Color(hex: "#4F7A5F"), &context)
        context.fill(ellipse(18, 32, 18, 10), with: .color(.white.opacity(0.35)))
        eye(26, 46, 6, &context)
        eye(44, 46, 6, &context)
    }

    // Abelha listrada.
    private static func bee(_ context: inout GraphicsContext) {
        let wing = Color(hex: "#E6F4FA").opacity(0.95)
        fillStroke(ellipse(30, 6, 22, 32), wing, &context, width: 2)
        fillStroke(ellipse(50, 8, 22, 30), wing, &context, width: 2)
        var body = context
        body.clip(to: ellipse(12, 30, 74, 50))
        body.fill(ellipse(12, 30, 74, 50), with: .color(Color(hex: "#F2B429")))
        for x in [36.0, 54.0, 72.0] {
            body.fill(Path(CGRect(x: x, y: 20, width: 9, height: 70)), with: .color(Color(hex: "#2A1A10")))
        }
        context.stroke(ellipse(12, 30, 74, 50), with: .color(outline), lineWidth: 3)
        var sting = Path()
        sting.move(to: CGPoint(x: 86, y: 50))
        sting.addLine(to: CGPoint(x: 96, y: 55))
        sting.addLine(to: CGPoint(x: 86, y: 60))
        context.fill(sting, with: .color(Color(hex: "#2A1A10")))
        eye(24, 50, 6, &context)
    }

    // Trevo de quatro folhas.
    private static func clover(_ context: inout GraphicsContext) {
        context.stroke(Path { $0.move(to: CGPoint(x: 50, y: 52)); $0.addQuadCurve(to: CGPoint(x: 66, y: 96), control: CGPoint(x: 52, y: 80)) },
                       with: .color(Color(hex: "#2F6B3A")), style: StrokeStyle(lineWidth: 6, lineCap: .round))
        for index in 0..<4 {
            var layer = context
            layer.translateBy(x: 50, y: 46)
            layer.rotate(by: .degrees(Double(index) * 90 + 45))
            var heart = Path()
            heart.move(to: .zero)
            heart.addCurve(to: CGPoint(x: 0, y: -38), control1: CGPoint(x: -30, y: -8), control2: CGPoint(x: -24, y: -42))
            heart.addCurve(to: .zero, control1: CGPoint(x: 24, y: -42), control2: CGPoint(x: 30, y: -8))
            fillStroke(heart, Color(hex: "#3FA34D"), &layer)
        }
        context.fill(circle(50, 46, 4), with: .color(Color(hex: "#C2E77F")))
    }

    // Concha em leque.
    private static func shell(_ context: inout GraphicsContext) {
        var fan = Path()
        fan.move(to: CGPoint(x: 50, y: 88))
        fan.addLine(to: CGPoint(x: 8, y: 44))
        fan.addQuadCurve(to: CGPoint(x: 92, y: 44), control: CGPoint(x: 50, y: -10))
        fan.closeSubpath()
        fillStroke(fan, Color(hex: "#F7B59A"), &context)
        for x in [20.0, 35.0, 50.0, 65.0, 80.0] {
            context.stroke(Path { $0.move(to: CGPoint(x: 50, y: 86)); $0.addLine(to: CGPoint(x: x, y: x == 50 ? 12 : (x == 35 || x == 65 ? 18 : 34))) },
                           with: .color(Color(hex: "#D9775A")), lineWidth: 3)
        }
        fillStroke(Path(roundedRect: CGRect(x: 38, y: 82, width: 24, height: 12), cornerRadius: 4), Color(hex: "#E8916F"), &context)
    }

    // Lua crescente dourada com estrelinha.
    private static func moon(_ context: inout GraphicsContext) {
        var crescent = Path()
        crescent.addPath(circle(46, 52, 38))
        crescent.addPath(circle(64, 40, 32))
        context.fill(crescent, with: .color(Color(hex: "#FFC93C")), style: FillStyle(eoFill: true))
        var layer = context
        layer.clip(to: circle(46, 52, 38))
        layer.clip(to: circle(64, 40, 32), options: .inverse)
        layer.stroke(circle(46, 52, 38), with: .color(outline), lineWidth: 6)
        layer.stroke(circle(64, 40, 32), with: .color(outline), lineWidth: 6)
        var star = Path()
        for index in 0..<10 {
            let angle = Double(index) * .pi / 5 - .pi / 2
            let r: Double = index.isMultiple(of: 2) ? 11 : 4.5
            let point = CGPoint(x: 80 + cos(angle) * r, y: 76 + sin(angle) * r)
            if index == 0 { star.move(to: point) } else { star.addLine(to: point) }
        }
        star.closeSubpath()
        fillStroke(star, Color(hex: "#FFE38A"), &context, width: 2)
    }
}

#Preview(traits: .landscapeLeft) {
    LazyVGrid(columns: Array(repeating: GridItem(.fixed(90)), count: 6), spacing: 16) {
        ForEach(MemoryFigure.allCases) { figure in
            VStack {
                MemoryFigureView(figure: figure).frame(width: 70, height: 70)
                Text(figure.displayName).font(.caption)
            }
        }
    }
    .padding()
    .background(Palette.cream)
}
