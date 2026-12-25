import Foundation

// MARK: - Esconde-esconde de Vaga-lume

/// Tamanho da lagoa e distâncias. As folhas ficam numa grade, numeradas da
/// esquerda para a direita e de cima para baixo; a margem fica à esquerda.
struct HideSeekBoard: Equatable {
    let columns: Int
    let rows: Int

    init(difficulty: Difficulty) {
        switch difficulty {
        case .calm: (columns, rows) = (4, 3)
        case .breeze: (columns, rows) = (5, 4)
        case .current: (columns, rows) = (6, 4)
        }
    }

    var leafCount: Int { columns * rows }

    static func title(for difficulty: Difficulty) -> String {
        "\(HideSeekBoard(difficulty: difficulty).leafCount) folhas"
    }

    func contains(_ leaf: Int) -> Bool { (0..<leafCount).contains(leaf) }
    func column(of leaf: Int) -> Int { leaf % columns }
    func row(of leaf: Int) -> Int { leaf / columns }

    /// Pulos que faltam de uma folha até a outra (na diagonal também vale).
    func distance(from a: Int, to b: Int) -> Int {
        max(abs(column(of: a) - column(of: b)), abs(row(of: a) - row(of: b)))
    }

    /// Da margem (`nil`) só dá para entrar pela primeira coluna; depois, só nas folhas vizinhas.
    func canHop(from leaf: Int?, to target: Int) -> Bool {
        guard contains(target) else { return false }
        guard let leaf else { return column(of: target) == 0 }
        return distance(from: leaf, to: target) == 1
    }
}

/// Pontos do Esconde-esconde: achar em menos saltos vale mais.
enum HideSeekScoring {
    /// Achou no primeiro salto.
    static let bestFind = 10
    /// Ninguém achou: pontos de quem se escondeu.
    static let escape = 5

    /// Cada salto a mais tira 1 ponto; achar sempre vale pelo menos 1.
    static func find(hops: Int) -> Int { max(1, bestFind - max(0, hops - 1)) }
}

/// Dica de quente e frio: o brilho que o sapo vê na folha onde está.
enum HideSeekGlow: Int, Codable, CaseIterable {
    case cold = 1
    case warm
    case hot
    case boiling

    /// `nil` em cima do vaga-lume: aí ele já foi achado.
    init?(distance: Int) {
        switch distance {
        case ..<1: return nil
        case 1: self = .boiling
        case 2: self = .hot
        case 3: self = .warm
        default: self = .cold
        }
    }

    var title: String {
        switch self {
        case .cold: return "Frio…"
        case .warm: return "Morno"
        case .hot: return "Quente!"
        case .boiling: return "Quentíssimo!"
        }
    }

    /// Força da luz, de 0 a 1.
    var strength: Double { Double(rawValue) / Double(Self.allCases.count) }

    /// Segundos de um pisca ao outro. Nunca passa de 2 piscadas por segundo.
    var blinkPeriod: TimeInterval {
        switch self {
        case .cold: return 2.4
        case .warm: return 1.6
        case .hot: return 0.95
        case .boiling: return 0.55
        }
    }
}

enum HideSeekStage: String, Codable {
    /// O vaga-lume está escolhendo a folha.
    case hiding
    /// Os sapos estão procurando.
    case seeking
    /// Mostra onde ele estava, antes da próxima rodada.
    case reveal
}

/// Um sapo que procura. A posição dos sapos todo mundo vê.
struct HideSeekFrog: Codable, Equatable {
    /// Folha onde está (`nil`: na margem).
    var leaf: Int?
    /// Folha para onde está pulando agora.
    var hopTo: Int?
    /// Saltos dados na rodada: anima a tela a cada salto e decide os pontos de quem achar.
    var hopSerial = 0
}

/// Como terminou uma rodada. Só existe depois que o esconderijo foi revelado.
struct HideSeekResult: Codable, Equatable {
    let serial: Int
    /// `nil`: quem escondeu foi o computador.
    let hiderId: String?
    /// `nil`: o tempo acabou e ninguém achou.
    let finderId: String?
    let leaf: Int
    /// Saltos de quem achou. `nil`: ninguém achou, ou o host tem uma versão antiga.
    var hops: Int?

    /// Pontos que a rodada deu.
    var points: Int {
        guard finderId != nil else { return hiderId == nil ? 0 : HideSeekScoring.escape }
        return hops.map(HideSeekScoring.find) ?? 1
    }
}

/// O que um cliente pede ao host.
enum HideSeekMove: Codable, Equatable {
    case hide(leaf: Int)
    case hop(leaf: Int)
}

/// Foto da partida para UM jogador. O esconderijo só vai para quem se escondeu
/// (ou para todos, depois da rodada); os outros recebem só o próprio brilho.
struct HideSeekSnapshot: Codable, Equatable {
    var matchId: Int
    var sequence: Int
    var phase: GamePhase
    var stage: HideSeekStage
    var players: [PlayerState]
    var hiderId: String?
    /// Rodada atual, a partir de 1.
    var round: Int
    var roundCount: Int
    var timeLeft: TimeInterval
    var frogs: [String: HideSeekFrog]
    var searched: [Int]
    var glow: HideSeekGlow?
    var hiddenLeaf: Int?
    var lastResult: HideSeekResult?
    var finds: [String: Int]
    var difficulty: Difficulty
}

extension RoundSummary {
    /// Pódio do Esconde-esconde: o destaque é quem achou mais vaga-lumes.
    init(hideSeekPlayers players: [PlayerState], finds: [String: Int]) {
        self.init(players: players, stats: finds.mapValues { PlayerStats(fireflies: $0) }, mode: .hideSeek)
    }
}
