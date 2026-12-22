import Foundation
@preconcurrency import MultipeerConnectivity
import Observation

/// Conecta até 4 aparelhos na mesma rede local, no modelo host-authoritative:
/// o host anuncia a sala, guarda a lista de jogadores e retransmite o chat;
/// os clientes procuram, entram, se apresentam (`hello`) e conversam só com o host.
@MainActor
@Observable
final class MultipeerManager: NSObject {

    enum Role: Equatable {
        case idle
        case host
        case client
    }

    enum Status: Equatable {
        case idle
        case hosting
        case browsing
        case connecting(hostName: String)
        case connected(hostName: String)
        case failed(String)
    }

    struct Room: Identifiable, Hashable {
        let peerID: MCPeerID
        let hostName: String
        var id: MCPeerID { peerID }
    }

    /// Precisa bater com `_lagoagame._tcp` em `NSBonjourServices` no Info.plist.
    static let serviceType = "lagoagame"
    /// Host + 3 clientes.
    static let maxPlayers = 4
    nonisolated static let maxNameLength = 20
    private static let inviteTimeout: TimeInterval = 15

    // MARK: Estado observado pelas telas

    private(set) var role: Role = .idle
    private(set) var status: Status = .idle
    private(set) var connectedPeers: [MCPeerID] = []
    private(set) var discoveredRooms: [Room] = []
    private(set) var messages: [ChatMessage] = []
    private(set) var localName = ""
    private(set) var localColorHex = FrogColor.esmeralda.hex
    /// Id deste jogador na partida. Muda a cada abertura do app.
    let localPlayerId = UUID().uuidString
    /// Quem está na sala, com o jogador local primeiro no host.
    /// No cliente, vem da última foto (`stateUpdate`) do host.
    private(set) var roster: [PlayerState] = []

    /// Pacotes de jogo (pulo, estado, início) para o MatchController.
    @ObservationIgnored var onGamePacket: ((NetworkPacket, MCPeerID) -> Void)?
    /// Host: a lista de jogadores mudou (entrou, saiu, se apresentou).
    @ObservationIgnored var onRosterChanged: (() -> Void)?
    /// A sala acabou para este aparelho (saiu, ou o host sumiu).
    @ObservationIgnored var onRoomClosed: (() -> Void)?

    /// Host: id de jogador de cada cliente, vindo do `hello`.
    @ObservationIgnored private var peerPlayers: [MCPeerID: PlayerState] = [:]

    // MARK: Multipeer

    @ObservationIgnored private var myPeerID: MCPeerID?
    @ObservationIgnored private var session: MCSession?
    @ObservationIgnored private var advertiser: MCNearbyServiceAdvertiser?
    @ObservationIgnored private var browser: MCNearbyServiceBrowser?
    @ObservationIgnored private var hostPeerID: MCPeerID?

    var isInRoom: Bool {
        switch status {
        case .hosting, .connected: return true
        default: return false
        }
    }

    /// Host: o jogador que fala por este aparelho, se ele já se apresentou.
    func playerId(for peer: MCPeerID) -> String? {
        peerPlayers[peer]?.id
    }

    // MARK: - Ações

    func startHosting(name: String, colorHex: String) {
        leave()
        let peer = prepareSession(name: name, colorHex: colorHex)
        role = .host
        status = .hosting

        let advertiser = MCNearbyServiceAdvertiser(
            peer: peer,
            discoveryInfo: ["host": localName],
            serviceType: Self.serviceType
        )
        advertiser.delegate = self
        advertiser.startAdvertisingPeer()
        self.advertiser = advertiser
        rebuildHostRoster()
        messages.append(.system("Sala criada. Esperando os irmãos entrarem…"))
    }

    func startBrowsing(name: String, colorHex: String) {
        leave()
        let peer = prepareSession(name: name, colorHex: colorHex)
        role = .client
        status = .browsing

        let browser = MCNearbyServiceBrowser(peer: peer, serviceType: Self.serviceType)
        browser.delegate = self
        browser.startBrowsingForPeers()
        self.browser = browser
    }

    func join(_ room: Room) {
        guard role == .client, let browser, let session else { return }
        hostPeerID = room.peerID
        status = .connecting(hostName: room.hostName)
        browser.invitePeer(room.peerID, to: session, withContext: nil, timeout: Self.inviteTimeout)
    }

    func leave() {
        let wasInRoom = role != .idle
        advertiser?.stopAdvertisingPeer()
        browser?.stopBrowsingForPeers()
        session?.disconnect()
        advertiser = nil
        browser = nil
        session = nil
        hostPeerID = nil
        role = .idle
        status = .idle
        connectedPeers = []
        discoveredRooms = []
        messages = []
        roster = []
        peerPlayers = [:]
        if wasInRoom { onRoomClosed?() }
    }

    func sendChat(_ rawText: String) {
        let text = rawText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty, isInRoom else { return }
        let message = ChatMessage(senderName: localName, senderColorHex: localColorHex, text: text)
        messages.append(message)
        send(.chat(message), to: connectedPeers)
    }

    /// Envia um pacote de jogo. O host manda para todos; o cliente, só para o host.
    /// `reliable` força o modo de entrega (ex.: foto de fim de partida).
    func send(_ packet: NetworkPacket, reliable: Bool? = nil) {
        let peers = Self.recipients(role: role, connected: connectedPeers, host: hostPeerID)
        send(packet, to: peers, reliable: reliable)
    }

    /// Na mesma sessão os clientes também se enxergam. O pacote de jogo de um
    /// cliente vai só para o host, para não contar segredos (onde se escondeu)
    /// aos outros aparelhos.
    static func recipients(role: Role, connected: [MCPeerID], host: MCPeerID?) -> [MCPeerID] {
        role == .client ? connected.filter { $0 == host } : connected
    }

    /// Host: envia um pacote só para o aparelho deste jogador.
    func send(_ packet: NetworkPacket, toPlayer playerId: String) {
        guard role == .host, let peer = peerPlayers.first(where: { $0.value.id == playerId })?.key else { return }
        send(packet, to: [peer])
    }

    /// Cliente: atualiza a lista de jogadores a partir da foto do host.
    func updateRoster(from snapshot: MatchSnapshot) {
        updateRoster(from: snapshot.players)
    }

    func updateRoster(from players: [PlayerState]) {
        guard role == .client else { return }
        roster = players.map {
            PlayerState(id: $0.id, name: $0.name, colorHex: $0.colorHex)
        }
    }

    // MARK: - Internos

    private func prepareSession(name: String, colorHex: String) -> MCPeerID {
        let cleanName = Self.sanitizedName(name)
        localName = cleanName
        localColorHex = colorHex

        let peer = PeerIdentityStore.peerID(for: cleanName)
        myPeerID = peer
        let session = MCSession(peer: peer, securityIdentity: nil, encryptionPreference: .required)
        session.delegate = self
        self.session = session
        return peer
    }

    private func send(_ packet: NetworkPacket, to peers: [MCPeerID], reliable: Bool? = nil) {
        guard let session, !peers.isEmpty else { return }
        do {
            let data = try packet.encoded()
            let isReliable = reliable ?? packet.requiresReliableDelivery
            try session.send(data, toPeers: peers, with: isReliable ? .reliable : .unreliable)
        } catch {
            messages.append(.system("Não consegui enviar: \(error.localizedDescription)"))
        }
    }

    private func handlePeer(_ peer: MCPeerID, changedTo state: MCSessionState) {
        switch state {
        case .connected:
            guard !connectedPeers.contains(peer) else { return }
            connectedPeers.append(peer)
            if role == .client, peer == hostPeerID {
                status = .connected(hostName: peer.displayName)
                browser?.stopBrowsingForPeers()
                roster = [PlayerState(id: localPlayerId, name: localName, colorHex: localColorHex)]
                send(.hello(playerId: localPlayerId, colorHex: localColorHex), to: [peer])
            }
            if role == .host {
                announce("\(peer.displayName) entrou na sala")
            }
        case .notConnected:
            let wasConnected = connectedPeers.contains(peer)
            connectedPeers.removeAll { $0 == peer }
            if role == .client, peer == hostPeerID {
                hostPeerID = nil
                status = wasConnected
                    ? .failed("A sala foi fechada ou a conexão caiu.")
                    : .failed("Não deu para entrar na sala. Tente de novo.")
                roster = []
                browser?.startBrowsingForPeers()
                if wasConnected { onRoomClosed?() }
            } else if role == .host, wasConnected {
                peerPlayers[peer] = nil
                rebuildHostRoster()
                announce("\(peer.displayName) saiu da sala")
            }
        case .connecting:
            break
        @unknown default:
            break
        }
    }

    /// Mensagem de sistema criada pelo host e repassada a todos.
    private func announce(_ text: String) {
        let message = ChatMessage.system(text)
        messages.append(message)
        send(.chat(message), to: connectedPeers)
    }

    private func handleData(_ data: Data, from peer: MCPeerID) {
        guard let packet = try? NetworkPacket.decode(data) else { return }
        let localIsHost = role == .host
        guard packet.isAccepted(localIsHost: localIsHost, senderIsHost: peer == hostPeerID) else { return }

        switch packet {
        case .chat(let incoming):
            if localIsHost {
                // O host assina a mensagem com o nome real do aparelho e não deixa
                // cliente se passar por evento do sistema.
                let message = ChatMessage(
                    id: incoming.id,
                    senderName: peer.displayName,
                    senderColorHex: incoming.senderColorHex,
                    text: incoming.text,
                    timestamp: incoming.timestamp
                )
                messages.append(message)
                send(.chat(message), to: connectedPeers.filter { $0 != peer })
            } else {
                let message = ChatMessage(
                    id: incoming.id,
                    senderName: incoming.senderName,
                    senderColorHex: incoming.senderColorHex,
                    text: incoming.text,
                    isSystemEvent: incoming.isSystemEvent,
                    timestamp: incoming.timestamp
                )
                messages.append(message)
            }
        case .hello(let playerId, let colorHex):
            registerPlayer(peer: peer, playerId: playerId, colorHex: colorHex)
        case .stateUpdate(let snapshot):
            updateRoster(from: snapshot)
            onGamePacket?(packet, peer)
        case .battleState(let snapshot):
            updateRoster(from: MatchSnapshot.lobby(matchId: snapshot.matchId, sequence: snapshot.sequence, players: snapshot.players))
            onGamePacket?(packet, peer)
        case .memoryState(let snapshot):
            updateRoster(from: snapshot.players)
            onGamePacket?(packet, peer)
        case .quizState(let snapshot):
            updateRoster(from: snapshot.players)
            onGamePacket?(packet, peer)
        case .danceState(let snapshot):
            updateRoster(from: snapshot.players)
            onGamePacket?(packet, peer)
        case .raceState(let snapshot):
            updateRoster(from: snapshot.players)
            onGamePacket?(packet, peer)
        case .tagState(let snapshot):
            updateRoster(from: snapshot.state.players)
            onGamePacket?(packet, peer)
        case .hideSeekState(let snapshot):
            updateRoster(from: snapshot.players)
            onGamePacket?(packet, peer)
        case .dragonflyState(let snapshot):
            updateRoster(from: snapshot.players)
            onGamePacket?(packet, peer)
        case .playerJump, .startGame, .battleMove, .memoryFlip, .quizJump, .danceHop, .raceJump, .tagMove, .hideSeekMove, .dragonflyTongue:
            onGamePacket?(packet, peer)
        }
    }

    /// Host: o cliente disse quem é. O nome vem do próprio aparelho conectado
    /// (o mesmo que assina o chat) e a cor precisa ser uma das do jogo.
    private func registerPlayer(peer: MCPeerID, playerId: String, colorHex: String) {
        guard role == .host, PlayerID.isValid(playerId) else { return }
        let takenByOther = playerId == localPlayerId
            || peerPlayers.contains { $0.key != peer && $0.value.id == playerId }
        // Um aparelho não troca de id no meio da sala.
        guard !takenByOther, peerPlayers[peer] == nil || peerPlayers[peer]?.id == playerId else { return }
        peerPlayers[peer] = PlayerState(
            id: playerId,
            name: Self.sanitizedName(peer.displayName),
            colorHex: FrogColor.validatedHex(colorHex)
        )
        rebuildHostRoster()
    }

    /// Host: ele mesmo primeiro, depois os clientes na ordem em que entraram.
    private func rebuildHostRoster() {
        guard role == .host else { return }
        let me = PlayerState(id: localPlayerId, name: localName, colorHex: localColorHex)
        roster = [me] + connectedPeers.compactMap { peerPlayers[$0] }
        onRosterChanged?()
    }

    private func handleInvitation(from peer: MCPeerID, reply: @escaping (Bool, MCSession?) -> Void) {
        let hasRoom = connectedPeers.count < Self.maxPlayers - 1
        guard role == .host, hasRoom, let session else {
            reply(false, nil)
            return
        }
        reply(true, session)
    }

    nonisolated static func sanitizedName(_ name: String) -> String {
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        let clipped = String(trimmed.prefix(maxNameLength))
        return clipped.isEmpty ? "Sapo" : clipped
    }

    private static func networkErrorText(_ error: Error) -> String {
        "Rede local indisponível. Confira se o Wi-Fi está ligado e se o app tem permissão de Rede Local em Ajustes. (\(error.localizedDescription))"
    }
}

// MARK: - Delegates
// O MultipeerConnectivity chama os delegates em filas próprias. Tudo é levado
// para a main queue em ordem de chegada antes de tocar no estado.

extension MultipeerManager: MCSessionDelegate {
    nonisolated func session(_ session: MCSession, peer peerID: MCPeerID, didChange state: MCSessionState) {
        DispatchQueue.main.async {
            MainActor.assumeIsolated {
                guard session === self.session else { return }
                self.handlePeer(peerID, changedTo: state)
            }
        }
    }

    nonisolated func session(_ session: MCSession, didReceive data: Data, fromPeer peerID: MCPeerID) {
        DispatchQueue.main.async {
            MainActor.assumeIsolated {
                guard session === self.session else { return }
                self.handleData(data, from: peerID)
            }
        }
    }

    nonisolated func session(_ session: MCSession, didReceive stream: InputStream, withName streamName: String, fromPeer peerID: MCPeerID) {
        stream.close()
    }

    nonisolated func session(_ session: MCSession, didStartReceivingResourceWithName resourceName: String, fromPeer peerID: MCPeerID, with progress: Progress) {}

    nonisolated func session(_ session: MCSession, didFinishReceivingResourceWithName resourceName: String, fromPeer peerID: MCPeerID, at localURL: URL?, withError error: Error?) {}
}

extension MultipeerManager: MCNearbyServiceAdvertiserDelegate {
    nonisolated func advertiser(_ advertiser: MCNearbyServiceAdvertiser, didReceiveInvitationFromPeer peerID: MCPeerID, withContext context: Data?, invitationHandler: @escaping (Bool, MCSession?) -> Void) {
        DispatchQueue.main.async {
            MainActor.assumeIsolated {
                self.handleInvitation(from: peerID, reply: invitationHandler)
            }
        }
    }

    nonisolated func advertiser(_ advertiser: MCNearbyServiceAdvertiser, didNotStartAdvertisingPeer error: Error) {
        DispatchQueue.main.async {
            MainActor.assumeIsolated {
                self.status = .failed(Self.networkErrorText(error))
            }
        }
    }
}

extension MultipeerManager: MCNearbyServiceBrowserDelegate {
    nonisolated func browser(_ browser: MCNearbyServiceBrowser, foundPeer peerID: MCPeerID, withDiscoveryInfo info: [String: String]?) {
        let hostName = info?["host"] ?? peerID.displayName
        DispatchQueue.main.async {
            MainActor.assumeIsolated {
                guard !self.discoveredRooms.contains(where: { $0.peerID == peerID }) else { return }
                self.discoveredRooms.append(Room(peerID: peerID, hostName: hostName))
            }
        }
    }

    nonisolated func browser(_ browser: MCNearbyServiceBrowser, lostPeer peerID: MCPeerID) {
        DispatchQueue.main.async {
            MainActor.assumeIsolated {
                self.discoveredRooms.removeAll { $0.peerID == peerID }
            }
        }
    }

    nonisolated func browser(_ browser: MCNearbyServiceBrowser, didNotStartBrowsingForPeers error: Error) {
        DispatchQueue.main.async {
            MainActor.assumeIsolated {
                self.status = .failed(Self.networkErrorText(error))
            }
        }
    }
}

// MARK: - Identidade estável do aparelho

/// A Apple recomenda reaproveitar o mesmo MCPeerID entre execuções; criar um novo
/// a cada vez faz o aparelho aparecer duplicado para os outros.
enum PeerIdentityStore {
    private static let nameKey = "multipeer.peerName"
    private static let dataKey = "multipeer.peerID"

    static func peerID(for name: String, defaults: UserDefaults = .standard) -> MCPeerID {
        if defaults.string(forKey: nameKey) == name,
           let data = defaults.data(forKey: dataKey),
           let saved = try? NSKeyedUnarchiver.unarchivedObject(ofClass: MCPeerID.self, from: data) {
            return saved
        }
        let peer = MCPeerID(displayName: name)
        if let data = try? NSKeyedArchiver.archivedData(withRootObject: peer, requiringSecureCoding: true) {
            defaults.set(name, forKey: nameKey)
            defaults.set(data, forKey: dataKey)
        }
        return peer
    }
}
