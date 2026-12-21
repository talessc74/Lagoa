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
}

/// O que acontece quando a criança quer jogar sem ninguém na sala.
enum SoloPlay: Equatable {
    case alone
    case againstComputer
    /// Só com mais gente: a tela oferece criar uma sala.
    case needsFriends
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

// MARK: - Catálogo

/// Para pôr um jogo novo na tela de escolha:
/// 1. crie o `case` em `GameMode` (a ordem dos cases é a ordem na tela);
/// 2. crie a simulação (um `GamePreviewScene` nesta pasta);
/// 3. descreva o jogo aqui. O compilador cobra: sem isto o app não compila.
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
                scene: VersusPreview.self
            )
        case .team:
            return GameInfo(
                title: "Equipe",
                tagline: "Todos juntos num placar só!",
                players: 2...4,
                solo: .needsFriends,
                emblem: .pad(.giant),
                scene: TeamPreview.self
            )
        case .battle:
            return GameInfo(
                title: "Batalha dos Sapos",
                tagline: "Ache os sapinhos escondidos!",
                players: 2...2,
                solo: .againstComputer,
                emblem: .surprisedFrog,
                scene: BattlePreview.self
            )
        case .memory:
            return GameInfo(
                title: "Jogo da Memória",
                tagline: "Ache as figuras iguais!",
                players: 1...4,
                solo: .alone,
                emblem: .figure(.borboleta),
                scene: MemoryPreview.self
            )
        }
    }
}
