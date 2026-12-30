import Foundation

// MARK: - Quiz do Brejo

/// Assunto da pergunta. Aparece na placa, em cima do texto.
enum QuizTopic: String, Codable, CaseIterable {
    case bichos
    case cores
    case contas
    case natureza
    case palavras
    case corpo
    case mundo
    case cotidiano
    case historias

    /// Os temas que toda versão do app conhece. Um aparelho com versão anterior descarta
    /// o pacote inteiro se receber outro, então os novos viajam só como título.
    var onNetwork: QuizTopic {
        switch self {
        case .bichos, .cores, .contas, .natureza: return self
        case .palavras, .corpo, .mundo, .cotidiano, .historias: return .natureza
        }
    }

    var title: String {
        switch self {
        case .bichos: return "Bichos"
        case .cores: return "Cores"
        case .contas: return "Continhas"
        case .natureza: return "Natureza"
        case .palavras: return "Palavras"
        case .corpo: return "Corpo"
        case .mundo: return "Mundo"
        case .cotidiano: return "Dia a dia"
        case .historias: return "Histórias"
        }
    }
}

/// Uma pergunta do banco (`Resources/perguntas.json`). Só o host e o treino usam:
/// a resposta certa nunca viaja junto com a pergunta.
struct QuizQuestion: Codable, Equatable {
    /// O texto precisa caber na placa e nas folhas, também no iPhone.
    static let maxTextLength = 70
    static let maxOptionLength = 18

    let level: Difficulty
    let topic: QuizTopic
    let text: String
    let correct: String
    let wrong: [String]

    init(level: Difficulty, topic: QuizTopic, text: String, correct: String, wrong: [String]) {
        self.level = level
        self.topic = topic
        self.text = text
        self.correct = correct
        self.wrong = wrong
    }

    /// Nomes em português no arquivo, para qualquer pessoa conseguir ampliar.
    private enum CodingKeys: String, CodingKey {
        case level = "nivel"
        case topic = "tema"
        case text = "pergunta"
        case correct = "certa"
        case wrong = "erradas"
    }

    private static let levelNames: [(name: String, level: Difficulty)] = [
        ("calmaria", .calm), ("brisa", .breeze), ("correnteza", .current),
    ]

    init(from decoder: Decoder) throws {
        let values = try decoder.container(keyedBy: CodingKeys.self)
        let name = try values.decode(String.self, forKey: .level)
        guard let level = Self.levelNames.first(where: { $0.name == name })?.level else {
            throw DecodingError.dataCorruptedError(forKey: .level, in: values, debugDescription: "Nível desconhecido: \(name)")
        }
        self.level = level
        topic = try values.decode(QuizTopic.self, forKey: .topic)
        text = try values.decode(String.self, forKey: .text)
        correct = try values.decode(String.self, forKey: .correct)
        wrong = try values.decode([String].self, forKey: .wrong)
    }

    func encode(to encoder: Encoder) throws {
        var values = encoder.container(keyedBy: CodingKeys.self)
        try values.encode(Self.levelNames.first { $0.level == level }?.name ?? "", forKey: .level)
        try values.encode(topic, forKey: .topic)
        try values.encode(text, forKey: .text)
        try values.encode(correct, forKey: .correct)
        try values.encode(wrong, forKey: .wrong)
    }

    /// Dá para jogar: textos do tamanho certo, respostas diferentes e em número suficiente.
    var isPlayable: Bool {
        let options = [correct] + wrong
        return !text.isEmpty && text.count <= Self.maxTextLength
            && options.allSatisfy { !$0.isEmpty && $0.count <= Self.maxOptionLength }
            && Set(options).count == options.count
            && wrong.count >= QuizRules(difficulty: level).leafCount - 1
    }
}

/// Banco de perguntas que vai dentro do app.
enum QuizBank {
    static let resourceName = "perguntas"

    static let bundled: [QuizQuestion] = {
        guard let url = Bundle.main.url(forResource: resourceName, withExtension: "json"),
              let data = try? Data(contentsOf: url) else { return [] }
        return questions(from: data)
    }()

    /// Uma pergunta com erro no arquivo fica de fora; as outras continuam valendo.
    static func questions(from data: Data) -> [QuizQuestion] {
        guard let entries = try? JSONDecoder().decode([Entry].self, from: data) else { return [] }
        return entries.compactMap(\.question).filter(\.isPlayable)
    }

    private struct Entry: Decodable {
        let question: QuizQuestion?

        init(from decoder: Decoder) throws {
            question = try? QuizQuestion(from: decoder)
        }
    }
}

/// O que muda em cada ritmo escolhido no lobby.
struct QuizRules: Equatable {
    /// Pontos de quem acerta, na ordem em que os sapinhos pularam.
    static let pointsByOrder = [40, 30, 20, 10]

    let questionCount: Int
    let leafCount: Int
    /// Só a pergunta na tela, antes de as folhas subirem: dá tempo de ler.
    let readingTime: TimeInterval
    let answerTime: TimeInterval

    init(difficulty: Difficulty) {
        switch difficulty {
        case .calm:
            (questionCount, leafCount, readingTime, answerTime) = (8, 3, 3.5, 20)
        case .breeze:
            (questionCount, leafCount, readingTime, answerTime) = (10, 4, 3, 15)
        case .current:
            (questionCount, leafCount, readingTime, answerTime) = (12, 4, 2.5, 10)
        }
    }

    /// `order` começa em 0: o primeiro que acertou.
    static func points(order: Int) -> Int {
        pointsByOrder[min(max(order, 0), pointsByOrder.count - 1)]
    }

    static func title(for difficulty: Difficulty) -> String {
        "\(difficulty.title) · \(QuizRules(difficulty: difficulty).leafCount) folhas"
    }
}

enum QuizStep: String, Codable {
    /// Só a pergunta aparece. O tempo corre depois que ela chega a todos os aparelhos.
    case reading
    /// As folhas estão na lagoa: pode pular.
    case answering
    /// O host mostrou a resposta certa.
    case reveal
}

/// O pulo de um sapinho nesta pergunta.
struct QuizJump: Codable, Equatable {
    let leaf: Int
    /// `nil` enquanto o sapinho está no ar.
    var isCorrect: Bool?
    var points = 0
}

struct QuizStats: Codable, Equatable {
    var correct = 0
    /// Quantas vezes foi o primeiro a acertar.
    var firsts = 0
    var bestStreak = 0
}

/// O quiz do jeito que um aparelho pode ver. O host monta uma foto para cada um:
/// a resposta certa e a folha dos outros só aparecem no `reveal`, para ninguém
/// copiar nem espiar.
struct QuizSnapshot: Codable, Equatable {
    var matchId = 0
    var sequence = 0
    var phase: GamePhase = .lobby
    var players: [PlayerState] = []
    var difficulty: Difficulty = .breeze
    /// Começa em 1.
    var questionNumber = 0
    var questionCount = 0
    var topic: QuizTopic = .bichos
    /// Título de um tema mais novo que `topic` (ver `QuizTopic.onNetwork`).
    var topicTitle: String?
    var text = ""
    /// Vazio durante a leitura.
    var options: [String] = []
    var step: QuizStep = .reading
    /// A pergunta ainda não apareceu em todos os aparelhos. Opcional para conversar
    /// com aparelhos que estão com uma versão anterior do app.
    var isWaiting: Bool?
    /// Segundos que faltavam neste passo quando a foto foi tirada.
    var timeLeft: TimeInterval = 0
    /// Quem já pulou (sem dizer para onde).
    var answered: [String] = []
    /// Os pulos que este aparelho pode ver.
    var jumps: [String: QuizJump] = [:]
    var correctLeaf: Int?
    var stats: [String: QuizStats] = [:]
}

extension QuizSnapshot {
    /// O tema que aparece na placa.
    var signTitle: String { topicTitle ?? topic.title }

    enum LeafState: Equatable {
        case open
        case right
        case sunk
    }

    /// Como a folha aparece neste aparelho: antes do `reveal`, só a folha em que
    /// o próprio jogador pousou muda.
    func leafState(_ leaf: Int, for playerId: String) -> LeafState {
        if let correctLeaf { return leaf == correctLeaf ? .right : .sunk }
        guard let mine = jumps[playerId], mine.leaf == leaf, let isCorrect = mine.isCorrect else { return .open }
        return isCorrect ? .right : .sunk
    }
}

/// Texto de uma folha. "🐶 Cachorro" vira figura grande em cima e palavra embaixo,
/// para quem ainda está aprendendo a ler.
struct QuizOptionLabel: Equatable {
    let picture: String?
    let words: String

    init(_ option: String) {
        let parts = option.split(separator: " ", maxSplits: 1)
        let isPicture = parts.count == 2 && !parts[0].contains { $0.isLetter || $0.isNumber || $0.isPunctuation }
        picture = isPicture ? String(parts[0]) : nil
        words = isPicture ? String(parts[1]) : option
    }
}
