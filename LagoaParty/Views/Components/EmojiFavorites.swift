import SwiftUI

/// Escolha dos seis emojis do acesso rápido: toque num lugar e depois no emoji.
struct EmojiFavoritesEditor: View {
    @AppStorage(QuickFavorites.storageKey) private var stored = ""
    @State private var slot = 0
    /// Falso quando a folha já tem o título.
    var showsTitle = true

    private var favorites: [QuickEmoji] { QuickFavorites.list(from: stored) }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            // O botão fica em cima para não sumir na borda de baixo do iPhone.
            HStack {
                if showsTitle { Text("Meus emojis").font(AppFont.body(15, weight: 800)) }
                Spacer(minLength: 0)
                Button("Voltar ao padrão") {
                    stored = ""
                    slot = 0
                }
                .font(AppFont.body(15, weight: 800))
                .foregroundStyle(Palette.actionDark)
                .frame(minHeight: 44)
                .disabled(favorites == QuickFavorites.standard)
                .opacity(favorites == QuickFavorites.standard ? 0.4 : 1)
            }
            Text("Toque num lugar e depois no emoji que vai nele.")
                .font(AppFont.body(14, weight: 600))
                .foregroundStyle(Palette.inkSoft)
            HStack(spacing: 6) {
                ForEach(Array(favorites.enumerated()), id: \.offset) { index, emoji in
                    key(emoji, selected: index == slot) { slot = index }
                        .accessibilityLabel("Lugar \(index + 1): \(emoji.spokenName)")
                }
            }
            LazyVGrid(columns: [GridItem(.adaptive(minimum: 44), spacing: 6)], spacing: 6) {
                ForEach(QuickEmoji.allCases) { emoji in
                    key(emoji, selected: false) { choose(emoji) }
                        .opacity(favorites.contains(emoji) ? 0.4 : 1)
                        .accessibilityLabel(emoji.spokenName)
                }
            }
            .padding(8)
            .background(Palette.sand.opacity(0.5), in: RoundedRectangle(cornerRadius: 16))
        }
    }

    private func choose(_ emoji: QuickEmoji) {
        stored = QuickFavorites.stored(QuickFavorites.placing(emoji, at: slot, in: favorites))
        slot = (slot + 1) % QuickFavorites.standard.count
    }

    private func key(_ emoji: QuickEmoji, selected: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(emoji.symbol)
                .font(.system(size: 26))
                .frame(width: 44, height: 44)
                .background(.white, in: RoundedRectangle(cornerRadius: 14))
                .overlay(RoundedRectangle(cornerRadius: 14).strokeBorder(selected ? Palette.ink : Palette.lineStrong, lineWidth: selected ? 4 : 2))
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(selected ? .isSelected : [])
    }
}
