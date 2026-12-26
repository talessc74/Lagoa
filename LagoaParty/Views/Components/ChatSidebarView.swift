import SwiftUI

/// Painel da conversa: balões, atalhos, figurinhas e campo de texto.
struct ChatSidebarView: View {
    @Environment(MultipeerManager.self) private var multipeer
    @Environment(\.verticalSizeClass) private var verticalSizeClass
    @Environment(\.scenePhase) private var scenePhase
    /// No iPhone o painel abre por cima da lagoa e ganha um botão de fechar.
    var onClose: (() -> Void)? = nil
    /// Falso quando uma tela cheia está por cima do painel: aí ninguém está vendo.
    var isOnScreen = true
    @State private var draft = ""
    @State private var showsStickers = false
    /// Balão com a escolha de reação aberta.
    @State private var pickingId: UUID?
    /// Quantas mensagens a lista mostra. As mais antigas entram pelo botão do topo.
    @State private var shownCount = Self.page
    @State private var feedHeight: CGFloat = 0
    @FocusState private var inputFocused: Bool

    private static let page = 60

    static let quickReplies = ["Boa!", "Vem cá!", "Cuidado!", "Uau!"]

    var body: some View {
        VStack(spacing: isTight ? 6 : 10) {
            if !isTight { header }
            feed.overlay(alignment: .bottom) {
                // Por cima da lista: com o teclado aberto no iPhone não sobra altura.
                if multipeer.isSlowedDown {
                    Text("Calma, sapinho! Espera um pouquinho.")
                        .font(AppFont.body(14, weight: 800))
                        .foregroundStyle(Palette.cream)
                        .multilineTextAlignment(.center)
                        .minimumScaleFactor(0.8)
                        .padding(.horizontal, 14)
                        .padding(.vertical, 6)
                        .background(Palette.actionStrong, in: RoundedRectangle(cornerRadius: 14))
                        .padding(8)
                        .transition(.opacity)
                }
            }
            if multipeer.isChatAllowed {
                if showsStickers {
                    StickerTray(colorHex: multipeer.localColorHex) {
                        if multipeer.sendSticker($0) { showsStickers = false }
                    }
                } else if !isTight {
                    quickChat
                }
                inputBar
            } else {
                Text("A conversa está desligada neste aparelho.")
                    .font(AppFont.body(14, weight: 700))
                    .foregroundStyle(Palette.inkSoft)
                    .multilineTextAlignment(.center)
            }
        }
        .padding(.vertical, isTight ? 6 : 12)
        .padding(.trailing, 12)
        .padding(.leading, onClose == nil ? 4 : 12)
        .background(Palette.cream)
        .animation(.easeOut(duration: 0.2), value: multipeer.isSlowedDown)
        .animation(.easeOut(duration: 0.2), value: showsStickers)
        // "Visto" vale para o que apareceu aqui com o app aberto.
        .onChange(of: isWatching ? multipeer.messages.count : -1, initial: true) {
            if isWatching { multipeer.markAllSeen() }
        }
        .onChange(of: inputFocused) { if inputFocused { showsStickers = false } }
        .onChange(of: draft) { multipeer.draftChanged(isEmpty: isDraftEmpty) }
        .onDisappear { multipeer.draftChanged(isEmpty: true) }
    }

    /// No iPhone deitado o teclado toma meia tela: título e frases saem, para as
    /// mensagens caberem. O botão de fechar o teclado passa para perto do campo.
    private var isTight: Bool { inputFocused && verticalSizeClass == .compact }

    private var isWatching: Bool { isOnScreen && scenePhase == .active }

    private var header: some View {
        HStack(spacing: 6) {
            Text("Conversa")
                .font(AppFont.display(22, relativeTo: .title3))
                .foregroundStyle(Palette.ink)
                .lineLimit(1)
                .minimumScaleFactor(0.8)
                .layoutPriority(1)
                .accessibilityAddTraits(.isHeader)
            Spacer(minLength: 4)
            if inputFocused {
                // Toma o lugar da contagem, que não caberia junto em painel estreito.
                headerButton("Fechar teclado", icon: "keyboard.chevron.compact.down") { inputFocused = false }
            } else {
                // Em painel estreito fica só a contagem, para nada vazar da borda.
                ViewThatFits(in: .horizontal) {
                    roster(showsLabel: true)
                    roster(showsLabel: false)
                    // Com 5 na sala as bolinhas tomavam o lugar do título.
                    Label("\(multipeer.roster.count)", systemImage: "person.2.fill")
                        .font(AppFont.body(13, weight: 800, relativeTo: .caption))
                        .foregroundStyle(Palette.inkSoft)
                        .fixedSize()
                        .accessibilityLabel("\(multipeer.roster.count) na lagoa")
                }
                .accessibilityElement(children: .combine)
            }
            if let onClose {
                headerButton("Fechar conversa", icon: "xmark", action: onClose)
            }
        }
        .padding(.horizontal, 4)
    }

    private func headerButton(_ label: String, icon: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: icon)
                .font(.system(size: 16, weight: .heavy))
                .foregroundStyle(Palette.ink)
                .frame(width: 44, height: 44)
                .background(.white, in: Circle())
                .overlay(Circle().strokeBorder(Palette.lineStrong, lineWidth: 2))
        }
        .buttonStyle(.plain)
        .accessibilityLabel(label)
    }

    private func roster(showsLabel: Bool) -> some View {
        HStack(spacing: 3) {
            ForEach(multipeer.roster) { player in
                Circle().fill(Color(hex: player.colorHex)).frame(width: 10, height: 10)
            }
            Text(showsLabel ? "\(multipeer.roster.count) na lagoa" : "\(multipeer.roster.count)")
                .font(AppFont.body(13, weight: 800, relativeTo: .caption))
                .foregroundStyle(Palette.inkSoft)
                .lineLimit(1)
                .fixedSize()
                .padding(.leading, 3)
        }
        .accessibilityLabel("\(multipeer.roster.count) na lagoa")
    }

    private var feed: some View {
        ScrollViewReader { proxy in
            ScrollView {
                let rows = ChatLayout.rows(for: multipeer.messages, localPlayerId: multipeer.localPlayerId)
                let lastMine = rows.last { $0.isMine && $0.message.reaction == nil }?.id
                // Sem LazyVStack: ela estima a altura das linhas, e a lista parava antes do fim.
                VStack(alignment: .leading, spacing: 0) {
                    if rows.count > shownCount {
                        Button("Ver mensagens antigas") {
                            let reading = rows.suffix(shownCount).first?.id
                            shownCount += Self.page
                            // As antigas entram por cima: volta para a mensagem que já estava no topo.
                            Task { if let reading { proxy.scrollTo(reading, anchor: .top) } }
                        }
                            .font(AppFont.body(13, weight: 800, relativeTo: .caption))
                            .foregroundStyle(Palette.inkMid)
                            .frame(maxWidth: .infinity, minHeight: 44)
                            .buttonStyle(.plain)
                    }
                    ForEach(rows.suffix(shownCount)) { row in
                        ChatRowView(row: row, showsDelivery: row.id == lastMine, isPicking: row.id == pickingId) {
                            // Com o teclado aberto, o toque no balão só fecha o teclado.
                            if inputFocused {
                                inputFocused = false
                                pickingId = nil
                                return
                            }
                            guard multipeer.isChatAllowed else { return }
                            pickingId = pickingId == row.id ? nil : row.id
                        }
                    }
                    TypingRow()
                    // A folga de baixo faz parte do fim, para o último balão não encostar na borda.
                    Color.clear.frame(height: 10).id(Self.feedEnd)
                }
                .padding(.horizontal, 10)
                .animation(.spring(duration: 0.25), value: pickingId)
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            // Tocar ou arrastar nas mensagens também fecha o teclado.
            .scrollDismissesKeyboard(.immediately)
            .onTapGesture {
                inputFocused = false
                pickingId = nil
            }
            .defaultScrollAnchor(.bottom)
            // Rola por dentro da borda, sem passar por cima dela.
            .clipShape(RoundedRectangle(cornerRadius: 17))
            .padding(3)
            .background(.white, in: RoundedRectangle(cornerRadius: 20))
            .overlay(RoundedRectangle(cornerRadius: 20).strokeBorder(Palette.line, lineWidth: 3))
            .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { feedHeight = $0 }
            // Mensagem nova, alguém escrevendo ou lista mudando de altura (o teclado abre aos
            // poucos): desce até o fim, e confere de novo quando a animação acaba.
            .task(id: FeedMoment(lastId: multipeer.messages.last?.id, isTyping: !multipeer.typingPlayers.isEmpty, height: feedHeight)) {
                withAnimation(.easeOut(duration: 0.2)) { proxy.scrollTo(Self.feedEnd, anchor: .bottom) }
                try? await Task.sleep(for: .seconds(0.4))
                if !Task.isCancelled { proxy.scrollTo(Self.feedEnd, anchor: .bottom) }
            }
        }
    }

    private static let feedEnd = "fim"

    /// O que faz a lista descer até o fim quando muda.
    private struct FeedMoment: Equatable {
        let lastId: UUID?
        let isTyping: Bool
        let height: CGFloat
    }

    private var quickChat: some View { QuickTalkPanel() }

    private var inputBar: some View {
        HStack(spacing: 8) {
            if isTight {
                headerButton("Fechar teclado", icon: "keyboard.chevron.compact.down") { inputFocused = false }
            } else {
                stickerButton
            }
            TextField("Escreva", text: $draft)
                .font(AppFont.body(15, weight: 600))
                .foregroundStyle(Palette.ink)
                .padding(.horizontal, 12)
                .frame(minHeight: 44)
                .background(.white, in: RoundedRectangle(cornerRadius: 14))
                .overlay(RoundedRectangle(cornerRadius: 14).strokeBorder(Palette.lineStrong, lineWidth: 2))
                .focused($inputFocused)
                .submitLabel(.send)
                .onSubmit(send)
                .onChange(of: draft) {
                    if draft.count > ChatMessage.maxLength {
                        draft = String(draft.prefix(ChatMessage.maxLength))
                    }
                }
                .accessibilityLabel("Mensagem")
            Button(action: send) {
                Image(systemName: "arrow.right")
                    .font(.system(size: 20, weight: .heavy))
                    .foregroundStyle(.white)
                    .frame(width: 46, height: 46)
                    .background(Palette.action, in: Circle())
                    .background(Circle().fill(Palette.actionShadow).offset(y: 3))
            }
            .buttonStyle(.plain)
            .disabled(isDraftEmpty)
            .opacity(isDraftEmpty ? 0.5 : 1)
            .accessibilityLabel("Enviar mensagem")
        }
    }

    private var stickerButton: some View {
        Button {
            inputFocused = false
            showsStickers.toggle()
        } label: {
            FrogView(look: multipeer.localPlayer.look, showsBelly: false)
                .frame(width: 28)
                .frame(width: 44, height: 44)
                .background(showsStickers ? Palette.lineStrong : .white, in: Circle())
                .overlay(Circle().strokeBorder(Palette.lineStrong, lineWidth: 2))
        }
        .buttonStyle(.plain)
        .accessibilityLabel(showsStickers ? "Fechar figurinhas" : "Figurinhas")
    }

    private var isDraftEmpty: Bool { draft.trimmingCharacters(in: .whitespaces).isEmpty }

    /// Mandou: o teclado fica, para emendar outra mensagem. Campo vazio: fecha.
    private func send() {
        guard !isDraftEmpty else {
            draft = ""
            inputFocused = false
            return
        }
        // Se o sapinho mandou demais, o texto fica no campo para tentar de novo.
        if multipeer.sendChat(draft) { draft = "" }
        inputFocused = true
    }
}

struct QuickReplyStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(AppFont.body(16, weight: 800))
            .foregroundStyle(Palette.ink)
            .lineLimit(1)
            .minimumScaleFactor(0.7)
            .frame(maxWidth: .infinity, minHeight: 44)
            .background(configuration.isPressed ? Palette.sand : .white, in: RoundedRectangle(cornerRadius: 14))
            .overlay(RoundedRectangle(cornerRadius: 14).strokeBorder(Palette.lineStrong, lineWidth: 2))
            .background(RoundedRectangle(cornerRadius: 14).fill(Palette.line).offset(y: configuration.isPressed ? 0 : 3))
            .offset(y: configuration.isPressed ? 3 : 0)
    }
}
