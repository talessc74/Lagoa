import Foundation
import Observation

/// Resultado de um toque (numa tecla ou no "Pronto").
enum HangmanTapOutcome: Equatable {
    /// A palavra foi escolhida.
    case chosen
    /// A letra está na palavra.
    case hit
    /// A letra não está: uma folha afundou.
    case miss
    /// Cliente: pedido enviado ao host.
    case requested
    /// Palavra que não serve (curta, longa ou com sinal que não é letra).
    case invalidWord
    /// Este jogador já tocou nessa letra nesta rodada.
    case repeated
    /// Esperando o host responder.
    case busy
    /// Agora não é hora de este jogador tocar.
    case notNow
}

/// Regras da Forca da Lagoa.
///
/// Um jogador escolhe a palavra secreta no aparelho dele. Os outros chutam letras,
/// um de cada vez e em segredo: cada um tem a própria palavra em tracinhos, o próprio
/// teclado e as próprias folhas, e dos outros só se sabe quantas letras acharam. Quem
/// escolheu a palavra vê os chutes de todos.
/// Letra certa vale pontos e joga de novo; letra errada afunda uma folha de quem
/// chutou e passa a vez. Quem completa a palavra primeiro ganha um bônus; se as folhas
/// de todos acabarem antes, o bônus vai para quem escolheu. Depois, outro escolhe.
/// Com um jogador só, quem escolhe é o computador.
///
/// Roda em modo autoridade (host ou treino) ou espelho (cliente). O espelho de
/// quem chuta nunca recebe a palavra nem os chutes dos outros.
/// O de quem escolheu recebe os dois.
@MainActor
@Observable
final class HangmanEngine: Identifiable {
    /// Tempo para escrever a palavra; depois disso, o jogo sorteia uma.
    static let chooseTime: TimeInterval = 60
    /// O computador escolhe depressa.
    static let computerChooseTime: TimeInterval = 1.5
    /// Tempo de cada um para chutar, quando há mais de um chutando. Acabou, passa a vez.
    static let turnTime: TimeInterval = 20
    static let revealTime: TimeInterval = 4
    /// Rodadas do treino.
    static let practiceRounds = 5
    /// Cliente: tempo máximo esperando o host responder.
    static let requestTimeout: TimeInterval = 1.0

    let id = UUID()
    let isMirror: Bool
    private(set) var difficulty: Difficulty

    /// Cliente: pede ao host esta jogada.
    @ObservationIgnored var onMove: ((HangmanMove) -> Void)?
    /// Host: algo mudou (hora de mandar as fotos).
    @ObservationIgnored var onChange: (() -> Void)?

    private(set) var phase: GamePhase = .lobby
    private(set) var stage: HangmanStage = .choosing
    private(set) var players: [PlayerState]
    /// `nil`: quem escolhe é o computador.
    private(set) var chooserId: String?
    /// Quem chuta agora (`nil` fora da hora de chutar).
    private(set) var turnId: String?
    private(set) var round = 0
    private(set) var roundCount = 0
    private(set) var timeLeft: TimeInterval = 0
    private(set) var hint: String?
    private(set) var lastResult: HangmanResult?
    /// Letras certas de cada um na partida (cada vez que a letra aparece conta).
    private(set) var hits: [String: Int] = [:]

    /// O segredo. Fora do motor, só sai por `word(for:)`.
    private var secretWord: String?
    /// Host: o de todos. Cliente: só o deste aparelho, ou o de todos se ele escolheu a palavra.
    private var boards: [String: HangmanBoard] = [:]
    /// Cliente: as letras que o host deixou ver.
    private var hostPattern: [String?] = []
    /// Cliente: quantas letras cada um achou e quantas a palavra tem.
    private var hostFound: [String: Int] = [:]
    private var hostLetterTotal = 0

    /// Quem escolhe em cada rodada (`nil` = computador).
    @ObservationIgnored private var turns: [String?] = []
    /// Quem começa escolhendo (gira a cada "Jogar de novo").
    @ObservationIgnored private var firstChooser = 0
    @ObservationIgnored private var usedWords: Set<String> = []
    @ObservationIgnored private var nextSerial = 0
    @ObservationIgnored private var rng: SeededGenerator
    @ObservationIgnored private var clock: TimeInterval = 0
    @ObservationIgnored private var lastNow: TimeInterval?
    @ObservationIgnored private var pendingRequestAt: TimeInterval?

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

    var chances: Int { HangmanRules.chances(for: difficulty) }
    var secondsLeft: Int { Int(timeLeft.rounded(.up)) }
    var chooser: PlayerState? { chooserId.flatMap(player) }
    var turnPlayer: PlayerState? { turnId.flatMap(player) }

    func player(_ id: String) -> PlayerState? { players.first { $0.id == id } }

    /// Quem chuta nesta rodada: todos, menos quem escolheu.
    var guessers: [PlayerState] { players.filter { $0.id != chooserId } }

    /// Teclas que este jogador já tocou na rodada, na ordem.
    func guessed(by playerId: String) -> [String] { boards[playerId]?.guessed ?? [] }

    /// Folhas que este jogador já perdeu na rodada.
    func misses(of playerId: String) -> Int { boards[playerId]?.misses ?? 0 }

    /// As folhas dele acabaram: espera a próxima rodada.
    func isOut(_ playerId: String) -> Bool { misses(of: playerId) >= chances }

    /// Quantas letras da palavra este jogador já achou. É tudo o que os outros sabem dele.
    func found(by playerId: String) -> Int {
        if isMirror { return hostFound[playerId] ?? 0 }
        guard let secretWord else { return 0 }
        return guessed(by: playerId).reduce(0) { $0 + HangmanWord.count(of: $1, in: secretWord) }
    }

    /// Letras que a palavra tem (0 enquanto ela não foi escolhida).
    var letterTotal: Int {
        isMirror ? hostLetterTotal : secretWord.map(HangmanWord.letterCount) ?? 0
    }

    /// Há relógio para a vez de chutar (só com mais de um chutando).
    var hasTurnClock: Bool { guessers.count > 1 }

    /// A palavra inteira, só para quem pode saber.
    func word(for playerId: String) -> String? {
        stage == .reveal || playerId == chooserId ? secretWord : nil
    }

    /// As letras na tela deste jogador: `nil` é uma letra que ele não achou ainda.
    /// No cliente só existe a deste aparelho.
    func pattern(for playerId: String) -> [String?] {
        if isMirror { return hostPattern }
        guard let secretWord else { return [] }
        if stage == .reveal { return secretWord.map { String($0) } }
        return HangmanWord.pattern(of: secretWord, guessed: Set(guessed(by: playerId)))
    }

    /// Tecla que este jogador já tocou e se estava na palavra (`nil`: ainda não tocou).
    /// Letra certa sempre aparece nas letras da tela dele, então serve também no cliente.
    func wasHit(_ letterKey: String, by playerId: String) -> Bool? {
        guard guessed(by: playerId).contains(letterKey) else { return nil }
        // Quem tem a palavra (host e quem escolheu) confere nela.
        if let secretWord { return HangmanWord.count(of: letterKey, in: secretWord) > 0 }
        return pattern(for: playerId).contains { slot in
            guard let character = slot?.first else { return false }
            return HangmanWord.key(of: character) == letterKey
        }
    }

    /// Por que este jogador não pode tocar nesta tecla agora (`nil`: pode).
    func refusal(guess letterKey: String, by playerId: String) -> HangmanTapOutcome? {
        guard phase == .playing, stage == .guessing, playerId == turnId else { return .notNow }
        guard HangmanWord.alphabet.contains(letterKey) else { return .notNow }
        if pendingRequestAt != nil { return .busy }
        return guessed(by: playerId).contains(letterKey) ? .repeated : nil
    }

    /// Este jogador pode escrever a palavra agora.
    func canChoose(_ playerId: String) -> Bool {
        phase == .playing && stage == .choosing && chooserId == playerId && pendingRequestAt == nil
    }

    // MARK: Partida

    func setPlayers(_ newPlayers: [PlayerState]) {
        players = newPlayers.map(\.identity)
    }

    func setDifficulty(_ newDifficulty: Difficulty) {
        difficulty = newDifficulty
    }

    func start() {
        guard !isMirror, !players.isEmpty else { return }
        for index in players.indices { players[index].score = 0 }
        hits = [:]
        lastResult = nil
        usedWords = []
        turns = makeTurns()
        roundCount = turns.count
        round = 0
        phase = .playing
        beginNextRound()
    }

    /// Todos escolhem o mesmo número de vezes. Em dupla, duas vezes cada.
    private func makeTurns() -> [String?] {
        guard players.count > 1 else { return Array(repeating: nil, count: Self.practiceRounds) }
        let first = firstChooser % players.count
        firstChooser += 1
        let order = Array(players[first...]) + Array(players[..<first])
        let lap: [String?] = order.map { $0.id }
        return players.count == 2 ? lap + lap : lap
    }

    private func beginNextRound() {
        secretWord = nil
        hint = nil
        boards = [:]
        turnId = nil
        guard round < turns.count else {
            phase = .finished
            chooserId = nil
            timeLeft = 0
            changed()
            return
        }
        chooserId = turns[round]
        round += 1
        stage = .choosing
        timeLeft = chooserId == nil ? Self.computerChooseTime : Self.chooseTime
        changed()
    }

    private func setWord(_ word: String, hint newHint: String?) {
        secretWord = word
        hint = newHint
        usedWords.insert(word)
        stage = .guessing
        turnId = firstGuesser()
        timeLeft = Self.turnTime
        changed()
    }

    /// Palavra sorteada da lista, sem repetir as da partida.
    private func randomEntry() -> HangmanWordList.Entry {
        let all = HangmanWordList.entries(for: difficulty)
        let fresh = all.filter { !usedWords.contains($0.word) }
        return (fresh.isEmpty ? all : fresh).randomElement(using: &rng) ?? HangmanWordList.Entry(word: "SAPO", hint: "Bicho")
    }

    /// Começa chutando quem vem logo depois de quem escolheu.
    private func firstGuesser() -> String? {
        let ids = players.map(\.id)
        guard let chooserId, let start = ids.firstIndex(of: chooserId) else { return guessers.first?.id }
        let order = Array(ids[(start + 1)...]) + Array(ids[..<start])
        return order.first
    }

    /// A vez passa para o próximo que ainda tem folhas (pode ser o mesmo, se só sobrou ele).
    private func passTurn() {
        let ids = guessers.map(\.id)
        let start = turnId.flatMap { ids.firstIndex(of: $0) }.map { $0 + 1 } ?? 0
        turnId = (Array(ids[start...]) + Array(ids[..<start])).first { !isOut($0) }
        timeLeft = Self.turnTime
    }

    /// Afunda uma folha deste jogador e passa a vez. Ninguém mais com folhas: fim da rodada.
    private func loseLeaf(_ playerId: String) {
        boards[playerId, default: HangmanBoard()].misses += 1
        if guessers.allSatisfy({ isOut($0.id) }) {
            endRound(solverId: nil)
        } else {
            passTurn()
            changed()
        }
    }

    /// Acabou o tempo do chute: a vez passa sem perder folha. Se só este jogador ainda tem
    /// folhas, uma afunda, para quem já parou não ficar esperando sem fim.
    private func turnTimedOut() {
        if let turnId, guessers.filter({ !isOut($0.id) }).count == 1 {
            loseLeaf(turnId)
        } else {
            passTurn()
            changed()
        }
    }

    private func endRound(solverId: String?) {
        guard let secretWord else { return }
        nextSerial += 1
        if solverId == nil, let chooserId, let index = players.firstIndex(where: { $0.id == chooserId }) {
            players[index].score += HangmanScoring.escape
        }
        lastResult = HangmanResult(serial: nextSerial, chooserId: chooserId, solverId: solverId, word: secretWord)
        turnId = nil
        stage = .reveal
        timeLeft = Self.revealTime
        changed()
    }

    /// Jogador saiu da sala. Se escolhia a palavra, a rodada é pulada, sem ponto.
    func removePlayer(_ playerId: String) {
        guard !isMirror, let index = players.firstIndex(where: { $0.id == playerId }) else { return }
        let wasTurn = turnId == playerId
        if wasTurn { passTurn() }
        players.remove(at: index)
        boards[playerId] = nil
        if turnId == playerId { turnId = nil }
        guard phase == .playing else {
            changed()
            return
        }
        let wasChooser = chooserId == playerId
        turns = Array(turns.prefix(round)) + Array(turns.dropFirst(round)).filter { $0 != playerId }
        if players.count < 2, turns.contains(where: { $0 != nil }) {
            // Sobrou um só: não dá mais para um escolher e o outro chutar.
            turns = Array(turns.prefix(round))
            roundCount = turns.count
            beginNextRound()
        } else if wasChooser, stage != .reveal {
            // A rodada pulada não conta.
            turns.remove(at: round - 1)
            round -= 1
            roundCount = turns.count
            beginNextRound()
        } else {
            roundCount = turns.count
            if stage == .guessing, turnId == nil {
                // Quem ficou já não tinha folhas.
                endRound(solverId: nil)
            } else {
                changed()
            }
        }
    }

    // MARK: Toques

    /// Quem escolhe mandou a palavra (e a dica, que pode ficar vazia).
    @discardableResult
    func choose(word text: String, hint hintText: String, by playerId: String) -> HangmanTapOutcome {
        guard canChoose(playerId) else { return pendingRequestAt != nil ? .busy : .notNow }
        guard let word = HangmanWord.sanitized(text) else { return .invalidWord }
        if isMirror {
            pendingRequestAt = clock
            onMove?(.choose(word: word, hint: HangmanWord.sanitizedHint(hintText) ?? ""))
            return .requested
        }
        setWord(word, hint: HangmanWord.sanitizedHint(hintText))
        return .chosen
    }

    /// Quem escolhe pediu para o jogo sortear uma palavra da lista.
    @discardableResult
    func chooseRandom(by playerId: String) -> HangmanTapOutcome {
        guard canChoose(playerId) else { return pendingRequestAt != nil ? .busy : .notNow }
        if isMirror {
            pendingRequestAt = clock
            onMove?(.chooseRandom)
            return .requested
        }
        let entry = randomEntry()
        setWord(entry.word, hint: entry.hint)
        return .chosen
    }

    /// Toque numa tecla de quem está na vez.
    @discardableResult
    func guess(_ letterKey: String, by playerId: String) -> HangmanTapOutcome {
        if let refusal = refusal(guess: letterKey, by: playerId) { return refusal }
        if isMirror {
            pendingRequestAt = clock
            onMove?(.guess(letter: letterKey))
            return .requested
        }
        guard let secretWord else { return .notNow }
        boards[playerId, default: HangmanBoard()].guessed.append(letterKey)
        let count = HangmanWord.count(of: letterKey, in: secretWord)
        guard count > 0 else {
            loseLeaf(playerId)
            return .miss
        }
        hits[playerId, default: 0] += count
        if let index = players.firstIndex(where: { $0.id == playerId }) {
            players[index].score += count * HangmanScoring.letter
        }
        if HangmanWord.keys(of: secretWord).isSubset(of: Set(guessed(by: playerId))) {
            if let index = players.firstIndex(where: { $0.id == playerId }) {
                players[index].score += HangmanScoring.solved
            }
            endRound(solverId: playerId)
        } else {
            // Acertou: joga de novo, com o relógio cheio.
            timeLeft = Self.turnTime
            changed()
        }
        return .hit
    }

    /// Host: jogada vinda de um cliente. Um pedido atrasado não vira outra coisa:
    /// escolher só vale escolhendo, chutar só na hora de chutar.
    @discardableResult
    func remote(_ move: HangmanMove, from playerId: String) -> HangmanTapOutcome {
        guard !isMirror else { return .notNow }
        switch move {
        case .choose(let word, let hint):
            return stage == .choosing ? choose(word: word, hint: hint, by: playerId) : .notNow
        case .chooseRandom:
            return stage == .choosing ? chooseRandom(by: playerId) : .notNow
        case .guess(let letter):
            return stage == .guessing ? guess(letter, by: playerId) : .notNow
        }
    }

    // MARK: Tempo

    func tick(now: TimeInterval) {
        defer { lastNow = now }
        guard let last = lastNow else { return }
        advance(by: min(max(0, now - last), 0.25))
    }

    func advance(by delta: TimeInterval) {
        clock += delta
        guard phase == .playing else { return }
        if isMirror {
            // O espelho só acompanha o relógio; quem decide é o host.
            timeLeft = max(0, timeLeft - delta)
            if let sent = pendingRequestAt, clock - sent > Self.requestTimeout { pendingRequestAt = nil }
            return
        }
        // Chutando sozinho, não há pressa.
        if stage == .guessing, !hasTurnClock { return }
        timeLeft = max(0, timeLeft - delta)
        guard timeLeft <= 0 else { return }
        switch stage {
        case .choosing:
            let entry = randomEntry()
            setWord(entry.word, hint: entry.hint)
        case .guessing:
            turnTimedOut()
        case .reveal:
            beginNextRound()
        }
    }

    private func changed() {
        onChange?()
    }

    // MARK: Rede

    /// Foto para este jogador: a palavra só vai se ele puder saber, e dos chutes dos
    /// outros vai só a contagem de letras achadas, menos para quem escolheu.
    func snapshot(for playerId: String, matchId: Int, sequence: Int) -> HangmanSnapshot {
        HangmanSnapshot(
            matchId: matchId, sequence: sequence, phase: phase, stage: stage, players: players,
            chooserId: chooserId, turnId: turnId, round: round, roundCount: roundCount, timeLeft: timeLeft,
            pattern: pattern(for: playerId), guessed: guessed(by: playerId), misses: misses(of: playerId),
            found: Dictionary(uniqueKeysWithValues: guessers.map { ($0.id, found(by: $0.id)) }),
            letterTotal: letterTotal, boards: playerId == chooserId ? boards : nil,
            chances: chances, hint: hint,
            word: word(for: playerId), lastResult: lastResult, hits: hits, difficulty: difficulty
        )
    }

    /// Cliente: troca o estado pela foto do host. `playerId` é o deste aparelho.
    func apply(_ snapshot: HangmanSnapshot, for playerId: String) {
        guard isMirror else { return }
        if snapshot.stage != stage || snapshot.round != round || snapshot.guessed != guessed(by: playerId) || snapshot.turnId != turnId {
            pendingRequestAt = nil
        }
        phase = snapshot.phase
        stage = snapshot.stage
        players = snapshot.players
        chooserId = snapshot.chooserId
        turnId = snapshot.turnId
        round = snapshot.round
        roundCount = snapshot.roundCount
        timeLeft = snapshot.timeLeft
        hostPattern = snapshot.pattern
        boards = snapshot.boards ?? [playerId: HangmanBoard(guessed: snapshot.guessed, misses: snapshot.misses)]
        hostFound = snapshot.found
        hostLetterTotal = snapshot.letterTotal
        hint = snapshot.hint
        secretWord = snapshot.word
        lastResult = snapshot.lastResult
        hits = snapshot.hits
        difficulty = snapshot.difficulty
    }
}
