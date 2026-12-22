import Foundation
import CoreGraphics

// MARK: - Pega-pega do Jacaré: o que todos os aparelhos veem

/// Medidas e pontos do Pega-pega. Distâncias em alturas da lagoa: a lagoa vai
/// de (0, 0) a (4/3, 1).
struct TagRules: Codable, Equatable {
    static let pondSize = CGSize(width: 4.0 / 3.0, height: 1)
    static let padRadius: CGFloat = 0.1
    /// Alcance do pulo, de centro a centro de folha.
    static let hopReach: CGFloat = 0.5
    static let hopDuration: TimeInterval = 0.5
    /// Descanso do sapo entre um pulo e outro.
    static let hopRest: TimeInterval = 0.2
    /// O jacaré pega quando a cabeça chega a esta distância do sapo pousado.
    static let catchDistance: CGFloat = 0.12
    /// Depois de pegar, o jacaré para um pouquinho para dar risada.
    static let giggleDuration: TimeInterval = 1.2
    /// O sapo pego volta para a lagoa depois deste tempo, com uma bolha protetora.
    static let returnDelay: TimeInterval = 2
    static let bubbleDuration: TimeInterval = 2
    static let readyDuration: TimeInterval = 3
    static let recapDuration: TimeInterval = 3
    static let coinInterval: TimeInterval = 1.2
    static let maxCoins = 4

    static let coinPoints = 10
    static let catchPoints = 30
    /// Sapo que terminou a rodada sem ser pego.
    static let escapePoints = 50

    /// Quanto dura cada rodada (cada vez de ser jacaré).
    var turnDuration: TimeInterval
    /// Quantas vezes cada um é o jacaré.
    var turnsPerPlayer: Int
    /// Velocidade do jacaré, em alturas da lagoa por segundo.
    var crocSpeed: CGFloat

    /// Divide o tempo da partida igualmente: todos são jacaré o mesmo número de vezes.
    init(difficulty: Difficulty, duration: Int, playerCount: Int) {
        let share = Double(duration) / Double(max(1, playerCount))
        turnsPerPlayer = max(1, Int(share / 30))
        turnDuration = max(20, share / Double(turnsPerPlayer))
        switch difficulty {
        case .calm: crocSpeed = 0.26
        case .breeze: crocSpeed = 0.34
        case .current: crocSpeed = 0.42
        }
    }

    static func distance(_ a: CGPoint, _ b: CGPoint) -> CGFloat {
        let dx = a.x - b.x
        let dy = a.y - b.y
        return (dx * dx + dy * dy).squareRoot()
    }

    /// O ponto mais perto que fica dentro da água.
    static func clamped(_ point: CGPoint) -> CGPoint {
        let margin: CGFloat = 0.05
        guard point.x.isFinite, point.y.isFinite else {
            return CGPoint(x: pondSize.width / 2, y: pondSize.height / 2)
        }
        return CGPoint(
            x: min(pondSize.width - margin, max(margin, point.x)),
            y: min(pondSize.height - margin, max(margin, point.y))
        )
    }
}

struct TagPad: Identifiable, Codable, Equatable {
    let id: Int
    var center: CGPoint
}

struct TagCoin: Identifiable, Codable, Equatable {
    let id: Int
    let padId: Int
    let bornAt: TimeInterval
}

struct TagHop: Codable, Equatable {
    let fromPadId: Int
    let startedAt: TimeInterval
}

struct TagFrog: Identifiable, Codable, Equatable {
    let playerId: String
    /// Folha onde está ou, no ar, para onde vai.
    var padId: Int
    var hop: TagHop?
    var restUntil: TimeInterval = 0
    /// Toque feito no meio do pulo: sai assim que pousar.
    var queuedPadId: Int?
    /// Foi pego e volta para a lagoa neste horário.
    var returnsAt: TimeInterval?
    /// Com bolha o jacaré não pega.
    var bubbleUntil: TimeInterval = 0
    var timesCaught = 0

    var id: String { playerId }
    var isCaught: Bool { returnsAt != nil }
}

struct TagCroc: Codable, Equatable {
    var playerId: String
    /// Onde está a cabeça.
    var position: CGPoint
    var target: CGPoint?
    /// Para onde olha, em radianos (0 = direita).
    var heading: Double = 0
    /// Rindo depois de pegar um sapo: não nada nem pega.
    var gigglesUntil: TimeInterval = 0
}

enum TagStage: String, Codable {
    /// Mostra quem é o jacaré; ninguém se mexe.
    case ready
    case chase
    /// Fim da rodada: quem escapou ganha o bônus.
    case recap
}

/// Acontecimento recente, para sons, vibração e os "+10" na tela.
struct TagEvent: Identifiable, Codable, Equatable {
    enum Kind: String, Codable {
        case hop, coin, caught, escaped
    }

    static let lifetime: TimeInterval = 1.4

    /// Cresce a cada acontecimento da partida.
    let id: Int
    let kind: Kind
    /// Quem fez (no `caught`, o jacaré).
    let playerId: String
    /// No `caught`, o sapo que foi pego.
    var frogId: String?
    let position: CGPoint
    let at: TimeInterval

    var points: Int {
        switch kind {
        case .hop: return 0
        case .coin: return TagRules.coinPoints
        case .caught: return TagRules.catchPoints
        case .escaped: return TagRules.escapePoints
        }
    }
}

struct TagStats: Codable, Equatable {
    var coins = 0
    var catches = 0
    var escapes = 0
}

/// Tudo o que se vê na lagoa. Nada aqui é segredo, então o host manda igual
/// para todos.
struct TagState: Codable, Equatable {
    var rules: TagRules
    var phase: GamePhase = .playing
    var stage: TagStage = .ready
    var clock: TimeInterval = 0
    var stageEndsAt: TimeInterval = 0
    var players: [PlayerState]
    /// Quem é o jacaré em cada rodada.
    var crocOrder: [String]
    var turnIndex = 0
    var pads: [TagPad] = []
    var frogs: [TagFrog] = []
    var croc: TagCroc
    var coins: [TagCoin] = []
    var events: [TagEvent] = []
    var stats: [String: TagStats] = [:]

    var secondsLeft: Int { Int(max(0, stageEndsAt - clock).rounded(.up)) }
    var isChasing: Bool { phase == .playing && stage == .chase }
    var crocIsGiggling: Bool { clock < croc.gigglesUntil }

    func player(_ id: String) -> PlayerState? { players.first { $0.id == id } }
    func pad(_ id: Int) -> TagPad? { pads.first { $0.id == id } }
    func frog(_ playerId: String) -> TagFrog? { frogs.first { $0.playerId == playerId } }
    func isCroc(_ playerId: String) -> Bool { croc.playerId == playerId }

    /// 0…1 no meio do pulo; `nil` com o sapo parado.
    func hopProgress(of frog: TagFrog) -> Double? {
        guard let hop = frog.hop else { return nil }
        return min(1, max(0, (clock - hop.startedAt) / TagRules.hopDuration))
    }

    func position(of frog: TagFrog) -> CGPoint {
        let end = pad(frog.padId)?.center ?? .zero
        guard let hop = frog.hop, let progress = hopProgress(of: frog), let start = pad(hop.fromPadId)?.center else {
            return end
        }
        let t = CGFloat(progress)
        return CGPoint(x: start.x + (end.x - start.x) * t, y: start.y + (end.y - start.y) * t)
    }

    func hasBubble(_ frog: TagFrog) -> Bool { !frog.isCaught && clock < frog.bubbleUntil }

    /// Outro sapo já está nesta folha (ou pulando para ela).
    func isTaken(_ padId: Int, except playerId: String) -> Bool {
        frogs.contains { $0.playerId != playerId && !$0.isCaught && $0.padId == padId }
    }

    /// Folhas para onde este sapo pode pular da folha em que está.
    func reachablePads(for frog: TagFrog) -> [TagPad] {
        guard let origin = pad(frog.padId)?.center else { return [] }
        return pads.filter {
            $0.id != frog.padId
                && TagRules.distance($0.center, origin) <= TagRules.hopReach
                && !isTaken($0.id, except: frog.playerId)
        }
    }

    /// Folha tocada: a mais perto do dedo, com folga para dedos pequenos.
    func pad(near point: CGPoint) -> TagPad? {
        pads.filter { TagRules.distance($0.center, point) <= TagRules.padRadius * 1.6 }
            .min { TagRules.distance($0.center, point) < TagRules.distance($1.center, point) }
    }

    /// Só o que é movimento: relógio e nado. O cliente usa entre uma foto e
    /// outra do host, sem decidir nada.
    mutating func glide(by delta: TimeInterval) {
        clock += delta
        guard isChasing, !crocIsGiggling, let target = croc.target else { return }
        let dx = target.x - croc.position.x
        let dy = target.y - croc.position.y
        let distance = (dx * dx + dy * dy).squareRoot()
        let step = rules.crocSpeed * CGFloat(delta)
        if distance <= max(step, 0.001) {
            croc.position = target
            croc.target = nil
        } else {
            croc.position.x += dx / distance * step
            croc.position.y += dy / distance * step
            croc.turn(toward: atan2(Double(dy), Double(dx)), delta: delta)
        }
    }
}

extension TagCroc {
    /// Vira aos poucos, pelo lado mais curto.
    mutating func turn(toward angle: Double, delta: TimeInterval) {
        let difference = (angle - heading).remainder(dividingBy: 2 * .pi)
        heading += difference * min(1, delta * 10)
    }
}

// MARK: - Rede

/// Foto do Pega-pega que o host manda (~16 vezes por segundo).
struct TagSnapshot: Codable, Equatable {
    var matchId: Int
    var sequence: Int
    var state: TagState
}

/// Cliente → host: o que o jogador fez.
enum TagMove: Codable, Equatable {
    /// Sapo: pular nesta folha.
    case hop(padId: Int)
    /// Jacaré: nadar até este ponto.
    case swim(to: CGPoint)
}

/// Separa os acontecimentos que a tela ainda não tocou. Cada um aparece em
/// várias fotos seguidas, porque uma foto pode se perder no caminho.
struct TagEventReader {
    private var lastId = 0
    private var lastClock: TimeInterval = 0

    mutating func fresh(in state: TagState) -> [TagEvent] {
        // O relógio voltou: partida nova, com a contagem do começo.
        if state.clock < lastClock - 1 { lastId = 0 }
        lastClock = state.clock
        let events = state.events.filter { $0.id > lastId }
        lastId = max(lastId, events.map(\.id).max() ?? 0)
        return events
    }
}
