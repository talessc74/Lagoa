import Foundation
import Observation

/// A sala de até 4 aparelhos, no modelo host-authoritative: o host guarda a lista de
/// jogadores e retransmite o chat; os clientes entram, se apresentam (`hello`) e
/// conversam só com o host.
///
/// Quem leva os bytes é um `RoomTransport`: `MultipeerTransport` na rede local ou
/// `GameCenterTransport` pela internet. As regras daqui valem para os dois.
@MainActor
@Observable
final class MultipeerManager {

    enum Role: Equatable {
        case idle
        case host
        case client
    }

    enum Status: Equatable {
        case idle
        case hosting
        case browsing
        /// Internet: convidando e esperando todos entrarem.
        case gathering
        case connecting(hostName: String)
        case connected(hostName: String)
        case failed(String)
    }

    struct Room: Identifiable, Hashable {
        let peer: Peer
        let hostName: String
        var id: Peer { peer }
    }

    /// Host + 3 clientes.
    static let maxPlayers = 4
    nonisolated static let maxNameLength = 20
    /// Quanto tempo o balão com o emoji fica sobre o sapo.
    static let reactionDuration: Duration = .seconds(3)
    /// Espera entre dois emojis do mesmo jogador.
    static let reactionCooldown: TimeInterval = 0.5
    /// O host aceita um pouco menos, porque a rede pode juntar dois envios.
    static let hostReactionCooldown: TimeInterval = 0.25

    // MARK: Estado observado pelas telas

    private(set) var role: Role = .idle
    private(set) var status: Status = .idle
    private(set) var connectedPeers: [Peer] = []
    private(set) var discoveredRooms: [Room] = []
    private(set) var messages: [ChatMessage] = []
    /// Emojis na tela agora, no máximo um por jogador.
    private(set) var reactions: [ChatMessage] = []
    private(set) var localName = ""
    private(set) var localColorHex = FrogColor.esmeralda.hex
    private(set) var localAccessory: FrogAccessory?
    /// Id deste jogador na partida. Muda a cada abertura do app.
    let localPlayerId = UUID().uuidString
    /// Quem está na sala, com o jogador local primeiro no host.
    /// No cliente, vem da última foto (`stateUpdate`) do host.
    private(set) var roster: [PlayerState] = []

    /// Pacotes de jogo (pulo, estado, início) para o MatchController.
    @ObservationIgnored var onGamePacket: ((NetworkPacket, Peer) -> Void)?
    /// Host: a lista de jogadores mudou (entrou, saiu, se apresentou).
    @ObservationIgnored var onRosterChanged: (() -> Void)?
    /// A sala acabou para este aparelho (saiu, ou o host sumiu).
    @ObservationIgnored var onRoomClosed: (() -> Void)?

    /// Host: id de jogador de cada cliente, vindo do `hello`.
    @ObservationIgnored private var peerPlayers: [Peer: PlayerState] = [:]
    /// Quando cada jogador mandou o último emoji.
    @ObservationIgnored private var lastReactionAt: [String: Date] = [:]

    /// A sala de agora (ou a última) é pela internet.
    private(set) var isOnline = false
    /// Um convite online foi aceito; a tela inicial chama `startOnline`.
    private(set) var hasInvite = false

    // MARK: Transporte

    @ObservationIgnored private let nearby: NearbyTransport
    /// Nil enquanto o jogo online estiver desligado (`FeatureFlags.onlinePlay`).
    @ObservationIgnored private let online: OnlineTransport?
    @ObservationIgnored private var hostPeer: Peer?

    init(nearby: NearbyTransport? = nil, online: OnlineTransport? = nil) {
        self.nearby = nearby ?? MultipeerTransport()
        self.online = online
        self.nearby.onEvent = { [weak self] in self?.handle($0, online: false) }
        online?.onEvent = { [weak self] in self?.handle($0, online: true) }
        online?.prepare()
    }

    private var transport: RoomTransport? { isOnline ? online : nearby }

    /// Mostra ou esconde o botão "Jogar online".
    var canPlayOnline: Bool { online != nil }

    /// Na rede local todos estão em casa. Na internet, vale a restrição do aparelho.
    var isChatAllowed: Bool { !isOnline || online?.allowsChat == true }

    var isInRoom: Bool {
        switch status {
        case .hosting, .connected: return true
        default: return false
        }
    }

    /// Host: o jogador que fala por este aparelho, se ele já se apresentou.
    func playerId(for peer: Peer) -> String? {
        peerPlayers[peer]?.id
    }

    // MARK: - Ações

    func startHosting(name: String, colorHex: String, accessory: FrogAccessory? = nil) {
        leave()
        setIdentity(name: name, colorHex: colorHex, accessory: accessory)
        role = .host
        status = .hosting
        nearby.host(name: localName)
        rebuildHostRoster()
        messages.append(.system("Sala criada. Esperando os irmãos entrarem…"))
    }

    func startBrowsing(name: String, colorHex: String, accessory: FrogAccessory? = nil) {
        leave()
        setIdentity(name: name, colorHex: colorHex, accessory: accessory)
        role = .client
        status = .browsing
        nearby.browse(name: localName)
    }

    func join(_ room: Room) {
        guard role == .client, !isOnline else { return }
        hostPeer = room.peer
        status = .connecting(hostName: room.hostName)
        nearby.join(room.peer)
    }

    /// Internet: convida os amigos (ou entra pelo convite aceito). Quem é o anfitrião
    /// só se sabe quando todos entram; até lá este aparelho conta como cliente.
    func startOnline(colorHex: String, accessory: FrogAccessory? = nil) {
        guard let online else { return }
        let isAnsweringInvite = hasInvite
        // Com convite na mão o transporte já saiu da sala antiga; `stop` apagaria o convite.
        leave(keepingTransport: isAnsweringInvite)
        hasInvite = false
        isOnline = true
        localColorHex = colorHex
        localAccessory = accessory
        role = .client
        status = .gathering
        online.openRoom()
    }

    func leave() {
        leave(keepingTransport: false)
    }

    private func leave(keepingTransport: Bool) {
        let wasInRoom = role != .idle
        if !(keepingTransport && isOnline) { transport?.stop() }
        isOnline = false
        hostPeer = nil
        role = .idle
        status = .idle
        connectedPeers = []
        discoveredRooms = []
        messages = []
        clearReactions()
        roster = []
        peerPlayers = [:]
        if wasInRoom { onRoomClosed?() }
    }

    func sendChat(_ rawText: String) {
        let text = rawText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty, isInRoom, isChatAllowed else { return }
        let message = ChatMessage(senderName: localName, senderColorHex: localColorHex, text: text)
        messages.append(message)
        send(.chat(message), to: connectedPeers)
    }

    /// Emoji rápido: entra na conversa e aparece sobre o sapo em todos os aparelhos.
    func sendReaction(_ emoji: QuickEmoji, now: Date = Date()) {
        guard isInRoom, isChatAllowed,
              canReact(localPlayerId, after: Self.reactionCooldown, now: now) else { return }
        let message = ChatMessage(
            senderName: localName, senderColorHex: localColorHex, text: "",
            reaction: emoji, senderId: localPlayerId
        )
        receive(message)
        send(.chat(message), to: connectedPeers)
    }

    /// Envia um pacote de jogo. O host manda para todos; o cliente, só para o host.
    /// `reliable` força o modo de entrega (ex.: foto de fim de partida).
    func send(_ packet: NetworkPacket, reliable: Bool? = nil) {
        let peers = Self.recipients(role: role, connected: connectedPeers, host: hostPeer)
        send(packet, to: peers, reliable: reliable)
    }

    /// Na mesma sessão os clientes também se enxergam. O pacote de jogo de um
    /// cliente vai só para o host, para não contar segredos (onde se escondeu)
    /// aos outros aparelhos.
    static func recipients(role: Role, connected: [Peer], host: Peer?) -> [Peer] {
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
        roster = players.map(\.identity)
    }

    // MARK: - Internos

    private func setIdentity(name: String, colorHex: String, accessory: FrogAccessory?) {
        localName = Self.sanitizedName(name)
        localColorHex = colorHex
        localAccessory = accessory
    }

    private func handle(_ event: TransportEvent, online fromOnline: Bool) {
        if case .invited = event {
            hasInvite = true
            return
        }
        // O transporte que não está em uso não mexe na sala do outro.
        guard fromOnline == isOnline, role != .idle else { return }
        switch event {
        case .roomFound(let peer, let hostName):
            guard !discoveredRooms.contains(where: { $0.peer == peer }) else { return }
            discoveredRooms.append(Room(peer: peer, hostName: hostName))
        case .roomLost(let peer):
            discoveredRooms.removeAll { $0.peer == peer }
        case .roomReady(let host):
            onlineRoomReady(host: host)
        case .connected(let peer):
            peerConnected(peer)
        case .disconnected(let peer):
            peerDisconnected(peer)
        case .received(let data, let peer):
            handleData(data, from: peer)
        case .failed(let reason):
            if isOnline { closeOnlineRoom(reason) } else { status = .failed(reason) }
        case .cancelled:
            leave()
        case .invited:
            break
        }
    }

    private func onlineRoomReady(host: Peer?) {
        // O nome do Game Center é o que os outros já veem.
        localName = Self.sanitizedName(online?.playerName ?? "")
        if let host {
            hostPeer = host
        } else {
            role = .host
            status = .hosting
            rebuildHostRoster()
        }
    }

    /// Na internet não há sala por perto para voltar a procurar: mostra o motivo e
    /// espera o jogador voltar para a tela inicial.
    private func closeOnlineRoom(_ reason: String) {
        let wasInRoom = isInRoom
        online?.stop()
        hostPeer = nil
        role = .client
        status = .failed(reason)
        connectedPeers = []
        peerPlayers = [:]
        clearReactions()
        roster = []
        if wasInRoom { onRoomClosed?() }
    }

    private func send(_ packet: NetworkPacket, to peers: [Peer], reliable: Bool? = nil) {
        guard let transport, !peers.isEmpty else { return }
        do {
            let data = try packet.encoded()
            let isReliable = reliable ?? packet.requiresReliableDelivery
            try transport.send(data, to: peers, reliable: isReliable)
        } catch {
            messages.append(.system("Não consegui enviar: \(error.localizedDescription)"))
        }
    }

    private func peerConnected(_ peer: Peer) {
        guard !connectedPeers.contains(peer) else { return }
        connectedPeers.append(peer)
        if role == .client, peer == hostPeer {
            status = .connected(hostName: peer.name)
            if !isOnline { nearby.pauseBrowsing() }
            roster = [localPlayer]
            send(.hello(playerId: localPlayerId, colorHex: localColorHex, accessory: localAccessory), to: [peer])
        }
        if role == .host {
            announce("\(peer.name) entrou na sala")
        }
    }

    private func peerDisconnected(_ peer: Peer) {
        let wasConnected = connectedPeers.contains(peer)
        connectedPeers.removeAll { $0 == peer }
        if role == .client, peer == hostPeer {
            let reason = wasConnected
                ? "A sala foi fechada ou a conexão caiu."
                : "Não deu para entrar na sala. Tente de novo."
            if isOnline {
                closeOnlineRoom(reason)
                return
            }
            hostPeer = nil
            status = .failed(reason)
            roster = []
            nearby.resumeBrowsing()
            if wasConnected { onRoomClosed?() }
        } else if role == .host, wasConnected {
            peerPlayers[peer] = nil
            rebuildHostRoster()
            announce("\(peer.name) saiu da sala")
        }
    }

    /// Mensagem de sistema criada pelo host e repassada a todos.
    func announce(_ text: String) {
        let message = ChatMessage.system(text)
        messages.append(message)
        send(.chat(message), to: connectedPeers)
    }

    /// Põe a mensagem na conversa e, se for um emoji, no balão do sapo.
    private func receive(_ message: ChatMessage) {
        messages.append(message)
        guard message.reaction != nil, let senderId = message.senderId else { return }
        reactions.removeAll { $0.senderId == senderId }
        reactions.append(message)
        Task { [weak self] in
            try? await Task.sleep(for: Self.reactionDuration)
            self?.reactions.removeAll { $0.id == message.id }
        }
    }

    private func canReact(_ playerId: String, after cooldown: TimeInterval, now: Date) -> Bool {
        if let last = lastReactionAt[playerId], abs(now.timeIntervalSince(last)) < cooldown { return false }
        lastReactionAt[playerId] = now
        return true
    }

    private func clearReactions() {
        reactions = []
        lastReactionAt = [:]
    }

    private func handleData(_ data: Data, from peer: Peer) {
        guard let packet = try? NetworkPacket.decode(data) else { return }
        let localIsHost = role == .host
        guard packet.isAccepted(localIsHost: localIsHost, senderIsHost: peer == hostPeer) else { return }

        switch packet {
        case .chat(let incoming):
            if localIsHost {
                // O host assina a mensagem com o nome real do aparelho e não deixa
                // cliente se passar por evento do sistema nem pelo sapo de outro.
                let senderId = incoming.reaction == nil ? nil : playerId(for: peer)
                if incoming.reaction != nil {
                    guard let senderId, canReact(senderId, after: Self.hostReactionCooldown, now: Date()) else { return }
                }
                let message = ChatMessage(
                    id: incoming.id,
                    senderName: peer.name,
                    senderColorHex: incoming.senderColorHex,
                    text: incoming.text,
                    timestamp: incoming.timestamp,
                    reaction: incoming.reaction,
                    senderId: senderId
                )
                if isChatAllowed { receive(message) }
                send(.chat(message), to: connectedPeers.filter { $0 != peer })
            } else {
                let message = ChatMessage(
                    id: incoming.id,
                    senderName: incoming.senderName,
                    senderColorHex: incoming.senderColorHex,
                    text: incoming.text,
                    isSystemEvent: incoming.isSystemEvent,
                    timestamp: incoming.timestamp,
                    reaction: incoming.reaction,
                    senderId: incoming.senderId
                )
                if isChatAllowed || message.isSystemEvent { receive(message) }
            }
        case .hello(let playerId, let colorHex, let accessory):
            registerPlayer(peer: peer, playerId: playerId, colorHex: colorHex, accessory: accessory)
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
        case .hangmanState(let snapshot):
            updateRoster(from: snapshot.players)
            onGamePacket?(packet, peer)
        case .playerJump, .startGame, .battleMove, .memoryFlip, .quizJump, .quizReady, .roomState, .roomMove, .danceHop, .raceJump, .tagMove, .hideSeekMove, .dragonflyTongue, .hangmanMove:
            onGamePacket?(packet, peer)
        }
    }

    /// Host: o cliente disse quem é. O nome vem do próprio aparelho conectado
    /// (o mesmo que assina o chat) e a cor precisa ser uma das do jogo.
    private func registerPlayer(peer: Peer, playerId: String, colorHex: String, accessory: FrogAccessory?) {
        guard role == .host, PlayerID.isValid(playerId) else { return }
        let takenByOther = playerId == localPlayerId
            || peerPlayers.contains { $0.key != peer && $0.value.id == playerId }
        // Um aparelho não troca de id no meio da sala.
        guard !takenByOther, peerPlayers[peer] == nil || peerPlayers[peer]?.id == playerId else { return }
        peerPlayers[peer] = PlayerState(
            id: playerId,
            name: Self.sanitizedName(peer.name),
            colorHex: FrogColor.validatedHex(colorHex),
            accessory: accessory
        )
        rebuildHostRoster()
    }

    private var localPlayer: PlayerState {
        PlayerState(id: localPlayerId, name: localName, colorHex: localColorHex, accessory: localAccessory)
    }

    /// Host: ele mesmo primeiro, depois os clientes na ordem em que entraram.
    private func rebuildHostRoster() {
        guard role == .host else { return }
        roster = [localPlayer] + connectedPeers.compactMap { peerPlayers[$0] }
        onRosterChanged?()
    }

    nonisolated static func sanitizedName(_ name: String) -> String {
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        let clipped = String(trimmed.prefix(maxNameLength))
        return clipped.isEmpty ? "Sapo" : clipped
    }
}
