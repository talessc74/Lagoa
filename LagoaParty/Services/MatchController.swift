import Foundation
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
    /// Pesca de Libélulas: de quanto em quanto tempo o relógio dos clientes é acertado.
    static let dragonflyClockInterval: TimeInterval = 0.25

    /// Partida em rede aberta neste aparelho (a arena mostra este motor).
    private(set) var engine: GameEngine?
    /// Batalha dos Sapos em rede aberta neste aparelho (no lugar da lagoa).
    private(set) var battle: BattleEngine?
    /// Jogo da memória em rede aberto neste aparelho (no lugar da lagoa).
    private(set) var memory: MemoryEngine?
    /// Quiz do Brejo em rede aberto neste aparelho (no lugar da lagoa).
    private(set) var quiz: QuizEngine?
    /// Dança das Folhas em rede aberta neste aparelho (no lugar da lagoa).
    private(set) var dance: LeafDanceEngine?
    /// Corrida da Lagoa em rede aberta neste aparelho (no lugar da lagoa).
    private(set) var race: RaceEngine?
    /// Pega-pega do Jacaré em rede aberto neste aparelho (no lugar da lagoa).
    private(set) var tag: TagEngine?
    /// Esconde-esconde de Vaga-lume em rede aberto neste aparelho (no lugar da lagoa).
    private(set) var hideSeek: HideSeekEngine?
    /// Pesca de Libélulas em rede aberta neste aparelho (no lugar da lagoa).
    private(set) var dragonfly: DragonflyEngine?
    /// Palavra do Sapo em rede aberta neste aparelho (no lugar da lagoa).
    private(set) var frogWord: FrogWordEngine?
    /// Forca da Lagoa em rede aberta neste aparelho (no lugar da lagoa).
    private(set) var hangman: HangmanEngine?
    /// Cliente: há uma rodada rolando no host (mesmo que a arena esteja fechada aqui).
    private(set) var remoteMatchId: Int?
    /// Jogo da sala, próximos e votação. No cliente fica `nil` até o host contar.
    private(set) var room: RoomState?

    @ObservationIgnored private let multipeer: MultipeerManager

    // Host
    @ObservationIgnored private var matchId = 0
    @ObservationIgnored private var sequence = 0
    @ObservationIgnored private var lastSentAt: TimeInterval?
    @ObservationIgnored private var lastSentRevision = -1
    @ObservationIgnored private var lastSentPhase: GamePhase?
    @ObservationIgnored private var lastSentPaused = false
    @ObservationIgnored private var lastSentTagStage: TagStage?

    /// Tempo que falta para a votação acabar.
    @ObservationIgnored private var voteClock: TimeInterval = 0
    /// Tempo que falta para o próximo da lista (`nil`: não está contando).
    @ObservationIgnored private var nextClock: TimeInterval?
    @ObservationIgnored private var roomTask: Task<Void, Never>?

    // Cliente
    @ObservationIgnored private var lastAppliedSequence = -1
    /// Rodada que o jogador fechou; não reabre sozinha até a próxima.
    @ObservationIgnored private var dismissedMatchId: Int?
    /// Última foto aceita, para reabrir a arena na hora (com a rodada já no fim,
    /// o host para de transmitir).
    @ObservationIgnored private var lastSnapshot: MatchSnapshot?
    @ObservationIgnored private var lastBattleSnapshot: BattleSnapshot?
    @ObservationIgnored private var lastMemorySnapshot: MemorySnapshot?
    @ObservationIgnored private var lastQuizSnapshot: QuizSnapshot?
    @ObservationIgnored private var lastDanceSnapshot: DanceSnapshot?
    @ObservationIgnored private var lastRaceSnapshot: RaceSnapshot?
    @ObservationIgnored private var lastTagSnapshot: TagSnapshot?
    @ObservationIgnored private var lastHideSeekSnapshot: HideSeekSnapshot?
    @ObservationIgnored private var lastDragonflySnapshot: DragonflySnapshot?
    @ObservationIgnored private var lastFrogWordSnapshot: FrogWordSnapshot?
    @ObservationIgnored private var lastHangmanSnapshot: HangmanSnapshot?

    init(multipeer: MultipeerManager) {
        self.multipeer = multipeer
        multipeer.onGamePacket = { [weak self] packet, peer in self?.handle(packet, from: peer) }
        multipeer.onRosterChanged = { [weak self] in self?.rosterChanged() }
        multipeer.onRoomClosed = { [weak self] in self?.reset() }
        multipeer.onHostChanged = { [weak self] in self?.hostChanged() }
        multipeer.isPlaying = { [weak self] in self?.isArenaOpen == true }
        multipeer.onMatchResumed = { [weak self] in self?.resumed() }
    }

    var localPlayerId: String { multipeer.localPlayerId }
    var isHost: Bool { multipeer.role == .host }

    /// Cliente: pode voltar para a rodada que fechou.
    var canRejoin: Bool { !isHost && !isArenaOpen && remoteMatchId != nil }

    /// Há uma partida em rede aberta neste aparelho, de qualquer jogo.
    var isArenaOpen: Bool {
        engine != nil || battle != nil || memory != nil || quiz != nil || dance != nil
            || race != nil || tag != nil || hideSeek != nil || dragonfly != nil || frogWord != nil || hangman != nil
    }

    /// Um jogo por vez: fecha todos, menos o de `mode` (sem `mode`, fecha todos).
    /// No cliente, esquece também a última foto dos jogos fechados.
    private func closeGames(except mode: GameMode? = nil) {
        if mode != .versus, mode != .team {
            engine = nil
            lastSnapshot = nil
        }
        if mode != .battle {
            battle?.stop()
            battle = nil
            lastBattleSnapshot = nil
        }
        if mode != .memory {
            memory = nil
            lastMemorySnapshot = nil
        }
        if mode != .quiz {
            quiz = nil
            lastQuizSnapshot = nil
        }
        if mode != .leafDance {
            dance = nil
            lastDanceSnapshot = nil
        }
        if mode != .race {
            race = nil
            lastRaceSnapshot = nil
        }
        if mode != .tag {
            tag = nil
            lastTagSnapshot = nil
        }
        if mode != .hideSeek {
            hideSeek = nil
            lastHideSeekSnapshot = nil
        }
        if mode != .dragonfly {
            dragonfly = nil
            lastDragonflySnapshot = nil
        }
        if mode != .frogWord {
            frogWord = nil
            lastFrogWordSnapshot = nil
        }
        if mode != .hangman {
            hangman = nil
            lastHangmanSnapshot = nil
        }
    }

    // MARK: - Host

    /// Ajustes da última partida (o "Jogar novamente" repete).
    private(set) var settings = MatchSettings()

    /// Começa uma rodada com todos que estão na sala. Sem `settings`, repete os últimos.
    func startMatch(settings newSettings: MatchSettings? = nil) {
        guard isHost, multipeer.isInRoom else { return }
        if let newSettings { settings = newSettings }
        nextClock = nil
        updateRoom {
            $0.vote = nil
            $0.secondsToNext = nil
        }
        switch settings.mode {
        case .versus, .team: startPond()
        case .battle: startBattle()
        case .memory: startMemory()
        case .quiz: startQuiz()
        case .leafDance: startDance()
        case .race: startRace()
        // Ainda não joga em sala, e a sala não deixa escolher.
        case .trail: return
        case .tag: startTag()
        case .hideSeek: startHideSeek()
        case .dragonfly: startDragonfly()
        case .frogWord: startFrogWord()
        case .hangman: startHangman()
        }
        multipeer.matchChanged(isRunning: isArenaOpen)
    }

    private func startPond() {
        closeGames(except: settings.mode)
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
        if isHost {
            // De volta à sala, o próximo da lista já fica escolhido.
            if isMatchOver, let next = nextInQueue { promote(next) }
            closeGames()
            multipeer.matchChanged(isRunning: false)
            broadcastLobby()
        } else {
            // A última foto fica guardada, para o jogador poder voltar.
            dismissedMatchId = remoteMatchId
            hideArena()
        }
    }

    /// Cliente: fecha a tela do jogo sem esquecer a última foto.
    private func hideArena() {
        engine = nil
        battle?.stop()
        battle = nil
        memory = nil
        quiz = nil
        dance = nil
        race = nil
        tag = nil
        hideSeek = nil
        dragonfly = nil
        frogWord = nil
        hangman = nil
    }

    // MARK: - Batalha dos Sapos (host)

    private func startBattle() {
        guard BattleEngine.canStart(playerCount: multipeer.roster.count) else { return }
        closeGames(except: .battle)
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
        closeGames(except: .memory)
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

    // MARK: - Dança das Folhas (host)

    private func startDance() {
        guard LeafDanceEngine.canStart(playerCount: multipeer.roster.count) else { return }
        closeGames(except: .leafDance)
        matchId += 1
        multipeer.send(.startGame)
        if let dance {
            dance.rematch(players: multipeer.roster, difficulty: settings.difficulty)
        } else {
            let dance = LeafDanceEngine(players: multipeer.roster, difficulty: settings.difficulty)
            dance.onChange = { [weak self] in self?.broadcastDance() }
            self.dance = dance
            broadcastDance()
        }
    }

    private func broadcastDance() {
        guard isHost, let dance else { return }
        sequence += 1
        multipeer.send(.danceState(dance.snapshot(matchId: matchId, sequence: sequence)), reliable: true)
    }

    // MARK: - Corrida da Lagoa (host)

    private func startRace() {
        guard RaceEngine.canStart(playerCount: multipeer.roster.count) else { return }
        closeGames(except: .race)
        matchId += 1
        if let race {
            race.start(players: multipeer.roster, difficulty: settings.difficulty)
        } else {
            let race = RaceEngine(
                players: multipeer.roster, localPlayerId: localPlayerId, difficulty: settings.difficulty, mode: .host
            )
            race.onChange = { [weak self] in self?.broadcastRace() }
            self.race = race
        }
        multipeer.send(.startGame)
        broadcastRace()
    }

    private func broadcastRace() {
        guard isHost, let race else { return }
        sequence += 1
        multipeer.send(.raceState(race.snapshot(matchId: matchId, sequence: sequence)))
    }

    // MARK: - Pega-pega do Jacaré (host)

    private func startTag() {
        guard TagEngine.canStart(playerCount: multipeer.roster.count) else { return }
        closeGames(except: .tag)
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

    // MARK: - Esconde-esconde de Vaga-lume (host)

    private func startHideSeek() {
        closeGames(except: .hideSeek)
        let hideSeek = self.hideSeek ?? makeHostHideSeek()
        hideSeek.setPlayers(multipeer.roster)
        hideSeek.setDifficulty(settings.difficulty)
        matchId += 1
        self.hideSeek = hideSeek
        multipeer.send(.startGame)
        hideSeek.start()
    }

    private func makeHostHideSeek() -> HideSeekEngine {
        let hideSeek = HideSeekEngine(players: multipeer.roster, difficulty: settings.difficulty)
        hideSeek.onChange = { [weak self] in self?.broadcastHideSeek() }
        return hideSeek
    }

    /// Cada aparelho recebe a própria foto: só o brilho dele, nunca o esconderijo.
    private func broadcastHideSeek() {
        guard isHost, let hideSeek else { return }
        sequence += 1
        for player in multipeer.roster where player.id != localPlayerId {
            let view = hideSeek.snapshot(for: player.id, matchId: matchId, sequence: sequence)
            multipeer.send(.hideSeekState(view), toPlayer: player.id)
        }
    }

    // MARK: - Palavra do Sapo (host)

    private func startFrogWord() {
        closeGames(except: .frogWord)
        let frogWord = self.frogWord ?? makeHostFrogWord()
        frogWord.setPlayers(multipeer.roster)
        frogWord.setDifficulty(settings.difficulty)
        matchId += 1
        self.frogWord = frogWord
        multipeer.send(.startGame)
        frogWord.start()
    }

    private func makeHostFrogWord() -> FrogWordEngine {
        let frogWord = FrogWordEngine(players: multipeer.roster, difficulty: settings.difficulty)
        frogWord.onChange = { [weak self] in self?.broadcastFrogWord() }
        return frogWord
    }

    /// Cada aparelho recebe a própria foto, sem a palavra nem as letras dos outros.
    private func broadcastFrogWord() {
        guard isHost, let frogWord else { return }
        sequence += 1
        for player in multipeer.roster where player.id != localPlayerId {
            let view = frogWord.snapshot(for: player.id, matchId: matchId, sequence: sequence)
            multipeer.send(.frogWordState(view), toPlayer: player.id)
        }
    }

    // MARK: - Forca da Lagoa (host)

    private func startHangman() {
        closeGames(except: .hangman)
        let hangman = self.hangman ?? makeHostHangman()
        hangman.setPlayers(multipeer.roster)
        hangman.setDifficulty(settings.difficulty)
        matchId += 1
        self.hangman = hangman
        multipeer.send(.startGame)
        hangman.start()
    }

    private func makeHostHangman() -> HangmanEngine {
        let hangman = HangmanEngine(players: multipeer.roster, difficulty: settings.difficulty)
        hangman.onChange = { [weak self] in self?.broadcastHangman() }
        return hangman
    }

    /// Cada aparelho recebe a própria foto: a palavra só vai para quem escolheu.
    private func broadcastHangman() {
        guard isHost, let hangman else { return }
        sequence += 1
        for player in multipeer.roster where player.id != localPlayerId {
            let view = hangman.snapshot(for: player.id, matchId: matchId, sequence: sequence)
            multipeer.send(.hangmanState(view), toPlayer: player.id)
        }
    }

    // MARK: - Pesca de Libélulas (host)

    private func startDragonfly() {
        closeGames(except: .dragonfly)
        let dragonfly = self.dragonfly ?? makeHostDragonfly()
        dragonfly.setUp(players: multipeer.roster, settings: settings)
        dragonfly.start()
        matchId += 1
        self.dragonfly = dragonfly
        multipeer.send(.startGame)
        broadcastDragonfly(reliable: true)
    }

    private func makeHostDragonfly() -> DragonflyEngine {
        let dragonfly = DragonflyEngine(players: multipeer.roster, settings: settings)
        dragonfly.onTick = { [weak self] now in self?.dragonflyFrame(now: now) }
        return dragonfly
    }

    /// Acontecimento (pega, erro, libélula nova, pausa, fim) vai na hora e com garantia.
    /// Sem novidade, uma foto de vez em quando acerta o relógio dos clientes.
    private func dragonflyFrame(now: TimeInterval) {
        guard isHost, let dragonfly else { return }
        if dragonfly.revision != lastSentRevision {
            broadcastDragonfly(reliable: true, now: now)
        } else if dragonfly.phase == .playing, now - (lastSentAt ?? 0) >= Self.dragonflyClockInterval {
            broadcastDragonfly(reliable: false, now: now)
        }
    }

    private func broadcastDragonfly(reliable: Bool, now: TimeInterval? = nil) {
        guard isHost, let dragonfly else { return }
        sequence += 1
        multipeer.send(.dragonflyState(dragonfly.snapshot(matchId: matchId, sequence: sequence)), reliable: reliable)
        lastSentAt = now ?? lastSentAt
        lastSentRevision = dragonfly.revision
        // A lagoa recomeça a contagem dela na próxima partida.
        lastSentPhase = nil
    }

    // MARK: - Cliente

    func rejoin() {
        guard canRejoin else { return }
        dismissedMatchId = nil
        if let battleSnapshot = lastBattleSnapshot, battleSnapshot.matchId == remoteMatchId {
            showBattle(battleSnapshot)
        } else if let memorySnapshot = lastMemorySnapshot, memorySnapshot.matchId == remoteMatchId {
            showMemory(memorySnapshot)
        } else if let quizSnapshot = lastQuizSnapshot, quizSnapshot.matchId == remoteMatchId {
            showQuiz(quizSnapshot)
        } else if let danceSnapshot = lastDanceSnapshot, danceSnapshot.matchId == remoteMatchId {
            showDance(danceSnapshot)
        } else if let raceSnapshot = lastRaceSnapshot, raceSnapshot.matchId == remoteMatchId {
            showRace(raceSnapshot)
        } else if let tagSnapshot = lastTagSnapshot, tagSnapshot.matchId == remoteMatchId {
            showTag(tagSnapshot)
        } else if let hideSeekSnapshot = lastHideSeekSnapshot, hideSeekSnapshot.matchId == remoteMatchId {
            showHideSeek(hideSeekSnapshot)
        } else if let dragonflySnapshot = lastDragonflySnapshot, dragonflySnapshot.matchId == remoteMatchId {
            showDragonfly(dragonflySnapshot)
        } else if let frogWordSnapshot = lastFrogWordSnapshot, frogWordSnapshot.matchId == remoteMatchId {
            showFrogWord(frogWordSnapshot)
        } else if let hangmanSnapshot = lastHangmanSnapshot, hangmanSnapshot.matchId == remoteMatchId {
            showHangman(hangmanSnapshot)
        } else if let snapshot = lastSnapshot {
            show(snapshot)
        }
    }

    // MARK: - Pacotes

    private func handle(_ packet: NetworkPacket, from peer: Peer) {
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
        case .quizJump(let playerId, let question, let leaf):
            guard isHost, let quiz, multipeer.playerId(for: peer) == playerId else { return }
            quiz.remoteJump(to: leaf, question: question, by: playerId)
        case .quizReady(let playerId, let question, let seen):
            guard isHost, let quiz, multipeer.playerId(for: peer) == playerId else { return }
            if let seen { quiz.avoid(seen, seenBy: playerId) }
            quiz.markReady(question: question, by: playerId)
        case .roomState(let state):
            guard !isHost else { return }
            room = state
        case .roomMove(let playerId, let move):
            guard isHost, multipeer.playerId(for: peer) == playerId else { return }
            apply(move, by: playerId)
        case .quizState(let snapshot):
            guard !isHost else { return }
            applyQuiz(snapshot)
        case .danceHop(let playerId, let point):
            guard isHost, let dance, multipeer.playerId(for: peer) == playerId else { return }
            dance.remoteTap(at: point, by: playerId)
        case .danceState(let snapshot):
            guard !isHost else { return }
            applyDance(snapshot)
        case .raceJump(let playerId, let target):
            guard isHost, let race, multipeer.playerId(for: peer) == playerId else { return }
            race.remoteJump(target, by: playerId)
        case .raceState(let snapshot):
            guard !isHost else { return }
            applyRace(snapshot)
        case .tagMove(let playerId, let move):
            guard isHost, let tag, multipeer.playerId(for: peer) == playerId else { return }
            tag.remote(move, from: playerId)
        case .tagState(let snapshot):
            guard !isHost else { return }
            applyTag(snapshot)
        case .hideSeekMove(let playerId, let move):
            guard isHost, let hideSeek, multipeer.playerId(for: peer) == playerId else { return }
            hideSeek.remote(move, from: playerId)
        case .hideSeekState(let snapshot):
            guard !isHost else { return }
            applyHideSeek(snapshot)
        case .dragonflyTongue(let playerId, let target):
            guard isHost, let dragonfly, multipeer.playerId(for: peer) == playerId else { return }
            dragonfly.remoteLaunch(playerId, at: target)
        case .dragonflyState(let snapshot):
            guard !isHost else { return }
            applyDragonfly(snapshot)
        case .frogWordMove(let playerId, let move):
            guard isHost, let frogWord, multipeer.playerId(for: peer) == playerId else { return }
            frogWord.remote(move, from: playerId)
        case .frogWordState(let snapshot):
            guard !isHost else { return }
            applyFrogWord(snapshot)
        case .hangmanMove(let playerId, let move):
            guard isHost, let hangman, multipeer.playerId(for: peer) == playerId else { return }
            hangman.remote(move, from: playerId)
        case .hangmanState(let snapshot):
            guard !isHost else { return }
            applyHangman(snapshot)
        case .chat, .chatSignal, .hello, .roomHandover, .roomTakeover:
            break
        }
    }

    private func applyBattle(_ snapshot: BattleSnapshot) {
        guard snapshot.sequence > lastAppliedSequence else { return }
        lastAppliedSequence = snapshot.sequence
        lastBattleSnapshot = snapshot
        closeGames(except: .battle)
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
        closeGames(except: .memory)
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

    private func applyDance(_ snapshot: DanceSnapshot) {
        guard snapshot.sequence > lastAppliedSequence else { return }
        lastAppliedSequence = snapshot.sequence
        lastDanceSnapshot = snapshot
        closeGames(except: .leafDance)
        remoteMatchId = snapshot.matchId
        guard snapshot.matchId != dismissedMatchId else { return }
        showDance(snapshot)
    }

    private func showDance(_ snapshot: DanceSnapshot) {
        if dance == nil {
            let mirror = LeafDanceEngine(players: [], isMirror: true)
            mirror.onHopRequest = { [weak self] point in
                guard let self else { return }
                self.multipeer.send(.danceHop(playerId: self.localPlayerId, point: point))
            }
            dance = mirror
        }
        dance?.apply(snapshot)
    }

    private func applyRace(_ snapshot: RaceSnapshot) {
        guard snapshot.sequence > lastAppliedSequence else { return }
        lastAppliedSequence = snapshot.sequence
        lastRaceSnapshot = snapshot
        closeGames(except: .race)
        remoteMatchId = snapshot.matchId
        guard snapshot.matchId != dismissedMatchId else { return }
        showRace(snapshot)
    }

    private func showRace(_ snapshot: RaceSnapshot) {
        if let race {
            race.apply(snapshot)
            return
        }
        let mirror = RaceEngine(mirroring: snapshot, localPlayerId: localPlayerId)
        mirror.onJumpRequest = { [weak self] target in
            guard let self else { return }
            self.multipeer.send(.raceJump(playerId: self.localPlayerId, target: target))
        }
        race = mirror
    }

    private func applyTag(_ snapshot: TagSnapshot) {
        // A foto contínua vai sem garantia de ordem: as atrasadas são descartadas.
        guard snapshot.sequence > lastAppliedSequence else { return }
        lastAppliedSequence = snapshot.sequence
        lastTagSnapshot = snapshot
        closeGames(except: .tag)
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

    private func applyHideSeek(_ snapshot: HideSeekSnapshot) {
        guard snapshot.sequence > lastAppliedSequence else { return }
        lastAppliedSequence = snapshot.sequence
        lastHideSeekSnapshot = snapshot
        closeGames(except: .hideSeek)
        remoteMatchId = snapshot.matchId
        guard snapshot.matchId != dismissedMatchId else { return }
        showHideSeek(snapshot)
    }

    private func showHideSeek(_ snapshot: HideSeekSnapshot) {
        if hideSeek == nil {
            let mirror = HideSeekEngine(players: [], isMirror: true)
            mirror.onMove = { [weak self] move in
                guard let self else { return }
                self.multipeer.send(.hideSeekMove(playerId: self.localPlayerId, move: move))
            }
            hideSeek = mirror
        }
        hideSeek?.apply(snapshot, for: localPlayerId)
    }

    private func applyFrogWord(_ snapshot: FrogWordSnapshot) {
        guard snapshot.sequence > lastAppliedSequence else { return }
        lastAppliedSequence = snapshot.sequence
        lastFrogWordSnapshot = snapshot
        closeGames(except: .frogWord)
        remoteMatchId = snapshot.matchId
        guard snapshot.matchId != dismissedMatchId else { return }
        showFrogWord(snapshot)
    }

    private func showFrogWord(_ snapshot: FrogWordSnapshot) {
        if frogWord == nil {
            let mirror = FrogWordEngine(players: [], isMirror: true)
            mirror.onMove = { [weak self] move in
                guard let self else { return }
                self.multipeer.send(.frogWordMove(playerId: self.localPlayerId, move: move))
            }
            frogWord = mirror
        }
        frogWord?.apply(snapshot, for: localPlayerId)
    }

    private func applyHangman(_ snapshot: HangmanSnapshot) {
        guard snapshot.sequence > lastAppliedSequence else { return }
        lastAppliedSequence = snapshot.sequence
        lastHangmanSnapshot = snapshot
        closeGames(except: .hangman)
        remoteMatchId = snapshot.matchId
        guard snapshot.matchId != dismissedMatchId else { return }
        showHangman(snapshot)
    }

    private func showHangman(_ snapshot: HangmanSnapshot) {
        if hangman == nil {
            let mirror = HangmanEngine(players: [], isMirror: true)
            mirror.onMove = { [weak self] move in
                guard let self else { return }
                self.multipeer.send(.hangmanMove(playerId: self.localPlayerId, move: move))
            }
            hangman = mirror
        }
        hangman?.apply(snapshot, for: localPlayerId)
    }

    private func applyDragonfly(_ snapshot: DragonflySnapshot) {
        guard snapshot.sequence > lastAppliedSequence else { return }
        lastAppliedSequence = snapshot.sequence
        lastDragonflySnapshot = snapshot
        closeGames(except: .dragonfly)
        remoteMatchId = snapshot.matchId
        guard snapshot.matchId != dismissedMatchId else { return }
        showDragonfly(snapshot)
    }

    private func showDragonfly(_ snapshot: DragonflySnapshot) {
        if dragonfly == nil {
            let mirror = DragonflyEngine(players: [], isMirror: true)
            mirror.onTongueRequest = { [weak self] target in
                guard let self else { return }
                self.multipeer.send(.dragonflyTongue(playerId: self.localPlayerId, target: target))
            }
            dragonfly = mirror
        }
        dragonfly?.apply(snapshot, localPlayerId: localPlayerId)
    }

    private func apply(_ snapshot: MatchSnapshot) {
        // Fotos fora de ordem (envio sem garantia) são descartadas.
        guard snapshot.sequence > lastAppliedSequence else { return }
        lastAppliedSequence = snapshot.sequence
        guard snapshot.phase != .lobby else {
            closeGames()
            remoteMatchId = nil
            return
        }
        closeGames(except: .versus)
        lastSnapshot = snapshot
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
        roomRosterChanged()
        if let race {
            race.rosterChanged(multipeer.roster)
            return
        }
        if let battle {
            battle.rosterChanged(multipeer.roster)
            return
        }
        if let quiz {
            quizRosterChanged(quiz)
            return
        }
        if let dance {
            let present = Set(multipeer.roster.map(\.id))
            for player in dance.players where !present.contains(player.id) {
                dance.removePlayer(player.id)
            }
            broadcastDance()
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
        if let hideSeek {
            let present = Set(multipeer.roster.map(\.id))
            for player in hideSeek.players where !present.contains(player.id) {
                hideSeek.removePlayer(player.id)
            }
            // Quem acabou de chegar assiste até a próxima partida.
            broadcastHideSeek()
            return
        }
        if let dragonfly {
            let present = Set(multipeer.roster.map(\.id))
            for player in dragonfly.players where !present.contains(player.id) {
                dragonfly.removePlayer(player.id)
            }
            broadcastDragonfly(reliable: true)
            return
        }
        if let frogWord {
            let present = Set(multipeer.roster.map(\.id))
            for player in frogWord.players where !present.contains(player.id) {
                frogWord.removePlayer(player.id)
            }
            // Quem acabou de chegar assiste até a próxima partida.
            broadcastFrogWord()
            return
        }
        if let hangman {
            let present = Set(multipeer.roster.map(\.id))
            for player in hangman.players where !present.contains(player.id) {
                hangman.removePlayer(player.id)
            }
            // Quem acabou de chegar assiste até a próxima partida.
            broadcastHangman()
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

    /// A sala trocou de anfitrião: a partida acaba, mas o jogo escolhido e a lista ficam.
    /// As contagens recomeçam, porque o novo anfitrião numera as fotos do zero.
    private func hostChanged() {
        var kept = room
        kept?.vote = nil
        kept?.secondsToNext = nil
        reset()
        room = kept
        if isHost, room != nil { startRoomClock() }
    }

    /// Cliente: a conexão caiu e voltou com o jogo aberto. Ele continua na tela, e a próxima
    /// foto acerta tudo. Se o anfitrião reabriu o app, a contagem dele recomeçou.
    private func resumed() {
        lastAppliedSequence = -1
        dismissedMatchId = nil
        quiz?.connectionReturned()
    }

    private func reset() {
        closeGames()
        room = nil
        nextClock = nil
        roomTask?.cancel()
        roomTask = nil
        lastSentTagStage = nil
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

// MARK: - Sala: jogo escolhido, próximos e votação

extension MatchController {
    static let voteDuration: TimeInterval = 20
    /// Tempo para ver o pódio antes de o próximo da lista começar.
    static let nextGameDelay: TimeInterval = 10
    /// Depois de uma votação, todos já viram o pódio.
    static let nextGameDelayAfterVote: TimeInterval = 5

    static func canStart(_ mode: GameMode, playerCount: Int) -> Bool {
        switch mode {
        case .battle: return BattleEngine.canStart(playerCount: playerCount)
        case .leafDance: return LeafDanceEngine.canStart(playerCount: playerCount)
        case .race: return RaceEngine.canStart(playerCount: playerCount)
        case .tag: return TagEngine.canStart(playerCount: playerCount)
        case .trail: return false
        case .versus, .team, .memory, .quiz, .hideSeek, .dragonfly, .frogWord, .hangman: return playerCount >= 1
        }
    }

    /// A partida aberta neste aparelho chegou ao fim (o pódio está na tela).
    var isMatchOver: Bool {
        engine?.phase == .finished || battle?.snapshot.phase == .finished || memory?.phase == .finished
            || quiz?.view.phase == .finished || dance?.stage == .finished || race?.game.isFinished == true
            || tag?.state.phase == .finished || hideSeek?.phase == .finished || dragonfly?.phase == .finished
            || frogWord?.phase == .finished || hangman?.phase == .finished
    }

    /// Host: abre a sala com este jogo escolhido. Quem assumiu a sala de outro já tem um.
    func openRoom(with mode: GameMode) {
        guard isHost, room == nil else { return }
        room = RoomState(game: mode.isSoloOnly ? .versus : mode)
        sendRoom()
        startRoomClock()
    }

    private func startRoomClock() {
        roomTask?.cancel()
        roomTask = Task { [weak self] in
            var last = Date.timeIntervalSinceReferenceDate
            while !Task.isCancelled {
                try? await Task.sleep(for: .milliseconds(250))
                guard let self, !Task.isCancelled else { return }
                let now = Date.timeIntervalSinceReferenceDate
                self.advanceRoom(by: min(max(0, now - last), 1))
                last = now
            }
        }
    }

    /// Pedido de quem usa este aparelho. No cliente vai ao host, que decide.
    func ask(_ move: RoomMove) {
        if isHost {
            apply(move, by: localPlayerId)
        } else {
            multipeer.send(.roomMove(playerId: localPlayerId, move: move))
        }
    }

    /// Host: relógio da votação e da espera pelo próximo jogo.
    func advanceRoom(by delta: TimeInterval) {
        guard isHost, let room else { return }
        if room.vote != nil {
            voteClock -= delta
            if voteClock <= 0 {
                closeVote()
            } else {
                updateRoom { $0.vote?.secondsLeft = Int(voteClock.rounded(.up)) }
            }
            return
        }
        guard isMatchOver, let next = nextInQueue else {
            nextClock = nil
            updateRoom { $0.secondsToNext = nil }
            return
        }
        let left = (nextClock ?? Self.nextGameDelay) - delta
        nextClock = left
        if left <= 0 {
            promote(next)
            var newSettings = settings
            newSettings.mode = next
            startMatch(settings: newSettings)
        } else {
            updateRoom { $0.secondsToNext = Int(left.rounded(.up)) }
        }
    }
}

private extension MatchController {
    /// Muda a sala e, se mudou mesmo, conta para todos.
    func updateRoom(_ change: (inout RoomState) -> Void) {
        guard isHost, var state = room else { return }
        change(&state)
        guard state != room else { return }
        room = state
        sendRoom()
    }

    func sendRoom() {
        guard let room else { return }
        multipeer.send(.roomState(room))
    }

    /// Quem acabou de chegar precisa saber o que a sala vai jogar; o voto de quem saiu some.
    func roomRosterChanged() {
        let present = Set(multipeer.roster.map(\.id))
        if let vote = room?.vote {
            room?.vote?.votes = vote.votes.filter { present.contains($0.key) }
        }
        sendRoom()
        closeVoteIfEveryoneVoted()
    }

    /// O primeiro da lista que dá para jogar com quem está na sala.
    var nextInQueue: GameMode? {
        room?.queue.first { Self.canStart($0, playerCount: multipeer.roster.count) }
    }

    /// Tira da lista e deixa como o jogo da sala.
    func promote(_ mode: GameMode) {
        updateRoom {
            $0.queue.removeAll { $0 == mode }
            $0.game = mode
        }
    }

    func apply(_ move: RoomMove, by playerId: String) {
        guard isHost, multipeer.isInRoom, let room else { return }
        let name = multipeer.roster.first { $0.id == playerId }?.name ?? "Alguém"
        switch move {
        case .choose(let mode):
            // Vale para a próxima partida: a que estiver rolando continua.
            guard mode != room.game, !mode.isSoloOnly else { return }
            updateRoom { $0.game = mode }
            multipeer.announce("\(name) escolheu o jogo: \(mode.title)")
        case .enqueue(let mode):
            guard !room.queue.contains(mode), !mode.isSoloOnly else { return }
            updateRoom { $0.queue.append(mode) }
            multipeer.announce("\(name) pôs na lista: \(mode.title)")
        case .dequeue(let mode):
            guard room.queue.contains(mode) else { return }
            updateRoom { $0.queue.removeAll { $0 == mode } }
            multipeer.announce("\(name) tirou da lista: \(mode.title)")
        case .openVote:
            // Ninguém interrompe quem está jogando, nem a lista que a sala montou.
            guard room.vote == nil, !isArenaOpen || isMatchOver,
                  room.allowsVote(byHost: playerId == localPlayerId) else { return }
            voteClock = Self.voteDuration
            nextClock = nil
            updateRoom {
                $0.secondsToNext = nil
                $0.vote = RoomVote(secondsLeft: Int(Self.voteDuration))
            }
            multipeer.announce("\(name) abriu uma votação")
        case .vote(let mode):
            guard room.vote != nil, Self.canStart(mode, playerCount: multipeer.roster.count) else { return }
            updateRoom { $0.vote?.votes[playerId] = mode }
            closeVoteIfEveryoneVoted()
        }
    }

    func closeVoteIfEveryoneVoted() {
        guard let vote = room?.vote, multipeer.roster.allSatisfy({ vote.votes[$0.id] != nil }) else { return }
        closeVote()
    }

    /// O mais votado vira o próximo; empate, a sorte decide.
    func closeVote() {
        guard let vote = room?.vote else { return }
        let winner = vote.leaders.randomElement()
        let isInLobby = !isArenaOpen
        updateRoom {
            $0.vote = nil
            guard let winner else { return }
            $0.queue.removeAll { $0 == winner }
            if isInLobby { $0.game = winner } else { $0.queue.insert(winner, at: 0) }
        }
        if winner != nil, !isInLobby { nextClock = Self.nextGameDelayAfterVote }
        multipeer.announce(winner.map { "A votação escolheu: \($0.title)" } ?? "Ninguém votou")
    }
}

// MARK: - Quiz do Brejo

private extension MatchController {
    // Host

    func startQuiz() {
        closeGames(except: .quiz)
        let quiz = self.quiz ?? makeHostQuiz()
        quiz.setPlayers(multipeer.roster)
        quiz.setDifficulty(settings.difficulty)
        matchId += 1
        self.quiz = quiz
        multipeer.send(.startGame)
        quiz.start()
    }

    func makeHostQuiz() -> QuizEngine {
        let quiz = QuizEngine(players: multipeer.roster, localPlayerId: localPlayerId, difficulty: settings.difficulty)
        quiz.onChange = { [weak self] in self?.broadcastQuiz() }
        return quiz
    }

    /// Cada aparelho recebe só o que pode ver (nunca a resposta antes da hora).
    func broadcastQuiz() {
        guard isHost, let quiz else { return }
        sequence += 1
        for player in multipeer.roster where player.id != localPlayerId {
            multipeer.send(.quizState(quiz.snapshot(for: player.id, matchId: matchId, sequence: sequence)), toPlayer: player.id)
        }
    }

    /// Quem saiu some do quiz. Quem chegou assiste e entra na próxima partida.
    func quizRosterChanged(_ quiz: QuizEngine) {
        let present = Set(multipeer.roster.map(\.id))
        for player in quiz.view.players where !present.contains(player.id) {
            quiz.removePlayer(player.id)
        }
        broadcastQuiz()
    }

    // Cliente

    func applyQuiz(_ snapshot: QuizSnapshot) {
        guard snapshot.sequence > lastAppliedSequence else { return }
        lastAppliedSequence = snapshot.sequence
        lastQuizSnapshot = snapshot
        closeGames(except: .quiz)
        remoteMatchId = snapshot.matchId
        guard snapshot.matchId != dismissedMatchId else { return }
        showQuiz(snapshot)
    }

    func showQuiz(_ snapshot: QuizSnapshot) {
        if quiz == nil {
            let mirror = QuizEngine(players: [], localPlayerId: localPlayerId, bank: [], history: .onDevice, isMirror: true)
            mirror.onJumpRequest = { [weak self] question, leaf in
                guard let self else { return }
                self.multipeer.send(.quizJump(playerId: self.localPlayerId, question: question, leaf: leaf))
            }
            mirror.onQuestionShown = { [weak self] question in
                guard let self else { return }
                // Uma vez por partida basta: na sala, todos anotam as mesmas perguntas.
                let seen = question == 1 ? QuizHistory.onDevice.digest : nil
                self.multipeer.send(.quizReady(playerId: self.localPlayerId, question: question, seen: seen))
            }
            quiz = mirror
        }
        quiz?.apply(snapshot)
    }
}
