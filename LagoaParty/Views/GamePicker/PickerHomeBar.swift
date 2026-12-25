import SwiftUI

/// Barra de cima da tela inicial: o sapo de quem joga, o título e as salas.
struct PickerHomeBar: View {
    let compact: Bool
    let onEditFrog: () -> Void
    let onCreateRoom: () -> Void
    let onJoinRoom: () -> Void
    /// Nil esconde o botão (jogo online desligado).
    var onPlayOnline: (() -> Void)?

    @AppStorage("playerName") private var playerName = ""
    @AppStorage("frogColor") private var frogColor = FrogColor.esmeralda
    @AppStorage("frogAccessory") private var frogAccessory: FrogAccessory?

    private var height: CGFloat { compact ? 44 : 60 }

    var body: some View {
        HStack(spacing: compact ? 10 : 18) {
            frogChip
            VStack(alignment: .leading, spacing: 0) {
                Text("Escolha o jogo")
                    .font(AppFont.display(compact ? 21 : 34, relativeTo: .title))
                    .accessibilityAddTraits(.isHeader)
                // Commit do build, para conferir se o aparelho está com a versão certa.
                Text("Lagoa Party · versão \(AppVersion.commit)")
                    .font(AppFont.body(13, weight: 600, relativeTo: .caption))
                    .foregroundStyle(Palette.inkSoft)
            }
            .lineLimit(1)
            .minimumScaleFactor(0.7)
            .layoutPriority(1)
            Spacer(minLength: 0)
            roomButton("Criar sala", action: onCreateRoom)
            roomButton("Entrar em sala", action: onJoinRoom)
            if let onPlayOnline { roomButton("Jogar online", action: onPlayOnline) }
        }
    }

    private var frogChip: some View {
        let name = playerName.trimmingCharacters(in: .whitespacesAndNewlines)
        return Button(action: onEditFrog) {
            HStack(spacing: 8) {
                FrogView(look: FrogLook(colorHex: frogColor.hex, accessory: frogAccessory)).frame(width: compact ? 32 : 46)
                Text(name.isEmpty ? "Seu sapo" : name)
                    .font(AppFont.body(compact ? 15 : 20, weight: 800))
                    .lineLimit(1)
                Image(systemName: "pencil")
                    .font(.system(size: compact ? 13 : 17, weight: .heavy))
                    .foregroundStyle(Palette.actionDark)
            }
            .padding(.horizontal, compact ? 10 : 16)
            .frame(minHeight: height)
            .background(.white, in: Capsule())
            .overlay(Capsule().strokeBorder(Palette.lineStrong, lineWidth: 2))
            .contentShape(Capsule())
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(name.isEmpty ? "Seu sapo" : "Seu sapo, \(name)")
        .accessibilityHint("Muda o nome, a cor, o enfeite, o som e a vibração")
        .accessibilityAddTraits(.isButton)
        .accessibilityAction { onEditFrog() }
    }

    private func roomButton(_ title: String, action: @escaping () -> Void) -> some View {
        Button(title, action: action)
            .buttonStyle(ToyButtonStyle(kind: .secondary, height: height, fontSize: compact ? 16 : 22))
            .fixedSize(horizontal: true, vertical: false)
    }
}
