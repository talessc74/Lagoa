import Foundation
import Observation

/// Resultado de um toque numa folha do quiz.
enum QuizTapOutcome: Equatable {
    /// O sapinho saiu pulando (host ou treino).
    case hopping
    /// Cliente: pedido enviado ao host.
    case requested
    case alreadyJumped
    /// Ainda lendo a pergunta, ou a resposta já apareceu.
    case notNow
    case notPlaying
}

/// Regras do Quiz do Brejo.
///
/// A pergunta aparece em todos os aparelhos, as folhas sobem e cada sapinho dá um pulo só. Quem
/// acerta primeiro ganha mais pontos; folha errada afunda e o sapinho fica de
/// fora até a próxima pergunta. A resposta certa aparece quando todos pularam
/// ou quando o tempo acaba.
///
/// Como os outros motores, roda em modo autoridade (host ou treino) ou espelho
/// (cliente). A tela lê sempre `view`, que só tem o que este aparelho pode ver:
/// nem a tela do host mostra a folha dos outros antes da hora.
@MainActor
@Observable
final class QuizEngine: Identifiable {
    static let hopDuration: TimeInterval = 0.45
    static let revealDuration: TimeInterval = 4
    /// Cliente: tempo máximo esperando o host responder a um pedido de pulo.
    static let requestTimeout: TimeInterval = 1
    /// Host: tempo máximo esperando a pergunta aparecer em todos os aparelhos.
    static let readyTimeout: TimeInterval = 6
    /// Espera mais curta que isto passa sem aviso, para a dica não piscar.
    static let waitingNoticeDelay: TimeInterval = 0.7

    let id = UUID()
    let isMirror: Bool
    let localPlayerId: String

    /// Cliente: pede ao host o pulo (número da pergunta, folha).
    @ObservationIgnored var onJumpRequest: ((Int, Int) -> Void)?
    /// Cliente: avisa o host que esta pergunta já está na tela.
    @ObservationIgnored var onQuestionShown: ((Int) -> Void)?
    /// Host: algo mudou (hora de mandar as fotos).
    @ObservationIgnored var onChange: (() -> Void)?

    /// O jogo do jeito que este aparelho vê.
    private(set) var view = QuizSnapshot()
    /// Segundos inteiros que faltam no passo atual (para a tela não redesenhar a cada quadro).
    private(set) var secondsLeft = 0
    private(set) var isPaused = false

    // Só na autoridade.
    @ObservationIgnored private var players: [PlayerState]
    @ObservationIgnored private var difficulty: Difficulty
    @ObservationIgnored private let bank: [QuizQuestion]
    /// Só com o banco do app: parte da partida são continhas montadas na hora.
    @ObservationIgnored private let hasSums: Bool
    /// O que já apareceu, para não repetir tão cedo.
    @ObservationIgnored private let history: QuizHistory
    /// Host: o que cada convidado contou que já viu no aparelho dele.
    @ObservationIgnored private var guestSeen: [String: Set<UInt32>] = [:]
    @ObservationIgnored private var round: [QuizQuestion] = []
    @ObservationIgnored private var phase: GamePhase = .lobby
    @ObservationIgnored private var step: QuizStep = .reading
    @ObservationIgnored private var questionIndex = 0
    @ObservationIgnored private var options: [String] = []
    @ObservationIgnored private var correctLeaf = 0
    @ObservationIgnored private var jumps: [String: QuizJump] = [:]
    @ObservationIgnored private var landings: [String: TimeInterval] = [:]
    @ObservationIgnored private var correctCount = 0
    /// Quem já está com a pergunta de agora na tela.
    @ObservationIgnored private var ready: Set<String> = []
    /// Quem não respondeu a tempo (fechou o jogo, conexão ruim): não segura os outros
    /// até dar sinal de novo.
    @ObservationIgnored private var away: Set<String> = []
    /// Desde quando espera a pergunta aparecer em todos (`nil`: a leitura já corre).
    @ObservationIgnored private var waitingSince: TimeInterval?
    @ObservationIgnored private var showsWaiting = false
    @ObservationIgnored private var streaks: [String: Int] = [:]
    @ObservationIgnored private var stats: [String: QuizStats] = [:]
    @ObservationIgnored private var rng: SeededGenerator

    // Relógio.
    @ObservationIgnored private var clock: TimeInterval = 0
    @ObservationIgnored private var lastNow: TimeInterval?
    @ObservationIgnored private var stepEndsAt: TimeInterval = 0
    @ObservationIgnored private var pendingRequestAt: TimeInterval?
    /// Cliente: última pergunta avisada ao host (partida e número).
    @ObservationIgnored private var shownQuestion: [Int] = []

    /// Sem `bank`, usa as perguntas do app e a memória deste aparelho.
    init(
        players: [PlayerState],
        localPlayerId: String,
        difficulty: Difficulty = .breeze,
        bank: [QuizQuestion]? = nil,
        history: QuizHistory? = nil,
        seed: UInt64 = .random(in: 0...UInt64.max),
        isMirror: Bool = false
    ) {
        self.players = players
        self.localPlayerId = localPlayerId
        self.difficulty = difficulty
        self.bank = bank ?? QuizBank.bundled
        self.hasSums = bank == nil
        self.history = history ?? (bank == nil ? .onDevice : QuizHistory())
        self.isMirror = isMirror
        rng = SeededGenerator(seed: seed)
    }

    // MARK: Estado derivado

    var rules: QuizRules { QuizRules(difficulty: view.difficulty) }
    var isPlaying: Bool { view.players.contains { $0.id == localPlayerId } }
    var localJump: QuizJump? { view.jumps[localPlayerId] }

    func player(_ id: String) -> PlayerState? { view.players.first { $0.id == id } }

    /// Por que este jogador não pode pular agora (`nil`: pode).
    func refusal(for playerId: String) -> QuizTapOutcome? {
        guard view.phase == .playing, !isPaused, view.players.contains(where: { $0.id == playerId }) else { return .notPlaying }
        guard view.step == .answering else { return .notNow }
        guard !view.answered.contains(playerId) else { return .alreadyJumped }
        return nil
    }

    // MARK: Rodada

    func setPlayers(_ newPlayers: [PlayerState]) {
        players = newPlayers
    }

    func setDifficulty(_ newDifficulty: Difficulty) {
        difficulty = newDifficulty
    }

    func start() {
        guard !isMirror else { return }
        players = players.map(\.identity)
        stats = Dictionary(uniqueKeysWithValues: players.map { ($0.id, QuizStats()) })
        streaks = [:]
        away = []
        round = drawQuestions(QuizRules(difficulty: difficulty).questionCount)
        questionIndex = 0
        isPaused = false
        guard !round.isEmpty else {
            phase = .finished
            changed()
            return
        }
        phase = .playing
        ask()
    }

    /// Perguntas do banco e continhas, misturadas. Nunca duas iguais na mesma partida.
    private func drawQuestions(_ count: Int) -> [QuizQuestion] {
        let sums = hasSums ? history.draw(QuizSums.count(in: count), from: QuizSums.all(for: difficulty), using: &rng) : []
        let written = history.draw(
            count - sums.count, from: bank.filter { $0.level == difficulty }, seenByGuests: seenByGuests, using: &rng
        )
        var drawn = (written + sums).shuffled(using: &rng)
        // Convidado que ainda não contou o que já viu: abre com uma continha, para a
        // primeira pergunta do banco já vir conferida.
        if players.contains(where: { $0.id != localPlayerId && guestSeen[$0.id] == nil }),
           let sum = sums.first, let index = drawn.firstIndex(of: sum) {
            drawn.swapAt(0, index)
        }
        return drawn
    }

    private var seenByGuests: Set<UInt32> {
        players.reduce(into: []) { $0.formUnion(guestSeen[$1.id] ?? []) }
    }

    /// Host: um convidado contou o que já viu. Troca as próximas perguntas da partida que
    /// ele conhece por outras novas para todos, enquanto houver.
    func avoid(_ digest: Data, seenBy playerId: String) {
        guard !isMirror, players.contains(where: { $0.id == playerId }),
              let codes = QuizHistory.codes(from: digest) else { return }
        guestSeen[playerId] = codes
        guard phase == .playing else { return }
        let everyone = seenByGuests
        let isKnown = { (question: QuizQuestion) in everyone.contains(QuizHistory.code(question.text)) }
        let written = Set(bank.map(\.text)), used = Set(round.map(\.text)), alreadySeen = Set(history.seen)
        let repeated = round.indices.filter { $0 > questionIndex && written.contains(round[$0].text) && isKnown(round[$0]) }
        let fresh = bank.filter {
            $0.level == view.difficulty && !used.contains($0.text) && !alreadySeen.contains($0.text) && !isKnown($0)
        }.shuffled(using: &rng)
        for (index, question) in zip(repeated, fresh) { round[index] = question }
    }

    private func ask() {
        let question = round[questionIndex]
        history.record(question.text)
        let wrong = question.wrong.shuffled(using: &rng).prefix(QuizRules(difficulty: difficulty).leafCount - 1)
        options = ([question.correct] + wrong).shuffled(using: &rng)
        correctLeaf = options.firstIndex(of: question.correct) ?? 0
        jumps = [:]
        landings = [:]
        correctCount = 0
        ready = [localPlayerId]
        showsWaiting = false
        waitingSince = clock
        if isEveryoneReady {
            startReading()
        } else {
            enter(.reading, lasting: Self.readyTimeout)
        }
    }

    // MARK: Todos juntos

    private var isEveryoneReady: Bool {
        players.allSatisfy { ready.contains($0.id) || away.contains($0.id) }
    }

    /// O tempo de leitura só corre com a pergunta em todas as telas; assim as
    /// folhas sobem para todos ao mesmo tempo.
    private func startReading() {
        waitingSince = nil
        showsWaiting = false
        enter(.reading, lasting: QuizRules(difficulty: difficulty).readingTime)
    }

    private func startReadingIfEveryoneReady() {
        guard phase == .playing, waitingSince != nil, isEveryoneReady else { return }
        startReading()
    }

    /// Host: a pergunta apareceu na tela deste jogador.
    func markReady(question: Int, by playerId: String) {
        guard !isMirror, phase == .playing, players.contains(where: { $0.id == playerId }) else { return }
        away.remove(playerId)
        guard question == questionIndex + 1 else { return }
        ready.insert(playerId)
        startReadingIfEveryoneReady()
    }

    /// Cliente: avisa uma vez por pergunta. Só o relógio da arena chama, então o
    /// aviso quer dizer que a pergunta está mesmo na tela.
    private func reportQuestionShown() {
        let question = [view.matchId, view.questionNumber]
        guard view.phase == .playing, view.step == .reading, isPlaying, question != shownQuestion else { return }
        shownQuestion = question
        // Este aparelho pode ser o host da próxima sala.
        history.record(view.text)
        onQuestionShown?(view.questionNumber)
    }

    /// A espera demorou: conta para todos o que está acontecendo.
    private func showWaitingIfLong() {
        guard let since = waitingSince, !showsWaiting, clock - since >= Self.waitingNoticeDelay else { return }
        showsWaiting = true
        changed()
    }

    private func enter(_ newStep: QuizStep, lasting duration: TimeInterval) {
        step = newStep
        stepEndsAt = clock + duration
        changed()
    }

    /// Jogador saiu da sala. Se só faltava ele pular, a resposta aparece.
    func removePlayer(_ playerId: String) {
        guard !isMirror, players.contains(where: { $0.id == playerId }) else { return }
        players.removeAll { $0.id == playerId }
        jumps[playerId] = nil
        landings[playerId] = nil
        changed()
        startReadingIfEveryoneReady()
        revealIfEveryoneLanded()
    }

    /// Só o treino para o relógio; na sala o quiz continua para os outros.
    func setPaused(_ paused: Bool) {
        guard !isMirror, paused != isPaused else { return }
        isPaused = paused
    }

    // MARK: Pulos

    /// Toque do jogador deste aparelho.
    @discardableResult
    func jump(to leaf: Int) -> QuizTapOutcome {
        if let refusal = refusal(for: localPlayerId) { return refusal }
        guard view.options.indices.contains(leaf) else { return .notNow }
        guard isMirror else { return hop(to: leaf, by: localPlayerId) }
        guard pendingRequestAt == nil else { return .alreadyJumped }
        pendingRequestAt = clock
        onJumpRequest?(view.questionNumber, leaf)
        return .requested
    }

    /// Host: pedido vindo de um cliente. Pedido atrasado, de outra pergunta, não vale.
    @discardableResult
    func remoteJump(to leaf: Int, question: Int, by playerId: String) -> QuizTapOutcome {
        guard !isMirror else { return .notPlaying }
        if let refusal = refusal(for: playerId) { return refusal }
        guard question == questionIndex + 1, options.indices.contains(leaf) else { return .notNow }
        return hop(to: leaf, by: playerId)
    }

    /// A ordem que vale é a de saída do pulo.
    private func hop(to leaf: Int, by playerId: String) -> QuizTapOutcome {
        // Tempo esgotado: só termina quem já estava no ar.
        guard clock < stepEndsAt else { return .notNow }
        var jump = QuizJump(leaf: leaf)
        if leaf == correctLeaf {
            jump.points = QuizRules.points(order: correctCount)
            if correctCount == 0 { stats[playerId, default: QuizStats()].firsts += 1 }
            correctCount += 1
        }
        jumps[playerId] = jump
        landings[playerId] = clock + Self.hopDuration
        changed()
        return .hopping
    }

    // MARK: Tempo

    func tick(now: TimeInterval) {
        defer { lastNow = now }
        guard let last = lastNow else { return }
        advance(by: min(max(0, now - last), 0.25))
    }

    func advance(by delta: TimeInterval) {
        guard !isPaused else { return }
        clock += delta
        if isMirror {
            reportQuestionShown()
            if let sent = pendingRequestAt, clock - sent > Self.requestTimeout { pendingRequestAt = nil }
        } else if phase == .playing {
            land()
            showWaitingIfLong()
            if step == .answering { revealIfEveryoneLanded() }
            if clock >= stepEndsAt { finishStep() }
        }
        updateSeconds()
    }

    private func land() {
        let landed = landings.filter { clock >= $0.value }.map(\.key)
        guard !landed.isEmpty else { return }
        for playerId in landed {
            landings[playerId] = nil
            guard var jump = jumps[playerId] else { continue }
            jump.isCorrect = jump.leaf == correctLeaf
            jumps[playerId] = jump
        }
        changed()
    }

    private func revealIfEveryoneLanded() {
        guard phase == .playing, step == .answering, landings.isEmpty,
              players.allSatisfy({ jumps[$0.id] != nil }) else { return }
        reveal()
    }

    private func finishStep() {
        switch step {
        case .reading where waitingSince != nil:
            away.formUnion(players.map(\.id).filter { !ready.contains($0) })
            startReading()
        case .reading:
            enter(.answering, lasting: QuizRules(difficulty: difficulty).answerTime)
        case .answering:
            // Quem já saiu do chão termina o pulo.
            if landings.isEmpty { reveal() }
        case .reveal:
            questionIndex += 1
            if questionIndex < round.count {
                ask()
            } else {
                phase = .finished
                changed()
            }
        }
    }

    /// Mostra a resposta certa e soma os pontos de todos de uma vez.
    private func reveal() {
        for index in players.indices {
            let playerId = players[index].id
            guard let jump = jumps[playerId], jump.isCorrect == true else {
                streaks[playerId] = 0
                continue
            }
            players[index].score += jump.points
            streaks[playerId, default: 0] += 1
            stats[playerId, default: QuizStats()].correct += 1
            stats[playerId, default: QuizStats()].bestStreak = max(stats[playerId]?.bestStreak ?? 0, streaks[playerId] ?? 0)
        }
        enter(.reveal, lasting: Self.revealDuration)
    }

    private func changed() {
        view = snapshot(for: localPlayerId)
        updateSeconds()
        onChange?()
    }

    private func updateSeconds() {
        let seconds = Int(max(0, stepEndsAt - clock).rounded(.up))
        if seconds != secondsLeft { secondsLeft = seconds }
    }

    // MARK: Rede

    /// O que o aparelho deste jogador pode ver agora.
    func snapshot(for playerId: String, matchId: Int = 0, sequence: Int = 0) -> QuizSnapshot {
        var snapshot = QuizSnapshot()
        snapshot.matchId = matchId
        snapshot.sequence = sequence
        snapshot.phase = phase
        snapshot.players = players
        snapshot.difficulty = difficulty
        snapshot.questionCount = round.count
        // Os destaques entregariam quem acertou: só vão no fim.
        if phase == .finished { snapshot.stats = stats }
        guard round.indices.contains(questionIndex) else { return snapshot }
        let revealed = step == .reveal
        snapshot.questionNumber = questionIndex + 1
        let topic = round[questionIndex].topic
        snapshot.topic = topic.onNetwork
        snapshot.topicTitle = topic == topic.onNetwork ? nil : topic.title
        snapshot.text = round[questionIndex].text
        snapshot.options = step == .reading ? [] : options
        snapshot.step = step
        snapshot.isWaiting = showsWaiting ? true : nil
        snapshot.timeLeft = max(0, stepEndsAt - clock)
        snapshot.answered = players.map(\.id).filter { jumps[$0] != nil }
        snapshot.correctLeaf = revealed ? correctLeaf : nil
        for (id, jump) in jumps where revealed || id == playerId {
            var visible = jump
            // No ar, nem o próprio jogador sabe se vai acertar.
            if visible.isCorrect == nil { visible.points = 0 }
            snapshot.jumps[id] = visible
        }
        return snapshot
    }

    /// Cliente: troca o estado pela foto do host.
    /// Cliente: a conexão voltou. O aviso de que a pergunta está na tela pode ter se perdido.
    func connectionReturned() {
        shownQuestion = []
    }

    func apply(_ snapshot: QuizSnapshot) {
        guard isMirror else { return }
        if snapshot.answered.contains(localPlayerId) || snapshot.questionNumber != view.questionNumber {
            pendingRequestAt = nil
        }
        view = snapshot
        stepEndsAt = clock + snapshot.timeLeft
        updateSeconds()
    }
}
