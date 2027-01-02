import SwiftUI

/// Chaves dos ajustes da partida guardados no aparelho do anfitrião.
enum MatchSettingsKeys {
    static let mode = "matchMode"
    static let duration = "matchDuration"
    static let difficulty = "matchDifficulty"
    static let frogWordSolo = "frogWordSoloDifficulty"
}

/// Anfitrião: jogo (escolhido na tela de escolha), duração e ritmo da próxima partida.
/// No iPad são fileiras de botões; no iPhone, tudo numa linha só.
struct MatchSettingsPanel: View {
    let mode: GameMode
    @Binding var duration: Int
    @Binding var difficulty: Difficulty
    let compact: Bool
    let playerCount: Int
    let onChooseGame: () -> Void

    var body: some View {
        if compact {
            HStack(spacing: 8) {
                gameButton
                if mode == .battle {
                    menu("Lagoa", value: Self.battleTitle(difficulty), options: Difficulty.allCases, title: { Self.battleTitle($0) }, selection: $difficulty)
                } else if mode == .memory {
                    menu("Peças", value: MemoryBoard.title(for: difficulty), options: Difficulty.allCases, title: { MemoryBoard.title(for: $0) }, selection: $difficulty)
                } else if mode == .quiz {
                    menu("Nível", value: QuizRules.title(for: difficulty), options: Difficulty.allCases, title: { QuizRules.title(for: $0) }, selection: $difficulty)
                } else if mode == .leafDance {
                    menu("Ritmo", value: difficulty.title, options: Difficulty.allCases, title: \.title, selection: $difficulty)
                } else if mode == .race {
                    menu("Pista", value: RaceRules.title(for: difficulty), options: Difficulty.allCases, title: { RaceRules.title(for: $0) }, selection: $difficulty)
                } else if mode == .hideSeek {
                    menu("Lagoa", value: HideSeekBoard.title(for: difficulty), options: Difficulty.allCases, title: { HideSeekBoard.title(for: $0) }, selection: $difficulty)
                } else if mode == .frogWord {
                    menu("Letras", value: FrogWordRules.title(for: difficulty), options: Difficulty.allCases, title: { FrogWordRules.title(for: $0) }, selection: $difficulty)
                } else if mode == .hangman {
                    menu("Chances", value: HangmanRules.title(for: difficulty), options: Difficulty.allCases, title: { HangmanRules.title(for: $0) }, selection: $difficulty)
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
                gameButton
                if mode == .battle {
                    row("Lagoa", options: Difficulty.allCases, title: { Self.battleTitle($0) }, selection: $difficulty)
                } else if mode == .memory {
                    row("Peças", options: Difficulty.allCases, title: { MemoryBoard.title(for: $0) }, selection: $difficulty)
                } else if mode == .quiz {
                    row("Nível", options: Difficulty.allCases, title: { QuizRules.title(for: $0) }, selection: $difficulty)
                } else if mode == .leafDance {
                    row("Ritmo", options: Difficulty.allCases, title: \.title, selection: $difficulty)
                } else if mode == .race {
                    row("Pista", options: Difficulty.allCases, title: { RaceRules.title(for: $0) }, selection: $difficulty)
                } else if mode == .hideSeek {
                    row("Lagoa", options: Difficulty.allCases, title: { HideSeekBoard.title(for: $0) }, selection: $difficulty)
                } else if mode == .frogWord {
                    row("Letras", options: Difficulty.allCases, title: { FrogWordRules.title(for: $0) }, selection: $difficulty)
                } else if mode == .hangman {
                    row("Chances", options: Difficulty.allCases, title: { HangmanRules.title(for: $0) }, selection: $difficulty)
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

    private var gameButton: some View {
        RoomGameButton(mode: mode, compact: compact, action: onChooseGame)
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
        case .quiz:
            return "Quiz: a pergunta aparece e cada um pula na folha da resposta. Quem acerta primeiro ganha mais pontos."
        case .leafDance:
            return playerCount >= 2
                ? "Dança: quando a música parar, corra para uma folha. Quem ficar sem folha sai. O último sapo vence!"
                : "Dança: precisa de 2 ou mais jogadores na sala. Sozinho, treine contra o computador na tela inicial."
        case .race:
            return playerCount >= 2
                ? "Corrida: cada sapo na sua raia. Quem chegar primeiro à flor gigante ganha!"
                : "Corrida: precisa de 2 sapos na sala. Sozinho, corra contra o computador na tela inicial."
        case .trail:
            return "Trilha: por enquanto é para um sapo só, na tela inicial."
        case .tag:
            return playerCount >= 2
                ? "Pega-pega: um é o jacaré e os outros são sapos. A cada rodada, troca quem é o jacaré."
                : "Pega-pega: precisa de 2 jogadores na sala. Sozinho, treine contra o computador no começo."
        case .hideSeek:
            return playerCount >= 2
                ? "Vaga-lume: um se esconde e os outros procuram pelo brilho. Todo mundo tem sua vez de se esconder."
                : "Vaga-lume: com 2 ou mais jogadores, um se esconde. Sozinho, quem esconde é o computador."
        case .dragonfly:
            return "Libélulas: todos juntos! Mire e solte a língua para pegar as libélulas. A dourada vale mais."
        case .frogWord:
            return "Palavra: todos tentam descobrir a mesma palavra ao mesmo tempo. Quanto menos palpites, mais pontos."
        case .hangman:
            return playerCount >= 2
                ? "Forca: um escolhe a palavra no próprio aparelho e os outros chutam em segredo, cada um na sua vez. Todo mundo escolhe uma vez."
                : "Forca: com 2 ou mais jogadores, um escolhe a palavra. Sozinho, quem escolhe é o computador."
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

/// Mostra o jogo da sala e abre a tela de escolha. Aparece para todos os jogadores.
struct RoomGameButton: View {
    let mode: GameMode
    let compact: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: compact ? 4 : 14) {
                GameEmblemView(emblem: mode.info.emblem)
                    .frame(width: compact ? 24 : 48, height: compact ? 24 : 48)
                Text(compact ? mode.title : mode.info.title)
                    .font(AppFont.display(compact ? 16 : 22, relativeTo: .headline))
                    .lineLimit(1)
                    .minimumScaleFactor(0.6)
                Spacer(minLength: 0)
                if !compact {
                    Text("Trocar jogo").font(AppFont.body(17, weight: 800)).foregroundStyle(Palette.actionDark)
                }
                Image(systemName: "chevron.right")
                    .font(.system(size: compact ? 12 : 17, weight: .heavy))
                    .foregroundStyle(Palette.actionDark)
            }
            .foregroundStyle(Palette.ink)
            .padding(.horizontal, compact ? 10 : 16)
            .frame(maxWidth: .infinity, minHeight: compact ? 44 : 64)
            .background(.white, in: RoundedRectangle(cornerRadius: 20))
            .overlay(RoundedRectangle(cornerRadius: 20).strokeBorder(Palette.action, lineWidth: 3))
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Jogo: \(mode.info.title)")
        .accessibilityHint("Abre a tela de escolha dos jogos")
    }
}

private struct MatchSettingsPreview: View {
    @State private var duration = 120
    @State private var difficulty = Difficulty.breeze

    var body: some View {
        VStack(spacing: 30) {
            MatchSettingsPanel(mode: .team, duration: $duration, difficulty: $difficulty, compact: false, playerCount: 3, onChooseGame: {})
            MatchSettingsPanel(mode: .team, duration: $duration, difficulty: $difficulty, compact: true, playerCount: 3, onChooseGame: {})
        }
        .padding()
        .background(Palette.cream)
    }
}

#Preview(traits: .landscapeLeft) {
    MatchSettingsPreview()
}
