import SwiftUI

/// Chat do iPhone deitado: uma coluna estreita ao lado da lagoa.
/// "Conversa" abre o painel completo por cima da lagoa; "Frases" abre as
/// frases prontas ao lado. Onde não há coluna de placar, "Emojis" troca os
/// outros botões pelos seis emojis, sem tapar a lagoa.
/// Mensagem nova de outro jogador aparece num balão por alguns segundos.
struct ChatDockView: View {
    @Environment(MultipeerManager.self) private var multipeer
    @Binding var isPanelOpen: Bool
    /// Falso nas telas em que os emojis já estão na coluna do placar.
    var showsEmojiButton = true

    @State private var showsQuickReplies = false
    @State private var showsEmojis = false
    @State private var seenCount = 0
    @State private var toast: ChatMessage?

    static let width: CGFloat = 60

    var body: some View {
        VStack(spacing: 8) {
            if showsEmojis {
                emojiButton
                EmojiColumn { showsEmojis = false }
            } else {
                DockButton(title: "Conversa", icon: "bubble.left.and.bubble.right.fill", badge: unreadCount) {
                    showsQuickReplies = false
                    showsEmojis = false
                    isPanelOpen = true
                }
                .accessibilityLabel(unreadCount > 0 ? "Abrir conversa, \(unreadCount) novas" : "Abrir conversa")
                if multipeer.isChatAllowed {
                    if showsEmojiButton { emojiButton }
                    DockButton(title: "Frases", icon: "hand.wave.fill", isOn: showsQuickReplies) {
                        showsEmojis = false
                        showsQuickReplies.toggle()
                    }
                    .accessibilityLabel(showsQuickReplies ? "Fechar frases prontas" : "Frases prontas")
                }
            }
            Spacer(minLength: 0)
        }
        .frame(width: Self.width)
        // Frases e balão ficam à esquerda da coluna, por cima da água.
        .overlay(alignment: .topLeading) {
            VStack(alignment: .trailing, spacing: 8) {
                if showsQuickReplies { quickReplies }
                if let toast, !isPanelOpen { toastBubble(toast) }
            }
            .fixedSize()
            .alignmentGuide(.leading) { $0.width + 8 }
            .animation(.spring(duration: 0.25), value: showsQuickReplies)
            .animation(.easeOut(duration: 0.2), value: toast?.id)
        }
        .onAppear { seenCount = multipeer.messages.count }
        .onChange(of: isPanelOpen) { if isPanelOpen { markAllSeen() } }
        .onChange(of: multipeer.messages.count) {
            if isPanelOpen {
                markAllSeen()
            } else if let last = multipeer.messages.last, isNews(last) {
                toast = last
            }
        }
        .task(id: toast?.id) {
            guard toast != nil else { return }
            try? await Task.sleep(for: .seconds(3.5))
            if !Task.isCancelled { toast = nil }
        }
    }

    private var emojiButton: some View {
        DockButton(title: "Emojis", icon: "face.smiling", isOn: showsEmojis) {
            showsQuickReplies = false
            showsEmojis.toggle()
        }
        .accessibilityLabel(showsEmojis ? "Fechar emojis" : "Emojis")
    }

    private var unreadCount: Int {
        guard !isPanelOpen else { return 0 }
        return multipeer.messages.dropFirst(seenCount).filter(isNews).count
    }

    /// O emoji já aparece sobre o sapo: não repete no aviso nem conta como nova.
    private func isNews(_ message: ChatMessage) -> Bool {
        !message.isSystemEvent && message.reaction == nil && !isMine(message)
    }

    private var quickReplies: some View {
        VStack(spacing: 8) {
            ForEach(ChatSidebarView.quickReplies, id: \.self) { reply in
                Button(reply) {
                    multipeer.sendChat(reply)
                    showsQuickReplies = false
                }
                .buttonStyle(QuickReplyStyle())
            }
        }
        .frame(width: 128)
        .padding(8)
        .background(Palette.cream.opacity(0.96), in: RoundedRectangle(cornerRadius: 18))
        .overlay(RoundedRectangle(cornerRadius: 18).strokeBorder(Palette.wood, lineWidth: 3))
        .shadow(color: Palette.ink.opacity(0.18), radius: 10, y: 6)
        .transition(.scale(scale: 0.85, anchor: .topTrailing).combined(with: .opacity))
    }

    private func toastBubble(_ message: ChatMessage) -> some View {
        Button {
            isPanelOpen = true
        } label: {
            VStack(alignment: .leading, spacing: 1) {
                Text(message.senderName)
                    .font(AppFont.bodyFixed(12, weight: 800))
                    .foregroundStyle(Palette.inkMid)
                Text(message.text)
                    .font(AppFont.bodyFixed(15, weight: 700))
                    .foregroundStyle(Palette.ink)
                    .lineLimit(2)
            }
            .frame(maxWidth: 200, alignment: .leading)
            .padding(.horizontal, 12)
            .padding(.vertical, 8)
            .background(Palette.cream.opacity(0.96), in: RoundedRectangle(cornerRadius: 16))
            .overlay(RoundedRectangle(cornerRadius: 16).strokeBorder(Color(hex: message.senderColorHex), lineWidth: 3))
            .shadow(color: Palette.ink.opacity(0.18), radius: 8, y: 4)
        }
        .buttonStyle(.plain)
        .transition(.move(edge: .trailing).combined(with: .opacity))
        .accessibilityLabel("\(message.senderName) disse: \(message.text). Abrir conversa")
    }

    private func markAllSeen() { seenCount = multipeer.messages.count }

    private func isMine(_ message: ChatMessage) -> Bool {
        message.senderName == multipeer.localName
    }
}

private struct DockButton: View {
    let title: String
    let icon: String
    var badge = 0
    var isOn = false
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            VStack(spacing: 2) {
                Image(systemName: icon)
                    .font(.system(size: 19, weight: .bold))
                Text(title)
                    .font(AppFont.bodyFixed(11, weight: 800))
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
            }
            .foregroundStyle(isOn ? Palette.cream : Palette.ink)
            .frame(width: ChatDockView.width, height: 56)
            .background(isOn ? Palette.ink : .white, in: RoundedRectangle(cornerRadius: 16))
            .overlay(RoundedRectangle(cornerRadius: 16).strokeBorder(Palette.lineStrong, lineWidth: 2))
            .background(RoundedRectangle(cornerRadius: 16).fill(Palette.line).offset(y: 3))
            .overlay(alignment: .topTrailing) {
                if badge > 0 {
                    Text(badge > 9 ? "9+" : "\(badge)")
                        .font(AppFont.bodyFixed(12, weight: 800))
                        .foregroundStyle(.white)
                        .frame(minWidth: 22, minHeight: 22)
                        .padding(.horizontal, 2)
                        .background(Palette.actionStrong, in: Capsule())
                        .overlay(Capsule().stroke(Palette.cream, lineWidth: 2))
                        .offset(x: 6, y: -6)
                        .transition(.scale.combined(with: .opacity))
                }
            }
            .animation(.spring(duration: 0.25), value: badge)
        }
        .buttonStyle(.plain)
    }
}
