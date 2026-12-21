import Foundation

// MARK: - Jogo da Memória

/// Figura escondida embaixo de uma vitória-régia. Desenhos próprios do jogo
/// (ver `MemoryFigureView`).
enum MemoryFigure: String, Codable, CaseIterable, Identifiable {
    case flor
    case peixinho
    case libelula
    case joaninha
    case caracol
    case borboleta
    case cogumelo
    case girino
    case abelha
    case trevo
    case concha
    case lua

    var id: String { rawValue }

    var displayName: String {
        switch self {
        case .flor: return "Flor"
        case .peixinho: return "Peixinho"
        case .libelula: return "Libélula"
        case .joaninha: return "Joaninha"
        case .caracol: return "Caracol"
        case .borboleta: return "Borboleta"
        case .cogumelo: return "Cogumelo"
        case .girino: return "Girino"
        case .abelha: return "Abelha"
        case .trevo: return "Trevo"
        case .concha: return "Concha"
        case .lua: return "Lua"
        }
    }
}

/// Quantos pares cada ritmo do lobby põe na lagoa.
enum MemoryBoard {
    static func pairCount(for difficulty: Difficulty) -> Int {
        switch difficulty {
        case .calm: return 6
        case .breeze: return 8
        case .current: return 12
        }
    }

    /// Colunas da grade (lagoa deitada): 12 → 4×3, 16 → 4×4, 24 → 6×4.
    static func columns(forTiles count: Int) -> Int {
        count > 16 ? 6 : 4
    }

    static func title(for difficulty: Difficulty) -> String {
        "\(pairCount(for: difficulty)) pares"
    }
}

/// Uma vitória-régia do tabuleiro, como todos veem: a figura só aparece
/// quando a folha está virada (ou o par já foi achado).
struct MemoryTile: Identifiable, Codable, Equatable {
    let id: Int
    /// `nil` enquanto a folha está virada para baixo.
    var figure: MemoryFigure?
    /// Quem achou o par desta folha.
    var matchedBy: String?

    var isMatched: Bool { matchedBy != nil }
}

/// Um pulo do sapinho até uma folha. `serial` cresce a cada pulo (a tela anima
/// quando ele muda).
struct MemoryHop: Codable, Equatable {
    let serial: Int
    let playerId: String
    let tileId: Int
}

/// Como terminou a última tentativa (som, vibração e balão na tela).
struct MemoryTurnResult: Codable, Equatable {
    enum Kind: String, Codable { case match, miss }
    let serial: Int
    let kind: Kind
    let playerId: String
    let figure: MemoryFigure?
}

struct MemoryStats: Codable, Equatable {
    var pairs = 0
    var misses = 0
    /// Maior número de pares seguidos numa mesma vez.
    var bestStreak = 0
}

/// Foto do jogo da memória que o host manda. As figuras das folhas viradas
/// para baixo não vão na foto: o cliente não tem como espiar.
struct MemorySnapshot: Codable, Equatable {
    var matchId: Int
    var sequence: Int
    var phase: GamePhase
    var players: [PlayerState]
    var tiles: [MemoryTile]
    var currentPlayerId: String?
    var revealed: [Int]
    var hop: MemoryHop?
    /// O sapinho ainda está no ar (a folha do pulo ainda não virou).
    var isHopping: Bool
    /// Folha onde o sapinho da vez está agora (`nil`: na margem).
    var frogTileId: Int?
    var lastResult: MemoryTurnResult?
    var stats: [String: MemoryStats]
    var difficulty: Difficulty
}
