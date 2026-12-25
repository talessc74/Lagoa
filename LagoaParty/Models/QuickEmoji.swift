import Foundation

/// Emojis que o sapinho pode "falar". A lista é fixa: um pacote com qualquer
/// outra coisa no lugar do emoji não é aceito.
enum QuickEmoji: String, Codable, CaseIterable, Identifiable {
    case laugh
    case wow
    case sad
    case like
    case clap
    case heart

    var id: String { rawValue }

    var symbol: String {
        switch self {
        case .laugh: return "😂"
        case .wow: return "😮"
        case .sad: return "😢"
        case .like: return "👍"
        case .clap: return "👏"
        case .heart: return "❤️"
        }
    }

    /// Lido pelo VoiceOver.
    var spokenName: String {
        switch self {
        case .laugh: return "Risada"
        case .wow: return "Surpresa"
        case .sad: return "Tristeza"
        case .like: return "Joinha"
        case .clap: return "Palmas"
        case .heart: return "Coração"
        }
    }
}
