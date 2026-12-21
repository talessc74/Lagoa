import SwiftUI

/// Uma lagoa da Batalha dos Sapos: grade de vitórias-régias sobre a água.
///
/// Serve para as duas lagoas da tela: a minha (com meus sapinhos e os pulos do
/// adversário) e a do adversário (com os meus pulos e o que deram).
struct BattlePondView: View {
    struct Cell: Equatable {
        enum Content: Equatable {
            /// Folha fechada.
            case pad
            /// Folha onde dá para tocar agora (esconder sapinho ou pular).
            case target
            /// Folha onde não dá para esconder (encostada num sapinho).
            case blocked
            case hiddenFrog(colorHex: String)
            case result(ShotResult, frogHex: String?)
            /// Fim da partida: sapinho que ninguém achou.
            case revealedFrog(colorHex: String)
        }

        var content: Content
        /// Este foi o último pulo da partida (anima).
        var isFresh = false
    }

    let rules: BattleRules
    let cells: [GridPoint: Cell]
    /// `nil` desliga os toques (lagoa só para olhar).
    var onTap: ((GridPoint) -> Void)?
    /// Nome da lagoa para o VoiceOver ("Sua lagoa", "Lagoa de Ana").
    let accessibilityName: String
    var showsLabels = true

    var body: some View {
        GeometryReader { geo in
            let labelSpace: CGFloat = showsLabels ? 16 : 0
            let side = min(geo.size.width - labelSpace, geo.size.height - labelSpace)
            let cellSize = side / CGFloat(rules.size)
            VStack(spacing: 0) {
                if showsLabels {
                    HStack(spacing: 0) {
                        Color.clear.frame(width: labelSpace)
                        ForEach(0..<rules.size, id: \.self) { col in
                            Text(GridPoint(0, col).label.prefix(1))
                                .frame(width: cellSize)
                        }
                    }
                    .frame(height: labelSpace)
                }
                HStack(spacing: 0) {
                    if showsLabels {
                        VStack(spacing: 0) {
                            ForEach(0..<rules.size, id: \.self) { row in
                                Text("\(row + 1)").frame(height: cellSize)
                            }
                        }
                        .frame(width: labelSpace)
                    }
                    grid(cellSize: cellSize)
                        .frame(width: side, height: side)
                        .background(water)
                        .clipShape(RoundedRectangle(cornerRadius: max(10, cellSize * 0.35)))
                        .overlay(RoundedRectangle(cornerRadius: max(10, cellSize * 0.35)).strokeBorder(Palette.waterDeep, lineWidth: 3))
                }
            }
            .font(AppFont.bodyFixed(11, weight: 800))
            .foregroundStyle(Palette.inkSoft)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .accessibilityElement(children: .contain)
        .accessibilityLabel(accessibilityName)
    }

    private var water: some View {
        LinearGradient(colors: [Palette.waterLight, Palette.water, Palette.waterDeep], startPoint: .topLeading, endPoint: .bottomTrailing)
    }

    private func grid(cellSize: CGFloat) -> some View {
        VStack(spacing: 0) {
            ForEach(0..<rules.size, id: \.self) { row in
                HStack(spacing: 0) {
                    ForEach(0..<rules.size, id: \.self) { col in
                        let point = GridPoint(row, col)
                        BattleCellView(cell: cells[point] ?? Cell(content: .pad), size: cellSize)
                            .frame(width: cellSize, height: cellSize)
                            .contentShape(Rectangle())
                            .onTapGesture { onTap?(point) }
                            .accessibilityElement()
                            .accessibilityLabel("\(point.label), \(Self.describe(cells[point]?.content ?? .pad))")
                            .accessibilityAddTraits(onTap != nil && isTappable(cells[point]?.content) ? .isButton : [])
                    }
                }
            }
        }
    }

    private func isTappable(_ content: Cell.Content?) -> Bool {
        switch content {
        case .target, .hiddenFrog: return true
        default: return false
        }
    }

    static func describe(_ content: Cell.Content) -> String {
        switch content {
        case .pad: return "folha fechada"
        case .target: return "folha livre"
        case .blocked: return "encostada num sapinho"
        case .hiddenFrog: return "seu sapinho escondido"
        case .result(.splash, _): return "respingo, nada por perto"
        case .result(.ripple, _): return "folha balançando, tem sapinho encostado"
        case .result(.frog, _): return "sapinho achado"
        case .revealedFrog: return "sapinho que não foi achado"
        }
    }
}

/// Uma folha da grade, com a animação do resultado.
private struct BattleCellView: View {
    let cell: BattlePondView.Cell
    let size: CGFloat

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var wobble = false
    @State private var pop = false

    var body: some View {
        ZStack {
            switch cell.content {
            case .pad, .target:
                PadSwatch(type: .normal)
                    .padding(size * 0.08)
                    .opacity(cell.content == .target ? 1 : 0.92)
            case .blocked:
                PadSwatch(type: .normal)
                    .padding(size * 0.08)
                    .opacity(0.4)
            case .hiddenFrog(let hex):
                PadSwatch(type: .normal).padding(size * 0.08)
                FrogView(colorHex: hex, showsBelly: false).padding(size * 0.16)
            case .result(.splash, _):
                SplashMark()
                    .padding(size * 0.12)
                    .scaleEffect(pop ? 1 : 0.4)
                    .opacity(pop ? 1 : 0)
            case .result(.ripple, _):
                PadSwatch(type: .unstable)
                    .padding(size * 0.08)
                    .rotationEffect(.degrees(wobble ? 0 : -14))
                    .overlay(RippleMark().padding(size * 0.04))
            case .result(.frog, let hex):
                PadSwatch(type: .golden).padding(size * 0.06)
                SurprisedFrog(colorHex: hex ?? FrogColor.esmeralda.hex)
                    .padding(size * 0.12)
                    .scaleEffect(pop ? 1 : 0.2)
                    .offset(y: pop ? 0 : size * 0.2)
            case .revealedFrog(let hex):
                PadSwatch(type: .normal).padding(size * 0.08).opacity(0.7)
                FrogView(colorHex: hex, showsBelly: false).padding(size * 0.18).opacity(0.75)
            }
        }
        .onAppear { settle(animated: cell.isFresh) }
        .onChange(of: cell) { _, newCell in settle(animated: newCell.isFresh) }
    }

    /// Último pulo: respingo cresce, folha balança, sapo salta da água.
    private func settle(animated: Bool) {
        guard animated, !reduceMotion else {
            wobble = true
            pop = true
            return
        }
        wobble = false
        pop = false
        withAnimation(.interpolatingSpring(stiffness: 260, damping: 5).delay(0.05)) { wobble = true }
        withAnimation(.spring(response: 0.35, dampingFraction: 0.55)) { pop = true }
    }
}

/// Respingo: anéis claros na água e três gotinhas.
private struct SplashMark: View {
    var body: some View {
        Canvas { context, size in
            let c = CGPoint(x: size.width / 2, y: size.height / 2)
            let r = min(size.width, size.height) / 2
            for (scale, alpha) in [(0.95, 0.35), (0.62, 0.6), (0.3, 0.85)] {
                let rect = CGRect(x: c.x - r * scale, y: c.y - r * scale * 0.6, width: r * scale * 2, height: r * scale * 1.2)
                context.stroke(Path(ellipseIn: rect), with: .color(.white.opacity(alpha)), lineWidth: max(1.5, r * 0.1))
            }
            for (dx, dy) in [(-0.45, -0.75), (0.0, -0.95), (0.45, -0.75)] {
                let d = r * 0.16
                context.fill(Path(ellipseIn: CGRect(x: c.x + dx * r - d / 2, y: c.y + dy * r * 0.7 - d / 2, width: d, height: d * 1.3)),
                             with: .color(.white.opacity(0.9)))
            }
        }
        .accessibilityHidden(true)
    }
}

/// Folha balançando: arquinhos de movimento dos dois lados.
private struct RippleMark: View {
    var body: some View {
        Canvas { context, size in
            let w = size.width
            let h = size.height
            for side in [-1.0, 1.0] {
                for k in 0..<2 {
                    var arc = Path()
                    let x = w / 2 + side * w * (0.36 + Double(k) * 0.1)
                    arc.move(to: CGPoint(x: x, y: h * 0.3))
                    arc.addQuadCurve(to: CGPoint(x: x, y: h * 0.7), control: CGPoint(x: x + side * w * 0.08, y: h * 0.5))
                    context.stroke(arc, with: .color(.white.opacity(0.85 - Double(k) * 0.3)), style: StrokeStyle(lineWidth: max(1.5, w * 0.045), lineCap: .round))
                }
            }
        }
        .accessibilityHidden(true)
    }
}

/// Sapinho achado: olhos arregalados, boca em "O" e um "!" em cima.
struct SurprisedFrog: View {
    let colorHex: String

    var body: some View {
        GeometryReader { geo in
            let w = geo.size.width
            ZStack {
                FrogView(colorHex: colorHex, showsBelly: false)
                // Boca em "O" por cima do sorriso.
                Ellipse()
                    .fill(Color(hex: colorHex))
                    .frame(width: w * 0.34, height: w * 0.16)
                    .offset(y: w * 0.11)
                Ellipse()
                    .fill(Palette.ink)
                    .frame(width: w * 0.13, height: w * 0.12)
                    .offset(y: w * 0.11)
                Text("!")
                    .font(AppFont.displayFixed(max(10, w * 0.42)))
                    .foregroundStyle(Palette.action)
                    .offset(x: w * 0.42, y: -w * 0.42)
            }
            .frame(width: geo.size.width, height: geo.size.height)
        }
        .aspectRatio(100 / 90, contentMode: .fit)
        .accessibilityHidden(true)
    }
}
