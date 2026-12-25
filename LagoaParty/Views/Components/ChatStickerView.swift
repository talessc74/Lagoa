import SwiftUI

/// Figurinha da conversa, desenhada em vetor. O sapinho sai na cor de quem mandou.
struct ChatStickerView: View {
    let sticker: ChatSticker
    let colorHex: String

    var body: some View {
        Canvas { context, size in
            let scale = min(size.width, size.height) / 100
            context.translateBy(x: (size.width - 100 * scale) / 2, y: (size.height - 100 * scale) / 2)
            context.scaleBy(x: scale, y: scale)
            ChatStickerDrawing.draw(sticker, tint: Color(hex: colorHex), in: &context)
        }
        .aspectRatio(1, contentMode: .fit)
        .accessibilityLabel(sticker.spokenName)
    }
}

enum ChatStickerDrawing {
    private static let outline = StrokeStyle(lineWidth: 2.5, lineCap: .round, lineJoin: .round)

    /// Desenha na caixa 0…100 × 0…100 do contexto.
    static func draw(_ sticker: ChatSticker, tint: Color, in context: inout GraphicsContext) {
        switch sticker {
        case .festa:
            frog(tint, in: context)
            partyHat(in: context)
            confetti(in: context)
        case .amor:
            frog(tint, in: context)
            heart(at: CGPoint(x: 50, y: 14), width: 24, in: context)
            heart(at: CGPoint(x: 14, y: 26), width: 15, in: context)
            heart(at: CGPoint(x: 87, y: 24), width: 17, in: context)
        case .campeao:
            frog(tint, in: context)
            crown(in: context)
        case .soninho:
            frog(tint, isAsleep: true, in: context)
            zed(at: CGPoint(x: 66, y: 22), size: 10, in: context)
            zed(at: CGPoint(x: 80, y: 8), size: 15, in: context)
        case .flor: MemoryFigureDrawing.draw(.flor, in: &context)
        case .peixinho: MemoryFigureDrawing.draw(.peixinho, in: &context)
        case .joaninha: MemoryFigureDrawing.draw(.joaninha, in: &context)
        case .borboleta: MemoryFigureDrawing.draw(.borboleta, in: &context)
        }
    }

    /// O sapo do jogo embaixo, com espaço para o enfeite em cima.
    private static func frog(_ tint: Color, isAsleep: Bool = false, in context: GraphicsContext) {
        var layer = context
        layer.translateBy(x: 10, y: 26)
        layer.scaleBy(x: 0.8, y: 0.8)
        FrogDrawing.draw(in: &layer, tint: tint, showsBelly: true)
        guard isAsleep else { return }
        for x in [29.0, 71.0] {
            layer.fill(Path(ellipseIn: CGRect(x: x - 11, y: 19, width: 22, height: 22)), with: .color(tint))
            var lid = Path()
            lid.move(to: CGPoint(x: x - 9, y: 30))
            lid.addCurve(to: CGPoint(x: x + 9, y: 30), control1: CGPoint(x: x - 5, y: 37), control2: CGPoint(x: x + 5, y: 37))
            layer.stroke(lid, with: .color(Palette.ink), style: StrokeStyle(lineWidth: 3, lineCap: .round))
        }
    }

    private static func fill(_ path: Path, _ color: Color, edge: Color, in context: GraphicsContext) {
        context.fill(path, with: .color(color))
        context.stroke(path, with: .color(edge), style: outline)
    }

    private static func partyHat(in context: GraphicsContext) {
        var hat = Path()
        hat.addLines([CGPoint(x: 35, y: 42), CGPoint(x: 50, y: 10), CGPoint(x: 65, y: 42)])
        hat.closeSubpath()
        context.fill(hat, with: .color(Palette.action))
        var stripe = Path()
        stripe.addLines([CGPoint(x: 41, y: 29), CGPoint(x: 44.5, y: 22), CGPoint(x: 62, y: 36), CGPoint(x: 65, y: 42), CGPoint(x: 58, y: 42)])
        stripe.closeSubpath()
        context.fill(stripe, with: .color(Palette.leafGoldenLight))
        context.stroke(hat, with: .color(Palette.actionShadow), style: outline)
        fill(Path(ellipseIn: CGRect(x: 44, y: 4, width: 12, height: 12)), Palette.petal, edge: Palette.petalEdge, in: context)
    }

    private static func confetti(in context: GraphicsContext) {
        let pieces: [(x: CGFloat, y: CGFloat, turn: Double, color: Color)] = [
            (12, 18, 20, Palette.petal), (24, 8, -30, Palette.gold), (28, 26, 50, Palette.waterLight),
            (74, 8, 35, Palette.waterLight), (88, 20, -20, Palette.action), (74, 25, 10, Palette.gold),
            (5, 42, -40, Palette.leaf), (95, 44, 60, Palette.petal),
        ]
        for piece in pieces {
            var layer = context
            layer.translateBy(x: piece.x, y: piece.y)
            layer.rotate(by: .degrees(piece.turn))
            layer.fill(Path(roundedRect: CGRect(x: -4, y: -2.5, width: 8, height: 5), cornerRadius: 1.5), with: .color(piece.color))
        }
    }

    private static func heart(at center: CGPoint, width: CGFloat, in context: GraphicsContext) {
        let half = width / 2
        func point(_ x: CGFloat, _ y: CGFloat) -> CGPoint { CGPoint(x: center.x + x * half, y: center.y + y * half) }
        var path = Path()
        path.move(to: point(0, 0.95))
        path.addCurve(to: point(0, -0.45), control1: point(-1.7, -0.1), control2: point(-0.8, -1.4))
        path.addCurve(to: point(0, 0.95), control1: point(0.8, -1.4), control2: point(1.7, -0.1))
        path.closeSubpath()
        fill(path, Palette.petalEdge, edge: Palette.ink.opacity(0.35), in: context)
    }

    private static func crown(in context: GraphicsContext) {
        var path = Path()
        path.addLines([
            CGPoint(x: 31, y: 40), CGPoint(x: 27, y: 14), CGPoint(x: 40, y: 26), CGPoint(x: 50, y: 7),
            CGPoint(x: 60, y: 26), CGPoint(x: 73, y: 14), CGPoint(x: 69, y: 40),
        ])
        path.closeSubpath()
        fill(path, Palette.gold, edge: Palette.goldEdge, in: context)
        for (x, y) in [(39.0, 33.0), (50.0, 31.0), (61.0, 33.0)] {
            context.fill(Path(ellipseIn: CGRect(x: x - 2.8, y: y - 2.8, width: 5.6, height: 5.6)), with: .color(Palette.action))
        }
    }

    private static func zed(at origin: CGPoint, size: CGFloat, in context: GraphicsContext) {
        var path = Path()
        path.addLines([
            origin, CGPoint(x: origin.x + size, y: origin.y),
            CGPoint(x: origin.x, y: origin.y + size), CGPoint(x: origin.x + size, y: origin.y + size),
        ])
        context.stroke(path, with: .color(Palette.water), style: StrokeStyle(lineWidth: size * 0.26, lineCap: .round, lineJoin: .round))
    }
}

/// Figurinhas para escolher; um toque manda.
struct StickerTray: View {
    let colorHex: String
    let onPick: (ChatSticker) -> Void

    var body: some View {
        LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 6), count: 4), spacing: 6) {
            ForEach(ChatSticker.allCases) { sticker in
                Button { onPick(sticker) } label: {
                    ChatStickerView(sticker: sticker, colorHex: colorHex)
                        .frame(maxWidth: 52, maxHeight: 52)
                        .frame(maxWidth: .infinity, minHeight: 52)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityHint("Manda a figurinha")
            }
        }
        .padding(8)
        .background(.white, in: RoundedRectangle(cornerRadius: 18))
        .overlay(RoundedRectangle(cornerRadius: 18).strokeBorder(Palette.lineStrong, lineWidth: 2))
    }
}

#Preview(traits: .landscapeLeft) {
    LazyVGrid(columns: Array(repeating: GridItem(.fixed(110)), count: 4)) {
        ForEach(ChatSticker.allCases) { ChatStickerView(sticker: $0, colorHex: FrogColor.esmeralda.hex).frame(width: 100, height: 100) }
    }
    .padding()
    .background(Palette.cream)
}
