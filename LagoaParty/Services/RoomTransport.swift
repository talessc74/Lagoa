import Foundation

/// Outro aparelho na sala, do jeito que o jogo o enxerga. Cada transporte
/// guarda por dentro a ligação com o tipo da Apple (MCPeerID ou GKPlayer).
struct Peer: Hashable, Sendable {
    let id: String
    let name: String
}

/// O que um transporte conta para a sala (MultipeerManager), sempre na main queue.
enum TransportEvent {
    /// Rede local: apareceu uma sala por perto.
    case roomFound(Peer, hostName: String)
    case roomLost(Peer)
    /// Internet: todos entraram e já se sabe quem manda. `host` é nil quando é este aparelho.
    case roomReady(host: Peer?)
    case connected(Peer)
    case disconnected(Peer)
    case received(Data, from: Peer)
    case failed(String)
    /// O jogador fechou a tela de convite sem jogar.
    case cancelled
    /// Este aparelho aceitou o convite de um amigo e precisa abrir a sala online.
    case invited
}

/// Como os bytes vão de um aparelho ao outro. As regras da sala (quem manda, chat,
/// lista de jogadores) ficam no MultipeerManager e valem para qualquer transporte.
@MainActor
protocol RoomTransport: AnyObject {
    var onEvent: ((TransportEvent) -> Void)? { get set }
    func send(_ data: Data, to peers: [Peer], reliable: Bool) throws
    /// Sai da sala. Depois disto, nada da sala antiga chega em `onEvent`.
    func stop()
}

/// Aparelhos na mesma rede: um anuncia a sala, os outros procuram.
@MainActor
protocol NearbyTransport: RoomTransport {
    func host(name: String)
    func browse(name: String)
    func join(_ peer: Peer)
    /// Convidado: larga a conexão que caiu ou travou e prepara outra para o próximo `join`.
    /// Nada da antiga chega mais em `onEvent`.
    func resetConnection()
    /// Anfitrião: para de anunciar a sala (e volta). Quem já entrou continua conectado.
    func pauseHosting()
    func resumeHosting()
    /// Convidado que assume a sala: passa a anunciá-la sem largar quem já está conectado.
    func takeOverHosting(name: String)
    /// Como `stop`, mas dá tempo de o último pacote chegar aos outros.
    func stopAfterSending()
    func pauseBrowsing()
    func resumeBrowsing()
}

/// Jogo pela internet: um serviço cuida do convite e junta os jogadores.
@MainActor
protocol OnlineTransport: RoomTransport {
    /// Nome público do jogador no serviço.
    var playerName: String { get }
    /// Falso quando os responsáveis restringiram a comunicação neste aparelho.
    var allowsChat: Bool { get }
    /// Identifica o jogador sem abrir tela. Chamado uma vez, na abertura do app.
    func prepare()
    /// Abre a tela de convite, ou entra pelo convite que acabou de ser aceito.
    func openRoom()
}

/// Sem um Wi-Fi em comum, o iOS derruba a conexão direta que fica parada, e há jogos em
/// que ninguém manda nada por muitos segundos. Uma batida pequena mantém a conexão viva.
enum KeepAlive {
    static let interval: Duration = .seconds(1)
    /// Não é um pacote do jogo: versões anteriores do app não conseguem ler e ignoram.
    static let beat = Data([0])
}
