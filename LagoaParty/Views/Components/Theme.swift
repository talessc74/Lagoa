import SwiftUI
import UIKit

// MARK: - Paleta (mockup aprovado + Design/DesignSystem.md)

enum Palette {
    static let cream = Color(hex: "#FFF4E2")
    static let creamDeep = Color(hex: "#FFE6C4")
    static let ink = Color(hex: "#3A2416")
    static let inkSoft = Color(hex: "#7A5236")
    static let inkMid = Color(hex: "#5C3A22")
    static let wood = Color(hex: "#A86B43")
    static let woodDark = Color(hex: "#7A4A2A")
    static let woodLight = Color(hex: "#C98A5A")
    static let line = Color(hex: "#EAD3B5")
    static let lineStrong = Color(hex: "#D9BC98")
    static let sand = Color(hex: "#F6EAD8")
    static let action = Color(hex: "#C9511C")
    /// Laranja para texto creme pequeno e estado pressionado (≈ 4.8:1).
    static let actionStrong = Color(hex: "#B8481A")
    static let actionDark = Color(hex: "#A8410F")
    static let actionShadow = Color(hex: "#8E3510")
    static let go = Color(hex: "#3FA34D")
    static let goShadow = Color(hex: "#26702F")
    static let goText = Color(hex: "#2F6B3A")
    static let waterLight = Color(hex: "#5DB3A3")
    static let water = Color(hex: "#2E837C")
    static let waterDeep = Color(hex: "#1E5F63")
    static let stagePill = Color(hex: "#174A4D")
    static let algae = Color(hex: "#3F9E6B")
    static let padLight = Color(hex: "#C2E77F")
    static let padBase = Color(hex: "#7DBF4E")
    static let padRim = Color(hex: "#5E9A38")
    static let leaf = Color(hex: "#5BAA4A")
    static let leafDark = Color(hex: "#4E9E43")
    static let leafLight = Color(hex: "#7BC46A")
    static let leafUnstable = Color(hex: "#D9C24A")
    static let leafUnstableRim = Color(hex: "#B59D2C")
    static let leafGolden = Color(hex: "#E9B730")
    static let leafGoldenLight = Color(hex: "#FFE38A")
    static let leafGoldenRim = Color(hex: "#C48F12")
    /// Flor gigante do modo Equipe.
    static let leafGiantLight = Color(hex: "#D3F0A2")
    static let leafGiant = Color(hex: "#5FAE45")
    static let leafGiantRim = Color(hex: "#3E7F2A")
    static let vein = Color(hex: "#1F4D1A")
    static let crack = Color(hex: "#6B5A12")
    static let petal = Color(hex: "#F49AB8")
    static let petalEdge = Color(hex: "#D9668E")
    static let pollen = Color(hex: "#FFD25C")
    static let glow = Color(hex: "#FFE066")
    static let firefly = Color(hex: "#FFD84A")
    static let fireflyEdge = Color(hex: "#C98A12")
    static let cheek = Color(hex: "#F28B7B")
    // Enfeites do sapo (tokens accessory.*).
    static let ribbon = Color(hex: "#F0568C")
    static let ribbonDark = Color(hex: "#C93A6E")
    static let tie = Color(hex: "#D8392B")
    static let tieDark = Color(hex: "#A82519")
    static let timerWarning = Color(hex: "#E0892B")
    static let gold = Color(hex: "#FFC93C")
    static let goldEdge = Color(hex: "#B9850F")
    static let precision = Color(hex: "#12566A")
    /// Luz quente do fim de tarde (token `glow.sun`).
    static let sun = Color(hex: "#FFD9A0")
}

// MARK: - Tipografia

/// Baloo 2 (títulos, placar) e Nunito (texto), fontes livres (SIL OFL 1.1)
/// que vão dentro do app em `Resources/Fonts`. Se não carregarem, cai na
/// fonte arredondada do sistema.
enum AppFont {
    static let displayFamily = "Baloo 2"
    static let bodyFamily = "Nunito"

    /// Títulos e números grandes (Baloo 2 ExtraBold).
    static func display(_ size: CGFloat, relativeTo style: Font.TextStyle = .title) -> Font {
        font(family: displayFamily, weight: 800, size: size, style: style, fallback: .heavy)
    }

    /// Texto corrido, chat e botões (Nunito). Peso 600 a 800.
    static func body(_ size: CGFloat, weight: CGFloat = 700, relativeTo style: Font.TextStyle = .body) -> Font {
        font(family: bodyFamily, weight: weight, size: size, style: style, fallback: weight >= 750 ? .heavy : .bold)
    }

    /// Tamanho fixo, para o Canvas da lagoa.
    static func displayFixed(_ size: CGFloat) -> Font {
        guard let font = uiFont(family: displayFamily, weight: 800, size: size) else {
            return .system(size: size, weight: .heavy, design: .rounded)
        }
        return Font(font)
    }

    /// Nunito em tamanho fixo (HUD, onde o espaço é contado).
    static func bodyFixed(_ size: CGFloat, weight: CGFloat = 700) -> Font {
        guard let font = uiFont(family: bodyFamily, weight: weight, size: size) else {
            return .system(size: size, weight: weight >= 750 ? .heavy : .bold, design: .rounded)
        }
        return Font(font)
    }

    private static func font(family: String, weight: CGFloat, size: CGFloat, style: Font.TextStyle, fallback: Font.Weight) -> Font {
        guard let font = uiFont(family: family, weight: weight, size: size) else {
            return .system(size: size, weight: fallback, design: .rounded)
        }
        return Font(UIFontMetrics(forTextStyle: style.uiKit).scaledFont(for: font))
    }

    private static let cache = NSCache<NSString, UIFont>()
    /// Eixo de peso ("wght") das fontes variáveis.
    private static let weightAxis = 0x7767_6874

    /// A fonte variável no peso pedido, ou `nil` se a família não estiver instalada.
    static func uiFont(family: String, weight: CGFloat, size: CGFloat) -> UIFont? {
        let key = "\(family)|\(weight)|\(size)" as NSString
        if let cached = cache.object(forKey: key) { return cached }
        let variation = UIFontDescriptor.AttributeName(rawValue: kCTFontVariationAttribute as String)
        let descriptor = UIFontDescriptor(fontAttributes: [.family: family])
            .addingAttributes([variation: [weightAxis: weight]])
        let font = UIFont(descriptor: descriptor, size: size)
        guard font.familyName == family else { return nil }
        cache.setObject(font, forKey: key)
        return font
    }
}

private extension Font.TextStyle {
    var uiKit: UIFont.TextStyle {
        switch self {
        case .largeTitle: return .largeTitle
        case .title: return .title1
        case .title2: return .title2
        case .title3: return .title3
        case .headline: return .headline
        case .subheadline: return .subheadline
        case .callout: return .callout
        case .footnote: return .footnote
        case .caption: return .caption1
        case .caption2: return .caption2
        default: return .body
        }
    }
}

// MARK: - Botões "de brinquedo"

/// Botão com sombra dura embaixo (token `shadow.toy`), que afunda ao tocar.
struct ToyButtonStyle: ButtonStyle {
    enum Kind { case primary, secondary, go }

    var kind: Kind = .primary
    var height: CGFloat = 52
    var fontSize: CGFloat = 19

    @Environment(\.isEnabled) private var isEnabled

    func makeBody(configuration: Configuration) -> some View {
        let pressed = configuration.isPressed
        let depth: CGFloat = kind == .secondary ? 0 : (height >= 60 ? 6 : 4)
        return configuration.label
            .font(AppFont.display(fontSize, relativeTo: .headline))
            .foregroundStyle(foreground)
            .lineLimit(1)
            .minimumScaleFactor(0.7)
            .padding(.horizontal, 18)
            .frame(maxWidth: .infinity, minHeight: height)
            .background(background(pressed: pressed), in: RoundedRectangle(cornerRadius: 18))
            .overlay {
                if kind == .secondary {
                    RoundedRectangle(cornerRadius: 18).strokeBorder(Palette.action, lineWidth: 3)
                }
            }
            .background(
                RoundedRectangle(cornerRadius: 18).fill(shadow).offset(y: pressed ? 0 : depth)
            )
            .offset(y: pressed ? depth : 0)
            .opacity(isEnabled ? 1 : 0.5)
            .animation(.spring(response: 0.2, dampingFraction: 0.6), value: pressed)
    }

    private var foreground: Color {
        kind == .secondary ? Palette.actionDark : .white
    }

    private func background(pressed: Bool) -> Color {
        switch kind {
        case .primary: return pressed ? Palette.actionStrong : Palette.action
        case .secondary: return pressed ? Palette.sand : .white
        case .go: return pressed ? Palette.goShadow : Palette.go
        }
    }

    private var shadow: Color {
        switch kind {
        case .primary: return Palette.actionShadow
        case .secondary: return .clear
        case .go: return Palette.goShadow
        }
    }
}

/// Cartão branco com borda areia e sombra dura, como no mockup.
struct ToyCard: ViewModifier {
    var radius: CGFloat = 28
    var padding: CGFloat = 24

    func body(content: Content) -> some View {
        content
            .padding(padding)
            .background(.white, in: RoundedRectangle(cornerRadius: radius))
            .overlay(RoundedRectangle(cornerRadius: radius).strokeBorder(Palette.line, lineWidth: 3))
            .background(RoundedRectangle(cornerRadius: radius).fill(Palette.line).offset(y: 6))
    }
}

extension View {
    func toyCard(radius: CGFloat = 28, padding: CGFloat = 24) -> some View {
        modifier(ToyCard(radius: radius, padding: padding))
    }
}

// MARK: - Sapo (mesmo desenho do mockup e do ícone)

/// Sapinho de frente, desenhado em vetor (caixa de 100 × 90).
struct FrogView: View {
    let look: FrogLook
    let showsBelly: Bool

    init(look: FrogLook, showsBelly: Bool = true) {
        self.look = look
        self.showsBelly = showsBelly
    }

    /// Sapo sem enfeite.
    init(colorHex: String, showsBelly: Bool = true) {
        self.init(look: FrogLook(colorHex: colorHex), showsBelly: showsBelly)
    }

    var body: some View {
        Canvas { context, size in
            let scale = min(size.width / 100, size.height / 90)
            context.translateBy(x: (size.width - 100 * scale) / 2, y: (size.height - 90 * scale) / 2)
            context.scaleBy(x: scale, y: scale)
            FrogDrawing.draw(in: &context, look: look, showsBelly: showsBelly)
        }
        .aspectRatio(100 / 90, contentMode: .fit)
        .accessibilityHidden(true)
    }
}

enum FrogDrawing {
    /// O sapo com o enfeite de quem joga, na mesma caixa.
    static func draw(in context: inout GraphicsContext, look: FrogLook, showsBelly: Bool) {
        draw(in: &context, tint: Color(hex: look.colorHex), showsBelly: showsBelly)
        switch look.accessory {
        case .bow: AccessoryDrawing.draw(.bow, at: CGPoint(x: 15, y: 13), width: 28, in: context)
        case .bowTie: AccessoryDrawing.draw(.bowTie, at: CGPoint(x: 50, y: 72), width: 36, in: context)
        case nil: break
        }
    }

    /// Desenha o sapo na caixa 0…100 × 0…90 do contexto.
    static func draw(in context: inout GraphicsContext, tint: Color, showsBelly: Bool) {
        let outline = Palette.ink.opacity(0.35)
        let shapes = [
            Path(ellipseIn: CGRect(x: 8, y: 33, width: 84, height: 54)),
            Path(ellipseIn: CGRect(x: 13, y: 14, width: 32, height: 32)),
            Path(ellipseIn: CGRect(x: 55, y: 14, width: 32, height: 32)),
        ]
        for shape in shapes {
            context.fill(shape, with: .color(tint))
            context.stroke(shape, with: .color(outline), lineWidth: 3)
        }
        if showsBelly {
            context.fill(Path(ellipseIn: CGRect(x: 25, y: 54, width: 50, height: 28)), with: .color(Palette.cream.opacity(0.5)))
        }
        for x in [29.0, 71.0] {
            context.fill(Path(ellipseIn: CGRect(x: x - 9, y: 21, width: 18, height: 18)), with: .color(.white))
            context.fill(Path(ellipseIn: CGRect(x: x + 2 - 4.5, y: 26.5, width: 9, height: 9)), with: .color(Palette.ink))
        }
        var mouth = Path()
        mouth.move(to: CGPoint(x: 36, y: 52))
        mouth.addQuadCurve(to: CGPoint(x: 64, y: 52), control: CGPoint(x: 50, y: 63))
        context.stroke(mouth, with: .color(Palette.ink), style: StrokeStyle(lineWidth: 3, lineCap: .round))
        for x in [22.0, 78.0] {
            context.fill(Path(ellipseIn: CGRect(x: x - 4, y: 48, width: 8, height: 8)), with: .color(Palette.cheek.opacity(0.7)))
        }
    }
}

extension View {
    /// Baloo 2 guarda embaixo do número uma folga que nenhum algarismo usa, e no cartão
    /// de placar ela empurrava o nome para a borda de cima. Tira a sobra da altura.
    func trimsBelowDigits(_ fontSize: CGFloat) -> some View {
        padding(.bottom, -fontSize * 0.32)
    }
}
