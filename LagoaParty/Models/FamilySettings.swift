import Foundation

/// Escolhas da área dos responsáveis, guardadas neste aparelho.
struct FamilySettings: Equatable {
    static let reminderKey = "family.roomReminder"
    static let quietStartKey = "family.quietStart"
    static let quietEndKey = "family.quietEnd"
    static let seenKey = "family.showsSeen"

    static let defaultQuietStart = 20
    static let defaultQuietEnd = 8

    /// Lembrete ao sair da sala. Começa desligado: só um adulto liga.
    var remindsRoom = false
    /// Horas cheias em que nenhum aviso toca. Início igual ao fim: sem horário de silêncio.
    var quietStart = defaultQuietStart
    var quietEnd = defaultQuietEnd
    /// Mostra e conta quem viu as mensagens.
    var showsSeen = true

    static func load(from defaults: UserDefaults = .standard) -> FamilySettings {
        FamilySettings(
            remindsRoom: defaults.object(forKey: reminderKey) as? Bool ?? false,
            quietStart: defaults.object(forKey: quietStartKey) as? Int ?? defaultQuietStart,
            quietEnd: defaults.object(forKey: quietEndKey) as? Int ?? defaultQuietEnd,
            showsSeen: defaults.object(forKey: seenKey) as? Bool ?? true
        )
    }

    /// O horário pode atravessar a meia-noite (20h às 8h).
    func isQuiet(hour: Int) -> Bool {
        if quietStart == quietEnd { return false }
        if quietStart < quietEnd { return (quietStart..<quietEnd).contains(hour) }
        return hour >= quietStart || hour < quietEnd
    }

    /// O lembrete vale para a sala local; na internet a sala continua sem o aparelho.
    func shouldRemind(isInNearbyRoom: Bool, hour: Int) -> Bool {
        remindsRoom && isInNearbyRoom && !isQuiet(hour: hour)
    }
}

/// Conta de multiplicar que separa o adulto da criança pequena.
struct AdultQuestion: Equatable {
    let first: Int
    let second: Int

    init(first: Int, second: Int) {
        self.first = first
        self.second = second
    }

    static func random() -> AdultQuestion {
        AdultQuestion(first: Int.random(in: 6...9), second: Int.random(in: 12...19))
    }

    var text: String { "Quanto é \(first) × \(second)?" }

    func accepts(_ answer: String) -> Bool {
        Int(answer.trimmingCharacters(in: .whitespaces)) == first * second
    }
}
