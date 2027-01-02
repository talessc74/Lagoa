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
    /// Folha com um ponto de interrogação.
    case question
    case leafDance
    case crocodile
    case hiddenFirefly
    case dragonfly
    /// Três letras com as cores dos palpites.
    case frogWord
    /// Folha com uma letra escondida.
    case hangman
    /// Sapinho pulando um vale.
    case trail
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
        case firefly
        case snail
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

    /// "1 a 5", "2".
    var playersText: String {
        players.count == 1 ? "\(players.lowerBound)" : "\(players.lowerBound) a \(players.upperBound)"
    }

    var playersSpoken: String { "Para \(playersText) \(players.upperBound == 1 ? "jogador" : "jogadores")" }

    /// Leitura da simulação para o VoiceOver.
    var spokenSummary: String {
        ([tagline] + scene.steps.map(\.caption)).joined(separator: " ")
    }
}

// MARK: - Regras das folhas (Disputa e Equipe)

private extension GameRule {
    static let pond = [
        GameRule(icon: .pad(.golden), title: "Vaga-lume", detail: "É o que mais vale! Voa e pousa numa folha. Chegue lá antes dele voar: +\(Scoring.firefly)."),
        GameRule(icon: .pad(.normal), title: "Folha comum", detail: "Firme. +\(Scoring.landing) por pouso e mais \(Scoring.centerBonus) no centro. Serve para desempatar."),
        GameRule(icon: .pad(.unstable), title: "Folha rachada", detail: "Afunda logo depois que você pisa."),
        GameRule(icon: .pad(.elastic), title: "Flor-de-lótus", detail: "É uma mola: o próximo pulo vai mais longe."),
    ]

    static let combo = GameRule(icon: .symbol("bolt.fill"), title: "Combo", detail: "Pulos rápidos em sequência fazem o som subir. Vale destaque no fim, mas não pontos.")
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
                tagline: "Corra para pegar o vaga-lume!",
                players: 1...5,
                solo: .alone,
                emblem: .pad(.golden),
                scene: VersusPreview.self,
                rules: GameRule.pond + [.combo]
            )
        case .team:
            return GameInfo(
                title: "Equipe",
                tagline: "Todos juntos num placar só!",
                players: 2...5,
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
                players: 1...5,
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
        case .quiz:
            return GameInfo(
                title: "Quiz do Brejo",
                tagline: "Pule na folha da resposta certa!",
                players: 1...5,
                solo: .alone,
                emblem: .question,
                scene: QuizPreview.self,
                rules: [
                    GameRule(icon: .symbol("questionmark"), title: "A pergunta", detail: "Leia primeiro. Logo depois, as folhas com as respostas sobem na lagoa."),
                    GameRule(icon: .pad(.normal), title: "Um pulo só", detail: "Toque na folha da resposta. Pense bem: não dá para trocar!"),
                    GameRule(icon: .symbol("hare.fill"), title: "Rápido vale mais", detail: "O primeiro que acerta ganha +\(QuizRules.points(order: 0)). Os outros ganham um pouco menos."),
                    GameRule(icon: .symbol("drop.fill"), title: "Folha errada", detail: "Ela afunda! O sapinho volta na próxima pergunta."),
                    GameRule(icon: .symbol("crown.fill"), title: "Quem ganha", detail: "Quem fizer mais pontos até a última pergunta."),
                ]
            )
        case .leafDance:
            return GameInfo(
                title: "Dança das Folhas",
                tagline: "A música parou? Pegue uma folha!",
                players: 2...5,
                solo: .againstComputer,
                emblem: .leafDance,
                scene: LeafDancePreview.self,
                rules: [
                    GameRule(icon: .symbol("music.note"), title: "Música tocando", detail: "Toque em qualquer lugar da lagoa e pule à vontade."),
                    GameRule(icon: .symbol("stop.fill"), title: "A música parou", detail: "Algumas folhas afundam. Toque depressa numa que sobrou!"),
                    GameRule(icon: .pad(.normal), title: "Uma folha, um sapo", detail: "Quem chega primeiro fica com ela."),
                    GameRule(icon: .symbol("drop.fill"), title: "Sem folha", detail: "Quem fica sem folha sai da dança."),
                    GameRule(icon: .symbol("crown.fill"), title: "Quem ganha", detail: "O último sapo que sobrar."),
                ]
            )
        case .race:
            return GameInfo(
                title: "Corrida da Lagoa",
                tagline: "Pule até a flor gigante primeiro!",
                players: 2...5,
                solo: .againstComputer,
                emblem: .pad(.elastic),
                scene: RacePreview.self,
                rules: [
                    GameRule(icon: .pad(.normal), title: "Folha comum", detail: "Firme. Toque na próxima folha para pular."),
                    GameRule(icon: .pad(.unstable), title: "Folha rachada", detail: "Afunda se você demorar! Quem cai volta para trás."),
                    GameRule(icon: .symbol("water.waves"), title: "Correnteza", detail: "As folhas vão e vêm. Pule quando uma chegar perto."),
                    GameRule(icon: .pad(.elastic), title: "Flor-de-lótus", detail: "É uma mola: o próximo pulo passa por cima de uma folha."),
                    GameRule(icon: .symbol("crown.fill"), title: "Quem ganha", detail: "Quem chegar primeiro à flor gigante."),
                ]
            )
        case .trail:
            return GameInfo(
                title: "Trilha do Sapo",
                tagline: "Cada partida, um caminho novo!",
                players: 1...1,
                solo: .alone,
                emblem: .trail,
                scene: TrailPreview.self,
                rules: [
                    GameRule(icon: .symbol("arrow.left.and.right"), title: "Ande", detail: "As setas ficam do lado esquerdo. Dá para parar e voltar."),
                    GameRule(icon: .symbol("arrow.up"), title: "Pule", detail: "O botão laranja pula. Segure para ir mais alto e mais longe."),
                    GameRule(icon: .pad(.normal), title: "Lagoas e vales", detail: "Atravesse de folha em folha. Caiu? Uma bolha leva você de volta."),
                    GameRule(icon: .pad(.unstable), title: "Folha rachada", detail: "Afunda se você demorar em cima dela."),
                    GameRule(icon: .pad(.elastic), title: "Flor-de-lótus", detail: "É uma mola! Pise nela para subir o barranco."),
                    GameRule(icon: .snail, title: "Caracol", detail: "De lado, ele empurra. Caia em cima da casca para quicar!"),
                    GameRule(icon: .firefly, title: "Vaga-lumes", detail: "Há \(TrailMaker.fireflyCount) até cada flor gigante. Não precisa de todos para passar."),
                    GameRule(icon: .symbol("flag.checkered"), title: "Flor gigante", detail: "Passou por ela, a trilha continua, um pouco mais difícil. Para parar, toque na pausa."),
                ]
            )
        case .tag:
            return GameInfo(
                title: "Pega-pega do Jacaré",
                tagline: "Fuja do jacaré e junte moedas!",
                players: 2...5,
                solo: .againstComputer,
                emblem: .crocodile,
                scene: TagPreview.self,
                rules: [
                    GameRule(icon: .pad(.normal), title: "Você é sapo", detail: "Toque numa folha perto para pular. No ar, o jacaré não pega!"),
                    GameRule(icon: .symbol("circle.circle.fill"), title: "Moedas", detail: "Pouse na folha com moeda: +\(TagRules.coinPoints)."),
                    GameRule(icon: .symbol("hand.draw.fill"), title: "Você é jacaré", detail: "Arraste o dedo na água para nadar. Cada sapo que pegar: +\(TagRules.catchPoints)."),
                    GameRule(icon: .symbol("bubble.fill"), title: "Foi pego?", detail: "Você volta logo, com uma bolha que protege um pouquinho."),
                    GameRule(icon: .symbol("figure.run"), title: "Escapou!", detail: "Sapo que ninguém pegou na rodada ganha +\(TagRules.escapePoints)."),
                    GameRule(icon: .symbol("arrow.triangle.2.circlepath"), title: "Todos são jacaré", detail: "A cada rodada, outro jogador vira o jacaré. Ganha quem fizer mais pontos."),
                ]
            )
        case .hideSeek:
            return GameInfo(
                title: "Esconde-esconde",
                tagline: "Ache o vaga-lume pelo brilho!",
                players: 1...5,
                solo: .againstComputer,
                emblem: .hiddenFirefly,
                scene: HideSeekPreview.self,
                rules: [
                    GameRule(icon: .symbol("eye.slash.fill"), title: "Esconda", detail: "O vaga-lume escolhe uma folha. Os outros não olham a tela dele!"),
                    GameRule(icon: .pad(.normal), title: "Procure", detail: "Todos pulam ao mesmo tempo, sempre numa folha vizinha."),
                    GameRule(icon: .symbol("flame.fill"), title: "Quente e frio", detail: "Quanto mais perto, mais forte e mais rápido o brilho pisca."),
                    GameRule(icon: .pad(.golden), title: "Achou!", detail: "O primeiro a pousar na folha certa ganha a rodada."),
                    GameRule(icon: .symbol("star.fill"), title: "Menos saltos", detail: "Achar no 1º salto vale \(HideSeekScoring.bestFind). Cada salto a mais tira 1 ponto, até sobrar 1."),
                    GameRule(icon: .symbol("timer"), title: "Acabou o tempo", detail: "Ninguém achou? O vaga-lume ganha \(HideSeekScoring.escape) pontos."),
                    GameRule(icon: .symbol("arrow.triangle.2.circlepath"), title: "Troca", detail: "Depois, outro jogador se esconde. Sozinho, quem esconde é o computador."),
                ]
            )
        case .dragonfly:
            return GameInfo(
                title: "Pesca de Libélulas",
                tagline: "Pegue libélulas com a língua!",
                players: 1...5,
                solo: .alone,
                emblem: .dragonfly,
                scene: DragonflyPreview.self,
                rules: [
                    GameRule(icon: .symbol("hand.draw.fill"), title: "Mire e solte", detail: "Ponha o dedo na lagoa, arraste para mirar e solte. A língua vai até lá!"),
                    GameRule(icon: .symbol("plus"), title: "Libélula azul", detail: "Cada uma vale +\(DragonflyKind.common.points)."),
                    GameRule(icon: .symbol("star.fill"), title: "Libélula dourada", detail: "É mais rápida e vale +\(DragonflyKind.golden.points)."),
                    GameRule(icon: .symbol("bolt.fill"), title: "Pegas seguidas", detail: "Pegue sem errar: cada uma vale +\(DragonflyScoring.comboStep) a mais. Errou, começa de novo."),
                    GameRule(icon: .symbol("crown.fill"), title: "Quem ganha", detail: "Quem tiver mais pontos quando o tempo acabar."),
                ]
            )
        case .frogWord:
            return GameInfo(
                title: "Palavra do Sapo",
                tagline: "Descubra a palavra em poucos palpites!",
                players: 1...5,
                solo: .alone,
                emblem: .frogWord,
                scene: FrogWordPreview.self,
                rules: [
                    GameRule(icon: .symbol("textformat.abc"), title: "Dê um palpite", detail: "Escreva uma palavra e toque em ✓. Todos procuram a mesma palavra, ao mesmo tempo."),
                    GameRule(icon: .symbol("circle.fill"), title: "Verde", detail: "A letra está na palavra e no lugar certo. Ela vira uma folha redonda."),
                    GameRule(icon: .symbol("arrow.left.arrow.right"), title: "Amarelo", detail: "A letra está na palavra, mas em outro lugar."),
                    GameRule(icon: .symbol("xmark"), title: "Apagada", detail: "Essa letra não está na palavra. Acento não conta: A serve para Ã."),
                    GameRule(icon: .symbol("star.fill"), title: "Poucos palpites", detail: "Descobrir no 1º vale \(FrogWordScoring.best). Cada palpite a mais tira 1 ponto. São \(FrogWordRules.chances) palpites."),
                    GameRule(icon: .symbol("hare.fill"), title: "Primeiro sapo", detail: "Quem descobrir primeiro ganha +\(FrogWordScoring.first). Os outros têm mais \(Int(FrogWordEngine.lastCallTime)) segundos."),
                    GameRule(icon: .symbol("eye.slash.fill"), title: "Segredo", detail: "Ninguém vê as letras dos outros, só quantos palpites eles já deram."),
                    GameRule(icon: .symbol("crown.fill"), title: "Quem ganha", detail: "Quem tiver mais pontos depois de \(FrogWordEngine.rounds) palavras."),
                ]
            )
        case .hangman:
            return GameInfo(
                title: "Forca da Lagoa",
                tagline: "Descubra a palavra secreta!",
                players: 1...5,
                solo: .againstComputer,
                emblem: .hangman,
                scene: HangmanPreview.self,
                rules: [
                    GameRule(icon: .symbol("pencil"), title: "Escolha", detail: "Um jogador escreve a palavra secreta no aparelho dele e, se quiser, uma dica."),
                    GameRule(icon: .symbol("textformat.abc"), title: "Chute letras", detail: "Um de cada vez, em segredo: dos outros você vê só quantas letras acharam."),
                    GameRule(icon: .symbol("checkmark"), title: "Letra certa", detail: "+\(HangmanScoring.letter) cada vez que ela aparece, e você joga de novo."),
                    GameRule(icon: .symbol("drop.fill"), title: "Letra errada", detail: "Uma folha da sua ponte afunda e passa a vez."),
                    GameRule(icon: .pad(.golden), title: "Descobriu!", detail: "Quem completar a palavra primeiro ganha +\(HangmanScoring.solved)."),
                    GameRule(icon: .symbol("water.waves"), title: "Tchibum!", detail: "As folhas de todos acabaram? Quem escolheu ganha +\(HangmanScoring.escape)."),
                    GameRule(icon: .symbol("arrow.triangle.2.circlepath"), title: "Troca", detail: "Depois, outro escolhe. Sozinho, quem escolhe é o computador."),
                ]
            )
        }
    }
}
