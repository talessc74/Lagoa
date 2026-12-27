import Foundation
import Observation

/// Resultado de mandar um palpite.
enum FrogWordOutcome: Equatable {
    /// Conferido: as letras ganharam cor.
    case checked
    /// Era a palavra!
    case solved
    /// Cliente: pedido enviado ao host.
    case requested
    /// Faltam letras (ou alguma não vale).
    case incomplete
    /// Este palpite já foi dado nesta palavra.
    case repeated
    /// Esperando o host responder.
    case busy
    case notNow
}

/// Regras da Palavra do Sapo.
///
/// O jogo sorteia uma palavra e todos tentam descobrir a mesma, ao mesmo tempo, cada um
/// com seus palpites. Quanto menos palpites, mais pontos, e o primeiro que descobre ganha
/// um bônus. A rodada acaba quando todos terminam ou o tempo passa.
/// Qualquer combinação de letras vale como palpite: criança não briga com dicionário.
///
/// Roda em modo autoridade (host ou treino) ou espelho (cliente). O espelho nunca recebe
/// a palavra antes do fim, nem as letras dos outros.
@MainActor
@Observable
final class FrogWordEngine: Identifiable {
    /// Tempo de cada palavra, quando há mais de um jogando.
    static let roundTime: TimeInterval = 180
    /// Depois que alguém descobre, os outros têm no máximo isto.
    static let lastCallTime: TimeInterval = 45
    static let revealTime: TimeInterval = 5
    static let rounds = 3
    /// Cliente: tempo máximo esperando o host responder.
    static let requestTimeout: TimeInterval = 1.0

    let id = UUID()
    let isMirror: Bool
    private(set) var difficulty: Difficulty

    /// Cliente: pede ao host este palpite.
    @ObservationIgnored var onMove: ((FrogWordMove) -> Void)?
    /// Host: algo mudou (hora de mandar as fotos).
    @ObservationIgnored var onChange: (() -> Void)?

    private(set) var phase: GamePhase = .lobby
    private(set) var stage: FrogWordStage = .guessing
    private(set) var players: [PlayerState]
    private(set) var round = 0
    private(set) var roundCount = 0
    private(set) var timeLeft: TimeInterval = 0
    /// Letras da palavra desta rodada.
    private(set) var length = 0
    private(set) var progress: [String: FrogWordProgress] = [:]
    private(set) var lastResult: FrogWordResult?
    /// Palavras que cada um descobriu na partida.
    private(set) var found: [String: Int] = [:]

    /// Host: palpites de todos. Cliente: só os deste aparelho. Lido por `guesses(of:)`.
    private var allGuesses: [String: [FrogWordGuess]] = [:]
    /// O segredo. Fora do motor, só sai por `revealedWord`.
    private var secretWord: String?
    private var secretHint: String?

    @ObservationIgnored private var firstId: String?
    @ObservationIgnored private var roundPoints: [String: Int] = [:]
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

    var secondsLeft: Int { Int(timeLeft.rounded(.up)) }
    /// Sozinho não há pressa.
    var hasClock: Bool { players.count > 1 }

    func player(_ id: String) -> PlayerState? { players.first { $0.id == id } }

    func guesses(of playerId: String) -> [FrogWordGuess] { allGuesses[playerId] ?? [] }

    func progress(of playerId: String) -> FrogWordProgress { progress[playerId] ?? FrogWordProgress() }

    /// A palavra, só depois que a rodada acabou.
    var revealedWord: String? { stage == .reveal ? secretWord : nil }

    /// A dica, quando este jogador já pode ver.
    func hint(for playerId: String) -> String? {
        if isMirror { return secretHint }
        let ready = progress(of: playerId).attempts >= FrogWordRules.guessesBeforeHint(for: difficulty)
        return ready || stage == .reveal ? secretHint : nil
    }

    /// O melhor que este jogador já sabe de uma tecla (`nil`: ainda não usou).
    func mark(of letterKey: String, for playerId: String) -> LetterMark? {
        var best: LetterMark?
        for guess in guesses(of: playerId) {
            for (letter, mark) in zip(guess.letters, guess.marks) where letter == letterKey {
                if mark == .correct { return .correct }
                if best != .misplaced { best = mark }
            }
        }
        return best
    }

    /// Este jogador ainda tem palpite para dar nesta palavra.
    func canGuess(_ playerId: String) -> Bool {
        phase == .playing && stage == .guessing && player(playerId) != nil && !progress(of: playerId).isDone
    }

    // MARK: Partida

    func setPlayers(_ newPlayers: [PlayerState]) {
        players = newPlayers.map(\.identity)
    }

    func setDifficulty(_ newDifficulty: Difficulty) {
        difficulty = newDifficulty
    }

    /// Jogando sozinho, dá para trocar o tamanho da palavra até o primeiro palpite da partida.
    var canChooseLength: Bool {
        !isMirror && players.count == 1 && phase == .playing && stage == .guessing
            && round == 1 && progress.isEmpty
    }

    /// Troca o tamanho da palavra (cada ritmo tem o seu) e sorteia outra na hora.
    func chooseLength(_ newDifficulty: Difficulty) {
        guard canChooseLength, newDifficulty != difficulty else { return }
        setDifficulty(newDifficulty)
        start()
    }

    func start() {
        guard !isMirror, !players.isEmpty else { return }
        for index in players.indices { players[index].score = 0 }
        found = [:]
        lastResult = nil
        usedWords = []
        round = 0
        roundCount = Self.rounds
        phase = .playing
        beginNextRound()
    }

    private func beginNextRound() {
        allGuesses = [:]
        progress = [:]
        roundPoints = [:]
        firstId = nil
        secretWord = nil
        secretHint = nil
        guard round < roundCount, !players.isEmpty else {
            phase = .finished
            timeLeft = 0
            changed()
            return
        }
        round += 1
        let entry = randomEntry()
        usedWords.insert(entry.word)
        secretWord = entry.word
        secretHint = entry.hint
        length = entry.word.count
        stage = .guessing
        timeLeft = Self.roundTime
        changed()
    }

    /// Palavra sorteada da lista, sem repetir as da partida.
    private func randomEntry() -> HangmanWordList.Entry {
        let all = FrogWordList.entries(for: difficulty)
        let fresh = all.filter { !usedWords.contains($0.word) }
        return (fresh.isEmpty ? all : fresh).randomElement(using: &rng) ?? HangmanWordList.Entry(word: "SAPO", hint: "Bicho")
    }

    private func endRound() {
        guard let secretWord else { return }
        nextSerial += 1
        lastResult = FrogWordResult(serial: nextSerial, word: secretWord, firstId: firstId, points: roundPoints)
        stage = .reveal
        timeLeft = Self.revealTime
    }

    private var everyoneIsDone: Bool { players.allSatisfy { progress(of: $0.id).isDone } }

    /// Jogador saiu da sala. Se só faltava ele, a rodada acaba.
    func removePlayer(_ playerId: String) {
        guard !isMirror, player(playerId) != nil else { return }
        players.removeAll { $0.id == playerId }
        allGuesses[playerId] = nil
        progress[playerId] = nil
        if phase == .playing, stage == .guessing, everyoneIsDone { endRound() }
        changed()
    }

    // MARK: Palpite

    /// Manda um palpite. `letters` são teclas do teclado (sem acento).
    @discardableResult
    func submit(_ letters: [String], by playerId: String) -> FrogWordOutcome {
        guard canGuess(playerId) else { return .notNow }
        if pendingRequestAt != nil { return .busy }
        guard letters.count == length, letters.allSatisfy(HangmanWord.alphabet.contains) else { return .incomplete }
        guard !guesses(of: playerId).contains(where: { $0.letters == letters }) else { return .repeated }
        if isMirror {
            pendingRequestAt = clock
            onMove?(FrogWordMove(round: round, attempt: guesses(of: playerId).count + 1, letters: letters))
            return .requested
        }
        guard let secretWord else { return .notNow }
        let guess = FrogWordGuess.check(letters, against: secretWord)
        allGuesses[playerId, default: []].append(guess)
        progress[playerId, default: FrogWordProgress()].attempts += 1
        if guess.isSolved { solved(by: playerId) }
        if everyoneIsDone { endRound() }
        changed()
        return guess.isSolved ? .solved : .checked
    }

    private func solved(by playerId: String) {
        progress[playerId]?.solved = true
        found[playerId, default: 0] += 1
        var points = FrogWordScoring.points(attempt: progress(of: playerId).attempts)
        if firstId == nil {
            firstId = playerId
            if hasClock {
                points += FrogWordScoring.first
                timeLeft = min(timeLeft, Self.lastCallTime)
            }
        }
        roundPoints[playerId] = points
        if let index = players.firstIndex(where: { $0.id == playerId }) { players[index].score += points }
    }

    /// Host: palpite vindo de um cliente. Só vale se for o próximo dele nesta palavra.
    @discardableResult
    func remote(_ move: FrogWordMove, from playerId: String) -> FrogWordOutcome {
        guard !isMirror, move.round == round, move.attempt == progress(of: playerId).attempts + 1 else { return .notNow }
        return submit(move.letters, by: playerId)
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
        if stage == .guessing, !hasClock { return }
        timeLeft = max(0, timeLeft - delta)
        guard timeLeft <= 0 else { return }
        switch stage {
        case .guessing:
            endRound()
            changed()
        case .reveal:
            beginNextRound()
        }
    }

    private func changed() {
        onChange?()
    }

    // MARK: Rede

    /// Foto para este jogador: a palavra só vai no fim, e dos outros só a contagem.
    func snapshot(for playerId: String, matchId: Int, sequence: Int) -> FrogWordSnapshot {
        FrogWordSnapshot(
            matchId: matchId, sequence: sequence, phase: phase, stage: stage, players: players,
            round: round, roundCount: roundCount, timeLeft: timeLeft, length: length,
            guesses: guesses(of: playerId), progress: progress, hint: hint(for: playerId),
            word: revealedWord, lastResult: lastResult, found: found, difficulty: difficulty
        )
    }

    /// Cliente: troca o estado pela foto do host. `playerId` é o deste aparelho.
    func apply(_ snapshot: FrogWordSnapshot, for playerId: String) {
        guard isMirror else { return }
        if snapshot.stage != stage || snapshot.round != round || snapshot.guesses != guesses(of: playerId) {
            pendingRequestAt = nil
        }
        phase = snapshot.phase
        stage = snapshot.stage
        players = snapshot.players
        round = snapshot.round
        roundCount = snapshot.roundCount
        timeLeft = snapshot.timeLeft
        length = snapshot.length
        allGuesses = [playerId: snapshot.guesses]
        progress = snapshot.progress
        secretHint = snapshot.hint
        secretWord = snapshot.word
        lastResult = snapshot.lastResult
        found = snapshot.found
        difficulty = snapshot.difficulty
    }
}
