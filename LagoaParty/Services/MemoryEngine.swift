import Foundation
import Observation

/// Resultado de um toque numa folha do jogo da memória.
enum MemoryTapOutcome: Equatable {
    /// O sapinho saiu pulando (host ou treino).
    case hopping
    /// Cliente: pedido enviado ao host.
    case requested
    case notYourTurn
    /// Folha já virada ou com par achado.
    case unavailable
    /// Ainda pulando, ou as duas folhas viradas esperando desvirar.
    case busy
    case notPlaying
}

/// Regras do Jogo da Memória na lagoa.
///
/// Cada um joga na sua vez: o sapinho pula numa vitória-régia e revela a
/// figura. Duas figuras iguais: o jogador fica com o par e joga de novo.
/// Diferentes: as folhas desviram e a vez passa. Quando todos os pares saem,
/// ganha quem tiver mais.
///
/// Como o `GameEngine`, roda em modo autoridade (host ou treino) ou espelho
/// (cliente, só mostra a foto do host e pede pulos).
@MainActor
@Observable
final class MemoryEngine: Identifiable {
    static let hopDuration: TimeInterval = 0.45
    /// Par certo: tempo para todo mundo ver antes de a folha ficar marcada.
    static let matchPause: TimeInterval = 0.8
    /// Par errado: tempo para decorar antes de desvirar.
    static let missPause: TimeInterval = 1.6
    /// Cliente: tempo máximo esperando o host responder a um pedido de pulo.
    static let requestTimeout: TimeInterval = 1.0

    let id = UUID()
    let isMirror: Bool
    private(set) var difficulty: Difficulty

    /// Cliente: pede ao host o pulo nesta folha.
    @ObservationIgnored var onFlipRequest: ((Int) -> Void)?
    /// Host: algo mudou (hora de mandar a foto).
    @ObservationIgnored var onChange: (() -> Void)?
    /// Cresce a cada mudança de estado.
    @ObservationIgnored private(set) var revision = 0

    private(set) var phase: GamePhase = .lobby
    private(set) var players: [PlayerState]
    private(set) var tiles: [MemoryTile] = []
    private(set) var currentPlayerId: String?
    private(set) var revealed: [Int] = []
    private(set) var hop: MemoryHop?
    private(set) var frogTileId: Int?
    private(set) var lastResult: MemoryTurnResult?
    private(set) var stats: [String: MemoryStats] = [:]

    @ObservationIgnored private var deck: [MemoryFigure] = []
    @ObservationIgnored private var rng: SeededGenerator
    @ObservationIgnored private var clock: TimeInterval = 0
    @ObservationIgnored private var lastNow: TimeInterval?
    @ObservationIgnored private var hopEndsAt: TimeInterval?
    @ObservationIgnored private var resolveAt: TimeInterval?
    @ObservationIgnored private var streak = 0
    @ObservationIgnored private var nextSerial = 0
    /// Quem começa a próxima rodada (gira a cada "Jogar de novo").
    @ObservationIgnored private var firstPlayerIndex = 0
    @ObservationIgnored private var pendingRequestAt: TimeInterval?
    /// Cliente: o host disse que o sapinho está no ar.
    private var hostIsHopping = false

    init(
        players: [PlayerState],
        difficulty: Difficulty = .breeze,
        seed: UInt64 = .random(in: 0...UInt64.max),
        isMirror: Bool = false
    ) {
        self.players = players
        self.difficulty = difficulty
        self.isMirror = isMirror
        self.rng = SeededGenerator(seed: seed)
    }

    // MARK: Estado derivado

    var pairCount: Int { tiles.count / 2 }
    var pairsLeft: Int { tiles.filter { !$0.isMatched }.count / 2 }
    var currentPlayer: PlayerState? { currentPlayerId.flatMap(player) }
    var isHopping: Bool { hostIsHopping || hopEndsAt != nil || pendingRequestAt != nil }
    /// As duas folhas estão viradas, esperando o resultado.
    var isResolving: Bool { revealed.count == 2 }

    func player(_ id: String) -> PlayerState? { players.first { $0.id == id } }
    func tile(_ id: Int) -> MemoryTile? { tiles.first { $0.id == id } }

    func canFlip(_ tileId: Int, by playerId: String) -> MemoryTapOutcome? {
        guard phase == .playing else { return .notPlaying }
        guard currentPlayerId == playerId else { return .notYourTurn }
        guard !isHopping, revealed.count < 2 else { return .busy }
        guard let tile = tile(tileId), !tile.isMatched, !revealed.contains(tileId) else { return .unavailable }
        return nil
    }

    // MARK: Rodada

    func setPlayers(_ newPlayers: [PlayerState]) {
        players = newPlayers.map { PlayerState(id: $0.id, name: $0.name, colorHex: $0.colorHex) }
    }

    func setDifficulty(_ newDifficulty: Difficulty) {
        difficulty = newDifficulty
    }

    /// Embaralha as folhas e começa. Quem começa gira a cada rodada.
    func start() {
        guard !isMirror else { return }
        var figures = MemoryFigure.allCases
        figures.shuffle(using: &rng)
        let chosen = figures.prefix(MemoryBoard.pairCount(for: difficulty))
        var newDeck = chosen.flatMap { [$0, $0] }
        newDeck.shuffle(using: &rng)
        start(deck: newDeck)
    }

    /// Começa com as figuras nesta ordem (testes).
    func start(deck newDeck: [MemoryFigure]) {
        guard !isMirror else { return }
        deck = newDeck
        tiles = newDeck.indices.map { MemoryTile(id: $0) }
        for index in players.indices { players[index].score = 0 }
        stats = Dictionary(uniqueKeysWithValues: players.map { ($0.id, MemoryStats()) })
        revealed = []
        hop = nil
        frogTileId = nil
        lastResult = nil
        hopEndsAt = nil
        resolveAt = nil
        streak = 0
        if players.isEmpty {
            currentPlayerId = nil
        } else {
            currentPlayerId = players[firstPlayerIndex % players.count].id
            firstPlayerIndex += 1
        }
        phase = .playing
        changed()
    }

    /// Jogador saiu da sala. Se era a vez dele, as folhas desviram e a vez passa.
    func removePlayer(_ playerId: String) {
        guard !isMirror, let index = players.firstIndex(where: { $0.id == playerId }) else { return }
        let wasCurrent = currentPlayerId == playerId
        let nextId = wasCurrent ? playerAfter(playerId) : currentPlayerId
        players.remove(at: index)
        if wasCurrent {
            revealed = []
            hopEndsAt = nil
            resolveAt = nil
            frogTileId = nil
            streak = 0
            currentPlayerId = nextId == playerId ? nil : nextId
            // Esconde de novo a folha que ele deixou virada.
            updateFaces()
        }
        changed()
    }

    // MARK: Toques

    /// Toque do jogador numa folha.
    @discardableResult
    func flip(_ tileId: Int, by playerId: String) -> MemoryTapOutcome {
        if let refusal = canFlip(tileId, by: playerId) { return refusal }
        if isMirror {
            pendingRequestAt = clock
            onFlipRequest?(tileId)
            return .requested
        }
        nextSerial += 1
        hop = MemoryHop(serial: nextSerial, playerId: playerId, tileId: tileId)
        hopEndsAt = clock + Self.hopDuration
        changed()
        return .hopping
    }

    /// Host: pedido de pulo vindo de um cliente.
    @discardableResult
    func remoteFlip(_ tileId: Int, by playerId: String) -> MemoryTapOutcome {
        guard !isMirror else { return .notPlaying }
        return flip(tileId, by: playerId)
    }

    // MARK: Tempo

    func tick(now: TimeInterval) {
        defer { lastNow = now }
        guard let last = lastNow else { return }
        advance(by: min(max(0, now - last), 0.25))
    }

    func advance(by delta: TimeInterval) {
        clock += delta
        if isMirror {
            if let sent = pendingRequestAt, clock - sent > Self.requestTimeout { pendingRequestAt = nil }
            return
        }
        guard phase == .playing else { return }
        if let end = hopEndsAt, clock >= end { land() }
        if let end = resolveAt, clock >= end { resolve() }
    }

    private func land() {
        hopEndsAt = nil
        guard let hop, tile(hop.tileId) != nil else { return }
        frogTileId = hop.tileId
        revealed.append(hop.tileId)
        updateFaces()
        if revealed.count == 2 {
            resolveAt = clock + (isPair ? Self.matchPause : Self.missPause)
        }
        changed()
    }

    private var isPair: Bool {
        revealed.count == 2 && deck[revealed[0]] == deck[revealed[1]]
    }

    private func resolve() {
        resolveAt = nil
        guard revealed.count == 2, let playerId = currentPlayerId else {
            revealed = []
            updateFaces()
            return
        }
        nextSerial += 1
        let figure = deck[revealed[0]]
        if isPair {
            for id in revealed {
                if let index = tiles.firstIndex(where: { $0.id == id }) { tiles[index].matchedBy = playerId }
            }
            if let index = players.firstIndex(where: { $0.id == playerId }) { players[index].score += 1 }
            streak += 1
            stats[playerId, default: MemoryStats()].pairs += 1
            stats[playerId, default: MemoryStats()].bestStreak = max(stats[playerId]?.bestStreak ?? 0, streak)
            lastResult = MemoryTurnResult(serial: nextSerial, kind: .match, playerId: playerId, figure: figure)
            revealed = []
            if tiles.allSatisfy(\.isMatched) { phase = .finished }
        } else {
            stats[playerId, default: MemoryStats()].misses += 1
            lastResult = MemoryTurnResult(serial: nextSerial, kind: .miss, playerId: playerId, figure: nil)
            revealed = []
            streak = 0
            frogTileId = nil
            currentPlayerId = playerAfter(playerId)
        }
        updateFaces()
        changed()
    }

    private func playerAfter(_ playerId: String) -> String? {
        guard let index = players.firstIndex(where: { $0.id == playerId }) else { return players.first?.id }
        return players[(index + 1) % players.count].id
    }

    /// Só a folha virada ou com par achado mostra a figura.
    private func updateFaces() {
        for index in tiles.indices {
            let visible = tiles[index].isMatched || revealed.contains(tiles[index].id)
            tiles[index].figure = visible && deck.indices.contains(tiles[index].id) ? deck[tiles[index].id] : nil
        }
    }

    private func changed() {
        revision += 1
        onChange?()
    }

    // MARK: Rede

    func snapshot(matchId: Int, sequence: Int) -> MemorySnapshot {
        MemorySnapshot(
            matchId: matchId, sequence: sequence, phase: phase, players: players, tiles: tiles,
            currentPlayerId: currentPlayerId, revealed: revealed, hop: hop, isHopping: hopEndsAt != nil, frogTileId: frogTileId,
            lastResult: lastResult, stats: stats, difficulty: difficulty
        )
    }

    /// Cliente: troca o estado pela foto do host.
    func apply(_ snapshot: MemorySnapshot) {
        guard isMirror else { return }
        if snapshot.hop != hop || snapshot.currentPlayerId != currentPlayerId { pendingRequestAt = nil }
        phase = snapshot.phase
        players = snapshot.players
        tiles = snapshot.tiles
        currentPlayerId = snapshot.currentPlayerId
        revealed = snapshot.revealed
        hop = snapshot.hop
        hostIsHopping = snapshot.isHopping
        frogTileId = snapshot.frogTileId
        lastResult = snapshot.lastResult
        stats = snapshot.stats
        difficulty = snapshot.difficulty
        revision += 1
    }
}
