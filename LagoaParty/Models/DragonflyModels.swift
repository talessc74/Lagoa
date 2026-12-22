import Foundation
import CoreGraphics

// MARK: - Pesca de Libélulas: regras puras (sem tela, sem rede)

enum DragonflyKind: String, Codable {
    case common
    case golden

    /// Pontos de uma pega, sem o bônus de combo.
    var points: Int { self == .golden ? 30 : 10 }
}

/// Placar: cada pega seguida, sem errar a língua, vale 5 a mais que a anterior.
enum DragonflyScoring {
    static let comboStep = 5
    static let maxCombo = 6

    /// `combo` é o número de pegas seguidas, contando esta (1 = a primeira).
    static func points(for kind: DragonflyKind, combo: Int) -> Int {
        kind.points + comboStep * (min(max(combo, 1), maxCombo) - 1)
    }
}

/// Quantas libélulas voam e com que pressa, conforme o ritmo escolhido.
struct DragonflyRules: Equatable {
    /// Libélulas no ar ao mesmo tempo com um jogador; cada sapo a mais soma uma.
    let baseCount: Int
    /// Segundos para atravessar a lagoa.
    let crossing: ClosedRange<TimeInterval>
    /// A cada quantas libélulas vem uma dourada.
    let goldenEvery: Int

    /// Douradas são mais ligeiras.
    static let goldenHurry = 0.75
    static let spawnInterval: TimeInterval = 0.5

    init(difficulty: Difficulty) {
        switch difficulty {
        case .calm: (baseCount, crossing, goldenEvery) = (5, 7...9, 5)
        case .breeze: (baseCount, crossing, goldenEvery) = (5, 5...7, 6)
        case .current: (baseCount, crossing, goldenEvery) = (6, 3.8...5.2, 7)
        }
    }

    func maxFlying(players: Int) -> Int { baseCount + max(0, players - 1) }
}

/// Medidas da lagoa da pesca, em coordenadas normalizadas (ver `PondGeometry`).
enum DragonflyField {
    /// Altura em que os sapos ficam sentados.
    static let frogY: CGFloat = 0.88
    /// Faixa por onde as libélulas voam.
    static let sky: ClosedRange<CGFloat> = 0.1...0.62
    /// Quanto a libélula começa e termina fora da lagoa.
    static let margin: CGFloat = 0.1

    /// Lugares repartidos por igual na margem de baixo.
    static func seat(_ index: Int, of count: Int) -> CGPoint {
        CGPoint(x: CGFloat(index + 1) / CGFloat(max(count, 1) + 1), y: frogY)
    }

    /// De onde sai a língua de um sapo sentado em `seat`.
    static func mouth(of seat: CGPoint) -> CGPoint { CGPoint(x: seat.x, y: seat.y - 0.03) }
}

/// Uma libélula no ar. O host sorteia o voo inteiro de uma vez; cada aparelho
/// calcula a posição com o relógio da partida, então todos veem o mesmo voo
/// sem mandar a posição a cada quadro.
struct Dragonfly: Identifiable, Codable, Equatable {
    let id: Int
    let kind: DragonflyKind
    let from: CGPoint
    let to: CGPoint
    let departedAt: TimeInterval
    let crossing: TimeInterval
    /// Tamanho e número das ondas do voo.
    let sway: CGFloat
    let waves: CGFloat

    var fliesRight: Bool { to.x > from.x }

    func hasLeft(at clock: TimeInterval) -> Bool { clock >= departedAt + crossing }

    func position(at clock: TimeInterval) -> CGPoint {
        let t = CGFloat(min(1, max(0, (clock - departedAt) / max(crossing, 0.01))))
        return CGPoint(
            x: from.x + (to.x - from.x) * t,
            y: from.y + (to.y - from.y) * t + sway * sin(t * waves * 2 * .pi)
        )
    }
}

/// Uma língua lançada: vai até o alvo e volta. Se encosta numa libélula no
/// caminho, volta dali com ela.
struct FrogTongue: Codable, Equatable {
    struct Catch: Codable, Equatable {
        let dragonflyId: Int
        let kind: DragonflyKind
        let at: CGPoint
        let time: TimeInterval
        let points: Int
        let combo: Int
    }

    /// Distância que a língua alcança, em alturas da lagoa.
    static let reach: CGFloat = 1
    /// Perto assim da ponta, a libélula gruda (folgado, para dedos pequenos).
    static let stickiness: CGFloat = 0.085
    static let outDuration: TimeInterval = 0.2
    static let backDuration: TimeInterval = 0.25

    let serial: Int
    let playerId: String
    let origin: CGPoint
    let target: CGPoint
    let launchedAt: TimeInterval
    var caught: Catch?

    /// Quando a língua começa a voltar.
    var turnsAt: TimeInterval { caught?.time ?? launchedAt + Self.outDuration }
    var endsAt: TimeInterval { turnsAt + Self.backDuration }

    /// Traz o alvo para dentro do alcance, sem mudar a direção.
    static func clampedTarget(_ target: CGPoint, from origin: CGPoint) -> CGPoint {
        let distance = PondGeometry.distance(origin, target)
        guard distance > reach else { return target }
        let scale = reach / distance
        return CGPoint(x: origin.x + (target.x - origin.x) * scale, y: origin.y + (target.y - origin.y) * scale)
    }

    /// Ponta da língua neste instante.
    func tip(at clock: TimeInterval) -> CGPoint {
        if clock < turnsAt {
            return Self.mix(origin, target, (clock - launchedAt) / Self.outDuration)
        }
        return Self.mix(caught?.at ?? target, origin, (clock - turnsAt) / Self.backDuration)
    }

    private static func mix(_ a: CGPoint, _ b: CGPoint, _ progress: Double) -> CGPoint {
        let t = CGFloat(min(1, max(0, progress)))
        return CGPoint(x: a.x + (b.x - a.x) * t, y: a.y + (b.y - a.y) * t)
    }
}

struct DragonflyStats: Codable, Equatable {
    var caught = 0
    var golden = 0
    var misses = 0
    var bestCombo = 0
}

// MARK: - Rede

/// Foto da pesca que o host manda: a cada acontecimento e, no intervalo, só
/// para acertar o relógio.
struct DragonflySnapshot: Codable, Equatable {
    var matchId: Int
    var sequence: Int
    var phase: GamePhase
    var isPaused: Bool
    var clock: TimeInterval
    var duration: TimeInterval
    var players: [PlayerState]
    var dragonflies: [Dragonfly]
    var tongues: [FrogTongue]
    var stats: [String: DragonflyStats]
}
