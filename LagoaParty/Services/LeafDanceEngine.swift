import Foundation
import CoreGraphics
import Observation

/// Resultado de um toque na Dança das Folhas.
enum DanceTapOutcome: Equatable {
    case hopping
    /// O sapo está no ar: pula para lá assim que cair.
    case queued
    /// Cliente: pedido enviado ao host.
    case requested
    /// Já tem uma folha: agora é só esperar.
    case safe
    /// Outro sapo chegou primeiro nesta folha.
    case taken
    /// A música parou e o toque não foi perto de nenhuma folha boiando.
    case water
    /// Já saiu da dança (ou só está assistindo).
    case out
    case notPlaying
}

/// Dança das Folhas: a dança das cadeiras da lagoa.
///
/// A música toca e os sapos pulam por onde quiserem. Quando ela para, sobra
/// uma folha a menos do que o número de sapos. Quem fica sem folha sai, as
/// folhas sobem de novo e a música volta, até restar um sapo.
///
/// Como o `MemoryEngine`, roda em modo autoridade (host ou treino) ou espelho
/// (cliente: mostra a foto do host e pede pulos).
@MainActor
@Observable
final class LeafDanceEngine: Identifiable {
    static let readyDuration: TimeInterval = 1.8
    static let revealDuration: TimeInterval = 2.6
    /// Folhas de cada dança. Quando a música para, as que ficam precisam estar vazias,
    /// então tem de haver folha para todos e mais uma para quase todos.
    static func leafCount(for frogs: Int) -> Int { max(8, frogs * 2) }
    /// Quantos sapos dançam no treino, contando com a criança.
    static let practiceFrogs = 4
    /// O host manda uma foto pelo menos neste intervalo, para acertar os relógios.
    static let syncInterval: TimeInterval = 1
    /// Toque até esta quantidade de raios do centro ainda vale para a folha.
    static let tapReach: CGFloat = 1.6

    let id = UUID()
    let isMirror: Bool
    private(set) var difficulty: Difficulty

    /// Cliente: pede ao host um pulo para este ponto.
    @ObservationIgnored var onHopRequest: ((CGPoint) -> Void)?
    /// Host: algo mudou (hora de mandar a foto).
    @ObservationIgnored var onChange: (() -> Void)?

    private(set) var stage: DanceStage = .ready
    private(set) var players: [PlayerState]
    private(set) var frogs: [DanceFrog] = []
    private(set) var leaves: [DanceLeaf] = []
    private(set) var danceNumber = 0
    private(set) var lastOut: [String] = []
    private(set) var winnerId: String?
    /// Relógio do jogo. Muda a cada quadro, por isso não avisa a tela sozinho.
    @ObservationIgnored private(set) var clock: TimeInterval = 0
    @ObservationIgnored private(set) var danceStartedAt: TimeInterval = 0

    @ObservationIgnored private let botIds: Set<String>
    @ObservationIgnored private var rng: SeededGenerator
    @ObservationIgnored private var lastNow: TimeInterval?
    @ObservationIgnored private var stageEndsAt: TimeInterval = 0
    @ObservationIgnored private var lastSyncAt: TimeInterval = 0
    /// Toque feito com o sapo no ar, por jogador.
    @ObservationIgnored private var queuedTaps: [String: CGPoint] = [:]
    @ObservationIgnored private var botActsAt: [String: TimeInterval] = [:]
    @ObservationIgnored private var needsBroadcast = false

    /// Host (`isMirror` falso) já começa a primeira dança.
    init(
        players: [PlayerState],
        botIds: Set<String> = [],
        difficulty: Difficulty = .breeze,
        seed: UInt64 = .random(in: 0...UInt64.max),
        isMirror: Bool = false
    ) {
        self.players = players
        self.botIds = botIds
        self.difficulty = difficulty
        self.isMirror = isMirror
        self.rng = SeededGenerator(seed: seed)
        if !isMirror { start() }
    }

    /// Treino: a criança e três sapos do computador, cada um de uma cor.
    static func practice(
        player: PlayerState, difficulty: Difficulty, seed: UInt64 = .random(in: 0...UInt64.max)
    ) -> LeafDanceEngine {
        let colors = FrogColor.allCases.map(\.hex).filter { $0 != player.colorHex }
        let bots = zip(["Pipoca", "Pingo", "Bolota"], colors).prefix(practiceFrogs - 1).map { name, hex in
            PlayerState(id: "computador-\(name)", name: name, colorHex: hex)
        }
        return LeafDanceEngine(players: [player] + bots, botIds: Set(bots.map(\.id)), difficulty: difficulty, seed: seed)
    }

    static func canStart(playerCount: Int) -> Bool { playerCount >= 2 }

    // MARK: Estado derivado

    private var rules: DanceRules { DanceRules(difficulty: difficulty) }
    /// Quem continua na dança.
    var dancing: [DanceFrog] { frogs.filter { !$0.isOut } }
    var floatingLeaves: [DanceLeaf] { leaves.filter { $0.sankAt == nil } }

    func player(_ id: String) -> PlayerState? { players.first { $0.id == id } }
    func frog(_ id: String) -> DanceFrog? { frogs.first { $0.id == id } }

    // MARK: Rodada

    /// "Jogar de novo", com quem estiver na sala agora.
    func rematch(players newPlayers: [PlayerState]? = nil, difficulty newDifficulty: Difficulty? = nil) {
        guard !isMirror else { return }
        if let newPlayers { players = newPlayers }
        if let newDifficulty { difficulty = newDifficulty }
        start()
        flush()
    }

    private func start() {
        frogs = players.map { DanceFrog(id: $0.id, position: .zero) }
        danceNumber = 0
        lastOut = []
        winnerId = nil
        beginDance()
        // Só na primeira dança: cada sapo começa em cima de uma folha.
        let spots = leaves.map(\.position).shuffled(using: &rng)
        for index in frogs.indices { frogs[index].position = spots[index % spots.count] }
    }

    /// Folhas novas sobem e quem sobrou volta a dançar.
    private func beginDance() {
        danceNumber += 1
        danceStartedAt = clock
        leaves = makeLeaves()
        queuedTaps = [:]
        for index in frogs.indices { frogs[index].leafId = nil }
        for id in botIds { botActsAt[id] = clock + .random(in: 0.4...1.4, using: &rng) }
        enter(.ready, for: Self.readyDuration)
    }

    /// Duas fileiras de folhas, um pouco desalinhadas. Fica livre a faixa do meio,
    /// onde aparece o aviso, e o alto, onde fica o placar.
    private func makeLeaves() -> [DanceLeaf] {
        let count = Self.leafCount(for: dancing.count)
        let columns = count / 2
        // Quatro colunas têm folga; com cinco, as folhas vão até mais perto da borda e
        // desalinham menos, para uma não subir na outra.
        let isCrowded = columns > 4
        let margin: CGFloat = isCrowded ? 0.115 : 0.14
        let step = (1 - 2 * margin) / CGFloat(columns - 1)
        let jitter: CGFloat = isCrowded ? 0.008 : 0.025
        // Com cinco colunas há folha embaixo de todo o placar: a fileira de cima desce um pouco.
        let topRow: CGFloat = isCrowded ? 0.36 : 0.33
        let rowJitter: CGFloat = isCrowded ? 0.015 : 0.03
        return (0..<count).map { index in
            let x: CGFloat = margin + step * CGFloat(index % columns) + .random(in: -jitter...jitter, using: &rng)
            let y: CGFloat = (index < columns ? topRow : 0.78) + .random(in: -rowJitter...rowJitter, using: &rng)
            return DanceLeaf(id: index, position: CGPoint(x: x, y: y))
        }
    }

    private func enter(_ newStage: DanceStage, for duration: TimeInterval) {
        stage = newStage
        stageEndsAt = clock + duration
        needsBroadcast = true
    }

    /// A música parou: sobra uma folha a menos do que o número de sapos.
    /// Só sobram folhas vazias, senão ganharia quem ficasse parado em cima de uma.
    private func stopMusic() {
        let landingSpots = dancing.map { $0.hop?.to ?? $0.position }
        func isEmpty(_ leaf: DanceLeaf) -> Bool {
            landingSpots.allSatisfy { PondGeometry.distance($0, leaf.position) > DanceLeaf.radius * 1.3 }
        }
        let shuffled = leaves.shuffled(using: &rng)
        let candidates = shuffled.filter(isEmpty) + shuffled.filter { !isEmpty($0) }
        let kept = Set(candidates.prefix(max(1, dancing.count - 1)).map(\.id))
        for index in leaves.indices where !kept.contains(leaves[index].id) { leaves[index].sankAt = clock }
        queuedTaps = [:]
        for id in botIds { botActsAt[id] = clock + .random(in: rules.botReaction, using: &rng) }
        enter(.scramble, for: rules.scramble)
    }

    private func endScramble() {
        // Ninguém pegou folha: ninguém sai, e a dança se repete.
        let someoneIsSafe = dancing.contains { $0.leafId != nil }
        lastOut = someoneIsSafe ? dancing.filter { $0.leafId == nil }.map(\.id) : []
        for index in frogs.indices where !frogs[index].isOut && frogs[index].leafId == nil {
            frogs[index].position = frogs[index].position(at: clock)
            frogs[index].hop = nil
            if someoneIsSafe { frogs[index].outInDance = danceNumber }
        }
        queuedTaps = [:]
        enter(.reveal, for: Self.revealDuration)
    }

    private func finish() {
        winnerId = dancing.first?.id
        enter(.finished, for: 0)
    }

    /// Jogador saiu da sala: a folha dele fica livre.
    func removePlayer(_ playerId: String) {
        guard !isMirror, players.contains(where: { $0.id == playerId }) else { return }
        players.removeAll { $0.id == playerId }
        frogs.removeAll { $0.id == playerId }
        lastOut.removeAll { $0 == playerId }
        queuedTaps[playerId] = nil
        for index in leaves.indices where leaves[index].ownerId == playerId { leaves[index].ownerId = nil }
        if winnerId == playerId { winnerId = nil }
        if stage != .finished, dancing.count <= 1 { finish() }
        needsBroadcast = true
        flush()
    }

    // MARK: Toques

    /// Toque do jogador num ponto da lagoa (coordenadas normalizadas).
    @discardableResult
    func tap(at rawPoint: CGPoint, by playerId: String) -> DanceTapOutcome {
        guard rawPoint.x.isFinite, rawPoint.y.isFinite, stage != .finished, stage != .reveal else { return .notPlaying }
        guard let index = frogs.firstIndex(where: { $0.id == playerId }), !frogs[index].isOut else { return .out }

        var target = CGPoint(x: min(0.95, max(0.05, rawPoint.x)), y: min(0.93, max(0.12, rawPoint.y)))
        var leafId: Int?
        if stage == .scramble {
            guard frogs[index].leafId == nil else { return .safe }
            guard let leaf = nearestFloatingLeaf(to: rawPoint) else { return .water }
            guard leaf.ownerId == nil else { return .taken }
            target = leaf.position
            leafId = leaf.id
        }
        if isMirror {
            onHopRequest?(rawPoint)
            return .requested
        }
        defer { flush() }
        if let hop = frogs[index].hop {
            // Já está indo para esta folha: toque repetido não muda nada.
            if leafId == nil || hop.leafId != leafId { queuedTaps[playerId] = rawPoint }
            return .queued
        }
        startHop(index, to: target, leafId: leafId)
        return .hopping
    }

    /// Host: pedido de pulo vindo de um cliente.
    @discardableResult
    func remoteTap(at point: CGPoint, by playerId: String) -> DanceTapOutcome {
        guard !isMirror else { return .notPlaying }
        return tap(at: point, by: playerId)
    }

    private func nearestFloatingLeaf(to point: CGPoint) -> DanceLeaf? {
        floatingLeaves
            .map { (leaf: $0, distance: PondGeometry.distance($0.position, point)) }
            .filter { $0.distance <= DanceLeaf.radius * Self.tapReach }
            .min { $0.distance < $1.distance }?
            .leaf
    }

    private func startHop(_ index: Int, to target: CGPoint, leafId: Int? = nil) {
        let from = frogs[index].position
        frogs[index].hop = DanceHop(
            from: from, to: target, start: clock,
            duration: Self.hopDuration(from: from, to: target), leafId: leafId
        )
        needsBroadcast = true
    }

    /// Pulo longe demora mais: estar perto da folha certa ajuda.
    static func hopDuration(from: CGPoint, to: CGPoint) -> TimeInterval {
        0.28 + 0.4 * Double(PondGeometry.distance(from, to))
    }

    // MARK: Tempo

    func tick(now: TimeInterval) {
        defer { lastNow = now }
        guard let last = lastNow else { return }
        advance(by: min(max(0, now - last), 0.25))
    }

    func advance(by delta: TimeInterval) {
        var left = delta
        // Passos curtos: num salto de tempo grande, a ordem de chegada continua certa.
        while left > 0 {
            let step = min(left, 0.02)
            left -= step
            clock += step
            if !isMirror { update() }
        }
        flush()
    }

    private func update() {
        guard stage != .finished else { return }
        landFrogs()
        moveBots()
        switch stage {
        case .ready:
            if clock >= stageEndsAt { enter(.music, for: .random(in: rules.music, using: &rng)) }
        case .music:
            if clock >= stageEndsAt { stopMusic() }
        case .scramble:
            let isOver = floatingLeaves.allSatisfy { $0.ownerId != nil } || dancing.allSatisfy { $0.leafId != nil }
            if isOver || clock >= stageEndsAt { endScramble() }
        case .reveal:
            guard clock >= stageEndsAt else { break }
            if dancing.count <= 1 { finish() } else { beginDance() }
        case .finished:
            break
        }
    }

    private func landFrogs() {
        let arrivals = frogs.indices
            .filter { frogs[$0].hop.map { $0.end <= clock } ?? false }
            .sorted { (frogs[$0].hop?.end ?? 0) < (frogs[$1].hop?.end ?? 0) }
        for index in arrivals {
            guard let hop = frogs[index].hop else { continue }
            frogs[index].hop = nil
            frogs[index].position = hop.to
            needsBroadcast = true
            let playerId = frogs[index].id
            if stage == .scramble, let leafId = hop.leafId, let leaf = leaves.firstIndex(where: { $0.id == leafId }) {
                if leaves[leaf].ownerId == nil {
                    leaves[leaf].ownerId = playerId
                    frogs[index].leafId = leafId
                    queuedTaps[playerId] = nil
                    continue
                }
                // Alguém chegou antes: cai na água, do lado da folha.
                frogs[index].position = Self.bumpSpot(beside: hop.to, comingFrom: hop.from)
            }
            if let point = queuedTaps.removeValue(forKey: playerId) { tap(at: point, by: playerId) }
        }
    }

    private static func bumpSpot(beside leaf: CGPoint, comingFrom origin: CGPoint) -> CGPoint {
        let angle = atan2(origin.y - leaf.y, (origin.x - leaf.x) * PondGeometry.aspect)
        return PondGeometry.point(from: leaf, distance: DanceLeaf.radius * 1.5, angle: angle)
    }

    // MARK: Sapos do computador

    private func moveBots() {
        guard !botIds.isEmpty, stage != .reveal else { return }
        for index in frogs.indices {
            let frog = frogs[index]
            guard botIds.contains(frog.id), !frog.isOut, frog.hop == nil, frog.leafId == nil,
                  clock >= botActsAt[frog.id] ?? 0 else { continue }
            if stage == .scramble {
                let free = floatingLeaves.filter { $0.ownerId == nil }
                // Na Calmaria ele escolhe qualquer folha; nos outros ritmos, a mais perto.
                let choice = difficulty == .calm
                    ? free.randomElement(using: &rng)
                    : free.min { PondGeometry.distance($0.position, frog.position) < PondGeometry.distance($1.position, frog.position) }
                guard let choice else { continue }
                startHop(index, to: choice.position, leafId: choice.id)
                // Se chegar atrasado, demora um pouco para tentar outra.
                botActsAt[frog.id] = clock + (frogs[index].hop?.duration ?? 0) + rules.botReaction.lowerBound
            } else {
                let target = CGPoint(x: .random(in: 0.1...0.9, using: &rng), y: .random(in: 0.25...0.88, using: &rng))
                startHop(index, to: target)
                botActsAt[frog.id] = clock + (frogs[index].hop?.duration ?? 0) + .random(in: 0.3...1.2, using: &rng)
            }
        }
    }

    // MARK: Rede

    /// Uma foto por mudança, e uma por segundo para acertar os relógios.
    private func flush() {
        guard !isMirror, needsBroadcast || clock - lastSyncAt >= Self.syncInterval else { return }
        needsBroadcast = false
        lastSyncAt = clock
        onChange?()
    }

    func snapshot(matchId: Int, sequence: Int) -> DanceSnapshot {
        DanceSnapshot(
            matchId: matchId, sequence: sequence, stage: stage, clock: clock, danceStartedAt: danceStartedAt,
            danceNumber: danceNumber, players: players, frogs: frogs, leaves: leaves,
            lastOut: lastOut, winnerId: winnerId, difficulty: difficulty
        )
    }

    /// Cliente: troca o estado pela foto do host.
    func apply(_ snapshot: DanceSnapshot) {
        guard isMirror else { return }
        clock = snapshot.clock
        danceStartedAt = snapshot.danceStartedAt
        stage = snapshot.stage
        danceNumber = snapshot.danceNumber
        players = snapshot.players
        frogs = snapshot.frogs
        leaves = snapshot.leaves
        lastOut = snapshot.lastOut
        winnerId = snapshot.winnerId
        difficulty = snapshot.difficulty
    }
}
