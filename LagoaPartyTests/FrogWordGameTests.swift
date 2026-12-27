import Foundation
import Testing
@testable import LagoaParty

/// Palavra do Sapo: a mesma palavra para todos, cores, pontos, tempo e segredo.
@MainActor
struct FrogWordGameTests {

    private func frog(_ id: String) -> PlayerState {
        PlayerState(id: id, name: id.uppercased(), colorHex: FrogColor.esmeralda.hex)
    }

    private func engine(_ players: [String] = ["a", "b"], difficulty: Difficulty = .calm) -> FrogWordEngine {
        let engine = FrogWordEngine(players: players.map(frog), difficulty: difficulty, seed: 7)
        engine.start()
        return engine
    }

    private func keys(_ text: String) -> [String] { text.map { String($0) } }

    /// Palpites que nunca descobrem (nenhuma palavra da lista repete a mesma letra assim).
    private func wrong(_ index: Int, length: Int = 4) -> [String] {
        Array(repeating: HangmanWord.alphabet[index], count: length)
    }

    /// A palavra da rodada, em teclas: abre uma cópia da mesma semente e deixa o tempo acabar.
    private func answer(of game: FrogWordEngine, players: [String] = ["a", "b"]) -> [String] {
        let copy = engine(players.count > 1 ? players : players + ["z"], difficulty: game.difficulty)
        while copy.round < game.round || copy.stage != .reveal {
            copy.advance(by: copy.timeLeft + 0.1)
        }
        return (copy.revealedWord ?? "").compactMap(HangmanWord.key)
    }

    // MARK: Cores

    @Test func coresMostramLugarForaDoLugarEAusente() {
        let guess = FrogWordGuess.check(keys("PATO"), against: "SAPO")
        #expect(guess.marks == [.misplaced, .correct, .absent, .correct])
        #expect(!guess.isSolved)
        #expect(FrogWordGuess.check(keys("SAPO"), against: "SAPO").isSolved)
    }

    @Test func letraRepetidaSoContaQuantasVezesAparece() {
        // BOLO tem dois O: o do lugar certo conta primeiro, o terceiro não conta.
        #expect(FrogWordGuess.check(keys("OOOB"), against: "BOLO").marks == [.misplaced, .correct, .absent, .misplaced])
        #expect(FrogWordGuess.check(keys("AAAA"), against: "SAPO").marks == [.absent, .correct, .absent, .absent])
    }

    @Test func acentoNaoConta() {
        #expect(FrogWordGuess.check(keys("LEAO"), against: "LEÃO").isSolved)
    }

    @Test(arguments: Difficulty.allCases)
    func listaTemPalavrasDoTamanhoCertoSemRepetir(difficulty: Difficulty) {
        let entries = FrogWordList.entries(for: difficulty)
        #expect(entries.count >= 20)
        #expect(Set(entries.map { $0.word.compactMap(HangmanWord.key) }).count == entries.count)
        for entry in entries {
            #expect(entry.word.count == FrogWordRules.length(for: difficulty), "\(entry.word)")
            #expect(entry.word.compactMap(HangmanWord.key).count == entry.word.count, "\(entry.word)")
        }
    }

    // MARK: Rodada

    @Test func todosJogamAMesmaPalavraAoMesmoTempo() {
        let game = engine()
        let secret = answer(of: game)
        #expect(game.canGuess("a") && game.canGuess("b"))
        #expect(game.submit(secret, by: "b") == .solved)
        #expect(game.stage == .guessing && game.canGuess("a") && !game.canGuess("b"))
        #expect(game.submit(secret, by: "a") == .solved)
        #expect(game.stage == .reveal)
        // O primeiro leva o bônus.
        #expect(game.player("b")?.score == FrogWordScoring.best + FrogWordScoring.first)
        #expect(game.player("a")?.score == FrogWordScoring.best)
        #expect(game.lastResult?.firstId == "b")
        #expect(game.found == ["a": 1, "b": 1])
    }

    @Test func menosPalpitesMaisPontos() {
        #expect((1...FrogWordRules.chances).map { FrogWordScoring.points(attempt: $0) } == [10, 9, 8, 7, 6, 5])
        let game = engine(["a"])
        let secret = answer(of: game, players: ["a"])
        game.submit(wrong(0), by: "a")
        game.submit(wrong(1), by: "a")
        game.submit(secret, by: "a")
        // Sozinho não há bônus de primeiro.
        #expect(game.player("a")?.score == 8)
    }

    @Test func palpiteRuimNaoGastaChance() {
        let game = engine()
        #expect(game.submit(keys("SA"), by: "a") == .incomplete)
        #expect(game.submit(["1", "2", "3", "4"], by: "a") == .incomplete)
        #expect(game.submit(wrong(0), by: "a") == .checked)
        #expect(game.submit(wrong(0), by: "a") == .repeated)
        #expect(game.submit(wrong(0), by: "z") == .notNow)
        #expect(game.progress(of: "a").attempts == 1)
    }

    @Test func palpitesAcabamEARodadaTermina() {
        let game = engine()
        for player in ["a", "b"] {
            for index in 0..<FrogWordRules.chances { game.submit(wrong(index), by: player) }
        }
        #expect(game.stage == .reveal && game.lastResult?.firstId == nil)
        #expect(game.lastResult?.points.isEmpty == true)
        #expect(game.submit(wrong(9), by: "a") == .notNow)
    }

    @Test func quandoUmDescobreORelogioEncurta() {
        let game = engine()
        #expect(game.timeLeft == FrogWordEngine.roundTime)
        game.submit(answer(of: game), by: "a")
        #expect(game.timeLeft == FrogWordEngine.lastCallTime)
        game.advance(by: FrogWordEngine.lastCallTime + 0.1)
        #expect(game.stage == .reveal && game.revealedWord != nil)
    }

    @Test func sozinhoNaoTemRelogioEAsPalavrasNaoRepetem() {
        let game = engine(["a"])
        var words: [String] = []
        while game.phase == .playing {
            game.advance(by: 1000)
            #expect(game.stage == .guessing)
            for index in 0..<FrogWordRules.chances { game.submit(wrong(index), by: "a") }
            words.append(game.lastResult?.word ?? "")
            game.advance(by: FrogWordEngine.revealTime + 0.1)
        }
        #expect(words.count == FrogWordEngine.rounds && Set(words).count == words.count)
    }

    @Test(arguments: Difficulty.allCases)
    func sozinhoEscolheQuantasLetrasAntesDoPrimeiroPalpite(choice: Difficulty) {
        let game = engine(["a"], difficulty: choice == .calm ? .current : .calm)
        game.chooseLength(choice)
        let length = FrogWordRules.length(for: choice)
        #expect(game.difficulty == choice && game.length == length)
        #expect(game.round == 1 && game.canChooseLength && game.guesses(of: "a").isEmpty)
        // A dica continua a do ritmo.
        #expect((game.hint(for: "a") != nil) == (FrogWordRules.guessesBeforeHint(for: choice) == 0))
        // As três palavras da partida têm o tamanho escolhido.
        while game.phase == .playing {
            for index in 0..<FrogWordRules.chances { game.submit(wrong(index, length: length), by: "a") }
            #expect(game.lastResult?.word.count == length)
            game.advance(by: FrogWordEngine.revealTime + 0.1)
        }
        // "Jogar de novo" mantém o tamanho e deixa escolher outra vez.
        game.start()
        #expect(game.length == length && game.canChooseLength)
    }

    @Test func depoisDoPrimeiroPalpiteOTamanhoNaoMuda() {
        let game = engine(["a"])
        game.submit(wrong(0), by: "a")
        game.chooseLength(.current)
        #expect(!game.canChooseLength && game.length == 4 && game.progress(of: "a").attempts == 1)
        // Nem na segunda palavra, para a partida inteira ter um tamanho só.
        for index in 1..<FrogWordRules.chances { game.submit(wrong(index), by: "a") }
        game.advance(by: FrogWordEngine.revealTime + 0.1)
        #expect(game.round == 2 && !game.canChooseLength)
    }

    @Test func comMaisGenteOuNoEspelhoNaoSeEscolheOTamanho() {
        let game = engine()
        game.chooseLength(.current)
        #expect(!game.canChooseLength && game.length == 4)
        let mirror = FrogWordEngine(players: [], isMirror: true)
        mirror.apply(engine(["a"]).snapshot(for: "a", matchId: 1, sequence: 1), for: "a")
        mirror.chooseLength(.current)
        #expect(!mirror.canChooseLength && mirror.length == 4)
    }

    @Test func dicaApareceNaHoraDeCadaRitmo() {
        #expect(engine(difficulty: .calm).hint(for: "a") != nil)
        let game = engine(difficulty: .breeze)
        #expect(game.length == 5 && game.hint(for: "a") == nil)
        game.submit(wrong(0, length: 5), by: "a")
        game.submit(wrong(1, length: 5), by: "a")
        #expect(game.hint(for: "a") != nil && game.hint(for: "b") == nil)
    }

    @Test func tecladoGuardaAMelhorCor() {
        let game = engine(["a"])
        let secret = answer(of: game, players: ["a"])
        #expect(game.mark(of: secret[0], for: "a") == nil)
        game.submit(Array(repeating: secret[0], count: 4), by: "a")
        #expect(game.mark(of: secret[0], for: "a") == .correct)
        game.submit(secret.reversed(), by: "a")
        #expect(game.mark(of: secret[0], for: "a") == .correct)
    }

    @Test func quemSaiNaoSeguraARodada() {
        let game = engine(["a", "b", "c"])
        let secret = answer(of: game, players: ["a", "b", "c"])
        game.submit(secret, by: "a")
        game.submit(secret, by: "b")
        #expect(game.stage == .guessing)
        game.removePlayer("c")
        #expect(game.stage == .reveal && game.players.count == 2)
    }

    @Test func jogarDeNovoZera() {
        let game = engine()
        game.submit(answer(of: game), by: "a")
        game.start()
        #expect(game.players.allSatisfy { $0.score == 0 })
        #expect(game.found.isEmpty && game.round == 1 && game.guesses(of: "a").isEmpty)
    }

    // MARK: Rede e segredo

    @Test func fotoNaoLevaPalavraNemLetrasDosOutros() throws {
        let game = engine(difficulty: .breeze)
        game.submit(wrong(25, length: 5), by: "a")
        let view = game.snapshot(for: "b", matchId: 1, sequence: 1)
        #expect(view.word == nil && view.lastResult == nil && view.hint == nil)
        #expect(view.guesses.isEmpty)
        #expect(view.progress["a"] == FrogWordProgress(attempts: 1, solved: false))
        let packet = NetworkPacket.frogWordState(view)
        #expect(try NetworkPacket.decode(packet.encoded()) == packet)
        #expect(game.snapshot(for: "a", matchId: 1, sequence: 1).guesses.count == 1)
    }

    @Test func espelhoPedeAoHostESegueAFoto() throws {
        let host = engine()
        let mirror = FrogWordEngine(players: [], isMirror: true)
        var moves: [FrogWordMove] = []
        mirror.onMove = { moves.append($0) }
        mirror.apply(host.snapshot(for: "b", matchId: 1, sequence: 1), for: "b")
        #expect(mirror.submit(wrong(0), by: "b") == .requested)
        #expect(mirror.submit(wrong(1), by: "b") == .busy)
        let move = try #require(moves.first)
        #expect(move == FrogWordMove(round: 1, attempt: 1, letters: wrong(0)))

        #expect(host.remote(move, from: "b") == .checked)
        // O mesmo pedido de novo não gasta outra chance.
        #expect(host.remote(move, from: "b") == .notNow)
        #expect(host.remote(FrogWordMove(round: 2, attempt: 2, letters: wrong(2)), from: "b") == .notNow)
        #expect(host.progress(of: "b").attempts == 1)

        mirror.apply(host.snapshot(for: "b", matchId: 1, sequence: 2), for: "b")
        #expect(mirror.guesses(of: "b").count == 1 && mirror.revealedWord == nil)
        #expect(mirror.submit(wrong(1), by: "b") == .requested)
        mirror.advance(by: FrogWordEngine.requestTimeout + 0.1)
        #expect(mirror.submit(wrong(1), by: "b") == .requested)
        // O espelho não decide nada sozinho, nem quando o tempo zera.
        mirror.advance(by: 1000)
        #expect(mirror.stage == .guessing)
        #expect(mirror.remote(move, from: "b") == .notNow)
    }

    @Test func pacotesRespeitamOHost() {
        let move = NetworkPacket.frogWordMove(playerId: "b", move: FrogWordMove(round: 1, attempt: 1, letters: ["A"]))
        #expect(move.isAccepted(localIsHost: true, senderIsHost: false))
        #expect(!move.isAccepted(localIsHost: false, senderIsHost: true))
        let state = NetworkPacket.frogWordState(engine().snapshot(for: "b", matchId: 1, sequence: 1))
        #expect(state.isAccepted(localIsHost: false, senderIsHost: true))
        #expect(!state.isAccepted(localIsHost: true, senderIsHost: false))
    }

    // MARK: Pódio, simulação e catálogo

    @Test func podioDestacaQuemDescobriuMaisPalavras() {
        let players = ["a", "b"].map(frog)
        let summary = RoundSummary(frogWordPlayers: players, found: ["a": 1, "b": 3])
        #expect(summary.highlights.map(\.kind) == [.wordFinder])
        #expect(summary.highlights.first?.players.map(\.id) == ["b"])
        #expect(RoundSummary(frogWordPlayers: players, found: [:]).highlights.isEmpty)
    }

    @Test func simulacaoSegueAsRegras() {
        let preview = FrogWordPreview.self
        #expect(Set(preview.marks(of: 0)) == [.correct, .misplaced, .absent])
        #expect(preview.marks(of: 1).allSatisfy { $0 == .correct })
        #expect(preview.solvedAt >= preview.start(of: 3) && preview.solvedAt < preview.duration)
        #expect(preview.steps[3].caption.contains("+\(FrogWordScoring.points(attempt: preview.guesses.count))"))
    }

    @Test func apareceNoCatalogo() {
        #expect(GamePickerView.action(for: .frogWord, in: .solo) == .play)
        #expect(MatchController.canStart(.frogWord, playerCount: 1))
    }
}
