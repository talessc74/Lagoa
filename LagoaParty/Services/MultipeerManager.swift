import Foundation
@preconcurrency import MultipeerConnectivity
import Observation

/// Conecta até 4 aparelhos na mesma rede local, no modelo host-authoritative:
/// o host anuncia a sala e retransmite o chat; os clientes procuram, entram e
/// conversam só com o host.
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

    /// Pacotes de jogo (pulo, estado, início) para o GameEngine das próximas etapas.
    @ObservationIgnored var onGamePacket: ((NetworkPacket, MCPeerID) -> Void)?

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

    /// Nomes de todos na sala, com o jogador local primeiro.
    var playerNames: [String] {
        [localName] + connectedPeers.map(\.displayName)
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
    }

    func sendChat(_ rawText: String) {
        let text = rawText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty, isInRoom else { return }
        let message = ChatMessage(senderName: localName, senderColorHex: localColorHex, text: text)
        messages.append(message)
        send(.chat(message), to: connectedPeers)
    }

    /// Envia um pacote de jogo. O host manda para todos; o cliente, só para o host.
    func send(_ packet: NetworkPacket) {
        send(packet, to: connectedPeers)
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

    private func send(_ packet: NetworkPacket, to peers: [MCPeerID]) {
        guard let session, !peers.isEmpty else { return }
        do {
            let data = try packet.encoded()
            try session.send(data, toPeers: peers, with: packet.requiresReliableDelivery ? .reliable : .unreliable)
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
                browser?.startBrowsingForPeers()
            } else if role == .host, wasConnected {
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
        case .stateUpdate, .playerJump, .startGame:
            onGamePacket?(packet, peer)
        }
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
