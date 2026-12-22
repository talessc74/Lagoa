import SwiftUI

/// Um passo da simulação: a frase curta que aparece embaixo e quanto tempo dura.
struct GameStep: Equatable {
    let caption: String
    let duration: TimeInterval
    /// Instante do passo que melhor explica a cena, usado com Reduzir Movimento.
    let still: TimeInterval
}

/// Simulação de um jogo: um roteiro curto, desenhado a partir do relógio.
///
/// `draw` é uma função pura do tempo (não guarda estado), então dá para pausar,
/// repetir e tirar um quadro parado de qualquer instante.
protocol GamePreviewScene {
    static var steps: [GameStep] { get }
    static func draw(_ brush: PreviewBrush, at time: TimeInterval)
}

extension GamePreviewScene {
    static var duration: TimeInterval { steps.reduce(0) { $0 + $1.duration } }

    /// Instante em que o passo começa.
    static func start(of index: Int) -> TimeInterval {
        steps.prefix(index).reduce(0) { $0 + $1.duration }
    }

    /// Passo que está na tela neste instante do roteiro.
    static func stepIndex(at time: TimeInterval) -> Int {
        var end: TimeInterval = 0
        for (index, step) in steps.enumerated() {
            end += step.duration
            if time < end { return index }
        }
        return max(0, steps.count - 1)
    }

    /// Leva o tempo corrido para dentro do roteiro, que se repete sem parar.
    static func looped(_ elapsed: TimeInterval) -> TimeInterval {
        guard duration > 0, elapsed > 0 else { return 0 }
        return elapsed.truncatingRemainder(dividingBy: duration)
    }

    /// Reduzir Movimento: um quadro parado por passo.
    static func stillTime(at time: TimeInterval) -> TimeInterval {
        guard !steps.isEmpty else { return 0 }
        let index = stepIndex(at: time)
        return start(of: index) + steps[index].still
    }
}

/// Figura que representa o jogo na lista.
enum GameEmblem: Equatable {
    case pad(PadType)
    case surprisedFrog
    case figure(MemoryFigure)
    case hiddenFirefly
}

/// O que acontece quando a criança quer jogar sem ninguém na sala.
enum SoloPlay: Equatable {
    case alone
    case againstComputer
    /// Só com mais gente: a tela oferece criar uma sala.
    case needsFriends
}

/// Uma regra do "Como jogar".
struct GameRule {
    enum Icon {
        case pad(PadType)
        /// Nome de um SF Symbol.
        case symbol(String)
    }

    let icon: Icon
    let title: String
    let detail: String
}

/// Tudo o que a tela de escolha sabe sobre um jogo.
struct GameInfo {
    let title: String
    let tagline: String
    /// Quantos jogam numa sala.
    let players: ClosedRange<Int>
    let solo: SoloPlay
    let emblem: GameEmblem
    let scene: any GamePreviewScene.Type
    let rules: [GameRule]

    /// "1 a 4", "2".
    var playersText: String {
        players.count == 1 ? "\(players.lowerBound)" : "\(players.lowerBound) a \(players.upperBound)"
    }

    var playersSpoken: String { "Para \(playersText) jogadores" }

    /// Leitura da simulação para o VoiceOver.
    var spokenSummary: String {
        ([tagline] + scene.steps.map(\.caption)).joined(separator: " ")
    }
}

// MARK: - Regras das folhas (Disputa e Equipe)

private extension GameRule {
    static let pond = [
        GameRule(icon: .pad(.normal), title: "Folha comum", detail: "Firme. +\(Scoring.landing) por pouso e mais \(Scoring.centerBonus) no centro."),
        GameRule(icon: .pad(.unstable), title: "Folha rachada", detail: "Afunda logo depois que você pisa."),
        GameRule(icon: .pad(.elastic), title: "Flor-de-lótus", detail: "É uma mola: o próximo pulo vai mais longe."),
        GameRule(icon: .pad(.golden), title: "Vaga-lume", detail: "Voa e pousa numa folha. Chegue lá antes dele voar: +\(Scoring.firefly)."),
    ]

    static let combo = GameRule(icon: .symbol("bolt.fill"), title: "Combo", detail: "Pule de novo bem depressa para multiplicar os pontos, até x10.")
}

// MARK: - Catálogo

/// Para pôr um jogo novo na tela de escolha:
/// 1. crie o `case` em `GameMode` (a ordem dos cases é a ordem na tela);
/// 2. crie a simulação (um `GamePreviewScene` nesta pasta);
/// 3. descreva o jogo e as regras do "Como jogar" aqui. O compilador cobra: sem isto o app não compila.
extension GameMode {
    var info: GameInfo {
        switch self {
        case .versus:
            return GameInfo(
                title: "Disputa",
                tagline: "Pule nas folhas e faça mais pontos!",
                players: 1...4,
                solo: .alone,
                emblem: .pad(.golden),
                scene: VersusPreview.self,
                rules: GameRule.pond + [.combo]
            )
        case .team:
            return GameInfo(
                title: "Equipe",
                tagline: "Todos juntos num placar só!",
                players: 2...4,
                solo: .needsFriends,
                emblem: .pad(.giant),
                scene: TeamPreview.self,
                rules: [
                    GameRule(icon: .symbol("person.2.fill"), title: "Um placar só", detail: "Os pontos de todo mundo se somam."),
                    GameRule(icon: .pad(.giant), title: "Flor gigante", detail: "Cabem dois sapos. Juntos nela, cada um ganha +\(Scoring.assist)."),
                ] + GameRule.pond + [.combo]
            )
        case .battle:
            return GameInfo(
                title: "Batalha dos Sapos",
                tagline: "Ache os sapinhos escondidos!",
                players: 2...2,
                solo: .againstComputer,
                emblem: .surprisedFrog,
                scene: BattlePreview.self,
                rules: [
                    GameRule(icon: .pad(.normal), title: "Esconda", detail: "Toque nas folhas para esconder seus sapinhos. Eles não podem ficar encostados."),
                    GameRule(icon: .symbol("drop.fill"), title: "Respingo", detail: "Errou: não tem sapinho nem ali nem encostado."),
                    GameRule(icon: .symbol("wind"), title: "Folha balançando", detail: "Quase! Tem sapinho numa folha encostada."),
                    GameRule(icon: .symbol("exclamationmark"), title: "Sapo surpreso", detail: "Achou! E você joga de novo."),
                    GameRule(icon: .symbol("crown.fill"), title: "Quem ganha", detail: "Quem achar primeiro todos os sapinhos do outro."),
                ]
            )
        case .memory:
            return GameInfo(
                title: "Jogo da Memória",
                tagline: "Ache as figuras iguais!",
                players: 1...4,
                solo: .alone,
                emblem: .figure(.borboleta),
                scene: MemoryPreview.self,
                rules: [
                    GameRule(icon: .pad(.normal), title: "Vire duas folhas", detail: "Toque numa folha e depois em outra para ver as figuras."),
                    GameRule(icon: .symbol("checkmark"), title: "Iguais", detail: "O par é seu, e você joga de novo."),
                    GameRule(icon: .symbol("arrow.uturn.backward"), title: "Diferentes", detail: "As folhas viram de volta. Com mais gente, passa a vez."),
                    GameRule(icon: .symbol("crown.fill"), title: "Quem ganha", detail: "Quem achar mais pares."),
                ]
            )
        case .hideSeek:
            return GameInfo(
                title: "Esconde-esconde",
                tagline: "Ache o vaga-lume pelo brilho!",
                players: 1...4,
                solo: .againstComputer,
                emblem: .hiddenFirefly,
                scene: HideSeekPreview.self,
                rules: [
                    GameRule(icon: .symbol("eye.slash.fill"), title: "Esconda", detail: "O vaga-lume escolhe uma folha. Os outros não olham a tela dele!"),
                    GameRule(icon: .pad(.normal), title: "Procure", detail: "Todos pulam ao mesmo tempo, sempre numa folha vizinha."),
                    GameRule(icon: .symbol("flame.fill"), title: "Quente e frio", detail: "Quanto mais perto, mais forte e mais rápido o brilho pisca."),
                    GameRule(icon: .pad(.golden), title: "Achou!", detail: "Quem pousar primeiro na folha certa ganha 1 ponto."),
                    GameRule(icon: .symbol("timer"), title: "Acabou o tempo", detail: "Ninguém achou? O ponto é do vaga-lume."),
                    GameRule(icon: .symbol("arrow.triangle.2.circlepath"), title: "Troca", detail: "Depois, outro jogador se esconde. Sozinho, quem esconde é o computador."),
                ]
            )
        }
    }
}
