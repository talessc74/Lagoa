import Foundation
import Testing
@testable import LagoaParty

/// Forca da Lagoa: escolher a palavra, chutar letras na vez, trocar quem escolhe e guardar segredo.
@MainActor
struct HangmanGameTests {

    private func frog(_ id: String) -> PlayerState {
        PlayerState(id: id, name: id.uppercased(), colorHex: FrogColor.esmeralda.hex)
    }

    /// Calmaria: 8 folhas (chances).
    private func engine(_ players: [String] = ["a", "b"], difficulty: Difficulty = .calm) -> HangmanEngine {
        let engine = HangmanEngine(players: players.map(frog), difficulty: difficulty, seed: 7)
        engine.start()
        return engine
    }

    /// Oito letras que não estão em SAPO.
    private let wrongForSapo = ["B", "C", "D", "E", "F", "G", "H", "I"]

    // MARK: Palavra

    @Test func palavraAceitaLetrasAcentosEHifen() {
        #expect(HangmanWord.sanitized("  sapo ") == "SAPO")
        #expect(HangmanWord.sanitized("arco-íris") == "ARCO-ÍRIS")
        #expect(HangmanWord.sanitized("bicho  da   seda") == "BICHO DA SEDA")
        #expect(HangmanWord.sanitized("pão") == "PÃO")
        #expect(HangmanWord.sanitized("ab") == nil)
        #expect(HangmanWord.sanitized("sapo1") == nil)
        #expect(HangmanWord.sanitized("um dois tres quatro") == nil)
        #expect(HangmanWord.sanitized(String(repeating: "a", count: HangmanWord.maxLength + 1)) == nil)
        #expect(HangmanWord.sanitized("😀sapo") == nil)
        #expect(HangmanWord.sanitized("   ") == nil)
    }

    @Test func letraSemAcentoAchaAComAcento() {
        #expect(HangmanWord.key(of: "ç") == "C")
        #expect(HangmanWord.key(of: "Ã") == "A")
        #expect(HangmanWord.key(of: "é") == "E")
        #expect(HangmanWord.key(of: "-") == nil && HangmanWord.key(of: " ") == nil)
        #expect(HangmanWord.count(of: "I", in: "ARCO-ÍRIS") == 2)
        #expect(HangmanWord.pattern(of: "PÃO", guessed: ["A"]) == [nil, "Ã", nil])
        #expect(HangmanWord.pattern(of: "VAGA-LUME", guessed: []) == [nil, nil, nil, nil, "-", nil, nil, nil, nil])
        #expect(HangmanWord.alphabet.count == 26 && HangmanWord.alphabet.first == "A" && HangmanWord.alphabet.last == "Z")
    }

    @Test func dicaECurtaEOpcional() {
        #expect(HangmanWord.sanitizedHint("   ") == nil)
        #expect(HangmanWord.sanitizedHint("  bicho   do  mato ") == "bicho do mato")
        #expect(HangmanWord.sanitizedHint(String(repeating: "x", count: 50))?.count == HangmanWord.hintMaxLength)
    }

    @Test func listaDoComputadorSoTemPalavrasQueServem() {
        for difficulty in Difficulty.allCases {
            let entries = HangmanWordList.entries(for: difficulty)
            #expect(entries.count >= HangmanEngine.practiceRounds)
            #expect(Set(entries.map(\.word)).count == entries.count)
            for entry in entries {
                #expect(HangmanWord.sanitized(entry.word) == entry.word, "\(entry.word)")
                #expect(!entry.hint.isEmpty && entry.hint.count <= HangmanWord.hintMaxLength)
            }
        }
    }

    // MARK: Rodada

    @Test func soQuemEscolheEscreveEDepoisOsOutrosChutam() {
        let game = engine()
        #expect(game.chooserId == "a" && game.stage == .choosing)
        #expect(game.choose(word: "SAPO", hint: "", by: "b") == .notNow)
        #expect(game.guess("A", by: "b") == .notNow)
        #expect(game.choose(word: "ab", hint: "", by: "a") == .invalidWord)
        #expect(game.stage == .choosing)
        #expect(game.choose(word: "sapo", hint: " Bicho ", by: "a") == .chosen)
        #expect(game.stage == .guessing && game.turnId == "b")
        #expect(game.hint == "Bicho")
        #expect(game.word(for: "a") == "SAPO" && game.word(for: "b") == nil)
        #expect(game.pattern(for: "b") == [nil, nil, nil, nil])
        #expect(game.guess("A", by: "a") == .notNow)
    }

    @Test func letraCertaPontuaEJogaDeNovo() {
        let game = engine()
        game.choose(word: "SAPO", hint: "", by: "a")
        #expect(game.guess("A", by: "b") == .hit)
        #expect(game.player("b")?.score == HangmanScoring.letter)
        #expect(game.turnId == "b")
        #expect(game.pattern(for: "b") == [nil, "A", nil, nil])
        #expect(game.wasHit("A", by: "b") == true && game.wasHit("E", by: "b") == nil)
        #expect(game.guess("A", by: "b") == .repeated)
        #expect(game.guess("E", by: "b") == .miss)
        #expect(game.misses(of: "b") == 1 && !game.isOut("b"))
        #expect(game.wasHit("E", by: "b") == false)
        for key in ["S", "P"] { #expect(game.guess(key, by: "b") == .hit) }
        #expect(game.guess("O", by: "b") == .hit)
        #expect(game.stage == .reveal)
        #expect(game.player("b")?.score == 4 * HangmanScoring.letter + HangmanScoring.solved)
        #expect(game.player("a")?.score == 0)
        #expect(game.lastResult?.solverId == "b" && game.lastResult?.word == "SAPO")
        #expect(game.hits == ["b": 4])
        #expect(game.word(for: "b") == "SAPO")
        #expect(game.pattern(for: "b") == ["S", "A", "P", "O"])
    }

    @Test func letraQueApareceVariasVezesValeCadaVez() {
        let game = engine()
        game.choose(word: "ARARA", hint: "", by: "a")
        game.guess("A", by: "b")
        #expect(game.player("b")?.score == 3 * HangmanScoring.letter)
        game.guess("R", by: "b")
        #expect(game.player("b")?.score == 5 * HangmanScoring.letter + HangmanScoring.solved)
        #expect(game.hits["b"] == 5)
    }

    @Test func errouPassaAVezEAcabouOTempoTambem() {
        let game = engine(["a", "b", "c"])
        game.choose(word: "SAPO", hint: "", by: "a")
        #expect(game.turnId == "b" && game.hasTurnClock)
        game.guess("Z", by: "b")
        #expect(game.turnId == "c")
        #expect(game.guess("Y", by: "b") == .notNow)
        game.guess("Y", by: "c")
        #expect(game.turnId == "b")
        game.guess("A", by: "b")
        #expect(game.turnId == "b")
        game.advance(by: HangmanEngine.turnTime + 0.1)
        #expect(game.turnId == "c" && game.misses(of: "b") == 1 && game.misses(of: "c") == 1)
        #expect(game.stage == .guessing)
    }

    @Test func folhasAcabaramQuemEscolheuGanha() {
        let game = engine()
        game.choose(word: "SAPO", hint: "", by: "a")
        for key in wrongForSapo { game.guess(key, by: "b") }
        #expect(game.stage == .reveal)
        #expect(game.misses(of: "b") == HangmanRules.chances(for: .calm) && game.isOut("b"))
        #expect(game.lastResult?.solverId == nil && game.lastResult?.chooserId == "a")
        #expect(game.player("a")?.score == HangmanScoring.escape)
        #expect(game.player("b")?.score == 0)
        #expect(game.hits.isEmpty)
    }

    // MARK: Cada um por si

    @Test func cadaUmTemAPropriaPalavraTecladoEFolhas() {
        let game = engine(["a", "b", "c"])
        game.choose(word: "SAPO", hint: "", by: "a")
        #expect(game.letterTotal == 4)
        game.guess("A", by: "b")
        game.guess("Z", by: "b")
        #expect(game.turnId == "c")
        #expect(game.pattern(for: "b") == [nil, "A", nil, nil])
        #expect(game.pattern(for: "c") == [nil, nil, nil, nil] && game.pattern(for: "a") == [nil, nil, nil, nil])
        #expect(game.misses(of: "b") == 1 && game.misses(of: "c") == 0)
        // As mesmas letras continuam valendo para o outro.
        #expect(game.wasHit("A", by: "c") == nil)
        #expect(game.guess("A", by: "c") == .hit)
        #expect(game.guess("S", by: "c") == .hit)
        #expect(game.found(by: "b") == 1 && game.found(by: "c") == 2 && game.found(by: "a") == 0)
        #expect(game.guess("Z", by: "c") == .miss)
    }

    @Test func quemCompletaPrimeiroGanhaARodada() {
        let game = engine(["a", "b", "c"])
        game.choose(word: "SAPO", hint: "", by: "a")
        for key in ["S", "A", "P"] { game.guess(key, by: "b") }
        game.guess("Z", by: "b")
        for key in ["S", "A", "P", "O"] { game.guess(key, by: "c") }
        #expect(game.stage == .reveal && game.lastResult?.solverId == "c")
        #expect(game.player("b")?.score == 3 * HangmanScoring.letter)
        #expect(game.player("c")?.score == 4 * HangmanScoring.letter + HangmanScoring.solved)
    }

    /// `b` fica sem folhas; `c` só errou uma vez a menos.
    private func onlyCStillIn() -> HangmanEngine {
        let game = engine(["a", "b", "c"])
        game.choose(word: "SAPO", hint: "", by: "a")
        for key in wrongForSapo {
            game.guess(key, by: "b")
            if key != wrongForSapo.last { game.guess(key, by: "c") }
        }
        return game
    }

    @Test func semFolhasEsperaEOsOutrosContinuam() {
        let game = onlyCStillIn()
        #expect(game.isOut("b") && !game.isOut("c"))
        #expect(game.stage == .guessing && game.turnId == "c")
        #expect(game.guess("S", by: "b") == .notNow)
        #expect(game.guess("S", by: "c") == .hit && game.turnId == "c")
        #expect(game.guess("Z", by: "c") == .miss)
        #expect(game.stage == .reveal && game.lastResult?.solverId == nil)
        #expect(game.player("a")?.score == HangmanScoring.escape)
    }

    @Test func soSobrouUmComFolhasOTempoAfundaUma() {
        let game = onlyCStillIn()
        game.advance(by: HangmanEngine.turnTime + 0.1)
        #expect(game.stage == .reveal && game.isOut("c"))
    }

    @Test func saiuOUnicoQueTinhaFolhasARodadaAcaba() {
        let game = onlyCStillIn()
        game.removePlayer("c")
        #expect(game.stage == .reveal && game.lastResult?.solverId == nil)
    }

    @Test func chancesMudamComORitmo() {
        #expect(Difficulty.allCases.map(HangmanRules.chances) == [8, 6, 5])
        #expect(engine(difficulty: .current).chances == 5)
        #expect(HangmanRules.title(for: .breeze) == "6 folhas")
    }

    @Test func demorouParaEscolherOJogoSorteia() {
        let game = engine()
        game.advance(by: HangmanEngine.chooseTime + 0.1)
        #expect(game.stage == .guessing)
        let word = game.word(for: "a")
        #expect(HangmanWordList.calm.contains { $0.word == word })
        #expect(game.hint != nil)
    }

    @Test func sortearEscolheDaLista() {
        let game = engine(difficulty: .current)
        #expect(game.chooseRandom(by: "b") == .notNow)
        #expect(game.chooseRandom(by: "a") == .chosen)
        let word = game.word(for: "a")
        #expect(HangmanWordList.current.contains { $0.word == word })
    }

    @Test func aVezDeEscolherPassaParaOProximo() {
        let game = engine(["a", "b", "c"])
        var choosers: [String?] = []
        while game.phase == .playing {
            choosers.append(game.chooserId)
            game.choose(word: "SAPO", hint: "", by: game.chooserId ?? "")
            // Cada um perde as próprias folhas, um chute por vez.
            for key in wrongForSapo { for _ in game.guessers { game.guess(key, by: game.turnId ?? "") } }
            game.advance(by: HangmanEngine.revealTime + 0.1)
        }
        #expect(choosers == ["a", "b", "c"])
        #expect(game.players.map(\.score) == [5, 5, 5])
        game.start()
        #expect(game.chooserId == "b")
        #expect(game.players.allSatisfy { $0.score == 0 })
    }

    @Test func emDuplaCadaUmEscolheDuasVezes() {
        #expect(engine().roundCount == 4)
        #expect(engine(["a", "b", "c", "d"]).roundCount == 4)
    }

    @Test func sozinhoOComputadorEscolheSemRepetir() {
        let game = engine(["a"])
        #expect(game.chooserId == nil && game.roundCount == HangmanEngine.practiceRounds)
        #expect(game.choose(word: "SAPO", hint: "", by: "a") == .notNow)
        var words: [String] = []
        while game.phase == .playing {
            game.advance(by: HangmanEngine.computerChooseTime + 0.1)
            #expect(game.turnId == "a")
            // Nem no treino a tela sabe a palavra.
            #expect(game.word(for: "a") == nil)
            // Chutando sozinho, não há relógio.
            game.advance(by: 100)
            #expect(game.stage == .guessing && game.turnId == "a")
            for key in HangmanWord.alphabet where game.stage == .guessing { game.guess(key, by: "a") }
            words.append(game.lastResult?.word ?? "")
            game.advance(by: HangmanEngine.revealTime + 0.1)
        }
        #expect(words.count == HangmanEngine.practiceRounds)
        #expect(Set(words).count == words.count)
        #expect(words.allSatisfy { word in HangmanWordList.calm.contains { $0.word == word } })
    }

    // MARK: Quem sai

    @Test func quemEscolhiaSaiuPulaARodada() {
        let game = engine(["a", "b", "c"])
        game.choose(word: "SAPO", hint: "", by: "a")
        game.removePlayer("a")
        #expect(game.chooserId == "b" && game.stage == .choosing)
        #expect(game.round == 1 && game.roundCount == 2)
        #expect(game.players.allSatisfy { $0.score == 0 })
    }

    @Test func quemEstavaNaVezSaiuAVezPassa() {
        let game = engine(["a", "b", "c"])
        game.choose(word: "SAPO", hint: "", by: "a")
        game.removePlayer("b")
        #expect(game.stage == .guessing && game.turnId == "c")
        #expect(game.roundCount == 2)
    }

    @Test func sobrouUmSoAcaba() {
        let game = engine()
        game.choose(word: "SAPO", hint: "", by: "a")
        game.removePlayer("b")
        #expect(game.phase == .finished)
    }

    // MARK: Rede e segredo

    @Test func palavraNaoVaiNaFotoDeQuemChuta() throws {
        let game = engine(["a", "b", "c"])
        game.choose(word: "SAPO", hint: "Bicho", by: "a")
        game.guess("A", by: "b")

        let guesser = game.snapshot(for: "b", matchId: 1, sequence: 1)
        #expect(guesser.word == nil && guesser.lastResult == nil)
        #expect(guesser.pattern == [nil, "A", nil, nil])
        #expect(guesser.hint == "Bicho" && guesser.guessed == ["A"])
        let data = try NetworkPacket.hangmanState(guesser).encoded()
        #expect(!String(decoding: data, as: UTF8.self).contains("SAPO"))
        #expect(try NetworkPacket.decode(data) == .hangmanState(guesser))

        #expect(game.snapshot(for: "z", matchId: 1, sequence: 1).word == nil)
        #expect(game.snapshot(for: "a", matchId: 1, sequence: 1).word == "SAPO")
    }

    @Test func dosOutrosSoVaiAContagem() {
        let game = engine(["a", "b", "c"])
        game.choose(word: "SAPO", hint: "", by: "a")
        for key in ["A", "S", "Z"] { game.guess(key, by: "b") }
        for id in ["c", "z"] {
            let view = game.snapshot(for: id, matchId: 1, sequence: 1)
            #expect(view.guessed.isEmpty && view.misses == 0)
            #expect(view.pattern == [nil, nil, nil, nil])
            #expect(view.found == ["b": 2, "c": 0] && view.letterTotal == 4)
            #expect(view.boards == nil)
        }
        let mirror = HangmanEngine(players: [], isMirror: true)
        mirror.apply(game.snapshot(for: "c", matchId: 1, sequence: 1), for: "c")
        #expect(mirror.found(by: "b") == 2 && mirror.letterTotal == 4)
        #expect(mirror.guessed(by: "b").isEmpty && mirror.wasHit("A", by: "c") == nil)
    }

    @Test func quemEscolheuVeOsChutesDeTodos() {
        let game = engine(["a", "b", "c"])
        game.choose(word: "SAPO", hint: "", by: "a")
        for key in ["A", "Z"] { game.guess(key, by: "b") }
        game.guess("S", by: "c")
        let mirror = HangmanEngine(players: [], isMirror: true)
        mirror.apply(game.snapshot(for: "a", matchId: 1, sequence: 1), for: "a")
        #expect(mirror.guessed(by: "b") == ["A", "Z"] && mirror.guessed(by: "c") == ["S"])
        #expect(mirror.misses(of: "b") == 1 && mirror.misses(of: "c") == 0)
        #expect(mirror.wasHit("A", by: "b") == true && mirror.wasHit("Z", by: "b") == false)
        #expect(mirror.wasHit("S", by: "c") == true)
    }

    @Test func rodadaNovaNaoCarregaAPalavraNova() {
        let game = engine()
        game.choose(word: "SAPO", hint: "", by: "a")
        for key in ["S", "A", "P", "O"] { game.guess(key, by: "b") }
        game.advance(by: HangmanEngine.revealTime + 0.1)
        #expect(game.chooserId == "b")
        game.choose(word: "LAGOA", hint: "", by: "b")
        let view = game.snapshot(for: "a", matchId: 1, sequence: 2)
        #expect(view.word == nil && view.lastResult?.word == "SAPO")
        #expect(view.pattern == [nil, nil, nil, nil, nil] && view.guessed.isEmpty)
    }

    @Test func espelhoPedeAoHostESegueAFoto() {
        let host = engine()
        let mirror = HangmanEngine(players: [], isMirror: true)
        var moves: [HangmanMove] = []
        mirror.onMove = { moves.append($0) }
        host.choose(word: "SAPO", hint: "", by: "a")
        mirror.apply(host.snapshot(for: "b", matchId: 1, sequence: 1), for: "b")
        #expect(mirror.guess("A", by: "b") == .requested)
        #expect(mirror.guess("E", by: "b") == .busy)
        #expect(moves == [.guess(letter: "A")])

        #expect(host.remote(.guess(letter: "A"), from: "b") == .hit)
        mirror.apply(host.snapshot(for: "b", matchId: 1, sequence: 2), for: "b")
        #expect(mirror.pattern(for: "b") == [nil, "A", nil, nil])
        #expect(mirror.wasHit("A", by: "b") == true)
        #expect(mirror.word(for: "b") == nil)
        #expect(mirror.guess("A", by: "b") == .repeated)
        // O espelho não decide nada sozinho, nem quando o tempo zera.
        mirror.advance(by: 100)
        #expect(mirror.stage == .guessing && mirror.turnId == "b")
        #expect(mirror.remote(.guess(letter: "S"), from: "b") == .notNow)
    }

    @Test func espelhoDeQuemEscolheMandaAPalavraArrumada() {
        let host = engine()
        let mirror = HangmanEngine(players: [], isMirror: true)
        var moves: [HangmanMove] = []
        mirror.onMove = { moves.append($0) }
        mirror.apply(host.snapshot(for: "a", matchId: 1, sequence: 1), for: "a")
        #expect(mirror.choose(word: "ab", hint: "", by: "a") == .invalidWord)
        #expect(mirror.choose(word: " lagoa ", hint: "  água  ", by: "a") == .requested)
        #expect(mirror.chooseRandom(by: "a") == .busy)
        #expect(moves == [.choose(word: "LAGOA", hint: "água")])
    }

    @Test func pedidoSemRespostaLiberaDepoisDeUmTempo() {
        let host = engine()
        host.choose(word: "SAPO", hint: "", by: "a")
        let mirror = HangmanEngine(players: [], isMirror: true)
        mirror.apply(host.snapshot(for: "b", matchId: 1, sequence: 1), for: "b")
        #expect(mirror.guess("A", by: "b") == .requested)
        #expect(mirror.guess("E", by: "b") == .busy)
        mirror.advance(by: HangmanEngine.requestTimeout + 0.1)
        #expect(mirror.guess("E", by: "b") == .requested)
    }

    @Test func hostRecusaPedidoForaDeHora() {
        let game = engine()
        #expect(game.remote(.guess(letter: "A"), from: "b") == .notNow)
        #expect(game.remote(.choose(word: "SAPO", hint: ""), from: "b") == .notNow)
        #expect(game.remote(.choose(word: "SAPO1", hint: ""), from: "a") == .invalidWord)
        #expect(game.remote(.choose(word: "SAPO", hint: ""), from: "a") == .chosen)
        #expect(game.hint == nil)
        #expect(game.remote(.chooseRandom, from: "a") == .notNow)
        #expect(game.remote(.choose(word: "LAGOA", hint: ""), from: "a") == .notNow)
        #expect(game.remote(.guess(letter: "a"), from: "b") == .notNow)
        #expect(game.remote(.guess(letter: "AB"), from: "b") == .notNow)
        #expect(game.remote(.guess(letter: "A"), from: "a") == .notNow)
        #expect(game.word(for: "a") == "SAPO" && game.guessed(by: "b").isEmpty)
    }

    @Test func pacotesRespeitamOHost() {
        let move = NetworkPacket.hangmanMove(playerId: "b", move: .guess(letter: "A"))
        #expect(move.isAccepted(localIsHost: true, senderIsHost: false))
        #expect(!move.isAccepted(localIsHost: false, senderIsHost: true))
        let state = NetworkPacket.hangmanState(engine().snapshot(for: "b", matchId: 1, sequence: 1))
        #expect(state.isAccepted(localIsHost: false, senderIsHost: true))
        #expect(!state.isAccepted(localIsHost: true, senderIsHost: false))
        #expect(!state.isAccepted(localIsHost: false, senderIsHost: false))
    }

    // MARK: Pódio e simulação

    @Test func podioDestacaQuemAchouMaisLetras() {
        var players = ["a", "b"].map(frog)
        players[0].score = 4
        players[1].score = 9
        let summary = RoundSummary(hangmanPlayers: players, hits: ["a": 2, "b": 3])
        #expect(summary.placements.first?.player.id == "b")
        #expect(summary.highlights.map(\.kind) == [.letterHunter])
        #expect(summary.highlights.first?.value == 3)
        #expect(RoundSummary(hangmanPlayers: players, hits: [:]).highlights.isEmpty)
    }

    @Test func simulacaoSegueAsRegras() {
        let preview = HangmanPreview.self
        #expect(preview.guesses.allSatisfy { guess in preview.keys.contains(guess.key) })
        #expect(HangmanWord.keys(of: preview.word).isSubset(of: Set(preview.guesses.map { $0.key })))
        #expect(preview.misses(at: preview.duration) == 1)
        #expect(preview.misses(at: preview.duration) < preview.chances)
        #expect(preview.score(at: 0) == 0)
        #expect(preview.score(at: preview.duration) == 4 * HangmanScoring.letter + HangmanScoring.solved)
        #expect(preview.solvedAt >= preview.start(of: 3) && preview.solvedAt < preview.duration)
        #expect(preview.steps[1].caption.contains("+\(HangmanScoring.letter)"))
        #expect(preview.steps[3].caption.contains("+\(HangmanScoring.solved)"))
    }

    @Test func forcaApareceNoCatalogo() {
        #expect(GameMode.allCases.last == .hangman)
        #expect(GamePickerView.action(for: .hangman, in: .solo) == .play)
        #expect(GamePickerView.note(for: .hangman, in: .solo) == "Você contra o computador")
        #expect(MatchController.canStart(.hangman, playerCount: 1))
    }
}
