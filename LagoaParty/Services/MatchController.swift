import Foundation
import MultipeerConnectivity
import Observation

/// Liga o GameEngine à rede (Etapa 3).
///
/// - **Host:** dono da partida. Roda o motor em modo autoridade, aplica os
///   pedidos de pulo dos clientes e transmite a foto do estado (`stateUpdate`)
///   cerca de 16 vezes por segundo, ou logo depois de um acontecimento.
/// - **Cliente:** roda o motor em modo espelho, desenha a última foto do host
///   e só envia pedidos de pulo (`playerJump`).
@MainActor
@Observable
final class MatchController {
    /// Intervalo do envio contínuo (~16 Hz, como no blueprint).
    static let broadcastInterval: TimeInterval = 0.06
    /// Depois de um acontecimento, o host manda na hora, mas não mais que ~30 vezes por segundo.
    static let eventBroadcastInterval: TimeInterval = 1.0 / 30.0

    /// Partida em rede aberta neste aparelho (a arena mostra este motor).
    private(set) var engine: GameEngine?
    /// Batalha dos Sapos em rede aberta neste aparelho (no lugar da lagoa).
    private(set) var battle: BattleEngine?
    /// Jogo da memória em rede aberto neste aparelho (no lugar da lagoa).
    private(set) var memory: MemoryEngine?
    /// Pega-pega do Jacaré em rede aberto neste aparelho (no lugar da lagoa).
    private(set) var tag: TagEngine?
    /// Cliente: há uma rodada rolando no host (mesmo que a arena esteja fechada aqui).
    private(set) var remoteMatchId: Int?

    @ObservationIgnored private let multipeer: MultipeerManager

    // Host
    @ObservationIgnored private var matchId = 0
    @ObservationIgnored private var sequence = 0
    @ObservationIgnored private var lastSentAt: TimeInterval?
    @ObservationIgnored private var lastSentRevision = -1
    @ObservationIgnored private var lastSentPhase: GamePhase?
    @ObservationIgnored private var lastSentPaused = false
    @ObservationIgnored private var lastSentTagStage: TagStage?

    // Cliente
    @ObservationIgnored private var lastAppliedSequence = -1
    /// Rodada que o jogador fechou; não reabre sozinha até a próxima.
    @ObservationIgnored private var dismissedMatchId: Int?
    /// Última foto aceita, para reabrir a arena na hora (com a rodada já no fim,
    /// o host para de transmitir).
    @ObservationIgnored private var lastSnapshot: MatchSnapshot?
    @ObservationIgnored private var lastBattleSnapshot: BattleSnapshot?
    @ObservationIgnored private var lastMemorySnapshot: MemorySnapshot?
    @ObservationIgnored private var lastTagSnapshot: TagSnapshot?

    init(multipeer: MultipeerManager) {
        self.multipeer = multipeer
        multipeer.onGamePacket = { [weak self] packet, peer in self?.handle(packet, from: peer) }
        multipeer.onRosterChanged = { [weak self] in self?.rosterChanged() }
        multipeer.onRoomClosed = { [weak self] in self?.reset() }
    }

    var localPlayerId: String { multipeer.localPlayerId }
    var isHost: Bool { multipeer.role == .host }

    /// Cliente: pode voltar para a rodada que fechou.
    var canRejoin: Bool { !isHost && engine == nil && battle == nil && memory == nil && tag == nil && remoteMatchId != nil }

    // MARK: - Host

    /// Ajustes da última partida (o "Jogar novamente" repete).
    private(set) var settings = MatchSettings()

    /// Começa uma rodada com todos que estão na sala. Sem `settings`, repete os últimos.
    func startMatch(settings newSettings: MatchSettings? = nil) {
        guard isHost, multipeer.isInRoom else { return }
        if let newSettings { settings = newSettings }
        if settings.mode == .tag {
            startTag()
            return
        }
        tag = nil
        if settings.mode == .battle {
            startBattle()
            return
        }
        battle?.stop()
        battle = nil
        if settings.mode == .memory {
            startMemory()
            return
        }
        memory = nil
        let engine = self.engine ?? makeHostEngine()
        engine.setPlayers(multipeer.roster)
        engine.setConfig(GameConfig(settings: settings))
        engine.start()
        matchId += 1
        self.engine = engine
        multipeer.send(.startGame)
        broadcast(reliable: true)
    }

    /// Fecha a arena. No host, a rodada acaba para todos e eles voltam à sala.
    func closeArena() {
        battle?.stop()
        tag = nil
        if isHost {
            engine = nil
            battle = nil
            memory = nil
            broadcastLobby()
        } else {
            dismissedMatchId = remoteMatchId
            engine = nil
            memory = nil
            battle = nil
        }
    }

    // MARK: - Batalha dos Sapos (host)

    private func startBattle() {
        guard BattleEngine.canStart(playerCount: multipeer.roster.count) else { return }
        engine = nil
        memory = nil
        matchId += 1
        if let battle {
            battle.rematch(players: multipeer.roster, difficulty: settings.difficulty)
        } else {
            let battle = BattleEngine(
                players: multipeer.roster,
                localPlayerId: localPlayerId,
                difficulty: settings.difficulty,
                mode: .host
            )
            battle.onChange = { [weak self] in self?.broadcastBattle() }
            self.battle = battle
        }
        multipeer.send(.startGame)
        broadcastBattle()
    }

    /// Cada aparelho recebe só o que pode ver (nunca os sapinhos do outro).
    private func broadcastBattle() {
        guard isHost, let battle else { return }
        sequence += 1
        for player in multipeer.roster where player.id != localPlayerId {
            guard let view = battle.snapshot(for: player.id, matchId: matchId, sequence: sequence) else { continue }
            multipeer.send(.battleState(view), toPlayer: player.id)
        }
    }

    private func startMemory() {
        engine = nil
        let memory = self.memory ?? makeHostMemory()
        memory.setPlayers(multipeer.roster)
        memory.setDifficulty(settings.difficulty)
        matchId += 1
        self.memory = memory
        multipeer.send(.startGame)
        memory.start()
    }

    private func makeHostMemory() -> MemoryEngine {
        let memory = MemoryEngine(players: multipeer.roster, difficulty: settings.difficulty)
        memory.onChange = { [weak self] in self?.broadcastMemory() }
        return memory
    }

    private func broadcastMemory() {
        guard isHost, let memory else { return }
        sequence += 1
        multipeer.send(.memoryState(memory.snapshot(matchId: matchId, sequence: sequence)), reliable: true)
    }

    // MARK: - Pega-pega do Jacaré (host)

    private func startTag() {
        guard TagEngine.canStart(playerCount: multipeer.roster.count) else { return }
        engine = nil
        battle?.stop()
        battle = nil
        memory = nil
        matchId += 1
        if let tag {
            tag.restart(players: multipeer.roster, difficulty: settings.difficulty, duration: settings.duration)
        } else {
            let tag = TagEngine(
                players: multipeer.roster,
                localPlayerId: localPlayerId,
                difficulty: settings.difficulty,
                duration: settings.duration,
                mode: .host
            )
            tag.onTick = { [weak self] now in self?.tagFrame(now: now) }
            self.tag = tag
        }
        multipeer.send(.startGame)
        broadcastTag(reliable: true)
    }

    /// Chamado a cada quadro da arena do host. Troca de etapa vai com entrega garantida.
    private func tagFrame(now: TimeInterval) {
        guard isHost, let tag else { return }
        if tag.state.phase != lastSentPhase || tag.state.stage != lastSentTagStage {
            broadcastTag(reliable: true, now: now)
        } else if tag.state.phase == .playing, now - (lastSentAt ?? 0) >= Self.broadcastInterval {
            broadcastTag(reliable: false, now: now)
        }
    }

    private func broadcastTag(reliable: Bool, now: TimeInterval? = nil) {
        guard isHost, let tag else { return }
        sequence += 1
        multipeer.send(.tagState(TagSnapshot(matchId: matchId, sequence: sequence, state: tag.state)), reliable: reliable)
        lastSentAt = now ?? lastSentAt
        lastSentPhase = tag.state.phase
        lastSentTagStage = tag.state.stage
    }

    // MARK: - Cliente

    func rejoin() {
        guard canRejoin else { return }
        dismissedMatchId = nil
        if let battleSnapshot = lastBattleSnapshot, battleSnapshot.matchId == remoteMatchId {
            showBattle(battleSnapshot)
        } else if let memorySnapshot = lastMemorySnapshot, memorySnapshot.matchId == remoteMatchId {
            showMemory(memorySnapshot)
        } else if let tagSnapshot = lastTagSnapshot, tagSnapshot.matchId == remoteMatchId {
            showTag(tagSnapshot)
        } else if let snapshot = lastSnapshot {
            show(snapshot)
        }
    }

    // MARK: - Pacotes

    private func handle(_ packet: NetworkPacket, from peer: MCPeerID) {
        switch packet {
        case .playerJump(let playerId, let padId, let aimOffset):
            // O host só aceita pulo do sapo que pertence ao aparelho que pediu.
            guard isHost, let engine, multipeer.playerId(for: peer) == playerId else { return }
            engine.remoteJump(playerId: playerId, to: padId, aimOffset: aimOffset)
        case .startGame:
            guard !isHost else { return }
            dismissedMatchId = nil
        case .stateUpdate(let snapshot):
            guard !isHost else { return }
            apply(snapshot)
        case .battleMove(let playerId, let move):
            guard isHost, let battle, multipeer.playerId(for: peer) == playerId else { return }
            battle.remote(move, from: playerId)
        case .battleState(let snapshot):
            guard !isHost else { return }
            applyBattle(snapshot)
        case .memoryFlip(let playerId, let tileId):
            guard isHost, let memory, multipeer.playerId(for: peer) == playerId else { return }
            memory.remoteFlip(tileId, by: playerId)
        case .memoryState(let snapshot):
            guard !isHost else { return }
            applyMemory(snapshot)
        case .tagMove(let playerId, let move):
            guard isHost, let tag, multipeer.playerId(for: peer) == playerId else { return }
            tag.remote(move, from: playerId)
        case .tagState(let snapshot):
            guard !isHost else { return }
            applyTag(snapshot)
        case .chat, .hello:
            break
        }
    }

    private func applyBattle(_ snapshot: BattleSnapshot) {
        guard snapshot.sequence > lastAppliedSequence else { return }
        lastAppliedSequence = snapshot.sequence
        lastBattleSnapshot = snapshot
        clearTag()
        lastSnapshot = nil
        engine = nil
        memory = nil
        lastMemorySnapshot = nil
        remoteMatchId = snapshot.matchId
        guard snapshot.matchId != dismissedMatchId else { return }
        showBattle(snapshot)
    }

    private func showBattle(_ snapshot: BattleSnapshot) {
        if let battle {
            battle.apply(snapshot)
            return
        }
        let mirror = BattleEngine(mirroring: snapshot, localPlayerId: localPlayerId)
        mirror.onMove = { [weak self] move in
            guard let self else { return }
            self.multipeer.send(.battleMove(playerId: self.localPlayerId, move: move))
        }
        battle = mirror
    }

    private func applyMemory(_ snapshot: MemorySnapshot) {
        // Host manda a memória com entrega garantida e em ordem; ainda assim, descarta foto velha.
        guard snapshot.sequence > lastAppliedSequence else { return }
        lastAppliedSequence = snapshot.sequence
        lastMemorySnapshot = snapshot
        clearTag()
        lastSnapshot = nil
        engine = nil
        battle = nil
        lastBattleSnapshot = nil
        remoteMatchId = snapshot.matchId
        guard snapshot.matchId != dismissedMatchId else { return }
        showMemory(snapshot)
    }

    private func showMemory(_ snapshot: MemorySnapshot) {
        if memory == nil {
            let mirror = MemoryEngine(players: [], isMirror: true)
            mirror.onFlipRequest = { [weak self] tileId in
                guard let self else { return }
                self.multipeer.send(.memoryFlip(playerId: self.localPlayerId, tileId: tileId))
            }
            memory = mirror
        }
        memory?.apply(snapshot)
    }

    private func applyTag(_ snapshot: TagSnapshot) {
        // A foto contínua vai sem garantia de ordem: as atrasadas são descartadas.
        guard snapshot.sequence > lastAppliedSequence else { return }
        lastAppliedSequence = snapshot.sequence
        lastTagSnapshot = snapshot
        lastSnapshot = nil
        engine = nil
        battle = nil
        lastBattleSnapshot = nil
        memory = nil
        lastMemorySnapshot = nil
        remoteMatchId = snapshot.matchId
        guard snapshot.matchId != dismissedMatchId else { return }
        showTag(snapshot)
    }

    private func showTag(_ snapshot: TagSnapshot) {
        if let tag {
            tag.apply(snapshot)
            return
        }
        let mirror = TagEngine(mirroring: snapshot, localPlayerId: localPlayerId)
        mirror.onMove = { [weak self] move in
            guard let self else { return }
            self.multipeer.send(.tagMove(playerId: self.localPlayerId, move: move))
        }
        tag = mirror
    }

    private func clearTag() {
        tag = nil
        lastTagSnapshot = nil
    }

    private func apply(_ snapshot: MatchSnapshot) {
        // Fotos fora de ordem (envio sem garantia) são descartadas.
        guard snapshot.sequence > lastAppliedSequence else { return }
        lastAppliedSequence = snapshot.sequence
        lastSnapshot = snapshot
        clearTag()

        guard snapshot.phase != .lobby else {
            remoteMatchId = nil
            engine = nil
            battle = nil
            lastBattleSnapshot = nil
            memory = nil
            lastMemorySnapshot = nil
            return
        }
        battle = nil
        lastBattleSnapshot = nil
        memory = nil
        lastMemorySnapshot = nil
        remoteMatchId = snapshot.matchId
        guard snapshot.matchId != dismissedMatchId else { return }
        show(snapshot)
    }

    /// Abre (se preciso) a arena espelho e mostra a foto.
    private func show(_ snapshot: MatchSnapshot) {
        if engine == nil {
            let mirror = GameEngine(players: [], isMirror: true)
            mirror.onJumpRequest = { [weak self] padId, aimOffset in
                self?.requestJump(to: padId, aimOffset: aimOffset)
            }
            engine = mirror
        }
        engine?.apply(snapshot)
    }

    private func requestJump(to padId: Int, aimOffset: CGPoint) {
        multipeer.send(.playerJump(playerId: localPlayerId, targetPadId: padId, aimOffset: aimOffset))
    }

    // MARK: - Transmissão (host)

    private func makeHostEngine() -> GameEngine {
        let engine = GameEngine(players: multipeer.roster)
        engine.onTick = { [weak self] now in self?.hostFrame(now: now) }
        return engine
    }

    /// Chamado a cada quadro da arena do host.
    private func hostFrame(now: TimeInterval) {
        guard isHost, let engine else { return }
        if engine.phase != lastSentPhase || engine.isPaused != lastSentPaused {
            broadcast(reliable: true, now: now)
            return
        }
        let elapsed = lastSentAt.map { now - $0 } ?? .infinity
        let changed = engine.revision != lastSentRevision
        if elapsed >= Self.broadcastInterval || (changed && elapsed >= Self.eventBroadcastInterval) {
            broadcast(reliable: false, now: now)
        }
    }

    private func broadcast(reliable: Bool, now: TimeInterval? = nil) {
        guard let engine else { return }
        sequence += 1
        let snapshot = engine.snapshot(matchId: matchId, sequence: sequence)
        multipeer.send(.stateUpdate(snapshot), reliable: reliable)
        lastSentAt = now ?? lastSentAt
        lastSentRevision = engine.revision
        lastSentPhase = engine.phase
        lastSentPaused = engine.isPaused
    }

    private func broadcastLobby() {
        guard isHost else { return }
        sequence += 1
        multipeer.send(.stateUpdate(.lobby(matchId: matchId, sequence: sequence, players: multipeer.roster)), reliable: true)
    }

    /// Host: alguém entrou, saiu ou se apresentou.
    private func rosterChanged() {
        guard isHost else { return }
        if let battle {
            battle.rosterChanged(multipeer.roster)
            return
        }
        if let tag {
            tag.rosterChanged(multipeer.roster)
            broadcastTag(reliable: true)
            return
        }
        if let memory, memory.phase != .lobby {
            let present = Set(multipeer.roster.map(\.id))
            for player in memory.players where !present.contains(player.id) {
                memory.removePlayer(player.id)
            }
            broadcastMemory()
            return
        }
        guard let engine, engine.phase != .lobby else {
            broadcastLobby()
            return
        }
        // Quem saiu some da lagoa. Quem chegou entra na próxima rodada.
        let present = Set(multipeer.roster.map(\.id))
        for player in engine.players where !present.contains(player.id) {
            engine.removePlayer(player.id)
        }
        broadcast(reliable: true)
    }

    private func reset() {
        clearTag()
        lastSentTagStage = nil
        battle?.stop()
        engine = nil
        battle = nil
        lastBattleSnapshot = nil
        memory = nil
        lastMemorySnapshot = nil
        remoteMatchId = nil
        matchId = 0
        sequence = 0
        lastSentAt = nil
        lastSentRevision = -1
        lastSentPhase = nil
        lastSentPaused = false
        lastAppliedSequence = -1
        dismissedMatchId = nil
        lastSnapshot = nil
    }
}
