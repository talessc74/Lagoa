import Foundation

/// No Game Center todos os aparelhos se falam e ninguém é o dono da partida.
/// O jogo precisa de um anfitrião, então, quando todos entram, cada aparelho manda
/// uma ficha para os outros. Ganha quem abriu a sala; no empate, a menor ficha.
/// Todos veem as mesmas fichas e chegam sozinhos ao mesmo anfitrião.
///
/// Não depende do GameKit, para poder ser testado sem conta e sem internet.
@MainActor
final class OnlineSession {
    struct Ticket: Codable, Equatable, Comparable {
        let openedRoom: Bool
        let draw: String

        static func < (a: Ticket, b: Ticket) -> Bool {
            a.openedRoom == b.openedRoom ? a.draw < b.draw : a.openedRoom
        }
    }

    /// O primeiro byte separa a ficha dos pacotes do jogo.
    private enum Frame {
        static let ticket: UInt8 = 0
        static let game: UInt8 = 1
    }

    private let mine: Ticket
    private let transmit: (Data, [Peer], Bool) throws -> Void
    private let onEvent: (TransportEvent) -> Void

    private var peers: Set<Peer>?
    private var tickets: [Peer: Ticket] = [:]
    /// Pacotes que chegaram antes de este aparelho saber quem é o anfitrião.
    private var held: [(Data, Peer)] = []
    private var isDecided = false

    init(
        openedRoom: Bool, draw: String = UUID().uuidString,
        transmit: @escaping (Data, [Peer], Bool) throws -> Void,
        onEvent: @escaping (TransportEvent) -> Void
    ) {
        mine = Ticket(openedRoom: openedRoom, draw: draw)
        self.transmit = transmit
        self.onEvent = onEvent
    }

    /// Todos os convidados estão conectados. Só a primeira chamada vale.
    func everyoneConnected(_ connected: [Peer]) {
        guard peers == nil else { return }
        peers = Set(connected)
        guard !connected.isEmpty else {
            decideIfPossible()
            return
        }
        do {
            try transmit(Data([Frame.ticket]) + JSONEncoder().encode(mine), connected, true)
            decideIfPossible()
        } catch {
            onEvent(.failed("Não consegui falar com os outros jogadores. Tente de novo."))
        }
    }

    func send(_ data: Data, to peers: [Peer], reliable: Bool) throws {
        try transmit(Data([Frame.game]) + data, peers, reliable)
    }

    func receive(_ data: Data, from peer: Peer) {
        let body = Data(data.dropFirst())
        switch data.first {
        case Frame.ticket:
            guard !isDecided, let ticket = try? JSONDecoder().decode(Ticket.self, from: body) else { return }
            tickets[peer] = ticket
            decideIfPossible()
        case Frame.game:
            if isDecided {
                onEvent(.received(body, from: peer))
            } else {
                held.append((body, peer))
            }
        default:
            break
        }
    }

    func disconnected(_ peer: Peer) {
        peers?.remove(peer)
        tickets[peer] = nil
        held.removeAll { $0.1 == peer }
        if isDecided {
            onEvent(.disconnected(peer))
        } else {
            decideIfPossible()
        }
    }

    private func decideIfPossible() {
        guard !isDecided, let peers else { return }
        guard !peers.isEmpty else {
            onEvent(.failed("Os outros jogadores saíram."))
            return
        }
        let received = tickets.filter { peers.contains($0.key) }
        guard received.count == peers.count, let best = received.min(by: { $0.value < $1.value }) else { return }
        isDecided = true

        if mine < best.value {
            onEvent(.roomReady(host: nil))
            for peer in peers.sorted(by: { $0.id < $1.id }) { onEvent(.connected(peer)) }
        } else {
            onEvent(.roomReady(host: best.key))
            onEvent(.connected(best.key))
        }
        let waiting = held
        held = []
        for (data, peer) in waiting { onEvent(.received(data, from: peer)) }
    }
}
