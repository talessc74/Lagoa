import Foundation
@preconcurrency import MultipeerConnectivity

/// Sala na rede local, com o Multipeer Connectivity da Apple.
@MainActor
final class MultipeerTransport: NSObject, NearbyTransport {
    /// Precisa bater com `_lagoagame._tcp` em `NSBonjourServices` no Info.plist.
    static let serviceType = "lagoagame"
    private static let inviteTimeout: TimeInterval = 15
    /// Folga entre conectar e parar de procurar: a conexão direta ainda está se firmando,
    /// e as duas usam o mesmo rádio.
    private static let browsingTail: Duration = .seconds(5)

    /// Desconectar logo depois de enviar pode perder o pacote.
    private static let farewellTime: Duration = .seconds(1)

    var onEvent: ((TransportEvent) -> Void)?

    private var session: MCSession?
    private var advertiser: MCNearbyServiceAdvertiser?
    private var browser: MCNearbyServiceBrowser?
    private var peers: [MCPeerID: Peer] = [:]
    private var pulses: [MCPeerID: LinkPulse] = [:]
    private var heartbeat: Task<Void, Never>?
    private var pausingBrowser: Task<Void, Never>?

    func host(name: String) {
        startAdvertising(as: openSession(name: name), name: name)
    }

    func takeOverHosting(name: String) {
        guard let session else { return }
        pausingBrowser?.cancel()
        browser?.stopBrowsingForPeers()
        browser = nil
        startAdvertising(as: session.myPeerID, name: name)
    }

    private func startAdvertising(as peer: MCPeerID, name: String) {
        let advertiser = MCNearbyServiceAdvertiser(
            peer: peer,
            discoveryInfo: ["host": name],
            serviceType: Self.serviceType
        )
        advertiser.delegate = self
        advertiser.startAdvertisingPeer()
        self.advertiser = advertiser
    }

    func browse(name: String) {
        let peer = openSession(name: name)
        let browser = MCNearbyServiceBrowser(peer: peer, serviceType: Self.serviceType)
        browser.delegate = self
        browser.startBrowsingForPeers()
        self.browser = browser
    }

    func join(_ peer: Peer) {
        guard let browser, let session, let peerID = peerID(for: peer) else { return }
        browser.invitePeer(peerID, to: session, withContext: nil, timeout: Self.inviteTimeout)
    }

    func resetConnection() {
        guard let old = session else { return }
        pulses = [:]
        startSession(as: old.myPeerID)
        old.disconnect()
    }

    func pauseHosting() { advertiser?.stopAdvertisingPeer() }

    func resumeHosting() { advertiser?.startAdvertisingPeer() }

    func pauseBrowsing() {
        pausingBrowser?.cancel()
        pausingBrowser = Task { [weak self] in
            try? await Task.sleep(for: Self.browsingTail)
            guard !Task.isCancelled else { return }
            self?.browser?.stopBrowsingForPeers()
        }
    }

    /// Recomeça a procura do zero, para achar de novo uma sala que já tinha aparecido.
    func resumeBrowsing() {
        pausingBrowser?.cancel()
        browser?.stopBrowsingForPeers()
        browser?.startBrowsingForPeers()
    }

    func send(_ data: Data, to peers: [Peer], reliable: Bool) throws {
        try session?.send(data, toPeers: peers.compactMap(peerID(for:)), with: reliable ? .reliable : .unreliable)
    }

    func stop() {
        heartbeat?.cancel()
        heartbeat = nil
        pausingBrowser?.cancel()
        advertiser?.stopAdvertisingPeer()
        browser?.stopBrowsingForPeers()
        session?.disconnect()
        advertiser = nil
        browser = nil
        session = nil
        peers = [:]
        pulses = [:]
    }

    func stopAfterSending() {
        let old = session
        // Sem a sessão guardada, nada da sala antiga chega mais em `onEvent`.
        session = nil
        stop()
        Task {
            try? await Task.sleep(for: Self.farewellTime)
            old?.disconnect()
        }
    }

    // MARK: - Internos

    private func openSession(name: String) -> MCPeerID {
        let peer = PeerIdentityStore.peerID(for: name)
        startSession(as: peer)
        return peer
    }

    private func startSession(as peer: MCPeerID) {
        let session = MCSession(peer: peer, securityIdentity: nil, encryptionPreference: .required)
        session.delegate = self
        self.session = session
    }

    /// Manda uma batida por segundo enquanto houver alguém conectado e conta como está o sinal.
    private func startHeartbeat() {
        heartbeat?.cancel()
        heartbeat = Task { [weak self] in
            while !Task.isCancelled {
                guard let session = self?.session, !session.connectedPeers.isEmpty else { return }
                // Uma batida perdida não faz falta: outra sai em um segundo.
                let ask = KeepAlive.ask(now: ProcessInfo.processInfo.systemUptime)
                try? session.send(ask, toPeers: session.connectedPeers, with: .unreliable)
                self?.reportPulses()
                try? await Task.sleep(for: KeepAlive.interval)
            }
        }
    }

    private func reportPulses() {
        for (peerID, old) in pulses {
            var pulse = old
            pulse.beat()
            pulses[peerID] = pulse
            onEvent?(.pulse(peer(for: peerID), pulse))
        }
    }

    /// Só quem conhece a batida de ida e volta tem o sinal medido.
    private func heard(_ beat: KeepAlive.Beat, from peerID: MCPeerID) {
        var pulse = pulses[peerID] ?? LinkPulse()
        pulse.heard()
        if case .reply(let roundTrip) = beat { pulse.measured(roundTrip) }
        pulses[peerID] = pulse
    }

    /// O mesmo MCPeerID vira sempre o mesmo Peer. Dois aparelhos podem ter o mesmo
    /// nome, então o nome não serve de id.
    private func peer(for peerID: MCPeerID) -> Peer {
        if let known = peers[peerID] { return known }
        let peer = Peer(id: UUID().uuidString, name: peerID.displayName)
        peers[peerID] = peer
        return peer
    }

    private func peerID(for peer: Peer) -> MCPeerID? {
        peers.first { $0.value == peer }?.key
    }

    private func handleInvitation(reply: (Bool, MCSession?) -> Void) {
        guard let session, session.connectedPeers.count < MultipeerManager.maxPlayers - 1 else {
            reply(false, nil)
            return
        }
        reply(true, session)
    }

    private static func networkErrorText(_ error: Error) -> String {
        "Rede local indisponível. Confira se o Wi-Fi está ligado e se o app tem permissão de Rede Local em Ajustes. (\(error.localizedDescription))"
    }
}

// MARK: - Delegates
// O MultipeerConnectivity chama os delegates em filas próprias. Tudo é levado
// para a main queue em ordem de chegada antes de tocar no estado.

extension MultipeerTransport: MCSessionDelegate {
    nonisolated func session(_ session: MCSession, peer peerID: MCPeerID, didChange state: MCSessionState) {
        DispatchQueue.main.async {
            MainActor.assumeIsolated {
                guard session === self.session else { return }
                switch state {
                case .connected:
                    self.startHeartbeat()
                    self.onEvent?(.connected(self.peer(for: peerID)))
                case .notConnected:
                    // Fim atrasado da conexão velha de quem já voltou por uma nova.
                    guard !session.connectedPeers.contains(peerID) else { return }
                    self.pulses[peerID] = nil
                    self.onEvent?(.disconnected(self.peer(for: peerID)))
                case .connecting: break
                @unknown default: break
                }
            }
        }
    }

    nonisolated func session(_ session: MCSession, didReceive data: Data, fromPeer peerID: MCPeerID) {
        if let beat = KeepAlive.read(data, now: ProcessInfo.processInfo.systemUptime) {
            guard beat != .old else { return }
            // Responde daqui mesmo: a medida é da rede, não da tela ocupada.
            if case .ask(let reply) = beat { try? session.send(reply, toPeers: [peerID], with: .unreliable) }
            DispatchQueue.main.async {
                MainActor.assumeIsolated {
                    guard session === self.session else { return }
                    self.heard(beat, from: peerID)
                }
            }
            return
        }
        DispatchQueue.main.async {
            MainActor.assumeIsolated {
                guard session === self.session else { return }
                self.pulses[peerID]?.heard()
                self.onEvent?(.received(data, from: self.peer(for: peerID)))
            }
        }
    }

    nonisolated func session(_ session: MCSession, didReceive stream: InputStream, withName streamName: String, fromPeer peerID: MCPeerID) {
        stream.close()
    }

    nonisolated func session(_ session: MCSession, didStartReceivingResourceWithName resourceName: String, fromPeer peerID: MCPeerID, with progress: Progress) {}

    nonisolated func session(_ session: MCSession, didFinishReceivingResourceWithName resourceName: String, fromPeer peerID: MCPeerID, at localURL: URL?, withError error: Error?) {}
}

extension MultipeerTransport: MCNearbyServiceAdvertiserDelegate {
    nonisolated func advertiser(_ advertiser: MCNearbyServiceAdvertiser, didReceiveInvitationFromPeer peerID: MCPeerID, withContext context: Data?, invitationHandler: @escaping (Bool, MCSession?) -> Void) {
        DispatchQueue.main.async {
            MainActor.assumeIsolated {
                guard advertiser === self.advertiser else {
                    invitationHandler(false, nil)
                    return
                }
                self.handleInvitation(reply: invitationHandler)
            }
        }
    }

    nonisolated func advertiser(_ advertiser: MCNearbyServiceAdvertiser, didNotStartAdvertisingPeer error: Error) {
        DispatchQueue.main.async {
            MainActor.assumeIsolated {
                guard advertiser === self.advertiser else { return }
                self.onEvent?(.failed(Self.networkErrorText(error)))
            }
        }
    }
}

extension MultipeerTransport: MCNearbyServiceBrowserDelegate {
    nonisolated func browser(_ browser: MCNearbyServiceBrowser, foundPeer peerID: MCPeerID, withDiscoveryInfo info: [String: String]?) {
        let hostName = info?["host"] ?? peerID.displayName
        DispatchQueue.main.async {
            MainActor.assumeIsolated {
                guard browser === self.browser else { return }
                self.onEvent?(.roomFound(self.peer(for: peerID), hostName: hostName))
            }
        }
    }

    nonisolated func browser(_ browser: MCNearbyServiceBrowser, lostPeer peerID: MCPeerID) {
        DispatchQueue.main.async {
            MainActor.assumeIsolated {
                guard browser === self.browser else { return }
                self.onEvent?(.roomLost(self.peer(for: peerID)))
            }
        }
    }

    nonisolated func browser(_ browser: MCNearbyServiceBrowser, didNotStartBrowsingForPeers error: Error) {
        DispatchQueue.main.async {
            MainActor.assumeIsolated {
                guard browser === self.browser else { return }
                self.onEvent?(.failed(Self.networkErrorText(error)))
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
