import Foundation

// MARK: - Sala

/// O que a sala vai jogar. Quem guarda é o host, que manda uma cópia para todos a
/// cada mudança; os clientes só pedem (`RoomMove`).
struct RoomState: Codable, Equatable {
    /// Jogo da próxima partida (ou da que está rolando).
    var game: GameMode
    /// Os jogos que vêm depois, em ordem e sem repetir.
    var queue: [GameMode] = []
    var vote: RoomVote?
    /// Fim de partida: segundos até o próximo da lista começar sozinho.
    var secondsToNext: Int?

    /// Com jogos na lista, só o anfitrião abre votação: ninguém corta a sequência sem querer.
    func allowsVote(byHost: Bool) -> Bool { byHost || queue.isEmpty }
}

/// Votação aberta. Cada jogador tem um voto e pode mudar até o fim.
struct RoomVote: Codable, Equatable {
    var votes: [String: GameMode] = [:]
    var secondsLeft: Int

    /// Os mais votados (mais de um quando empata; nenhum quando ninguém votou).
    var leaders: [GameMode] {
        let counts = Dictionary(grouping: votes.values, by: { $0 }).mapValues(\.count)
        guard let best = counts.values.max() else { return [] }
        return GameMode.allCases.filter { counts[$0] == best }
    }
}

/// O que um jogador pode pedir na sala.
enum RoomMove: Codable, Equatable {
    /// Trocar o jogo da próxima partida.
    case choose(GameMode)
    /// Pôr no fim da lista de próximos.
    case enqueue(GameMode)
    case dequeue(GameMode)
    case openVote
    case vote(GameMode)
}
