import SwiftUI

/// Painel de chat lateral: feed, quick chat e campo de texto.
struct ChatSidebarView: View {
    @Environment(MultipeerManager.self) private var multipeer
    @State private var draft = ""
    @FocusState private var inputFocused: Bool

    static let quickReplies = ["Boa!", "Vem cá!", "Cuidado!", "Uau!"]

    var body: some View {
        VStack(spacing: 8) {
            feed
            quickChat
            inputBar
        }
        .padding(10)
        .background(.ultraThinMaterial)
    }

    private var feed: some View {
        ScrollViewReader { proxy in
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 6) {
                    ForEach(multipeer.messages) { message in
                        ChatBubble(message: message, isMine: isMine(message))
                            .id(message.id)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .onChange(of: multipeer.messages.count) {
                guard let last = multipeer.messages.last else { return }
                withAnimation(.easeOut(duration: 0.2)) {
                    proxy.scrollTo(last.id, anchor: .bottom)
                }
            }
        }
    }

    private var quickChat: some View {
        HStack(spacing: 6) {
            ForEach(Self.quickReplies, id: \.self) { reply in
                Button(reply) { multipeer.sendChat(reply) }
                    .buttonStyle(.bordered)
                    .controlSize(.small)
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
            }
        }
        .frame(maxWidth: .infinity)
    }

    private var inputBar: some View {
        HStack(spacing: 6) {
            TextField("Mensagem", text: $draft)
                .textFieldStyle(.roundedBorder)
                .focused($inputFocused)
                .submitLabel(.send)
                .onSubmit(send)
                .onChange(of: draft) {
                    if draft.count > ChatMessage.maxLength {
                        draft = String(draft.prefix(ChatMessage.maxLength))
                    }
                }
            Button(action: send) {
                Image(systemName: "paperplane.fill")
            }
            .buttonStyle(.borderedProminent)
            .disabled(draft.trimmingCharacters(in: .whitespaces).isEmpty)
            .accessibilityLabel("Enviar mensagem")
        }
    }

    private func send() {
        multipeer.sendChat(draft)
        draft = ""
        inputFocused = true
    }

    private func isMine(_ message: ChatMessage) -> Bool {
        !message.isSystemEvent && message.senderName == multipeer.localName
    }
}

private struct ChatBubble: View {
    let message: ChatMessage
    let isMine: Bool

    var body: some View {
        if message.isSystemEvent {
            Text(message.text)
                .font(.caption)
                .italic()
                .foregroundStyle(.secondary)
                .frame(maxWidth: .infinity, alignment: .center)
        } else {
            VStack(alignment: .leading, spacing: 2) {
                Text(isMine ? "Você" : message.senderName)
                    .font(.caption2.weight(.bold))
                    .foregroundStyle(Color(hex: message.senderColorHex))
                Text(message.text)
                    .font(.callout)
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 6)
            .background(
                Color(hex: message.senderColorHex).opacity(isMine ? 0.25 : 0.15),
                in: RoundedRectangle(cornerRadius: 12)
            )
            .frame(maxWidth: .infinity, alignment: isMine ? .trailing : .leading)
            .accessibilityElement(children: .combine)
        }
    }
}
