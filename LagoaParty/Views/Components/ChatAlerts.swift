import SwiftUI

/// Aviso de mensagem nova, para quem está com a conversa fechada.
struct ChatToast: View {
    @Environment(MultipeerManager.self) private var multipeer
    let message: ChatMessage
    let onOpen: () -> Void

    var body: some View {
        Button(action: onOpen) {
            HStack(spacing: 8) {
                FrogView(look: multipeer.look(of: message), showsBelly: false).frame(width: 30)
                VStack(alignment: .leading, spacing: 1) {
                    Text(message.senderName)
                        .font(AppFont.bodyFixed(12, weight: 800))
                        .foregroundStyle(Palette.inkMid)
                        .lineLimit(1)
                    if let sticker = message.sticker {
                        ChatStickerView(sticker: sticker, colorHex: message.senderColorHex).frame(width: 52, height: 52)
                    } else {
                        Text(message.text)
                            .font(AppFont.bodyFixed(15, weight: 700))
                            .foregroundStyle(Palette.ink)
                            .multilineTextAlignment(.leading)
                            .lineLimit(2)
                    }
                }
            }
            .frame(maxWidth: 220, alignment: .leading)
            .padding(.horizontal, 12)
            .padding(.vertical, 8)
            .background(Palette.cream.opacity(0.96), in: RoundedRectangle(cornerRadius: 16))
            .overlay(RoundedRectangle(cornerRadius: 16).strokeBorder(Color(hex: message.senderColorHex), lineWidth: 3))
            .shadow(color: Palette.ink.opacity(0.18), radius: 8, y: 4)
        }
        .buttonStyle(.plain)
        .accessibilityLabel("\(message.senderName) disse: \(message.text). Abrir conversa")
    }
}

/// Guarda a mensagem nova por alguns segundos. Some antes se a conversa for aberta.
struct ChatToastKeeper: ViewModifier {
    @Environment(MultipeerManager.self) private var multipeer
    @Binding var toast: ChatMessage?

    static let duration: Duration = .seconds(3.5)

    func body(content: Content) -> some View {
        let newest = multipeer.unreadMessages.last
        content
            .onChange(of: newest?.id) { toast = newest }
            .task(id: toast?.id) {
                guard toast != nil else { return }
                try? await Task.sleep(for: Self.duration)
                if !Task.isCancelled { toast = nil }
            }
    }
}

/// Número de mensagens novas, no canto do botão da conversa.
struct UnreadBadge: View {
    let count: Int

    var body: some View {
        if count > 0 {
            Text(count > 9 ? "9+" : "\(count)")
                .font(AppFont.bodyFixed(12, weight: 800))
                .foregroundStyle(.white)
                .frame(minWidth: 22, minHeight: 22)
                .padding(.horizontal, 2)
                .background(Palette.actionStrong, in: Capsule())
                .overlay(Capsule().stroke(Palette.cream, lineWidth: 2))
                .offset(x: 6, y: -6)
                .transition(.scale.combined(with: .opacity))
                .accessibilityHidden(true)
        }
    }
}

extension EnvironmentValues {
    /// Abre a conversa por cima do jogo (ver `RoomArenaFrame`).
    @Entry var openChat: () -> Void = {}
}

/// Diz à moldura da partida que o jogo usa o botão redondo da conversa, e a que
/// distância do topo o aviso de mensagem nova aparece. `nil`: o jogo não usa.
struct ChatButtonToastTop: PreferenceKey {
    static let defaultValue: CGFloat? = nil
    static func reduce(value: inout CGFloat?, nextValue: () -> CGFloat?) { value = value ?? nextValue() }
}

/// Botão redondo da conversa para as telas sem painel (Batalha e Corrida).
struct ChatButton: View {
    @Environment(MultipeerManager.self) private var multipeer
    @Environment(\.openChat) private var openChat
    var size: CGFloat = 44
    /// O aviso fica no canto esquerdo; cada tela diz a altura em que ele não tapa nada de tocar.
    var toastTop: CGFloat = 8

    var body: some View {
        if multipeer.showsRoom {
            let unread = multipeer.unreadMessages.count
            Button(action: openChat) {
                Image(systemName: "bubble.left.and.bubble.right.fill")
                    .font(.system(size: size * 0.38, weight: .bold))
                    .foregroundStyle(Palette.ink)
                    .frame(width: size, height: size)
                    .background(.white, in: Circle())
                    .overlay(Circle().strokeBorder(Palette.line, lineWidth: 3))
                    .overlay(alignment: .topTrailing) { UnreadBadge(count: unread) }
            }
            .buttonStyle(.plain)
            .animation(.spring(duration: 0.25), value: unread)
            .accessibilityLabel(unread > 0 ? "Abrir conversa, \(unread) novas" : "Abrir conversa")
            .preference(key: ChatButtonToastTop.self, value: toastTop)
        }
    }
}

/// Painel e aviso da conversa por cima dos jogos que usam `ChatButton`.
struct ChatOverArena: ViewModifier {
    @Environment(MultipeerManager.self) private var multipeer
    @State private var isOpen = false
    @State private var toastTop: CGFloat?
    @State private var toast: ChatMessage?

    func body(content: Content) -> some View {
        content
            .environment(\.openChat) { isOpen = true }
            .onPreferenceChange(ChatButtonToastTop.self) { toastTop = $0 }
            .overlay {
                if let toastTop, multipeer.showsRoom {
                    GeometryReader { geo in
                        ZStack(alignment: .trailing) {
                            if isOpen {
                                ChatSidebarView(onClose: { isOpen = false })
                                    .frame(width: min(360, max(280, geo.size.width * 0.36)))
                                    .background(Palette.cream, in: RoundedRectangle(cornerRadius: 24))
                                    .overlay(RoundedRectangle(cornerRadius: 24).strokeBorder(Palette.wood, lineWidth: 4))
                                    .clipShape(RoundedRectangle(cornerRadius: 24))
                                    .shadow(color: Palette.ink.opacity(0.25), radius: 16, x: -4)
                                    .padding(6)
                                    .transition(.move(edge: .trailing).combined(with: .opacity))
                            } else if let toast {
                                ChatToast(message: toast) { isOpen = true }
                                    .padding(.top, toastTop)
                                    .padding(.leading, 8)
                                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
                                    .transition(.move(edge: .top).combined(with: .opacity))
                            }
                        }
                        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .trailing)
                    }
                }
            }
            .modifier(ChatToastKeeper(toast: $toast))
            .animation(.spring(duration: 0.3), value: isOpen)
            .animation(.easeOut(duration: 0.2), value: toast?.id)
    }
}
