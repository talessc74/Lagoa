import Foundation

// MARK: - Forca da Lagoa

/// Números da Forca. As folhas da ponte são as chances: cada letra errada afunda uma.
enum HangmanRules {
    /// Letras erradas que a ponte aguenta antes de o sapo cair na água.
    static func chances(for difficulty: Difficulty) -> Int {
        switch difficulty {
        case .calm: return 8
        case .breeze: return 6
        case .current: return 5
        }
    }

    static func title(for difficulty: Difficulty) -> String {
        "\(chances(for: difficulty)) folhas"
    }
}

/// Pontos da Forca.
enum HangmanScoring {
    /// Por vez que a letra certa aparece na palavra.
    static let letter = 2
    /// Para quem descobre a última letra.
    static let solved = 5
    /// Para quem escolheu, se as folhas acabarem antes.
    static let escape = 5
}

/// Regras da palavra secreta: o que vale escrever e como as letras se comparam.
enum HangmanWord {
    /// Letras, espaços e hífens, no máximo.
    static let maxLength = 16
    static let minLetters = 3
    /// Até 3 palavras ("BICHO DA SEDA").
    static let maxWords = 3
    static let hintMaxLength = 20

    private static let locale = Locale(identifier: "pt_BR")

    /// A tecla que acha esta letra: sem acento e maiúscula. Ç sai no C, Ã no A.
    /// `nil` para o que não é letra (espaço, hífen).
    static func key(of character: Character) -> String? {
        let folded = String(character)
            .folding(options: [.diacriticInsensitive, .caseInsensitive], locale: locale)
            .uppercased()
        guard folded.count == 1, let letter = folded.first, letter.isASCII, letter.isLetter else { return nil }
        return folded
    }

    /// Palavra pronta para o jogo (maiúscula, espaços arrumados) ou `nil` se não serve.
    static func sanitized(_ text: String) -> String? {
        let words = text.uppercased(with: locale).split(whereSeparator: \.isWhitespace)
        guard !words.isEmpty, words.count <= maxWords else { return nil }
        let word = words.joined(separator: " ")
        guard word.count <= maxLength else { return nil }
        var letters = 0
        for character in word {
            if key(of: character) != nil {
                letters += 1
            } else if character != " " && character != "-" {
                return nil
            }
        }
        return letters >= minLetters ? word : nil
    }

    /// Dica curta, opcional. Texto vazio vira `nil`.
    static func sanitizedHint(_ text: String) -> String? {
        let hint = text.split(whereSeparator: \.isWhitespace).joined(separator: " ")
        return hint.isEmpty ? nil : String(hint.prefix(hintMaxLength))
    }

    /// Teclas diferentes que a palavra tem.
    static func keys(of word: String) -> Set<String> {
        Set(word.compactMap(key))
    }

    /// Quantas vezes a tecla aparece na palavra.
    static func count(of letterKey: String, in word: String) -> Int {
        word.filter { key(of: $0) == letterKey }.count
    }

    /// O que todos veem: cada letra já achada no lugar; espaço e hífen sempre à mostra.
    static func pattern(of word: String, guessed: Set<String>) -> [String?] {
        word.map { character in
            guard let letterKey = key(of: character) else { return String(character) }
            return guessed.contains(letterKey) ? String(character) : nil
        }
    }

    /// As 26 teclas do teclado, em ordem.
    static let alphabet: [String] = "ABCDEFGHIJKLMNOPQRSTUVWXYZ".map { String($0) }
}

/// Palavras que o computador (ou o botão "Sortear") escolhe, com a dica.
/// Calmaria: palavras curtas. Brisa e Correnteza: mais compridas.
enum HangmanWordList {
    struct Entry: Equatable {
        let word: String
        let hint: String
    }

    static func entries(for difficulty: Difficulty) -> [Entry] {
        switch difficulty {
        case .calm: return calm
        case .breeze: return breeze
        case .current: return current
        }
    }

    private static func list(_ hint: String, _ words: [String]) -> [Entry] {
        words.map { Entry(word: $0, hint: hint) }
    }

    static let calm: [Entry] =
        list("Bicho", ["SAPO", "PATO", "PEIXE", "GATO", "URSO", "LOBO", "VACA", "GALO"])
        + list("Natureza", ["FLOR", "FOLHA", "LAGOA", "CHUVA", "NUVEM", "PEDRA", "ÁRVORE"])
        + list("Comida", ["BOLO", "PÃO", "MILHO", "SUCO", "UVA"])

    static let breeze: [Entry] =
        list("Bicho", ["TARTARUGA", "LIBÉLULA", "GIRAFA", "CORUJA", "MACACO", "COELHO", "GOLFINHO"])
        + list("Natureza", ["CACHOEIRA", "ARCO-ÍRIS", "MONTANHA", "VULCÃO", "ESTRELA"])
        + list("Comida", ["PIPOCA", "BANANA", "MORANGO", "SORVETE", "BRIGADEIRO"])

    static let current: [Entry] =
        list("Bicho", ["JACARÉ", "BORBOLETA", "VAGA-LUME", "CARANGUEJO", "HIPOPÓTAMO", "ORNITORRINCO"])
        + list("Natureza", ["REDEMOINHO", "TEMPESTADE", "VITÓRIA-RÉGIA", "GIRASSOL"])
        + list("Coisa", ["BICICLETA", "TELESCÓPIO", "GUARDA-CHUVA", "HELICÓPTERO"])
}

enum HangmanStage: String, Codable {
    /// Quem escolhe está escrevendo a palavra.
    case choosing
    /// Os outros chutam letras, cada um na sua vez.
    case guessing
    /// Mostra a palavra inteira, antes da próxima rodada.
    case reveal
}

/// Como terminou uma rodada. Aqui a palavra já pode ir para todos.
struct HangmanResult: Codable, Equatable {
    let serial: Int
    /// `nil`: quem escolheu foi o computador.
    let chooserId: String?
    /// Quem achou a última letra. `nil`: as folhas acabaram.
    let solverId: String?
    let word: String
    let misses: Int
}

/// O que um cliente pede ao host.
enum HangmanMove: Codable, Equatable {
    /// A palavra (e a dica) que quem escolhe escreveu.
    case choose(word: String, hint: String)
    /// Quem escolhe pediu para o jogo sortear.
    case chooseRandom
    case guess(letter: String)
}

/// Foto da partida para UM jogador. A palavra só vai para quem escolheu
/// (ou para todos, no fim da rodada); os outros recebem só as letras achadas.
struct HangmanSnapshot: Codable, Equatable {
    var matchId: Int
    var sequence: Int
    var phase: GamePhase
    var stage: HangmanStage
    var players: [PlayerState]
    var chooserId: String?
    /// Quem chuta agora.
    var turnId: String?
    var round: Int
    var roundCount: Int
    var timeLeft: TimeInterval
    var pattern: [String?]
    /// Teclas já tocadas na rodada, na ordem.
    var guessed: [String]
    var misses: Int
    var chances: Int
    var hint: String?
    var word: String?
    var lastResult: HangmanResult?
    /// Letras certas de cada um na partida.
    var hits: [String: Int]
    var difficulty: Difficulty
}
