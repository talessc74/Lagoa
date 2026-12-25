import SwiftUI

/// Painel de chat lateral: feed, quick chat e campo de texto.
struct ChatSidebarView: View {
    @Environment(MultipeerManager.self) private var multipeer
    @Environment(\.verticalSizeClass) private var verticalSizeClass
    /// No iPhone o painel abre por cima da lagoa e ganha um botão de fechar.
    var onClose: (() -> Void)? = nil
    @State private var draft = ""
    @FocusState private var inputFocused: Bool

    static let quickReplies = ["Boa!", "Vem cá!", "Cuidado!", "Uau!"]

    var body: some View {
        VStack(spacing: 10) {
            header
            feed
            if multipeer.isChatAllowed {
                // No iPhone deitado o teclado toma meia tela: as frases saem
                // para o topo, com o botão de fechar o teclado, continuar à vista.
                if !(inputFocused && verticalSizeClass == .compact) { quickChat }
                inputBar
            } else {
                Text("A conversa está desligada neste aparelho.")
                    .font(AppFont.body(14, weight: 700))
                    .foregroundStyle(Palette.inkSoft)
                    .multilineTextAlignment(.center)
            }
        }
        .padding(.vertical, 12)
        .padding(.trailing, 12)
        .padding(.leading, onClose == nil ? 4 : 12)
        .background(Palette.cream)
    }

    private var header: some View {
        HStack(spacing: 6) {
            Text("Conversa")
                .font(AppFont.display(22, relativeTo: .title3))
                .foregroundStyle(Palette.ink)
                .lineLimit(1)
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
                LazyVStack(alignment: .leading, spacing: 8) {
                    ForEach(multipeer.messages) { message in
                        ChatBubble(message: message, isMine: isMine(message))
                            .id(message.id)
                    }
                }
                .padding(10)
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            // Tocar ou arrastar nas mensagens também fecha o teclado.
            .scrollDismissesKeyboard(.immediately)
            .onTapGesture { inputFocused = false }
            .background(.white, in: RoundedRectangle(cornerRadius: 20))
            .overlay(RoundedRectangle(cornerRadius: 20).strokeBorder(Palette.line, lineWidth: 3))
            .onChange(of: multipeer.messages.count) {
                guard let last = multipeer.messages.last else { return }
                withAnimation(.easeOut(duration: 0.2)) {
                    proxy.scrollTo(last.id, anchor: .bottom)
                }
            }
        }
    }

    private var quickChat: some View {
        LazyVGrid(columns: [GridItem(.flexible(), spacing: 8), GridItem(.flexible(), spacing: 8)], spacing: 8) {
            ForEach(Self.quickReplies, id: \.self) { reply in
                Button(reply) { multipeer.sendChat(reply) }
                    .buttonStyle(QuickReplyStyle())
            }
        }
    }

    private var inputBar: some View {
        HStack(spacing: 8) {
            TextField("Escreva aqui…", text: $draft)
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

    private var isDraftEmpty: Bool { draft.trimmingCharacters(in: .whitespaces).isEmpty }

    /// Mandou: o teclado fica, para emendar outra mensagem. Campo vazio: fecha.
    private func send() {
        guard !isDraftEmpty else {
            draft = ""
            inputFocused = false
            return
        }
        multipeer.sendChat(draft)
        draft = ""
        inputFocused = true
    }

    private func isMine(_ message: ChatMessage) -> Bool {
        !message.isSystemEvent && message.senderName == multipeer.localName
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

private struct ChatBubble: View {
    let message: ChatMessage
    let isMine: Bool

    var body: some View {
        if message.isSystemEvent {
            Text(message.text)
                .font(AppFont.body(13, weight: 700, relativeTo: .caption))
                .foregroundStyle(Palette.inkMid)
                .multilineTextAlignment(.center)
                .padding(.horizontal, 12)
                .padding(.vertical, 5)
                .background(Palette.sand, in: Capsule())
                .frame(maxWidth: .infinity, alignment: .center)
        } else {
            let tint = Color(hex: message.senderColorHex)
            VStack(alignment: isMine ? .trailing : .leading, spacing: 2) {
                Text(isMine ? "Você" : message.senderName)
                    .font(AppFont.body(13, weight: 800, relativeTo: .caption))
                    .foregroundStyle(Palette.inkMid)
                Text(message.text)
                    .font(AppFont.body(15, weight: 600, relativeTo: .callout))
                    .foregroundStyle(Palette.ink)
                    .padding(.horizontal, 12)
                    .padding(.vertical, 8)
                    .background(
                        tint.opacity(isMine ? 0.28 : 0.18),
                        in: UnevenRoundedRectangle(
                            topLeadingRadius: isMine ? 16 : 4, bottomLeadingRadius: 16,
                            bottomTrailingRadius: 16, topTrailingRadius: isMine ? 4 : 16
                        )
                    )
            }
            .frame(maxWidth: .infinity, alignment: isMine ? .trailing : .leading)
            .accessibilityElement(children: .combine)
        }
    }
}
