import Foundation
import CoreGraphics

// MARK: - Dança das Folhas (regras em `Design/DancaDasFolhas.md`)

enum DanceStage: String, Codable {
    /// As folhas sobem; todo mundo já pode pular.
    case ready
    /// A música toca e os sapos pulam por onde quiserem.
    case music
    /// A música parou: cada um corre para uma das folhas que sobraram.
    case scramble
    /// Mostra quem ficou sem folha.
    case reveal
    case finished
}

/// Um pulo no ar. A posição sai do relógio do jogo, então host e clientes
/// desenham o mesmo arco sem mandar foto a cada quadro.
struct DanceHop: Codable, Equatable {
    let from: CGPoint
    let to: CGPoint
    let start: TimeInterval
    let duration: TimeInterval
    /// Folha que o sapo quer pegar (só depois que a música para).
    let leafId: Int?

    var end: TimeInterval { start + duration }

    func progress(at clock: TimeInterval) -> Double {
        min(1, max(0, (clock - start) / max(duration, 0.01)))
    }

    func position(at clock: TimeInterval) -> CGPoint {
        let t = CGFloat(progress(at: clock))
        return CGPoint(x: from.x + (to.x - from.x) * t, y: from.y + (to.y - from.y) * t)
    }
}

struct DanceFrog: Identifiable, Codable, Equatable {
    let id: String
    /// Onde está parado (ou de onde saiu, durante um pulo).
    var position: CGPoint
    var hop: DanceHop?
    /// Folha que ele pegou nesta dança.
    var leafId: Int?
    /// Número da dança em que saiu (`nil` = continua dançando).
    var outInDance: Int?

    var isOut: Bool { outInDance != nil }

    func position(at clock: TimeInterval) -> CGPoint { hop?.position(at: clock) ?? position }
}

struct DanceLeaf: Identifiable, Codable, Equatable {
    let id: Int
    /// Coordenadas normalizadas, como em `PondGeometry`.
    let position: CGPoint
    /// Quando começou a afundar (`nil` = está boiando).
    var sankAt: TimeInterval?
    /// Quem pegou esta folha.
    var ownerId: String?

    /// Raio em alturas da lagoa. Grande, para dedo pequeno.
    static let radius: CGFloat = 0.115
}

/// Números que mudam com o ritmo escolhido no lobby.
struct DanceRules: Equatable {
    /// Quanto dura a música: sorteado a cada dança, para ninguém adivinhar.
    let music: ClosedRange<TimeInterval>
    /// Tempo máximo para pegar uma folha.
    let scramble: TimeInterval
    /// Tempo que o sapo do computador leva para perceber que a música parou.
    let botReaction: ClosedRange<TimeInterval>

    init(difficulty: Difficulty) {
        switch difficulty {
        case .calm:
            music = 6...10
            scramble = 9
            botReaction = 1.3...2.4
        case .breeze:
            music = 5...9
            scramble = 7
            botReaction = 0.8...1.6
        case .current:
            music = 3...8
            scramble = 5
            botReaction = 0.45...0.95
        }
    }
}

/// Foto da dança que o host manda. Nunca diz quando a música vai parar nem
/// quais folhas vão sobrar.
struct DanceSnapshot: Codable, Equatable {
    var matchId: Int
    var sequence: Int
    var stage: DanceStage
    var clock: TimeInterval
    /// Quando as folhas desta dança começaram a subir.
    var danceStartedAt: TimeInterval
    var danceNumber: Int
    var players: [PlayerState]
    var frogs: [DanceFrog]
    var leaves: [DanceLeaf]
    /// Quem saiu na última dança.
    var lastOut: [String]
    var winnerId: String?
    var difficulty: Difficulty
}
