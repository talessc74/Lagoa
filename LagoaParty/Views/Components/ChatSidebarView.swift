import SwiftUI

/// Painel de chat lateral: feed, quick chat e campo de texto.
struct ChatSidebarView: View {
    @Environment(MultipeerManager.self) private var multipeer
    @State private var draft = ""
    @FocusState private var inputFocused: Bool

    static let quickReplies = ["Boa!", "Vem cá!", "Cuidado!", "Uau!"]

    var body: some View {
        VStack(spacing: 10) {
            header
            feed
            quickChat
            inputBar
        }
        .padding(.vertical, 12)
        .padding(.trailing, 12)
        .padding(.leading, 4)
        .background(Palette.cream)
    }

    private var header: some View {
        HStack {
            Text("Conversa")
                .font(AppFont.display(22, relativeTo: .title3))
                .foregroundStyle(Palette.ink)
                .accessibilityAddTraits(.isHeader)
            Spacer(minLength: 4)
            HStack(spacing: 3) {
                ForEach(multipeer.roster) { player in
                    Circle().fill(Color(hex: player.colorHex)).frame(width: 10, height: 10)
                }
                Text("\(multipeer.roster.count) na lagoa")
                    .font(AppFont.body(13, weight: 800, relativeTo: .caption))
                    .foregroundStyle(Palette.inkSoft)
                    .padding(.leading, 3)
            }
            .accessibilityElement(children: .combine)
        }
        .padding(.horizontal, 4)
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

    private func send() {
        multipeer.sendChat(draft)
        draft = ""
        inputFocused = true
    }

    private func isMine(_ message: ChatMessage) -> Bool {
        !message.isSystemEvent && message.senderName == multipeer.localName
    }
}

private struct QuickReplyStyle: ButtonStyle {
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
