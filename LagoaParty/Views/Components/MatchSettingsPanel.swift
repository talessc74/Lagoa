import SwiftUI

/// Chaves dos ajustes da partida guardados no aparelho do anfitrião.
enum MatchSettingsKeys {
    static let mode = "matchMode"
    static let duration = "matchDuration"
    static let difficulty = "matchDifficulty"
}

/// Anfitrião: modo, duração e ritmo da próxima partida.
/// No iPad são fileiras de botões; no iPhone, três menus numa linha só.
struct MatchSettingsPanel: View {
    @Binding var mode: GameMode
    @Binding var duration: Int
    @Binding var difficulty: Difficulty
    let compact: Bool
    let playerCount: Int

    var body: some View {
        if compact {
            HStack(spacing: 8) {
                menu("Modo", value: mode.title, options: GameMode.allCases, title: \.title, selection: $mode)
                if mode == .battle {
                    menu("Lagoa", value: Self.battleTitle(difficulty), options: Difficulty.allCases, title: { Self.battleTitle($0) }, selection: $difficulty)
                } else if mode == .memory {
                    menu("Peças", value: MemoryBoard.title(for: difficulty), options: Difficulty.allCases, title: { MemoryBoard.title(for: $0) }, selection: $difficulty)
                } else {
                    menu("Tempo", value: Self.durationTitle(duration), options: MatchSettings.durations, title: { Self.durationTitle($0) }, selection: $duration)
                    menu("Ritmo", value: difficulty.title, options: Difficulty.allCases, title: \.title, selection: $difficulty)
                }
            }
        } else {
            VStack(alignment: .leading, spacing: 10) {
                Text("Ajustes da partida")
                    .font(AppFont.display(20, relativeTo: .title3))
                    .accessibilityAddTraits(.isHeader)
                row("Modo", options: GameMode.allCases, title: \.title, selection: $mode)
                if mode == .battle {
                    row("Lagoa", options: Difficulty.allCases, title: { Self.battleTitle($0) }, selection: $difficulty)
                } else if mode == .memory {
                    row("Peças", options: Difficulty.allCases, title: { MemoryBoard.title(for: $0) }, selection: $difficulty)
                } else {
                    row("Tempo", options: MatchSettings.durations, title: { Self.durationTitle($0) }, selection: $duration)
                    row("Ritmo", options: Difficulty.allCases, title: \.title, selection: $difficulty)
                }
                Text(note)
                    .font(AppFont.body(14, weight: 600))
                    .foregroundStyle(Palette.inkSoft)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    static func durationTitle(_ seconds: Int) -> String { "\(seconds / 60) min" }

    /// Batalha: o ritmo vira o tamanho da lagoa ("6×6 · 4 sapos").
    static func battleTitle(_ difficulty: Difficulty) -> String {
        let rules = BattleRules(difficulty: difficulty)
        return "\(rules.size)×\(rules.size) · \(rules.frogCount) sapos"
    }

    private var note: String {
        switch mode {
        case .versus:
            return "Disputa: cada sapo por si. Quem fizer mais pontos ganha."
        case .team:
            return playerCount >= 2
                ? "Equipe: os pontos somam num placar só. Pousem juntos na flor gigante: +50 para cada um!"
                : "Equipe: os pontos somam num placar só. A flor gigante aparece com 2 ou mais sapos."
        case .battle:
            return playerCount >= 2
                ? "Batalha: cada um esconde seus sapinhos e tenta achar os do outro. Joga o anfitrião contra o primeiro que entrou."
                : "Batalha: precisa de 2 jogadores na sala. Sozinho, treine contra o computador no começo."
        case .memory:
            return "Memória: cada um na sua vez. O sapinho pula na folha e mostra a figura. Achou o par, joga de novo; errou, passa a vez."
        }
    }

    private func row<Option: Hashable>(
        _ label: String, options: [Option], title: @escaping (Option) -> String, selection: Binding<Option>
    ) -> some View {
        HStack(spacing: 10) {
            Text(label)
                .font(AppFont.body(15, weight: 800))
                .foregroundStyle(Palette.inkMid)
                .frame(width: 58, alignment: .leading)
            ForEach(options, id: \.self) { option in
                let selected = option == selection.wrappedValue
                Button {
                    selection.wrappedValue = option
                } label: {
                    Text(title(option))
                        .font(AppFont.body(16, weight: 800))
                        .lineLimit(1)
                        .minimumScaleFactor(0.7)
                        .foregroundStyle(selected ? .white : Palette.ink)
                        .padding(.horizontal, 14)
                        .frame(maxWidth: .infinity, minHeight: 44)
                        .background(selected ? Palette.goText : .white, in: Capsule())
                        .overlay(Capsule().strokeBorder(selected ? Palette.goShadow : Palette.line, lineWidth: 3))
                }
                .buttonStyle(.plain)
                .accessibilityLabel("\(label): \(title(option))")
                .accessibilityAddTraits(selected ? .isSelected : [])
            }
        }
    }

    private func menu<Option: Hashable>(
        _ label: String, value: String, options: [Option], title: @escaping (Option) -> String, selection: Binding<Option>
    ) -> some View {
        Menu {
            Picker(label, selection: selection) {
                ForEach(options, id: \.self) { Text(title($0)).tag($0) }
            }
        } label: {
            HStack(spacing: 4) {
                Text(value).font(AppFont.body(15, weight: 800)).lineLimit(1).minimumScaleFactor(0.7)
                Image(systemName: "chevron.down").font(.system(size: 11, weight: .bold))
            }
            .foregroundStyle(Palette.ink)
            .padding(.horizontal, 12)
            .frame(maxWidth: .infinity, minHeight: 40)
            .background(.white, in: Capsule())
            .overlay(Capsule().strokeBorder(Palette.line, lineWidth: 3))
        }
        .accessibilityLabel("\(label): \(value)")
    }
}

private struct MatchSettingsPreview: View {
    @State private var mode = GameMode.team
    @State private var duration = 120
    @State private var difficulty = Difficulty.breeze

    var body: some View {
        VStack(spacing: 30) {
            MatchSettingsPanel(mode: $mode, duration: $duration, difficulty: $difficulty, compact: false, playerCount: 3)
            MatchSettingsPanel(mode: $mode, duration: $duration, difficulty: $difficulty, compact: true, playerCount: 3)
        }
        .padding()
        .background(Palette.cream)
    }
}

#Preview(traits: .landscapeLeft) {
    MatchSettingsPreview()
}
