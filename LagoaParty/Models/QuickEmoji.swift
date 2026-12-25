import Foundation

/// Emojis que o sapinho pode "falar". O catálogo é fixo: um pacote com qualquer
/// outra coisa no lugar do emoji não é aceito. Cada pessoa escolhe nele os seis
/// do acesso rápido (`QuickFavorites`).
enum QuickEmoji: String, Codable, CaseIterable, Identifiable {
    case laugh, wow, sad, like, clap, heart
    case smile, wink, love, party, cool, think
    case sleepy, angry, scared, shy, rofl, silly
    case confetti, fire, star, rainbow, clover, frog
    case fly, croc, please, wave, handshake, strong

    var id: String { rawValue }

    var symbol: String { details.symbol }

    /// Lido pelo VoiceOver.
    var spokenName: String { details.name }

    private var details: (symbol: String, name: String) {
        switch self {
        case .laugh: return ("😂", "Risada")
        case .wow: return ("😮", "Surpresa")
        case .sad: return ("😢", "Tristeza")
        case .like: return ("👍", "Joinha")
        case .clap: return ("👏", "Palmas")
        case .heart: return ("❤️", "Coração")
        case .smile: return ("😀", "Sorriso")
        case .wink: return ("😉", "Piscadinha")
        case .love: return ("😍", "Apaixonado")
        case .party: return ("🥳", "Festa")
        case .cool: return ("😎", "De óculos escuros")
        case .think: return ("🤔", "Pensando")
        case .sleepy: return ("😴", "Sono")
        case .angry: return ("😡", "Bravo")
        case .scared: return ("😱", "Susto")
        case .shy: return ("🙈", "Vergonha")
        case .rofl: return ("🤣", "Rolando de rir")
        case .silly: return ("😜", "Língua de fora")
        case .confetti: return ("🎉", "Comemoração")
        case .fire: return ("🔥", "Fogo")
        case .star: return ("⭐️", "Estrela")
        case .rainbow: return ("🌈", "Arco-íris")
        case .clover: return ("🍀", "Sorte")
        case .frog: return ("🐸", "Sapo")
        case .fly: return ("🪰", "Mosca")
        case .croc: return ("🐊", "Jacaré")
        case .please: return ("🙏", "Por favor")
        case .wave: return ("👋", "Tchau")
        case .handshake: return ("🤝", "Aperto de mãos")
        case .strong: return ("💪", "Força")
        }
    }
}

/// Os seis emojis do acesso rápido deste aparelho, guardados como texto.
/// Sempre seis e sem repetir, mesmo que o texto guardado esteja estragado.
enum QuickFavorites {
    static let storageKey = "quickEmojis"
    static let standard: [QuickEmoji] = [.laugh, .wow, .sad, .like, .clap, .heart]

    static func list(from stored: String) -> [QuickEmoji] {
        var list: [QuickEmoji] = []
        let saved = stored.split(separator: ",").compactMap { QuickEmoji(rawValue: String($0)) }
        for emoji in saved + standard where !list.contains(emoji) && list.count < standard.count {
            list.append(emoji)
        }
        return list
    }

    static func stored(_ list: [QuickEmoji]) -> String {
        list.map(\.rawValue).joined(separator: ",")
    }

    /// Põe o emoji no lugar escolhido. Se ele já estava em outro, os dois trocam.
    static func placing(_ emoji: QuickEmoji, at slot: Int, in list: [QuickEmoji]) -> [QuickEmoji] {
        guard list.indices.contains(slot) else { return list }
        var list = list
        if let other = list.firstIndex(of: emoji) {
            list.swapAt(other, slot)
        } else {
            list[slot] = emoji
        }
        return list
    }
}
