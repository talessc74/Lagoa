import SwiftUI

// MARK: - Escolher o emoji

/// Um emoji que manda na hora, com um toque.
private struct EmojiKey: View {
    @Environment(MultipeerManager.self) private var multipeer
    let emoji: QuickEmoji
    var onSend: () -> Void = {}

    var body: some View {
        Button {
            multipeer.sendReaction(emoji)
            onSend()
        } label: {
            Text(emoji.symbol).font(.system(size: 26))
        }
        .buttonStyle(EmojiKeyStyle())
        .accessibilityLabel(emoji.spokenName)
        .accessibilityHint("Aparece em cima do seu sapo para todos")
    }
}

private struct EmojiKeyStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .frame(width: 44, height: 44)
            .background(configuration.isPressed ? Palette.sand : .white, in: RoundedRectangle(cornerRadius: 14))
            .overlay(RoundedRectangle(cornerRadius: 14).strokeBorder(Palette.lineStrong, lineWidth: 2))
            .contentShape(Rectangle())
    }
}

/// Os seis emojis num quadrinho que abre por cima da lagoa.
struct EmojiPicker: View {
    let onSend: () -> Void
    @AppStorage(QuickFavorites.storageKey) private var stored = ""

    var body: some View {
        LazyVGrid(columns: Array(repeating: GridItem(.fixed(46), spacing: 6), count: 3), spacing: 6) {
            ForEach(QuickFavorites.list(from: stored)) { EmojiKey(emoji: $0, onSend: onSend) }
        }
        .padding(8)
        .background(Palette.cream.opacity(0.96), in: RoundedRectangle(cornerRadius: 18))
        .overlay(RoundedRectangle(cornerRadius: 18).strokeBorder(Palette.wood, lineWidth: 3))
        .shadow(color: Palette.ink.opacity(0.18), radius: 10, y: 6)
        .fixedSize()
        .transition(.scale(scale: 0.85, anchor: .topTrailing).combined(with: .opacity))
    }
}

// MARK: - Na barra lateral

/// Coluna de placar do iPhone com os emojis embaixo dos nomes, fora da lagoa.
/// Os seis ficam sempre à vista; se a coluna não tiver altura (4 ou 5 jogadores
/// em alguns jogos), viram um botão que abre os seis por cima dos nomes.
struct RailWithEmojis<Content: View, Footer: View>: View {
    @Environment(MultipeerManager.self) private var multipeer
    /// O rodapé é só enfeite e pode sair para os emojis caberem.
    var canDropFooter = false
    @ViewBuilder let content: Content
    @ViewBuilder let footer: Footer
    @State private var isOpen = false

    var body: some View {
        if EmojiRail.isShown(multipeer) {
            ViewThatFits(in: .vertical) {
                column(footer: true) { EmojiGrid() }
                if canDropFooter { column(footer: false) { EmojiGrid() } }
                column(footer: true) { toggle }
            }
        } else {
            column(footer: true) { EmptyView() }
        }
    }

    private func column(footer showsFooter: Bool, @ViewBuilder emojis: () -> some View) -> some View {
        VStack(spacing: 6) {
            content
            emojis()
            Spacer(minLength: 0)
            if showsFooter { footer }
        }
    }

    private var toggle: some View {
        Button {
            isOpen.toggle()
        } label: {
            Label("Emojis", systemImage: "face.smiling")
                .font(AppFont.bodyFixed(14, weight: 800))
                .foregroundStyle(isOpen ? Palette.cream : Palette.ink)
                .frame(maxWidth: .infinity, minHeight: 44)
                .background(isOpen ? Palette.ink : .white, in: RoundedRectangle(cornerRadius: 14))
                .overlay(RoundedRectangle(cornerRadius: 14).strokeBorder(Palette.lineStrong, lineWidth: 2))
        }
        .buttonStyle(.plain)
        .overlay(alignment: .bottom) {
            if isOpen {
                EmojiGrid { isOpen = false }
                    .padding(.vertical, 4)
                    .background(Palette.cream, in: RoundedRectangle(cornerRadius: 16))
                    .shadow(color: Palette.ink.opacity(0.18), radius: 8)
                    .fixedSize()
                    .offset(y: -50)
            }
        }
    }
}

enum EmojiRail {
    @MainActor
    static func isShown(_ multipeer: MultipeerManager) -> Bool { multipeer.isInRoom && multipeer.isChatAllowed }

    /// Na sala a coluna alarga um pouco, para caber três emojis de 44 pt.
    @MainActor
    static func width(_ multipeer: MultipeerManager) -> CGFloat { isShown(multipeer) ? 140 : 116 }
}

private struct EmojiGrid: View {
    var onSend: () -> Void = {}
    @AppStorage(QuickFavorites.storageKey) private var stored = ""

    var body: some View {
        LazyVGrid(columns: Array(repeating: GridItem(.fixed(44), spacing: 4), count: 3), spacing: 4) {
            ForEach(QuickFavorites.list(from: stored)) { EmojiKey(emoji: $0, onSend: onSend) }
        }
        .frame(width: 140)
    }
}

/// Os seis emojis em pé, dentro da coluna estreita do chat (Pega-pega e Dança).
struct EmojiColumn: View {
    let onSend: () -> Void
    @AppStorage(QuickFavorites.storageKey) private var stored = ""

    var body: some View {
        VStack(spacing: 4) {
            ForEach(QuickFavorites.list(from: stored)) { EmojiKey(emoji: $0, onSend: onSend) }
        }
    }
}

/// Botão redondo de emojis para as telas sem chat (Batalha e Corrida).
/// Só aparece na sala: sozinho não há quem veja.
struct EmojiButton: View {
    @Environment(MultipeerManager.self) private var multipeer
    var size: CGFloat = 44
    @State private var isOpen = false

    var body: some View {
        if multipeer.isInRoom, multipeer.isChatAllowed {
            Button {
                isOpen.toggle()
            } label: {
                Image(systemName: "face.smiling")
                    .font(.system(size: size * 0.48, weight: .bold))
                    .foregroundStyle(isOpen ? Palette.cream : Palette.ink)
                    .frame(width: size, height: size)
                    .background(isOpen ? Palette.ink : .white, in: Circle())
                    .overlay(Circle().strokeBorder(Palette.line, lineWidth: 3))
            }
            .buttonStyle(.plain)
            .accessibilityLabel(isOpen ? "Fechar emojis" : "Emojis")
            .overlay(alignment: .topTrailing) {
                if isOpen {
                    EmojiPicker { isOpen = false }
                        .offset(y: size + 8)
                }
            }
            .animation(.spring(duration: 0.25), value: isOpen)
        }
    }
}

/// Atalhos do painel de conversa: emojis em cima, frases prontas embaixo.
struct QuickTalkPanel: View {
    @Environment(MultipeerManager.self) private var multipeer
    @Environment(\.verticalSizeClass) private var verticalSizeClass
    @AppStorage(QuickFavorites.storageKey) private var stored = ""
    @State private var isEditing = false

    var body: some View {
        VStack(spacing: 8) {
            if verticalSizeClass == .compact {
                // iPhone deitado: uma fileira só, que rola de lado se não couber.
                // O lápis fica fora da rolagem, sempre à vista.
                HStack(spacing: 4) {
                    ViewThatFits(in: .horizontal) {
                        emojis
                        ScrollView(.horizontal) { emojis }.scrollIndicators(.hidden)
                    }
                    editButton
                }
            } else {
                // iPad: há altura, então quebra em duas linhas e nenhum emoji fica cortado.
                LazyVGrid(columns: [GridItem(.adaptive(minimum: 44), spacing: 4)], spacing: 4) {
                    ForEach(QuickFavorites.list(from: stored)) { EmojiKey(emoji: $0) }
                    editButton
                }
            }
            if verticalSizeClass == .compact {
                // iPhone deitado: uma fileira só, para a conversa não perder altura.
                ScrollView(.horizontal) {
                    HStack(spacing: 8) { phrases(width: 92) }.padding(.bottom, 3)
                }
                .scrollIndicators(.hidden)
            } else {
                LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 8), count: 2), spacing: 8) {
                    phrases(width: nil)
                }
            }
        }
        .sheet(isPresented: $isEditing) { EmojiFavoritesSheet() }
    }

    private var emojis: some View {
        HStack(spacing: 4) {
            ForEach(QuickFavorites.list(from: stored)) { EmojiKey(emoji: $0) }
        }
    }

    private var editButton: some View {
        Button {
            isEditing = true
        } label: {
            Image(systemName: "pencil")
                .font(.system(size: 18, weight: .bold))
                .foregroundStyle(Palette.ink)
        }
        .buttonStyle(EmojiKeyStyle())
        .accessibilityLabel("Trocar meus emojis")
    }

    private func phrases(width: CGFloat?) -> some View {
        ForEach(ChatSidebarView.quickReplies, id: \.self) { reply in
            Button(reply) { multipeer.sendChat(reply) }
                .buttonStyle(QuickReplyStyle())
                .frame(width: width)
        }
    }
}

// MARK: - Balão

/// Balão de fala com o emoji, na cor do sapo.
struct EmojiBubble: View {
    let message: ChatMessage
    let side: CGFloat
    /// Lado do balão onde fica o biquinho, virado para o sapo.
    let tail: Edge

    static func tailLength(_ side: CGFloat) -> CGFloat { side * 0.18 }

    var body: some View {
        let shape = SpeechBubbleShape(tail: tail, length: Self.tailLength(side))
        Text(message.text)
            .font(.system(size: side * 0.58))
            .frame(width: side, height: side)
            .padding(Edge.Set(tail), Self.tailLength(side))
            .background {
                shape.fill(Palette.cream)
                shape.stroke(Color(hex: message.senderColorHex), style: StrokeStyle(lineWidth: max(2.5, side * 0.06), lineJoin: .round))
            }
            .accessibilityHidden(true)
    }
}

private struct SpeechBubbleShape: Shape {
    let tail: Edge
    let length: CGFloat

    func path(in rect: CGRect) -> Path {
        let half = length * 0.9
        // Começa um pouco dentro do corpo, para a união não deixar emenda.
        let inside: CGFloat = 4
        var body = rect
        var points: [CGPoint]
        switch tail {
        case .bottom:
            body.size.height -= length
            points = [CGPoint(x: rect.midX - half, y: body.maxY - inside), CGPoint(x: rect.midX + half, y: body.maxY - inside), CGPoint(x: rect.midX, y: rect.maxY)]
        case .top:
            body.origin.y += length
            body.size.height -= length
            points = [CGPoint(x: rect.midX - half, y: body.minY + inside), CGPoint(x: rect.midX + half, y: body.minY + inside), CGPoint(x: rect.midX, y: rect.minY)]
        case .leading:
            body.origin.x += length
            body.size.width -= length
            points = [CGPoint(x: body.minX + inside, y: rect.midY - half), CGPoint(x: body.minX + inside, y: rect.midY + half), CGPoint(x: rect.minX, y: rect.midY)]
        case .trailing:
            body.size.width -= length
            points = [CGPoint(x: body.maxX - inside, y: rect.midY - half), CGPoint(x: body.maxX - inside, y: rect.midY + half), CGPoint(x: rect.maxX, y: rect.midY)]
        }
        var beak = Path()
        beak.addLines(points)
        beak.closeSubpath()
        return Path(roundedRect: body, cornerRadius: min(body.width, body.height) * 0.36).union(beak)
    }
}

// MARK: - Balões sobre os sapos

/// Emojis da vez por cima da lagoa. Quem não tem sapo visível ali (saiu da dança,
/// está na raia de outro aparelho, só assiste) fala de um canto, com o sapinho ao lado.
struct ReactionLayer: View {
    @Environment(MultipeerManager.self) private var multipeer
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    /// Faixa de cima coberta pelo placar.
    var topInset: CGFloat = 0
    var corner: Alignment = .bottomLeading
    /// Animação do pulo, nas lagoas em que o SwiftUI é que move o sapo.
    var follow: Animation?
    /// Onde está o sapo deste jogador, se ele aparece nesta tela.
    let anchor: (String) -> FrogAnchor?

    var body: some View {
        GeometryReader { geo in
            let side = BubblePlacement.side(forHeight: geo.size.height)
            let spots = multipeer.reactions.map { (message: $0, anchor: $0.senderId.flatMap(anchor)) }
            ZStack {
                // Um balão por sapo: trocar de emoji muda o desenho no mesmo lugar,
                // sem o antigo e o novo aparecerem sobrepostos.
                ForEach(spots.filter { $0.anchor != nil }, id: \.message.senderId) { spot in
                    if let anchor = spot.anchor {
                        bubble(spot.message, over: anchor, side: side, in: geo.size)
                    }
                }
                VStack(alignment: .leading, spacing: 6) {
                    ForEach(spots.filter { $0.anchor == nil }, id: \.message.id) { spot in
                        CornerFrog(message: spot.message, isLocal: spot.message.senderId == multipeer.localPlayerId, side: side)
                            .transition(transition)
                    }
                }
                .padding(.horizontal, 14)
                .padding(.top, topInset + 14)
                .padding(.bottom, 14)
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: corner)
            }
            .animation(.spring(duration: 0.3), value: multipeer.reactions.map(\.id))
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
        .onChange(of: multipeer.reactions.last?.id) { announce() }
    }

    private var transition: AnyTransition {
        reduceMotion ? .opacity : .scale(scale: 0.4).combined(with: .opacity)
    }

    private func bubble(_ message: ChatMessage, over anchor: FrogAnchor, side: CGFloat, in size: CGSize) -> some View {
        let box = CGSize(width: side, height: side + EmojiBubble.tailLength(side))
        let place = BubblePlacement(anchor: anchor, bubble: box, in: size, topInset: topInset)
        return EmojiBubble(message: message, side: side, tail: place.isBelow ? .top : .bottom)
            .transition(transition)
            .position(place.center)
            .animation(follow, value: place.center)
    }

    /// VoiceOver: conta quem mandou e o quê.
    private func announce() {
        guard let last = multipeer.reactions.last, last.senderId != multipeer.localPlayerId,
              let emoji = last.reaction else { return }
        AccessibilityNotification.Announcement("\(last.senderName): \(emoji.spokenName)").post()
    }
}

/// Sapinho com nome e balão, para quem não aparece na lagoa.
private struct CornerFrog: View {
    let message: ChatMessage
    let isLocal: Bool
    let side: CGFloat

    var body: some View {
        HStack(spacing: 2) {
            VStack(spacing: 0) {
                FrogView(colorHex: message.senderColorHex, showsBelly: false)
                    .frame(width: side * 0.8)
                Text(isLocal ? "Você" : message.senderName)
                    .font(AppFont.bodyFixed(12, weight: 800))
                    .foregroundStyle(Palette.cream)
                    .lineLimit(1)
                    .padding(.horizontal, 6)
                    .background(Palette.ink.opacity(0.82), in: Capsule())
                    .frame(maxWidth: side * 1.4)
            }
            EmojiBubble(message: message, side: side * 0.9, tail: .leading)
        }
        .fixedSize()
    }
}

/// Na sala de espera: o balão ao lado do sapo de cada jogador.
struct FrogSpeech: ViewModifier {
    @Environment(MultipeerManager.self) private var multipeer
    @Environment(\.verticalSizeClass) private var verticalSizeClass
    let playerId: String

    func body(content: Content) -> some View {
        content.overlay(alignment: .topTrailing) {
            ZStack {
                if let message = multipeer.reactions.last(where: { $0.senderId == playerId }) {
                    // No iPhone o balão é menor, para não invadir o cartão do vizinho.
                    EmojiBubble(message: message, side: verticalSizeClass == .compact ? 28 : 38, tail: .leading)
                        .fixedSize()
                        .id(message.id)
                        .transition(.opacity)
                }
            }
            .alignmentGuide(.trailing) { $0[.leading] }
            .animation(.easeOut(duration: 0.2), value: multipeer.reactions.map(\.id))
        }
    }
}
