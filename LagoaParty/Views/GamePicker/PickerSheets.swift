import SwiftUI

/// Regras do jogo escolhido, uma linha por regra.
struct HowToPlaySheet: View {
    let info: GameInfo

    var body: some View {
        PickerSheet(title: "Como jogar", subtitle: info.title, done: "Entendi") {
            LazyVGrid(columns: [GridItem(.adaptive(minimum: 290), spacing: 20, alignment: .topLeading)], alignment: .leading, spacing: 16) {
                ForEach(info.rules, id: \.title) { rule in
                    row(rule)
                }
            }
        }
    }

    private func row(_ rule: GameRule) -> some View {
        HStack(alignment: .top, spacing: 12) {
            icon(rule.icon).frame(width: 48, height: 48)
            VStack(alignment: .leading, spacing: 2) {
                Text(rule.title).font(AppFont.body(18, weight: 800))
                Text(rule.detail)
                    .font(AppFont.body(16, weight: 600))
                    .foregroundStyle(Palette.inkMid)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .accessibilityElement(children: .combine)
    }

    @ViewBuilder
    private func icon(_ icon: GameRule.Icon) -> some View {
        switch icon {
        case .pad(let type):
            PadSwatch(type: type)
        case .symbol(let name):
            Image(systemName: name)
                .font(.system(size: 22, weight: .heavy))
                .foregroundStyle(Palette.actionDark)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .background(Palette.sand, in: Circle())
                .accessibilityHidden(true)
        case .firefly:
            FireflyView()
                .padding(8)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .background(Palette.sand, in: Circle())
                .accessibilityHidden(true)
        case .snail:
            SnailIcon()
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .background(Palette.sand, in: Circle())
        }
    }
}

/// Nome, cor e enfeite do sapo, mais som e vibração do aparelho.
struct FrogSheet: View {
    @AppStorage("playerName") private var playerName = ""
    @AppStorage("frogColor") private var frogColor = FrogColor.esmeralda
    @AppStorage("frogAccessory") private var frogAccessory: FrogAccessory?
    @State private var showsFamilyArea = false

    var body: some View {
        PickerSheet(title: "Seu sapo", subtitle: nil, done: "Pronto") {
            VStack(alignment: .leading, spacing: 20) {
                LazyVGrid(columns: [GridItem(.adaptive(minimum: 290), spacing: 24, alignment: .top)], alignment: .leading, spacing: 20) {
                    VStack(alignment: .leading, spacing: 16) {
                        HStack(spacing: 16) {
                            FrogView(look: FrogLook(colorHex: frogColor.hex, accessory: frogAccessory)).frame(width: 76)
                            nameField
                        }
                        accessoryPicker
                    }
                    VStack(alignment: .leading, spacing: 8) {
                        Text("Cor do sapo").font(AppFont.body(15, weight: 800))
                        LazyVGrid(columns: [GridItem(.flexible(), spacing: 8), GridItem(.flexible(), spacing: 8)], spacing: 8) {
                            ForEach(FrogColor.allCases) { color in
                                colorButton(color)
                            }
                        }
                    }
                }
                // Na largura toda, para som e vibração ficarem lado a lado.
                FeedbackToggles()
                EmojiFavoritesEditor()
                Button { showsFamilyArea = true } label: {
                    Label("Área dos responsáveis", systemImage: "lock.fill")
                        .font(AppFont.body(15, weight: 800))
                        .foregroundStyle(Palette.inkMid)
                        .frame(minHeight: 44)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
            }
        }
        .sheet(isPresented: $showsFamilyArea) { FamilyAreaSheet() }
    }

    private var nameField: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text("Seu nome").font(AppFont.body(15, weight: 800))
            TextField("Seu nome", text: $playerName)
                .font(AppFont.body(18, weight: 700))
                .textInputAutocapitalization(.words)
                .autocorrectionDisabled()
                .submitLabel(.done)
                .padding(.horizontal, 14)
                .frame(minHeight: 48)
                .background(Color(hex: "#FFFBF4"), in: RoundedRectangle(cornerRadius: 14))
                .overlay(RoundedRectangle(cornerRadius: 14).strokeBorder(Palette.lineStrong, lineWidth: 2))
        }
    }

    private var accessoryPicker: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Enfeite").font(AppFont.body(15, weight: 800))
            HStack(spacing: 8) {
                ForEach(FrogAccessory.allCases) { accessoryButton($0) }
                accessoryButton(nil)
            }
        }
    }

    private func accessoryButton(_ accessory: FrogAccessory?) -> some View {
        let selected = frogAccessory == accessory
        return Button {
            frogAccessory = accessory
        } label: {
            VStack(spacing: 2) {
                FrogView(look: FrogLook(colorHex: frogColor.hex, accessory: accessory)).frame(width: 48)
                Text(accessory?.displayName ?? "Sem")
                    .font(AppFont.body(15, weight: selected ? 800 : 700))
                Text(accessory?.detail ?? "enfeite")
                    .font(AppFont.body(13, weight: 600, relativeTo: .caption))
                    .foregroundStyle(Palette.inkSoft)
            }
            .lineLimit(1)
            .minimumScaleFactor(0.7)
            .foregroundStyle(Palette.ink)
            .padding(.vertical, 8)
            .padding(.horizontal, 4)
            .frame(maxWidth: .infinity)
            .background(selected ? Color(hex: "#F1F8EE") : .white, in: RoundedRectangle(cornerRadius: 14))
            .overlay(RoundedRectangle(cornerRadius: 14).strokeBorder(selected ? Palette.ink : Palette.line, lineWidth: selected ? 3 : 2))
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(selected ? [.isButton, .isSelected] : .isButton)
    }

    private func colorButton(_ color: FrogColor) -> some View {
        let selected = frogColor == color
        return Button {
            frogColor = color
        } label: {
            HStack(spacing: 10) {
                Circle().fill(Color(hex: color.hex)).frame(width: 24, height: 24)
                Text(color.displayName)
                    .font(AppFont.body(15, weight: selected ? 800 : 700))
                    .lineLimit(2)
                    .multilineTextAlignment(.leading)
                    .minimumScaleFactor(0.8)
                Spacer(minLength: 0)
            }
            .foregroundStyle(Palette.ink)
            .padding(.horizontal, 12)
            .frame(minHeight: 52)
            .background(selected ? Color(hex: "#F1F8EE") : .white, in: RoundedRectangle(cornerRadius: 14))
            .overlay(RoundedRectangle(cornerRadius: 14).strokeBorder(selected ? Palette.ink : Palette.line, lineWidth: selected ? 3 : 2))
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(selected ? .isSelected : [])
    }
}

/// Os emojis do acesso rápido, abertos pelo lápis do painel de conversa.
struct EmojiFavoritesSheet: View {
    var body: some View {
        PickerSheet(title: "Meus emojis", subtitle: nil, done: "Pronto") {
            EmojiFavoritesEditor(showsTitle: false)
        }
    }
}

/// Moldura das folhas da tela de escolha: título, botão de fechar e conteúdo que rola.
struct PickerSheet<Content: View>: View {
    let title: String
    let subtitle: String?
    let done: String
    @ViewBuilder let content: Content

    @Environment(\.dismiss) private var dismiss

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 16) {
                VStack(alignment: .leading, spacing: 0) {
                    Text(title)
                        .font(AppFont.display(26, relativeTo: .title2))
                        .accessibilityAddTraits(.isHeader)
                    if let subtitle {
                        Text(subtitle)
                            .font(AppFont.body(16, weight: 700))
                            .foregroundStyle(Palette.inkSoft)
                    }
                }
                Spacer(minLength: 0)
                Button(done) { dismiss() }
                    .buttonStyle(ToyButtonStyle(kind: .go, height: 48, fontSize: 20))
                    .fixedSize(horizontal: true, vertical: false)
            }
            .padding(.horizontal, 24)
            .padding(.top, 18)
            .padding(.bottom, 14)
            ScrollView {
                content
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.horizontal, 24)
                    .padding(.vertical, 10)
            }
            .scrollBounceBehavior(.basedOnSize)
        }
        .foregroundStyle(Palette.ink)
        .presentationBackground(Palette.cream)
    }
}

#Preview("Como jogar", traits: .landscapeLeft) {
    HowToPlaySheet(info: GameMode.team.info)
}

#Preview("Seu sapo", traits: .landscapeLeft) {
    FrogSheet()
}
