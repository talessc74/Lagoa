import Foundation
import Testing
@testable import LagoaParty

/// Quiz do Brejo: banco de perguntas, pontos, tempo, fim de partida e rede.
@MainActor
struct QuizGameTests {

    private func frog(_ id: String) -> PlayerState {
        PlayerState(id: id, name: id.uppercased(), colorHex: FrogColor.esmeralda.hex)
    }

    private func bank(_ count: Int = 30, level: Difficulty = .calm) -> [QuizQuestion] {
        (0..<count).map {
            QuizQuestion(level: level, topic: .contas, text: "Pergunta \($0)?", correct: "certa \($0)", wrong: ["a", "b", "c"])
        }
    }

    /// Já com as folhas na lagoa.
    private func engine(_ players: [String] = ["a", "b"], difficulty: Difficulty = .calm) -> QuizEngine {
        let game = QuizEngine(players: players.map(frog), localPlayerId: "a", difficulty: difficulty, bank: bank(level: difficulty), seed: 7)
        game.start()
        finishReading(game)
        return game
    }

    private func finishReading(_ game: QuizEngine) {
        showEverywhere(game)
        game.advance(by: game.rules.readingTime + 0.01)
    }

    /// A pergunta apareceu na tela de todo mundo.
    private func showEverywhere(_ game: QuizEngine) {
        for player in game.view.players { game.markReady(question: game.view.questionNumber, by: player.id) }
    }

    private func right(_ game: QuizEngine) -> Int {
        game.view.options.firstIndex { $0.hasPrefix("certa") } ?? -1
    }

    private func wrong(_ game: QuizEngine) -> Int {
        game.view.options.firstIndex { !$0.hasPrefix("certa") } ?? -1
    }

    @discardableResult
    private func jump(_ game: QuizEngine, _ player: String, to leaf: Int) -> QuizTapOutcome {
        game.remoteJump(to: leaf, question: game.view.questionNumber, by: player)
    }

    private func land(_ game: QuizEngine) {
        game.advance(by: QuizEngine.hopDuration + 0.01)
    }

    private func nextQuestion(_ game: QuizEngine) {
        game.advance(by: QuizEngine.revealDuration + 0.01)
        finishReading(game)
    }

    // MARK: Banco de perguntas

    /// Lê o arquivo que vai no app sem pular linha com erro.
    @Test func todaPerguntaDoArquivoDaParaJogar() throws {
        let url = try #require(Bundle.main.url(forResource: QuizBank.resourceName, withExtension: "json"))
        let all = try JSONDecoder().decode([QuizQuestion].self, from: Data(contentsOf: url))
        for question in all {
            #expect(question.isPlayable, "\(question.text)")
        }
        #expect(QuizBank.bundled == all)
        #expect(Set(all.map(\.text)).count == all.count, "Pergunta repetida")
    }

    @Test(arguments: Difficulty.allCases)
    func cadaNivelTemPerguntasParaQuarentaPartidasETodosOsTemas(level: Difficulty) {
        let questions = QuizBank.bundled.filter { $0.level == level }
        let perGame = QuizRules(difficulty: level).questionCount
        #expect(questions.count >= (perGame - QuizSums.count(in: perGame)) * 40)
        #expect(Set(questions.map(\.topic)) == Set(QuizTopic.allCases))
    }

    @Test func linhaComErroNaoDerrubaOArquivo() {
        let json = """
        [
          {"nivel": "calmaria", "tema": "bichos", "pergunta": "Boa?", "certa": "Sim", "erradas": ["Não", "Talvez"]},
          {"nivel": "tempestade", "tema": "bichos", "pergunta": "Nível errado?", "certa": "Sim", "erradas": ["Não", "Talvez"]},
          {"nivel": "calmaria", "tema": "bichos", "pergunta": "Repetida?", "certa": "Sim", "erradas": ["Sim", "Não"]},
          {"nivel": "brisa", "tema": "bichos", "pergunta": "Faltam erradas?", "certa": "Sim", "erradas": ["Não"]},
          {"pergunta": "Sem o resto?"}
        ]
        """
        #expect(QuizBank.questions(from: Data(json.utf8)).map(\.text) == ["Boa?"])
        #expect(QuizBank.questions(from: Data("quebrado".utf8)).isEmpty)
    }

    @Test func figuraDaRespostaSeparaDaPalavra() {
        #expect(QuizOptionLabel("🐶 Cachorro").picture == "🐶")
        #expect(QuizOptionLabel("☀️ Sol").words == "Sol")
        #expect(QuizOptionLabel("Azul e amarelo").picture == nil)
        #expect(QuizOptionLabel("12").words == "12")
    }

    // MARK: Pergunta

    @Test(arguments: Difficulty.allCases)
    func cadaNivelTemSuasFolhas(level: Difficulty) {
        let game = engine(difficulty: level)
        let rules = QuizRules(difficulty: level)
        #expect(game.view.options.count == rules.leafCount)
        #expect(game.view.questionCount == rules.questionCount)
        #expect(right(game) >= 0)
    }

    @Test func primeiroLeDepoisPula() {
        let game = QuizEngine(players: [frog("a")], localPlayerId: "a", difficulty: .calm, bank: bank(), seed: 1)
        game.start()
        #expect(game.view.step == .reading)
        #expect(!game.view.text.isEmpty && game.view.options.isEmpty)
        #expect(game.jump(to: 0) == .notNow)
        finishReading(game)
        #expect(game.view.step == .answering)
        #expect(game.jump(to: 99) == .notNow)
        #expect(game.jump(to: 0) == .hopping)
    }

    @Test func aRespostaCertaMudaDeLugar() {
        let game = engine(["a"])
        var places: Set<Int> = []
        for _ in 0..<game.view.questionCount {
            places.insert(right(game))
            game.jump(to: right(game))
            land(game)
            nextQuestion(game)
        }
        #expect(places.count > 1)
    }

    // MARK: Todos juntos

    private func waitingGame(_ players: [String] = ["a", "b", "c"]) -> QuizEngine {
        let game = QuizEngine(players: players.map(frog), localPlayerId: "a", difficulty: .calm, bank: bank(), seed: 3)
        game.start()
        return game
    }

    @Test func folhasEsperamAPerguntaAparecerEmTodos() {
        let game = waitingGame()
        game.markReady(question: 1, by: "b")
        game.advance(by: game.rules.readingTime + 1)
        #expect(game.view.step == .reading && game.view.options.isEmpty)
        #expect(game.view.isWaiting == true)

        // O tempo de ler começa inteiro quando chega ao último.
        game.markReady(question: 1, by: "c")
        #expect(game.view.isWaiting == nil)
        game.advance(by: game.rules.readingTime - 0.1)
        #expect(game.view.options.isEmpty)
        game.advance(by: 0.2)
        #expect(game.view.step == .answering && game.view.options.count == game.rules.leafCount)
    }

    @Test func esperaCurtaNaoMostraAviso() {
        let game = waitingGame()
        game.advance(by: QuizEngine.waitingNoticeDelay / 2)
        #expect(game.view.isWaiting == nil)
    }

    @Test func avisoDeOutraPerguntaOuDeVisitanteNaoVale() {
        let game = waitingGame(["a", "b"])
        game.markReady(question: 2, by: "b")
        game.markReady(question: 1, by: "visitante")
        game.advance(by: game.rules.readingTime + 0.1)
        #expect(game.view.step == .reading && game.view.options.isEmpty)
    }

    @Test func quemSumiuSeguraSoUmaVez() {
        let game = waitingGame(["a", "b"])
        game.advance(by: QuizEngine.readyTimeout + 0.01)
        #expect(game.view.step == .reading && game.view.isWaiting == nil)
        game.advance(by: game.rules.readingTime + 0.01)
        #expect(game.view.step == .answering)
        game.advance(by: game.rules.answerTime + 0.01)
        game.advance(by: QuizEngine.revealDuration + 0.01)
        // Segunda pergunta: ninguém espera por ele.
        #expect(game.view.questionNumber == 2)
        // Deu sinal: volta a contar a partir da próxima.
        game.markReady(question: 2, by: "b")
        game.advance(by: game.rules.readingTime + 0.01)
        #expect(game.view.step == .answering)
        game.advance(by: game.rules.answerTime + 0.01)
        game.advance(by: QuizEngine.revealDuration + 0.01)
        game.advance(by: game.rules.readingTime + 0.01)
        #expect(game.view.questionNumber == 3 && game.view.step == .reading)
    }

    @Test func quemSaiNaoSeguraAsFolhas() {
        let game = waitingGame(["a", "b"])
        game.advance(by: 1)
        game.removePlayer("b")
        #expect(game.view.isWaiting == nil)
        game.advance(by: game.rules.readingTime + 0.01)
        #expect(game.view.step == .answering)
    }

    @Test func espelhoAvisaUmaVezPorPergunta() {
        let host = waitingGame(["a", "b"])
        let mirror = QuizEngine(players: [], localPlayerId: "b", bank: [], isMirror: true)
        var shown: [Int] = []
        mirror.onQuestionShown = { shown.append($0) }
        mirror.apply(host.snapshot(for: "b", matchId: 1, sequence: 1))
        // Chegou, mas a tela ainda não está rodando.
        #expect(shown.isEmpty)
        mirror.advance(by: 0.03)
        mirror.advance(by: 0.03)
        #expect(shown == [1])
        // "Jogar de novo": pergunta 1 de outra partida.
        mirror.apply(host.snapshot(for: "b", matchId: 2, sequence: 2))
        mirror.advance(by: 0.03)
        #expect(shown == [1, 1])
    }

    // MARK: Pontos

    @Test func quemAcertaPrimeiroGanhaMais() {
        let game = engine(["a", "b", "c", "d"])
        let answer = right(game)
        jump(game, "c", to: answer)
        jump(game, "b", to: wrong(game))
        jump(game, "a", to: answer)
        jump(game, "d", to: answer)
        land(game)
        #expect(game.view.step == .reveal)
        #expect(["a", "b", "c", "d"].map { game.player($0)?.score } == [30, 0, 40, 20])
    }

    @Test func umPuloSoPorPergunta() {
        let game = engine()
        let answer = right(game)
        #expect(game.jump(to: wrong(game)) == .hopping)
        #expect(game.jump(to: answer) == .alreadyJumped)
        land(game)
        #expect(game.view.leafState(wrong(game), for: "a") == .sunk)
        #expect(game.jump(to: answer) == .alreadyJumped)
        jump(game, "b", to: answer)
        land(game)
        #expect(game.player("a")?.score == 0)
        // Na pergunta seguinte, quem errou volta a jogar.
        nextQuestion(game)
        #expect(game.view.jumps.isEmpty)
        #expect(game.jump(to: right(game)) == .hopping)
    }

    @Test func respostaApareceQuandoOTempoAcaba() {
        let game = engine()
        let answer = right(game)
        jump(game, "b", to: answer)
        land(game)
        #expect(game.view.step == .answering)
        #expect(game.view.correctLeaf == nil)
        game.advance(by: game.rules.answerTime)
        #expect(game.view.step == .reveal)
        #expect(game.view.correctLeaf == answer)
        #expect(game.player("a")?.score == 0)
        #expect(game.player("b")?.score == 40)
    }

    @Test func quemJaEstaNoArTerminaOPulo() {
        let game = engine()
        let answer = right(game)
        game.advance(by: game.rules.answerTime - 0.1)
        jump(game, "a", to: answer)
        game.advance(by: 0.2)
        #expect(game.view.step == .answering)
        #expect(jump(game, "b", to: answer) == .notNow)
        land(game)
        #expect(game.view.step == .reveal)
        #expect(game.player("a")?.score == 40)
    }

    // MARK: Partida

    @Test func acabaDepoisDaUltimaPergunta() {
        let game = engine()
        for number in 1...game.view.questionCount {
            #expect(game.view.questionNumber == number)
            #expect(game.view.phase == .playing)
            let answer = right(game)
            jump(game, "a", to: answer)
            jump(game, "b", to: number == 1 ? wrong(game) : answer)
            land(game)
            nextQuestion(game)
        }
        #expect(game.view.phase == .finished)
        #expect(game.jump(to: 0) == .notPlaying)

        let summary = RoundSummary(quizPlayers: game.view.players, stats: game.view.stats)
        #expect(summary.mode == .quiz && summary.scoreUnit == "pts")
        #expect(summary.placements.map(\.player.id) == ["a", "b"])
        #expect(summary.highlights.map(\.kind) == [.quizStreak, .quizFirst])
        #expect(summary.highlights.map(\.value) == [8, 8])
        #expect(summary.highlights.allSatisfy { $0.players.map(\.id) == ["a"] })
    }

    @Test func sozinhoNaoGanhaDestaqueDeMaisRapido() {
        let summary = RoundSummary(quizPlayers: [frog("a")], stats: ["a": QuizStats(correct: 1, firsts: 1, bestStreak: 1)])
        #expect(summary.highlights.isEmpty)
    }

    @Test func jogarDeNovoTrazPerguntasNovas() {
        let game = QuizEngine(players: [frog("a")], localPlayerId: "a", difficulty: .calm, bank: bank(16), seed: 5)
        var seen: [String] = []
        for _ in 0..<2 {
            game.start()
            #expect(game.player("a")?.score == 0)
            while game.view.phase == .playing {
                seen.append(game.view.text)
                finishReading(game)
                game.jump(to: right(game))
                land(game)
                game.advance(by: QuizEngine.revealDuration + 0.01)
            }
        }
        #expect(seen.count == 16 && Set(seen).count == 16)
    }

    @Test func montePequenoNaoRepeteNaMesmaPartida() {
        let game = QuizEngine(players: [frog("a")], localPlayerId: "a", difficulty: .calm, bank: bank(11), seed: 5)
        for _ in 0..<4 {
            game.start()
            var seen: [String] = []
            while game.view.phase == .playing {
                if game.view.step == .reading { seen.append(game.view.text) }
                game.advance(by: 25)
            }
            #expect(seen.count == 8 && Set(seen).count == 8)
        }
    }

    // MARK: Sorteio

    /// Joga uma partida inteira sozinho e devolve as perguntas que apareceram.
    private func playedTexts(_ game: QuizEngine) -> [String] {
        game.start()
        var texts: [String] = []
        while game.view.phase == .playing {
            if game.view.step == .reading { texts.append(game.view.text) }
            game.advance(by: 25)
        }
        return texts
    }

    /// Sair da sala ou trocar de jogo cria outro motor; fechar o app cria outra memória.
    @Test func perguntasVistasNaoVoltamDepoisDeFecharOApp() throws {
        let suite = "quiz-historico-\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        var seen: [String] = []
        for seed in 1...3 {
            let game = QuizEngine(
                players: [frog("a")], localPlayerId: "a", difficulty: .calm, bank: bank(24),
                history: QuizHistory(defaults: defaults), seed: UInt64(seed)
            )
            seen += playedTexts(game)
        }
        #expect(seen.count == 24 && Set(seen).count == 24)
    }

    @Test func depoisDeVerTudoAsRecentesEsperamEAOrdemMuda() {
        let history = QuizHistory()
        let pool = bank(20)
        pool.forEach { history.record($0.text) }
        let recent = Set(pool.suffix(10).map(\.text))
        var orders: Set<[String]> = []
        for seed in 1...5 {
            var rng = SeededGenerator(seed: UInt64(seed))
            let drawn = history.draw(8, from: pool, using: &rng).map(\.text)
            #expect(Set(drawn).count == 8 && recent.isDisjoint(with: drawn))
            orders.insert(drawn)
        }
        #expect(orders.count > 1)
    }

    // MARK: Memória da sala

    @Test func resumoDoQueFoiVistoVaiEVolta() throws {
        let history = QuizHistory()
        ["Quem coaxa?", "Quanto é 2 + 2?"].forEach { history.record($0) }
        #expect(history.digest.count == 8)
        #expect(QuizHistory.codes(from: history.digest) == Set(history.seen.map(QuizHistory.code)))
        #expect(QuizHistory.codes(from: Data([1, 2, 3])) == nil)
        #expect(QuizHistory.codes(from: Data(count: (QuizHistory.limit + 1) * 4)) == nil)
        let texts = QuizBank.bundled.map(\.text)
        #expect(Set(texts.map(QuizHistory.code)).count == texts.count, "Duas perguntas com o mesmo número")
        // Com a memória cheia, o aviso ainda cabe num pacote.
        let full = NetworkPacket.quizReady(playerId: "b", question: 1, seen: Data(count: QuizHistory.limit * 4))
        #expect(try full.encoded().count < NetworkPacket.maxPayloadBytes)
        #expect(try NetworkPacket.decode(full.encoded()) == full)
        let old = Data(#"{"quizReady":{"playerId":"b","question":1}}"#.utf8)
        #expect(try NetworkPacket.decode(old) == .quizReady(playerId: "b", question: 1))
    }

    /// O convidado treinou sozinho no aparelho dele e viu 20 das 30 perguntas.
    @Test func salaNaoRepeteOQueOConvidadoJaViuSozinho() {
        let guest = QuizHistory()
        bank().prefix(20).forEach { guest.record($0.text) }
        for seed in 1...5 {
            let game = QuizEngine(players: [frog("a"), frog("b")], localPlayerId: "a", difficulty: .calm, bank: bank(), seed: UInt64(seed))
            game.start()
            game.avoid(guest.digest, seenBy: "b")
            var texts: [String] = []
            while game.view.phase == .playing {
                if game.view.step == .reading, texts.last != game.view.text { texts.append(game.view.text) }
                game.advance(by: 25)
            }
            #expect(texts.count == 8 && Set(texts).count == 8)
            #expect(texts.dropFirst().allSatisfy { !guest.seen.contains($0) })
        }
    }

    @Test func salaComecaComContinhaAteSaberOQueOConvidadoViu() {
        let sums = Set(QuizSums.all(for: .calm).map(\.text))
        for seed in 1...5 {
            let game = QuizEngine(
                players: [frog("a"), frog("b")], localPlayerId: "a", difficulty: .calm, history: QuizHistory(), seed: UInt64(seed)
            )
            game.start()
            #expect(sums.contains(game.view.text))
        }
    }

    @Test func temaNovoViajaComoTituloParaVersoesAnteriores() {
        let known: Set<QuizTopic> = [.bichos, .cores, .contas, .natureza]
        for topic in QuizTopic.allCases {
            let question = QuizQuestion(level: .calm, topic: topic, text: "Pergunta?", correct: "certa", wrong: ["a", "b"])
            let game = QuizEngine(players: [frog("a")], localPlayerId: "a", difficulty: .calm, bank: [question], seed: 1)
            game.start()
            #expect(known.contains(game.view.topic) && game.view.signTitle == topic.title)
        }
    }

    /// Joga o banco inteiro do app, partida depois de partida, num ritmo só.
    @Test(arguments: Difficulty.allCases)
    func nadaDoBancoSeRepeteAteEsgotar(level: Difficulty) {
        let written = Set(QuizBank.bundled.filter { $0.level == level }.map(\.text))
        let history = QuizHistory()
        let perGame = QuizRules(difficulty: level).questionCount
        var seen: [String] = []
        for seed in 1...written.count / (perGame - QuizSums.count(in: perGame)) {
            let game = QuizEngine(players: [frog("a")], localPlayerId: "a", difficulty: level, history: history, seed: UInt64(seed))
            seen += playedTexts(game).filter(written.contains)
        }
        #expect(Set(seen).count == seen.count && seen.count > written.count - perGame)
    }

    /// Só conta como vista a pergunta que apareceu: sair no meio não gasta as outras.
    @Test func sairNoMeioNaoGastaAsOutrasPerguntas() {
        let history = QuizHistory()
        let game = QuizEngine(players: [frog("a")], localPlayerId: "a", difficulty: .calm, bank: bank(), history: history, seed: 2)
        game.start()
        #expect(history.seen == [game.view.text])
    }

    @Test func convidadoTambemAnotaOQueViu() {
        let host = waitingGame(["a", "b"])
        let history = QuizHistory()
        let mirror = QuizEngine(players: [], localPlayerId: "b", bank: [], history: history, isMirror: true)
        mirror.apply(host.snapshot(for: "b", matchId: 1, sequence: 1))
        mirror.advance(by: 0.03)
        #expect(history.seen == [host.view.text])
    }

    @Test(arguments: Difficulty.allCases)
    func continhasEstaoCertasESaoMuitas(level: Difficulty) throws {
        let sums = QuizSums.all(for: level)
        #expect(sums.count >= 30 && Set(sums.map(\.text)).count == sums.count)
        for sum in sums {
            #expect(sum.isPlayable && sum.level == level, "\(sum.text)")
            let parts = sum.text.dropFirst("Quanto é ".count).dropLast().split(separator: " ")
            let first = try #require(Int(parts[0])), second = try #require(Int(parts[2]))
            let result = parts[1] == "+" ? first + second : parts[1] == "-" ? first - second : first * second
            #expect(sum.correct == "\(result)", "\(sum.text)")
        }
    }

    @Test(arguments: Difficulty.allCases)
    func partidaDoAppMisturaBancoEContinhas(level: Difficulty) {
        let game = QuizEngine(players: [frog("a")], localPlayerId: "a", difficulty: level, history: QuizHistory(), seed: 4)
        let texts = playedTexts(game)
        let sums = Set(QuizSums.all(for: level).map(\.text))
        #expect(texts.count == game.rules.questionCount && Set(texts).count == texts.count)
        #expect(texts.filter(sums.contains).count == QuizSums.count(in: texts.count))
    }

    @Test func semPerguntasAcabaEmVezDeTravar() {
        let game = QuizEngine(players: [frog("a")], localPlayerId: "a", bank: [])
        game.start()
        #expect(game.view.phase == .finished)
    }

    @Test func pausaDoTreinoParaORelogio() {
        let game = engine(["a"])
        game.setPaused(true)
        game.advance(by: 100)
        #expect(game.view.step == .answering)
        #expect(game.jump(to: 0) == .notPlaying)
        game.setPaused(false)
        #expect(game.secondsLeft == Int(game.rules.answerTime))
        #expect(game.jump(to: 0) == .hopping)
    }

    @Test func quemSaiNaoSeguraAPergunta() {
        let game = engine(["a", "b"])
        game.jump(to: right(game))
        land(game)
        #expect(game.view.step == .answering)
        game.removePlayer("b")
        #expect(game.view.step == .reveal)
        #expect(game.view.players.map(\.id) == ["a"])
    }

    // MARK: Rede

    @Test func fotoNaoEntregaARespostaNemAFolhaDosOutros() throws {
        let game = engine()
        let answer = right(game)
        jump(game, "b", to: answer)

        // No ar, nem o próprio B sabe se vai acertar.
        #expect(game.snapshot(for: "b").jumps["b"] == QuizJump(leaf: answer))
        land(game)

        let forA = game.snapshot(for: "a", matchId: 1, sequence: 2)
        #expect(forA.answered == ["b"])
        #expect(forA.jumps.isEmpty && forA.correctLeaf == nil && forA.stats.isEmpty)
        #expect(forA.players.allSatisfy { $0.score == 0 })
        #expect(game.view.jumps.isEmpty, "A tela do host também não mostra")
        #expect(game.view.leafState(answer, for: "a") == .open)

        let forB = game.snapshot(for: "b")
        #expect(forB.jumps["b"] == QuizJump(leaf: answer, isCorrect: true, points: 40))
        #expect(forB.leafState(answer, for: "b") == .right)
        #expect(forB.correctLeaf == nil)

        jump(game, "a", to: wrong(game))
        land(game)
        let revealed = game.snapshot(for: "a")
        #expect(revealed.correctLeaf == answer && revealed.jumps.count == 2)

        let packet = NetworkPacket.quizState(revealed)
        #expect(try NetworkPacket.decode(packet.encoded()) == packet)
    }

    @Test func espelhoMostraAFotoEPedeAoHost() {
        let host = engine()
        let mirror = QuizEngine(players: [], localPlayerId: "b", bank: [], isMirror: true)
        var requests: [[Int]] = []
        mirror.onJumpRequest = { requests.append([$0, $1]) }
        mirror.apply(host.snapshot(for: "b", matchId: 1, sequence: 1))
        #expect(mirror.view.options == host.view.options)
        #expect(mirror.secondsLeft == host.secondsLeft)

        #expect(mirror.jump(to: 1) == .requested)
        #expect(mirror.jump(to: 2) == .alreadyJumped)
        #expect(requests == [[1, 1]])
        // Pedido perdido: depois de um tempo dá para tentar de novo.
        mirror.advance(by: QuizEngine.requestTimeout + 0.1)
        #expect(mirror.jump(to: 1) == .requested)

        #expect(host.remoteJump(to: 1, question: 1, by: "b") == .hopping)
        mirror.apply(host.snapshot(for: "b", matchId: 1, sequence: 2))
        #expect(mirror.jump(to: 2) == .alreadyJumped)
        #expect(mirror.localJump == QuizJump(leaf: 1))

        // O espelho nunca decide nada sozinho.
        mirror.advance(by: 60)
        #expect(mirror.view.step == .answering && mirror.secondsLeft == 0)
        #expect(mirror.remoteJump(to: 0, question: 1, by: "a") == .notPlaying)
    }

    @Test func hostRecusaPedidoAtrasadoOuDeQuemNaoJoga() {
        let game = engine()
        #expect(game.remoteJump(to: 0, question: 2, by: "b") == .notNow)
        #expect(game.remoteJump(to: 9, question: 1, by: "b") == .notNow)
        #expect(game.remoteJump(to: 0, question: 1, by: "visitante") == .notPlaying)
        #expect(game.view.answered.isEmpty)
    }

    @Test func pacotesDoQuizRespeitamOHost() {
        let request = NetworkPacket.quizJump(playerId: "p", question: 1, leaf: 2)
        #expect(request.isAccepted(localIsHost: true, senderIsHost: false))
        #expect(!request.isAccepted(localIsHost: false, senderIsHost: true))
        let state = NetworkPacket.quizState(QuizSnapshot())
        #expect(state.isAccepted(localIsHost: false, senderIsHost: true))
        #expect(!state.isAccepted(localIsHost: false, senderIsHost: false))
        #expect(!state.isAccepted(localIsHost: true, senderIsHost: false))
        #expect(state.requiresReliableDelivery)
    }

    // MARK: Tela

    @Test(arguments: [CGSize(width: 520, height: 230), CGSize(width: 700, height: 460), CGSize(width: 960, height: 480)])
    func folhasGrandesQueNaoSeEncostam(size: CGSize) {
        for level in Difficulty.allCases {
            let count = QuizRules(difficulty: level).leafCount
            let layout = QuizPondLayout(size: size, leafCount: count)
            #expect(layout.leafSize >= 110)
            for index in 0..<count {
                let center = layout.leaf(index)
                #expect(center.x - layout.leafSize / 2 >= 0 && center.x + layout.leafSize / 2 <= size.width)
                #expect(center.y - layout.leafSize / 2 >= -1 && center.y + layout.leafSize / 2 <= size.height)
                if index > 0 { #expect(center.x - layout.leaf(index - 1).x >= layout.leafSize) }
            }
            #expect(layout.hintWidth(frogs: 4) >= 180)
        }
    }

    @Test func simulacaoEnsinaARegraCerta() {
        #expect(QuizPreview.question == "2 + 1 = ?" && QuizPreview.answers[QuizPreview.correctLeaf] == "3")
        #expect(QuizPreview.greenLeaf == QuizPreview.correctLeaf)
        #expect(QuizPreview.blueLeaf != QuizPreview.correctLeaf)
    }
}
