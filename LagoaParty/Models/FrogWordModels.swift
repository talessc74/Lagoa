import Foundation

// MARK: - Palavra do Sapo

/// Números da Palavra do Sapo. Cada palpite é um pulo do sapo para a fileira de baixo.
enum FrogWordRules {
    /// Palpites de cada um por palavra.
    static let chances = 6

    /// Tamanho da palavra, que muda com o ritmo.
    static func length(for difficulty: Difficulty) -> Int {
        switch difficulty {
        case .calm: return 4
        case .breeze: return 5
        case .current: return 6
        }
    }

    /// Palpites que o jogador precisa dar antes de ver a dica dele.
    static func guessesBeforeHint(for difficulty: Difficulty) -> Int {
        switch difficulty {
        case .calm: return 0
        case .breeze: return 2
        case .current: return 3
        }
    }

    static func title(for difficulty: Difficulty) -> String {
        "\(length(for: difficulty)) letras"
    }
}

/// Pontos da Palavra do Sapo: quanto menos palpites, mais pontos.
enum FrogWordScoring {
    static let best = 10
    /// Para o primeiro que descobre, quando há mais gente jogando.
    static let first = 3

    /// Pontos de quem descobriu neste palpite (o primeiro é 1).
    static func points(attempt: Int) -> Int { max(1, best + 1 - attempt) }
}

/// O que cada letra de um palpite conta.
enum LetterMark: String, Codable {
    /// Está na palavra, neste lugar.
    case correct
    /// Está na palavra, em outro lugar.
    case misplaced
    /// Não está (ou já foi contada em outra casa).
    case absent
}

/// Um palpite já conferido pelo host.
struct FrogWordGuess: Codable, Equatable {
    /// Letras sem acento, como no teclado.
    let letters: [String]
    let marks: [LetterMark]

    var isSolved: Bool { marks.allSatisfy { $0 == .correct } }

    /// Confere `letters` com a palavra secreta. Letra repetida só conta tantas vezes
    /// quantas aparece: primeiro as que estão no lugar, depois da esquerda para a direita.
    static func check(_ letters: [String], against word: String) -> FrogWordGuess {
        let secret = word.compactMap(HangmanWord.key)
        var marks = [LetterMark](repeating: .absent, count: letters.count)
        var left: [String: Int] = [:]
        for (index, key) in secret.enumerated() {
            if index < letters.count, letters[index] == key {
                marks[index] = .correct
            } else {
                left[key, default: 0] += 1
            }
        }
        for (index, key) in letters.enumerated() where marks[index] != .correct {
            guard let count = left[key], count > 0 else { continue }
            marks[index] = .misplaced
            left[key] = count - 1
        }
        return FrogWordGuess(letters: letters, marks: marks)
    }
}

/// O que todos podem ver de um jogador: quantos palpites deu, nunca as letras.
struct FrogWordProgress: Codable, Equatable {
    var attempts = 0
    var solved = false

    var isDone: Bool { solved || attempts >= FrogWordRules.chances }
}

/// Palavras do jogo, todas conhecidas por crianças, com a dica.
enum FrogWordList {
    static func entries(for difficulty: Difficulty) -> [HangmanWordList.Entry] {
        switch difficulty {
        case .calm: return calm
        case .breeze: return breeze
        case .current: return current
        }
    }

    private static func list(_ hint: String, _ words: [String]) -> [HangmanWordList.Entry] {
        words.map { HangmanWordList.Entry(word: $0, hint: hint) }
    }

    static let calm: [HangmanWordList.Entry] =
        list("Bicho", ["SAPO", "PATO", "GATO", "URSO", "LOBO", "VACA", "GALO", "FOCA", "LEÃO"])
        + list("Natureza", ["FLOR", "LAGO", "NEVE", "ONDA", "ILHA", "MATO"])
        + list("Comida", ["BOLO", "SUCO", "PERA", "SOPA"])
        + list("Coisa", ["BOLA", "CASA", "DADO", "PIPA", "MEIA", "CAMA", "MESA", "SINO"])

    static let breeze: [HangmanWordList.Entry] =
        list("Bicho", ["PEIXE", "COBRA", "ZEBRA", "TIGRE", "PANDA", "GANSO", "POMBO", "PORCO", "POLVO", "COALA"])
        + list("Natureza", ["LAGOA", "FOLHA", "CHUVA", "NUVEM", "PEDRA", "PRAIA", "AREIA", "VENTO"])
        + list("Comida", ["MILHO", "ARROZ", "PIZZA", "LEITE", "LIMÃO", "MELÃO"])
        + list("Coisa", ["LIVRO", "BALÃO", "LÁPIS", "CARRO", "BARCO", "PIANO"])

    static let current: [HangmanWordList.Entry] =
        list("Bicho", ["GIRAFA", "MACACO", "COELHO", "CORUJA", "JACARÉ", "ABELHA", "OVELHA", "CAVALO", "RAPOSA"])
        + list("Natureza", ["ÁRVORE", "VULCÃO", "TROVÃO", "JARDIM", "PLANTA"])
        + list("Comida", ["BANANA", "PIPOCA", "QUEIJO", "TOMATE", "BATATA"])
        + list("Coisa", ["VIOLÃO", "JANELA", "ESCOLA", "BONECA", "CAMISA", "SAPATO"])
}

enum FrogWordStage: String, Codable {
    case guessing
    /// Mostra a palavra, antes da próxima.
    case reveal
}

/// Como terminou uma palavra. Aqui ela já pode ir para todos.
struct FrogWordResult: Codable, Equatable {
    let serial: Int
    let word: String
    /// Quem descobriu primeiro (`nil`: ninguém descobriu).
    let firstId: String?
    /// Pontos ganhos por cada um nesta palavra.
    let points: [String: Int]
}

/// O que um cliente pede ao host. Leva a rodada e o número do palpite, para um
/// pedido repetido ou atrasado não gastar outra chance.
struct FrogWordMove: Codable, Equatable {
    let round: Int
    let attempt: Int
    let letters: [String]
}

/// Foto da partida para UM jogador: os palpites dele e só a contagem dos outros.
struct FrogWordSnapshot: Codable, Equatable {
    var matchId: Int
    var sequence: Int
    var phase: GamePhase
    var stage: FrogWordStage
    var players: [PlayerState]
    var round: Int
    var roundCount: Int
    var timeLeft: TimeInterval
    var length: Int
    var guesses: [FrogWordGuess]
    var progress: [String: FrogWordProgress]
    var hint: String?
    /// Só no fim da rodada.
    var word: String?
    var lastResult: FrogWordResult?
    /// Palavras que cada um descobriu na partida.
    var found: [String: Int]
    var difficulty: Difficulty
}
