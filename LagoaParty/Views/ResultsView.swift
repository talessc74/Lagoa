import SwiftUI

/// Tela 3: pódio, destaques da rodada e revanche.
struct ResultsView: View {
    let summary: RoundSummary
    let subtitle: String
    let localPlayerId: String
    /// `nil` no cliente: quem recomeça é o anfitrião.
    let onPlayAgain: (() -> Void)?
    let playAgainNote: String
    let onBackToLobby: () -> Void

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var revealed = false

    var body: some View {
        GeometryReader { geo in
            let compact = geo.size.height < 560
            VStack(alignment: .leading, spacing: compact ? 10 : 20) {
                header(compact: compact)
                HStack(alignment: .top, spacing: compact ? 16 : 28) {
                    podiumCard(compact: compact)
                        .frame(width: geo.size.width * (compact ? 0.5 : 0.55))
                    sidePanel(compact: compact)
                }
                .frame(maxHeight: .infinity)
            }
            .padding(.horizontal, compact ? 20 : 40)
            .padding(.vertical, compact ? 14 : 32)
        }
        .background(Palette.cream.ignoresSafeArea())
        .onAppear {
            // Esta tela cobre o chat: um teclado aberto taparia os botões.
            UIApplication.shared.sendAction(#selector(UIResponder.resignFirstResponder), to: nil, from: nil, for: nil)
            if reduceMotion {
                withAnimation(.easeOut(duration: 0.15)) { revealed = true }
            } else {
                revealed = true
            }
        }
    }

    /// No iPhone deitado os botões ficam aqui, no topo: embaixo dos destaques
    /// não sobra altura e eles saíam da tela.
    @ViewBuilder
    private func header(compact: Bool) -> some View {
        if compact {
            HStack(alignment: .top, spacing: 16) {
                VStack(alignment: .leading, spacing: -4) {
                    title(size: 32)
                    subtitleText(size: 15)
                }
                .lineLimit(1)
                .minimumScaleFactor(0.7)
                .layoutPriority(1)
                Spacer(minLength: 0)
                actions(compact: true)
                    .frame(maxWidth: onPlayAgain == nil ? 300 : 440)
            }
        } else {
            HStack(alignment: .firstTextBaseline, spacing: 18) {
                title(size: 48)
                subtitleText(size: 17)
            }
        }
    }

    private func title(size: CGFloat) -> some View {
        Text("Fim de partida!")
            .font(AppFont.display(size, relativeTo: .largeTitle))
            .foregroundStyle(Palette.ink)
            .accessibilityAddTraits(.isHeader)
    }

    private func subtitleText(size: CGFloat) -> some View {
        Text(subtitle)
            .font(AppFont.body(size, weight: 700))
            .foregroundStyle(Palette.inkSoft)
    }

    // MARK: Pódio

    private func podiumCard(compact: Bool) -> some View {
        VStack(spacing: 8) {
            PodiumScene(summary: summary, localPlayerId: localPlayerId, revealed: revealed, reduceMotion: reduceMotion)
            if !summary.others.isEmpty {
                // 4º e 5º lado a lado no iPhone: sai a unidade, que está no pódio falado e nos destaques.
                let isShort = compact && summary.others.count > 1
                HStack(spacing: 12) {
                    ForEach(summary.others) { placement in
                        HStack(spacing: isShort ? 5 : 8) {
                            Text("\(placement.rank)º").font(AppFont.display(isShort ? 16 : 18))
                            FrogView(look: placement.player.look, showsBelly: false).frame(width: isShort ? 20 : 30)
                            Text(placement.player.name)
                                .font(AppFont.body(16, weight: 800))
                                .minimumScaleFactor(isShort ? 0.6 : 0.7)
                            Text(isShort ? "\(placement.player.score)" : "\(placement.player.score) \(summary.scoreUnit)")
                                .font(AppFont.body(15, weight: 700))
                                .monospacedDigit()
                                .fixedSize()
                        }
                        // 4º e 5º dividem a mesma linha: nome comprido encolhe em vez de quebrar.
                        .lineLimit(1)
                        .foregroundStyle(Palette.ink)
                        .accessibilityElement(children: .combine)
                    }
                }
                .padding(.horizontal, 12)
                .padding(.bottom, 10)
            }
        }
        .background(Palette.creamDeep)
        .clipShape(RoundedRectangle(cornerRadius: 32))
        .overlay(RoundedRectangle(cornerRadius: 32).strokeBorder(Palette.line, lineWidth: 3))
        .background(RoundedRectangle(cornerRadius: 32).fill(Palette.line).offset(y: 6))
    }

    // MARK: Destaques e ações

    /// Os destaques rolam quando não cabem; os botões ficam sempre à vista.
    private func sidePanel(compact: Bool) -> some View {
        VStack(alignment: .leading, spacing: 14) {
            ScrollView {
                highlights(compact: compact)
            }
            .scrollBounceBehavior(.basedOnSize)
            if !compact {
                actions(compact: false)
            }
        }
    }

    private func highlights(compact: Bool) -> some View {
        VStack(alignment: .leading, spacing: compact ? 6 : 14) {
            if summary.mode == .team {
                TeamBanner(score: summary.teamScore, compact: compact)
            }
            Text("Destaques da rodada")
                .font(AppFont.display(compact ? 18 : 26, relativeTo: .title2))
                .foregroundStyle(Palette.ink)
                .accessibilityAddTraits(.isHeader)

            if summary.highlights.isEmpty {
                Text(summary.noHighlightText)
                    .font(AppFont.body(15, weight: 600))
                    .foregroundStyle(Palette.inkMid)
            }
            ForEach(Array(summary.highlights.enumerated()), id: \.element.id) { index, highlight in
                HighlightRow(highlight: highlight, compact: compact)
                    .opacity(revealed ? 1 : 0)
                    .offset(x: revealed || reduceMotion ? 0 : 30)
                    .animation(.easeOut(duration: 0.25).delay(reduceMotion ? 0 : 0.9 + Double(index) * 0.12), value: revealed)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    @ViewBuilder
    private func actions(compact: Bool) -> some View {
        let layout = compact ? AnyLayout(HStackLayout(spacing: 10)) : AnyLayout(VStackLayout(spacing: 12))
        VStack(spacing: 8) {
            layout {
                if let onPlayAgain {
                    Button(action: onPlayAgain) {
                        Label("Jogar novamente", systemImage: "arrow.clockwise")
                    }
                    .buttonStyle(ToyButtonStyle(kind: .primary, height: compact ? 46 : 64, fontSize: compact ? 18 : 25))
                }
                Button("Voltar ao lobby", action: onBackToLobby)
                    .buttonStyle(ToyButtonStyle(kind: .secondary, height: compact ? 46 : 54, fontSize: compact ? 18 : 20))
            }
            NextMatchNote(text: playAgainNote)
                .font(AppFont.body(14, weight: 600, relativeTo: .footnote))
                .foregroundStyle(Palette.inkSoft)
                .multilineTextAlignment(.center)
                .lineLimit(compact ? 1 : nil)
                .minimumScaleFactor(compact ? 0.8 : 1)
                .frame(maxWidth: .infinity)
        }
        .padding(.bottom, compact ? 0 : 6)
    }
}

private struct HighlightRow: View {
    let highlight: RoundSummary.Highlight
    let compact: Bool

    var body: some View {
        HStack(spacing: compact ? 10 : 14) {
            icon
                .frame(width: compact ? 36 : 52, height: compact ? 36 : 52)
                .background(iconBackground, in: Circle())
            VStack(alignment: .leading, spacing: compact ? 0 : 2) {
                Text(highlight.title)
                    .font(AppFont.body(compact ? 16 : 17, weight: 800))
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
                Text(highlight.detail)
                    .font(AppFont.body(15, weight: 600))
                    .foregroundStyle(Palette.inkMid)
                    .lineLimit(1)
                    .minimumScaleFactor(compact ? 0.65 : 0.8)
            }
            Spacer(minLength: 4)
            Text(highlight.valueText)
                .font(AppFont.display(compact ? 24 : 28))
                .lineLimit(1)
                .fixedSize()
                .foregroundStyle(valueColor)
                .monospacedDigit()
        }
        .foregroundStyle(Palette.ink)
        .padding(.horizontal, compact ? 12 : 16)
        .padding(.vertical, compact ? 4 : 14)
        .background(.white, in: RoundedRectangle(cornerRadius: 22))
        .overlay(RoundedRectangle(cornerRadius: 22).strokeBorder(Palette.line, lineWidth: 3))
        .accessibilityElement(children: .combine)
    }

    @ViewBuilder
    private var icon: some View {
        switch highlight.kind {
        case .bestCombo:
            Image(systemName: "flame.fill").font(.system(size: compact ? 20 : 26)).foregroundStyle(Palette.action)
        case .fireflyHunter:
            Canvas { context, size in
                let s = min(size.width, size.height) / 24
                context.scaleBy(x: s, y: s)
                context.fill(Path(ellipseIn: CGRect(x: 3, y: 6, width: 10, height: 6)), with: .color(Color(hex: "#E8D9B8")))
                context.fill(Path(ellipseIn: CGRect(x: 11, y: 6, width: 10, height: 6)), with: .color(Color(hex: "#E8D9B8")))
                let body = Path(ellipseIn: CGRect(x: 7, y: 9, width: 10, height: 10))
                context.fill(body, with: .color(Palette.gold))
                context.stroke(body, with: .color(Palette.goldEdge), lineWidth: 1.5)
            }
            .frame(width: compact ? 22 : 28, height: compact ? 22 : 28)
        case .precision:
            Image(systemName: "scope").font(.system(size: compact ? 20 : 26, weight: .bold)).foregroundStyle(Palette.precision)
        case .teamwork:
            Image(systemName: "person.2.fill").font(.system(size: compact ? 18 : 23, weight: .bold)).foregroundStyle(Palette.goText)
        case .memoryStreak:
            MemoryFigureView(figure: .flor).frame(width: compact ? 26 : 32, height: compact ? 26 : 32)
        case .quizStreak:
            Image(systemName: "checkmark").font(.system(size: compact ? 20 : 26, weight: .heavy)).foregroundStyle(Palette.goText)
        case .quizFirst:
            Image(systemName: "hare.fill").font(.system(size: compact ? 18 : 23)).foregroundStyle(Palette.actionDark)
        case .tagCatches:
            CrocFaceView().frame(width: compact ? 28 : 36)
        case .tagCoins:
            Canvas { context, size in
                CoinDrawing.draw(at: CGPoint(x: size.width / 2, y: size.height / 2), radius: size.height * 0.42, in: &context)
            }
            .frame(width: compact ? 24 : 30, height: compact ? 24 : 30)
        case .goldenDragonfly:
            DragonflyEmblem(kind: .golden).frame(width: compact ? 30 : 38, height: compact ? 30 : 38)
        case .letterHunter:
            Image(systemName: "textformat.abc").font(.system(size: compact ? 18 : 23, weight: .bold)).foregroundStyle(Palette.goText)
        case .wordFinder:
            Image(systemName: "magnifyingglass").font(.system(size: compact ? 18 : 23, weight: .bold)).foregroundStyle(Palette.goText)
        }
    }

    private var iconBackground: Color {
        switch highlight.kind {
        case .bestCombo: return Color(hex: "#FDE2D3")
        case .fireflyHunter: return Color(hex: "#FFF0C7")
        case .precision: return Color(hex: "#DDF1F6")
        case .teamwork: return Color(hex: "#DFF2DA")
        case .memoryStreak: return Color(hex: "#FCE3EC")
        case .quizStreak: return Color(hex: "#DFF2DA")
        case .quizFirst: return Color(hex: "#FDE2D3")
        case .tagCatches: return Color(hex: "#E6F4D7")
        case .tagCoins: return Color(hex: "#FFF0C7")
        case .goldenDragonfly: return Color(hex: "#FFF0C7")
        case .letterHunter, .wordFinder: return Color(hex: "#DFF2DA")
        }
    }

    private var valueColor: Color {
        switch highlight.kind {
        case .bestCombo: return Palette.actionDark
        case .fireflyHunter: return Color(hex: "#8A5A00")
        case .precision: return Palette.precision
        case .teamwork: return Palette.goText
        case .memoryStreak: return Color(hex: "#A8395F")
        case .quizStreak: return Palette.goText
        case .quizFirst: return Palette.actionDark
        case .tagCatches: return Palette.goText
        case .tagCoins: return Color(hex: "#8A5A00")
        case .goldenDragonfly: return Color(hex: "#8A5A00")
        case .letterHunter, .wordFinder: return Palette.goText
        }
    }
}

/// Modo Equipe: o placar que todo mundo fez junto.
private struct TeamBanner: View {
    let score: Int
    let compact: Bool

    var body: some View {
        HStack(spacing: 12) {
            Image(systemName: "person.3.fill")
                .font(.system(size: compact ? 18 : 22, weight: .bold))
                .foregroundStyle(.white)
                .frame(width: compact ? 36 : 48, height: compact ? 36 : 48)
                .background(Palette.go, in: Circle())
            VStack(alignment: .leading, spacing: 0) {
                Text("Placar da equipe")
                    .font(AppFont.body(compact ? 16 : 15, weight: 800))
                    .foregroundStyle(Palette.goText)
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
                if !compact {
                    Text("Juntos, vocês fizeram")
                        .font(AppFont.body(14, weight: 600))
                        .foregroundStyle(Palette.inkMid)
                }
            }
            Spacer(minLength: 4)
            Text("\(score) pts")
                .font(AppFont.display(compact ? 24 : 32))
                .lineLimit(1)
                .fixedSize()
                .foregroundStyle(Palette.ink)
                .monospacedDigit()
        }
        .padding(.horizontal, 16)
        .padding(.vertical, compact ? 4 : 12)
        .background(Color(hex: "#EAF6E4"), in: RoundedRectangle(cornerRadius: 22))
        .overlay(RoundedRectangle(cornerRadius: 22).strokeBorder(Palette.go.opacity(0.45), lineWidth: 3))
        .accessibilityElement(children: .combine)
    }
}

/// Céu quente, água, confete e os blocos de madeira com os sapos.
private struct PodiumScene: View {
    let summary: RoundSummary
    let localPlayerId: String
    let revealed: Bool
    let reduceMotion: Bool

    var body: some View {
        GeometryReader { geo in
            let w = geo.size.width
            let h = geo.size.height
            let blockWidth = min(w * 0.27, 190)
            let maxBlock = h * 0.42
            // iPhone deitado: o bloco é baixo demais para nome e pontos, que descem para uma etiqueta.
            let isLow = h < 300
            ZStack(alignment: .bottom) {
                backdrop
                HStack(alignment: .bottom, spacing: w * 0.015) {
                    ForEach(summary.podium) { placement in
                        if isLow {
                            lowColumn(placement, width: blockWidth, sceneHeight: h)
                        } else {
                            column(placement, width: blockWidth, maxBlock: maxBlock)
                        }
                    }
                }
                .padding(.bottom, isLow ? 8 : h * 0.1)
            }
            .frame(width: w, height: h)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Pódio")
        .accessibilityValue(summary.placements.map { "\($0.rank)º \($0.player.name), \($0.player.score) \(summary.scoreUnitSpoken)" }.joined(separator: ". "))
    }

    private func blockHeight(rank: Int, max: CGFloat) -> CGFloat {
        switch rank {
        case 1: return max
        case 2: return max * 0.74
        case 3: return max * 0.52
        default: return max * 0.4
        }
    }

    private func wood(rank: Int) -> (base: Color, top: Color) {
        switch rank {
        case 1: return (Color(hex: "#B8774A"), Color(hex: "#D89B67"))
        case 2: return (Palette.wood, Palette.woodLight)
        default: return (Color(hex: "#9A6038"), Color(hex: "#BB7E50"))
        }
    }

    /// Sobe do 3º para o 1º.
    private func riseDelay(rank: Int) -> Double {
        reduceMotion ? 0 : 0.15 + Double(3 - min(rank, 3)) * 0.22
    }

    /// Versão do iPhone: tudo sai da altura da cena, para a coroa e o nome caberem inteiros.
    private func lowColumn(_ placement: RoundSummary.Placement, width: CGFloat, sceneHeight: CGFloat) -> some View {
        let rank = placement.rank
        let delay = riseDelay(rank: rank)
        // O que sobra depois da etiqueta, dos vãos e da folga de baixo e de cima.
        let room = max(60, sceneHeight - 76)
        let height = blockHeight(rank: rank, max: room * 0.38)
        let (base, top) = wood(rank: rank)
        let frog = min(width * 0.6, room * (rank == 1 ? 0.44 : 0.4))
        let crown = room * 0.16
        return VStack(spacing: 3) {
            if rank == 1 {
                Crown()
                    .frame(width: crown * 1.55, height: crown)
                    .opacity(revealed ? 1 : 0)
                    .animation(.easeOut(duration: 0.25).delay(delay + 0.35), value: revealed)
            }
            FrogView(look: placement.player.look)
                .frame(width: frog, height: frog)
                .offset(y: revealed || reduceMotion ? 0 : -24)
                .opacity(revealed ? 1 : 0)
                .animation(.spring(response: 0.35, dampingFraction: 0.6).delay(delay + 0.2), value: revealed)
            ZStack {
                RoundedRectangle(cornerRadius: 10).fill(base)
                Capsule().fill(top).frame(height: 8).frame(maxHeight: .infinity, alignment: .top)
                Text("\(rank)")
                    .font(AppFont.displayFixed(min(28, height * 0.72)))
                    .foregroundStyle(Palette.cream)
            }
            .frame(width: width, height: revealed || reduceMotion ? height : 8)
            .clipShape(RoundedRectangle(cornerRadius: 10))
            .animation(.spring(response: 0.5, dampingFraction: 0.72).delay(delay), value: revealed)
            VStack(spacing: -3) {
                Text(placement.player.id == localPlayerId ? "Você" : placement.player.name)
                    .font(AppFont.bodyFixed(15, weight: 800))
                    .minimumScaleFactor(0.7)
                Text(placement.player.score.formatted())
                    .font(AppFont.displayFixed(16))
                    .monospacedDigit()
            }
            .lineLimit(1)
            .foregroundStyle(Palette.ink)
            .padding(.horizontal, 6)
            .frame(width: width)
            .background(Palette.cream.opacity(0.92), in: RoundedRectangle(cornerRadius: 10))
        }
    }

    private func column(_ placement: RoundSummary.Placement, width: CGFloat, maxBlock: CGFloat) -> some View {
        let rank = placement.rank
        let height = blockHeight(rank: rank, max: maxBlock)
        let delay = riseDelay(rank: rank)
        let isLocal = placement.player.id == localPlayerId
        let (base, top) = wood(rank: rank)
        // Texto proporcional ao bloco (no iPhone deitado o pódio é baixo).
        let k = min(1, maxBlock / 230)
        return VStack(spacing: 4) {
            if rank == 1 {
                Crown()
                    .frame(width: width * 0.4, height: width * 0.26)
                    .offset(y: revealed || reduceMotion ? 0 : -40)
                    .opacity(revealed ? 1 : 0)
                    .animation(.spring(response: 0.4, dampingFraction: 0.5).delay(delay + 0.35), value: revealed)
            }
            FrogView(look: placement.player.look)
                .frame(width: width * (rank == 1 ? 0.62 : 0.54))
                .offset(y: revealed || reduceMotion ? 0 : -24)
                .opacity(revealed ? 1 : 0)
                .animation(.spring(response: 0.35, dampingFraction: 0.6).delay(delay + 0.2), value: revealed)
            ZStack(alignment: .top) {
                RoundedRectangle(cornerRadius: 14).fill(base)
                Capsule().fill(top).frame(height: 22)
                // Baloo 2 tem entrelinha alta: espaçamento negativo aproxima as linhas.
                VStack(spacing: -12 * k) {
                    Text("\(rank)").font(AppFont.displayFixed((rank == 1 ? 60 : 42) * k))
                    Text(isLocal ? "\(placement.player.name) (você)" : placement.player.name)
                        .font(AppFont.displayFixed(22 * k))
                        .lineLimit(1)
                        .minimumScaleFactor(0.6)
                    Text(placement.player.score.formatted())
                        .font(AppFont.displayFixed((rank == 1 ? 32 : 26) * k))
                        .monospacedDigit()
                }
                .foregroundStyle(Palette.cream)
                .padding(.top, 10 * k)
                .padding(.horizontal, 6)
            }
            .frame(width: width, height: revealed || reduceMotion ? height : 8)
            .clipShape(RoundedRectangle(cornerRadius: 14))
            .animation(.spring(response: 0.5, dampingFraction: 0.72).delay(delay), value: revealed)
        }
    }

    private var backdrop: some View {
        Canvas { context, size in
            let w = size.width
            let h = size.height
            context.fill(Path(CGRect(origin: .zero, size: size)), with: .color(Palette.creamDeep))
            context.fill(Path(ellipseIn: CGRect(x: w * 0.72, y: h * 0.1, width: h * 0.2, height: h * 0.2)), with: .color(Color(hex: "#FFD08A")))
            var back = Path()
            back.move(to: CGPoint(x: 0, y: h * 0.78))
            back.addQuadCurve(to: CGPoint(x: w * 0.5, y: h * 0.79), control: CGPoint(x: w * 0.25, y: h * 0.74))
            back.addQuadCurve(to: CGPoint(x: w, y: h * 0.77), control: CGPoint(x: w * 0.75, y: h * 0.83))
            back.addLine(to: CGPoint(x: w, y: h))
            back.addLine(to: CGPoint(x: 0, y: h))
            context.fill(back, with: .color(Color(hex: "#3E9C8F")))
            var front = Path()
            front.move(to: CGPoint(x: 0, y: h * 0.86))
            front.addQuadCurve(to: CGPoint(x: w, y: h * 0.85), control: CGPoint(x: w * 0.5, y: h * 0.82))
            front.addLine(to: CGPoint(x: w, y: h))
            front.addLine(to: CGPoint(x: 0, y: h))
            context.fill(front, with: .color(Palette.water))
            // Confete fixo (mesma posição sempre).
            let colors = [Palette.action, Color(hex: "#2BA6C4"), Color(hex: "#9B5DE5"), Color(hex: "#3FA34D"), Color(hex: "#F2B429")]
            let pieces: [(CGFloat, CGFloat, Double)] = [
                (0.13, 0.1, 20), (0.3, 0.06, -25), (0.62, 0.07, 35), (0.44, 0.17, -10), (0.69, 0.27, 50),
                (0.2, 0.25, -40), (0.91, 0.34, 15), (0.37, 0.3, 30), (0.06, 0.36, -15), (0.56, 0.04, 60),
            ]
            for (index, piece) in pieces.enumerated() {
                var layer = context
                layer.translateBy(x: w * piece.0, y: h * piece.1)
                layer.rotate(by: .degrees(piece.2))
                let rect = CGRect(x: -5, y: -8, width: 10, height: 16)
                layer.fill(Path(roundedRect: rect, cornerRadius: 3), with: .color(colors[index % colors.count]))
            }
        }
    }
}

private struct Crown: View {
    var body: some View {
        Canvas { context, size in
            let sx = size.width / 76
            let sy = size.height / 46
            context.scaleBy(x: sx, y: sy)
            var crown = Path()
            crown.move(to: CGPoint(x: 4, y: 42))
            crown.addLine(to: CGPoint(x: 0, y: 8))
            crown.addLine(to: CGPoint(x: 20, y: 26))
            crown.addLine(to: CGPoint(x: 38, y: 0))
            crown.addLine(to: CGPoint(x: 56, y: 26))
            crown.addLine(to: CGPoint(x: 76, y: 8))
            crown.addLine(to: CGPoint(x: 72, y: 42))
            crown.closeSubpath()
            context.fill(crown, with: .color(Palette.gold))
            context.stroke(crown, with: .color(Palette.goldEdge), style: StrokeStyle(lineWidth: 3, lineJoin: .round))
            context.fill(Path(ellipseIn: CGRect(x: 33, y: 25, width: 10, height: 10)), with: .color(Palette.action))
        }
        .accessibilityHidden(true)
    }
}

#Preview(traits: .landscapeLeft) {
    let players = [
        PlayerState(id: "a", name: "Bia", colorHex: FrogColor.solar.hex, score: 1580),
        PlayerState(id: "b", name: "Lucas", colorHex: FrogColor.esmeralda.hex, score: 1240),
        PlayerState(id: "c", name: "Téo", colorHex: FrogColor.ciano.hex, score: 910),
    ]
    let stats = [
        "a": PlayerStats(jumps: 40, bestCombo: 5, centerLandings: 6, fireflies: 3),
        "b": PlayerStats(jumps: 38, bestCombo: 7, centerLandings: 4, fireflies: 1),
        "c": PlayerStats(jumps: 30, bestCombo: 3, centerLandings: 12, fireflies: 0),
    ]
    return ResultsView(
        summary: RoundSummary(players: players, stats: stats),
        subtitle: "3 jogadores · 2 minutos",
        localPlayerId: "b",
        onPlayAgain: {},
        playAgainNote: "Todo mundo continua na sala e o placar volta a zero.",
        onBackToLobby: {}
    )
}
