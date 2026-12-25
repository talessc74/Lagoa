import SwiftUI

/// Lacinho e gravata borboleta do sapo, em vetor.
///
/// As curvas são cúbicas de propósito: no simulador (iOS 18.0), formas com
/// `addQuadCurve` preenchidas no Canvas saem vazadas.
enum AccessoryDrawing {
    /// Desenha com o nó em `center`. `width` é a largura de ponta a ponta.
    static func draw(_ accessory: FrogAccessory, at center: CGPoint, width: CGFloat, in context: GraphicsContext) {
        var layer = context
        layer.translateBy(x: center.x, y: center.y)
        layer.scaleBy(x: width / 40, y: width / 40)
        // O lacinho vai de lado, na lateral da cabeça, caindo um pouco sobre o olho.
        if accessory == .bow { layer.rotate(by: .degrees(-28)) }
        switch accessory {
        case .bow: bow(in: layer)
        case .bowTie: bowTie(in: layer)
        }
    }

    /// Duas alças redondas, duas pontas de fita e o nó (caixa de 40 de largura).
    private static func bow(in context: GraphicsContext) {
        for side in [CGFloat(-1), 1] {
            var ribbon = Path()
            ribbon.move(to: CGPoint(x: 0, y: 0))
            ribbon.addLine(to: CGPoint(x: side * 11, y: 12))
            ribbon.addLine(to: CGPoint(x: side * 6, y: 12.5))
            ribbon.addLine(to: CGPoint(x: side * 3.5, y: 16))
            ribbon.closeSubpath()
            paint(ribbon, fill: Palette.ribbonDark, in: context)
        }
        for side in [CGFloat(-1), 1] {
            var loop = Path()
            loop.move(to: .zero)
            loop.addCurve(to: CGPoint(x: side * 19, y: -7), control1: CGPoint(x: side * 5, y: -9), control2: CGPoint(x: side * 15, y: -15))
            loop.addCurve(to: CGPoint(x: side * 17, y: 8), control1: CGPoint(x: side * 21, y: -2), control2: CGPoint(x: side * 21, y: 5))
            loop.addCurve(to: .zero, control1: CGPoint(x: side * 12, y: 11), control2: CGPoint(x: side * 5, y: 7))
            loop.closeSubpath()
            paint(loop, fill: Palette.ribbon, in: context)
            // Brilho no alto da alça.
            context.fill(Path(ellipseIn: CGRect(x: side * 12.5 - 3.5, y: -8, width: 7, height: 3.6)), with: .color(.white.opacity(0.5)))
        }
        paint(Path(ellipseIn: CGRect(x: -4.5, y: -5, width: 9, height: 10)), fill: Palette.ribbonDark, in: context)
    }

    /// Duas asas retas e o nó quadradinho (caixa de 40 de largura).
    private static func bowTie(in context: GraphicsContext) {
        for side in [CGFloat(-1), 1] {
            var wing = Path()
            wing.move(to: CGPoint(x: 0, y: -3))
            wing.addLine(to: CGPoint(x: side * 16, y: -10))
            wing.addCurve(to: CGPoint(x: side * 16, y: 10), control1: CGPoint(x: side * 21, y: -11), control2: CGPoint(x: side * 21, y: 11))
            wing.addLine(to: CGPoint(x: 0, y: 3))
            wing.closeSubpath()
            paint(wing, fill: Palette.tie, in: context)
            for y in [CGFloat(-4), 4] {
                context.fill(Path(ellipseIn: CGRect(x: side * 13 - 1.7, y: y - 1.7, width: 3.4, height: 3.4)), with: .color(Palette.cream))
            }
        }
        paint(Path(roundedRect: CGRect(x: -4.5, y: -5, width: 9, height: 10), cornerRadius: 3), fill: Palette.tieDark, in: context)
    }

    private static func paint(_ shape: Path, fill: Color, in context: GraphicsContext) {
        context.fill(shape, with: .color(fill))
        context.stroke(shape, with: .color(Palette.ink.opacity(0.55)), style: StrokeStyle(lineWidth: 2, lineJoin: .round))
    }
}
