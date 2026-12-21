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

    // Cliente
    @ObservationIgnored private var lastAppliedSequence = -1
    /// Rodada que o jogador fechou; não reabre sozinha até a próxima.
    @ObservationIgnored private var dismissedMatchId: Int?
    /// Última foto aceita, para reabrir a arena na hora (com a rodada já no fim,
    /// o host para de transmitir).
    @ObservationIgnored private var lastSnapshot: MatchSnapshot?
    @ObservationIgnored private var lastBattleSnapshot: BattleSnapshot?

    init(multipeer: MultipeerManager) {
        self.multipeer = multipeer
        multipeer.onGamePacket = { [weak self] packet, peer in self?.handle(packet, from: peer) }
        multipeer.onRosterChanged = { [weak self] in self?.rosterChanged() }
        multipeer.onRoomClosed = { [weak self] in self?.reset() }
    }

    var localPlayerId: String { multipeer.localPlayerId }
    var isHost: Bool { multipeer.role == .host }

    /// Cliente: pode voltar para a rodada que fechou.
    var canRejoin: Bool { !isHost && engine == nil && battle == nil && remoteMatchId != nil }

    // MARK: - Host

    /// Ajustes da última partida (o "Jogar novamente" repete).
    private(set) var settings = MatchSettings()

    /// Começa uma rodada com todos que estão na sala. Sem `settings`, repete os últimos.
    func startMatch(settings newSettings: MatchSettings? = nil) {
        guard isHost, multipeer.isInRoom else { return }
        if let newSettings { settings = newSettings }
        if settings.mode == .battle {
            startBattle()
            return
        }
        battle?.stop()
        battle = nil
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
        if isHost {
            engine = nil
            battle = nil
            broadcastLobby()
        } else {
            dismissedMatchId = remoteMatchId
            engine = nil
            battle = nil
        }
    }

    // MARK: - Batalha dos Sapos (host)

    private func startBattle() {
        guard BattleEngine.canStart(playerCount: multipeer.roster.count) else { return }
        engine = nil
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

    // MARK: - Cliente

    func rejoin() {
        guard canRejoin else { return }
        dismissedMatchId = nil
        if let battleSnapshot = lastBattleSnapshot, battleSnapshot.matchId == remoteMatchId {
            showBattle(battleSnapshot)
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
        case .chat, .hello:
            break
        }
    }

    private func applyBattle(_ snapshot: BattleSnapshot) {
        guard snapshot.sequence > lastAppliedSequence else { return }
        lastAppliedSequence = snapshot.sequence
        lastBattleSnapshot = snapshot
        lastSnapshot = nil
        engine = nil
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

    private func apply(_ snapshot: MatchSnapshot) {
        // Fotos fora de ordem (envio sem garantia) são descartadas.
        guard snapshot.sequence > lastAppliedSequence else { return }
        lastAppliedSequence = snapshot.sequence
        lastSnapshot = snapshot

        guard snapshot.phase != .lobby else {
            remoteMatchId = nil
            engine = nil
            battle = nil
            lastBattleSnapshot = nil
            return
        }
        battle = nil
        lastBattleSnapshot = nil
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
        battle?.stop()
        engine = nil
        battle = nil
        lastBattleSnapshot = nil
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
