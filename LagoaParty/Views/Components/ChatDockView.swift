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
        // Atrás do painel aberto, uma pontinha dos botões sobrava no canto arredondado.
        .opacity(isPanelOpen ? 0 : 1)
        // Frases e balão ficam à esquerda da coluna, por cima da água.
        .overlay(alignment: .topLeading) {
            VStack(alignment: .trailing, spacing: 8) {
                if showsQuickReplies { quickReplies }
                if let toast, !isPanelOpen {
                    ChatToast(message: toast) { isPanelOpen = true }
                        .transition(.move(edge: .trailing).combined(with: .opacity))
                }
            }
            .fixedSize()
            .alignmentGuide(.leading) { $0.width + 8 }
            .animation(.spring(duration: 0.25), value: showsQuickReplies)
            .animation(.easeOut(duration: 0.2), value: toast?.id)
        }
        .modifier(ChatToastKeeper(toast: $toast))
    }

    private var emojiButton: some View {
        DockButton(title: "Emojis", icon: "face.smiling", isOn: showsEmojis) {
            showsQuickReplies = false
            showsEmojis.toggle()
        }
        .accessibilityLabel(showsEmojis ? "Fechar emojis" : "Emojis")
    }

    private var unreadCount: Int { multipeer.unreadMessages.count }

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
            .overlay(alignment: .topTrailing) { UnreadBadge(count: badge) }
            .animation(.spring(duration: 0.25), value: badge)
        }
        .buttonStyle(.plain)
    }
}
