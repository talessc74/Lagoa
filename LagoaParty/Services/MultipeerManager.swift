import Foundation
import Observation
import os

/// A sala de até 5 aparelhos, no modelo host-authoritative: o host guarda a lista de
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

    private struct HeldSeat {
        let peer: Peer
        let player: PlayerState
        let expiry: Task<Void, Never>
    }

    /// Com o anfitrião. O teto do Multipeer é 8: ver `Design/SalaPara8.md` antes de subir.
    static let maxPlayers = 5
    nonisolated static let maxNameLength = 20
    /// Quanto tempo o balão com o emoji fica sobre o sapo.
    static let reactionDuration: Duration = .seconds(3)
    /// Espera entre dois emojis do mesmo jogador.
    static let reactionCooldown: TimeInterval = 0.5
    /// O host aceita um pouco menos, porque a rede pode juntar dois envios.
    static let hostReactionCooldown: TimeInterval = 0.25
    /// "Digitando" some sozinho se ninguém renovar.
    static let typingDuration: Duration = .seconds(4)
    /// De quanto em quanto tempo quem escreve renova o sinal.
    static let typingInterval: TimeInterval = 2
    /// Quanto tempo o aviso de ir com calma fica na tela.
    static let slowDownDuration: Duration = .seconds(2.5)
    /// Quanto tempo o convidado espera o anfitrião voltar para a sala.
    static let hostWait: Duration = .seconds(120)
    /// Ao voltar para o app, quanto tempo procura a sala antes de dizer que fechou.
    /// No meio de uma partida o anfitrião só volta a anunciar a sala depois de notar
    /// que alguém caiu, e isso leva alguns segundos.
    static let returnSearch: Duration = .seconds(30)
    private static let rejoinPause: Duration = .seconds(3)
    /// Silêncio de um convidado que faz o anfitrião anunciar a sala, para ele poder voltar.
    static let quietBeats = 4
    /// Silêncio do anfitrião que o convidado já trata como queda. O Multipeer pode levar
    /// bem mais para avisar, e a tela fica parada enquanto isso.
    static let lostBeats = 8
    /// Sem rede em comum, o Multipeer às vezes recusa o primeiro convite ou fica preso
    /// em "conectando". Por isso a entrada tem prazo e é repetida.
    static let maxJoinTries = 3
    static let couldNotJoinText = "Não deu para entrar na sala. Cheguem mais perto, confiram o Wi-Fi e o Bluetooth e tentem de novo."

    // MARK: Estado observado pelas telas

    private(set) var role: Role = .idle
    private(set) var status: Status = .idle
    private(set) var connectedPeers: [Peer] = []
    private(set) var discoveredRooms: [Room] = []
    private(set) var messages: [ChatMessage] = []
    /// Emojis na tela agora, no máximo um por jogador.
    private(set) var reactions: [ChatMessage] = []
    /// O que aconteceu com cada mensagem: chegou, foi vista, ganhou reação.
    private(set) var ledger = ChatLedger()
    /// Quem está escrevendo agora, sem contar este jogador.
    private(set) var typingPlayers: [String] = []
    /// Este jogador mandou mensagens demais e precisa esperar um pouquinho.
    private(set) var isSlowedDown = false
    /// A conexão caiu; se o anfitrião voltar, este aparelho entra sozinho.
    private(set) var isWaitingForHost = false
    /// Convidado: a conexão caiu no meio do jogo, que fica na tela enquanto ele volta.
    private(set) var isHoldingMatch = false
    /// Pior sinal entre os aparelhos conectados. `nil`: ninguém mediu ainda.
    private(set) var signal: LinkSignal?
    /// Mensagens dos outros que já apareceram na tela deste aparelho.
    private var seenIds: Set<UUID> = []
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
    /// A sala continua, com outro anfitrião (que pode ser este aparelho).
    @ObservationIgnored var onHostChanged: (() -> Void)?
    /// Há um jogo aberto neste aparelho.
    @ObservationIgnored var isPlaying: () -> Bool = { false }
    /// Convidado: voltou para a mesma sala com o jogo ainda na tela.
    @ObservationIgnored var onMatchResumed: (() -> Void)?
    @ObservationIgnored var diary = ConnectionDiary()

    /// Host: id de jogador de cada cliente, vindo do `hello`.
    @ObservationIgnored private var peerPlayers: [Peer: PlayerState] = [:]
    /// Host: quem disse no `hello` que lê `CompactPacket`.
    @ObservationIgnored private var compactPeers: Set<Peer> = []
    /// Host: há uma partida aberta, então a sala não precisa ser anunciada.
    @ObservationIgnored private var isMatchRunning = false
    @ObservationIgnored private var isAdvertising = false
    /// Host: quantos caíram no meio da partida e ainda podem voltar.
    @ObservationIgnored private var missingPeers = 0
    @ObservationIgnored private var missingTask: Task<Void, Never>?
    /// Quando cada jogador mandou o último emoji.
    @ObservationIgnored private var lastReactionAt: [String: Date] = [:]
    @ObservationIgnored private var chatThrottle = ChatThrottle(limit: 5, window: 4)
    /// O host aceita um pouco mais, porque a rede pode juntar envios.
    @ObservationIgnored private var hostChatThrottle = ChatThrottle(limit: 7, window: 4)
    @ObservationIgnored private var bubbleThrottle = ChatThrottle(limit: 8, window: 4)
    @ObservationIgnored private var hostSignalThrottle = ChatThrottle(limit: 40, window: 4)
    /// Host: autor de cada mensagem repassada, para levar o "visto" só a ele.
    @ObservationIgnored private var authors: [UUID: String] = [:]
    @ObservationIgnored private var typingTasks: [String: Task<Void, Never>] = [:]
    @ObservationIgnored private var lastTypingSentAt: Date?
    @ObservationIgnored private var slowDownTask: Task<Void, Never>?
    /// Sala de onde este aparelho caiu e para onde tenta voltar.
    @ObservationIgnored private var lostRoom: Room?
    @ObservationIgnored private var lostRoomTask: Task<Void, Never>?
    /// Convidado: sala em que está entrando e quantas vezes já tentou.
    @ObservationIgnored private var joining: (room: Room, tries: Int)?
    @ObservationIgnored private var joinTask: Task<Void, Never>?
    /// Um pouco mais que o prazo do convite em `MultipeerTransport`.
    @ObservationIgnored var joinLimit: Duration = .seconds(18)
    @ObservationIgnored var joinPause: Duration = .seconds(1.5)
    /// Quem está voltando tenta mais depressa: o lugar dele tem prazo.
    @ObservationIgnored var returnLimit: Duration = .seconds(8)
    /// Quanto tempo o jogo fica na tela do convidado que caiu. Um pouco mais que o lugar guardado.
    @ObservationIgnored var matchHold: Duration = .seconds(40)
    @ObservationIgnored private var holdTask: Task<Void, Never>?
    @ObservationIgnored private var lostAt: Date?
    @ObservationIgnored private var pulses: [Peer: LinkPulse] = [:]
    /// Host: lugares de quem perdeu o sinal no meio da partida.
    @ObservationIgnored private var heldSeats: [HeldSeat] = []
    /// Quanto tempo o lugar espera. Dá para a sala reaparecer e o convite ser aceito.
    @ObservationIgnored var seatHold: Duration = .seconds(30)
    /// Convidado: quem o anfitrião, ao sair, disse que assume a sala.
    @ObservationIgnored private var heirId: String?
    /// Convidado: alguém se apresentou como novo anfitrião antes de o aviso do antigo chegar.
    @ObservationIgnored private var earlyTakeover: (peer: Peer, playerId: String)?
    @ObservationIgnored private var takeoverTask: Task<Void, Never>?
    /// Quanto tempo o convidado espera o novo anfitrião se apresentar.
    @ObservationIgnored var takeoverWait: Duration = .seconds(5)
    /// Escolhas da área dos responsáveis.
    @ObservationIgnored var familySettings: () -> FamilySettings = { .load() }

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

    /// A tela da sala (conversa, emojis) fica no lugar enquanto o jogo espera a conexão.
    var showsRoom: Bool { isInRoom || isHoldingMatch }

    /// Com a tela apagada o iOS corta a rede local. Quem está na sala, ou voltando
    /// para ela, precisa da tela acesa mesmo sem tocar em nada.
    var needsScreenOn: Bool {
        if case .connecting = status { return true }
        return isInRoom || isWaitingForHost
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
        isAdvertising = true
        diary.note("Criou a sala")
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
        if room.peer != lostRoom?.peer { forgetLostRoom() }
        tryJoin(room, tries: 1)
    }

    private func tryJoin(_ room: Room, tries: Int) {
        joining = (room, tries)
        hostPeer = room.peer
        status = .connecting(hostName: room.hostName)
        nearby.join(room.peer)
        startJoinTimer(lostRoom == nil ? joinLimit : returnLimit) { $0.joinFailed() }
    }

    /// O convite foi recusado, se perdeu ou travou: tenta de novo com uma conexão nova.
    private func joinFailed() {
        guard let (room, tries) = joining else { return }
        diary.note("Não entrou na sala (tentativa \(tries))")
        nearby.resetConnection()
        connectedPeers = []
        guard tries >= Self.maxJoinTries else {
            startJoinTimer(joinPause) { $0.tryJoin(room, tries: tries + 1) }
            return
        }
        stopJoining()
        hostPeer = nil
        status = .failed(Self.couldNotJoinText)
        if lostRoom?.peer == room.peer { retryLostRoom() }
    }

    private func startJoinTimer(_ duration: Duration, then action: @escaping @MainActor (MultipeerManager) -> Void) {
        joinTask?.cancel()
        joinTask = Task { [weak self] in
            try? await Task.sleep(for: duration)
            guard !Task.isCancelled, let self else { return }
            action(self)
        }
    }

    private func stopJoining() {
        joinTask?.cancel()
        joinTask = nil
        joining = nil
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
        if wasInRoom, !isOnline { diary.note("Saiu da sala") }
        // O `onRoomClosed` do fim já fecha o jogo.
        isHoldingMatch = false
        if handOverRoom() {
            nearby.stopAfterSending()
        } else if !(keepingTransport && isOnline) {
            transport?.stop()
        }
        forgetHandover()
        isOnline = false
        hostPeer = nil
        role = .idle
        status = .idle
        connectedPeers = []
        discoveredRooms = []
        clearChat()
        clearReactions()
        forgetLostRoom()
        stopJoining()
        roster = []
        peerPlayers = [:]
        releaseSeats()
        compactPeers = []
        isMatchRunning = false
        isAdvertising = false
        forgetMissingPeers()
        clearPulses()
        lostAt = nil
        if wasInRoom { onRoomClosed?() }
    }

    /// Devolve `false` se a mensagem não entrou na conversa (o texto continua no campo).
    @discardableResult
    func sendChat(_ rawText: String, now: Date = Date()) -> Bool {
        let text = rawText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty else { return false }
        return post(ownMessage(text: text), now: now)
    }

    @discardableResult
    func sendSticker(_ sticker: ChatSticker, now: Date = Date()) -> Bool {
        post(ownMessage(sticker: sticker), now: now)
    }

    /// Manda de novo uma mensagem que não saiu. Vai com o mesmo id: quem já recebeu não vê duas vezes.
    func resend(_ id: UUID, now: Date = Date()) {
        guard let old = messages.first(where: { $0.id == id }), old.isFrom(localPlayerId),
              ledger.delivery(of: id, showsSeen: false) == .failed else { return }
        post(ownMessage(id: id, text: old.text, sticker: old.sticker), now: now, replacing: true)
    }

    private func ownMessage(id: UUID = UUID(), text: String = "", sticker: ChatSticker? = nil) -> ChatMessage {
        ChatMessage(
            id: id, senderName: localName, senderColorHex: localColorHex, text: text,
            sticker: sticker, senderId: localPlayerId
        )
    }

    @discardableResult
    private func post(_ message: ChatMessage, now: Date, replacing: Bool = false) -> Bool {
        guard isInRoom, isChatAllowed else { return false }
        guard chatThrottle.allows(localPlayerId, now: now) else {
            slowDown()
            return false
        }
        if replacing {
            messages.removeAll { $0.id == message.id }
            ledger.clearFailure(message.id)
        }
        messages.append(message)
        authors[message.id] = localPlayerId
        lastTypingSentAt = nil
        if !send(.chat(message), to: connectedPeers) { ledger.markFailed(message.id) }
        return true
    }

    /// O campo de texto mudou. Os outros só ficam sabendo que há alguém escrevendo.
    func draftChanged(isEmpty: Bool, now: Date = Date()) {
        guard isInRoom, isChatAllowed else { return }
        if isEmpty {
            guard lastTypingSentAt != nil else { return }
            lastTypingSentAt = nil
        } else {
            if let last = lastTypingSentAt, abs(now.timeIntervalSince(last)) < Self.typingInterval { return }
            lastTypingSentAt = now
        }
        sendSignal(.typing(!isEmpty))
    }

    /// Põe a reação no balão; a mesma de novo tira.
    func toggleBubbleReaction(_ reaction: BubbleReaction, on messageId: UUID, now: Date = Date()) {
        guard isInRoom, isChatAllowed, messages.contains(where: { $0.id == messageId && !$0.isSystemEvent }),
              bubbleThrottle.allows(localPlayerId, now: now) else { return }
        let new = ledger.reaction(to: messageId, by: localPlayerId) == reaction ? nil : reaction
        ledger.react(new, to: messageId, by: localPlayerId)
        sendSignal(.bubbleReaction(messageId: messageId, reaction: new))
    }

    func delivery(of message: ChatMessage) -> ChatDelivery {
        ledger.delivery(of: message.id, showsSeen: familySettings().showsSeen)
    }

    /// Mensagens dos outros que ainda não apareceram na tela. O emoji rápido já
    /// aparece sobre o sapo, então não conta.
    var unreadMessages: [ChatMessage] {
        messages.filter { !$0.isSystemEvent && $0.reaction == nil && !$0.isFrom(localPlayerId) && !seenIds.contains($0.id) }
    }

    /// Sapo de quem mandou, com enfeite. Quem já saiu da sala fica só com a cor.
    func look(of message: ChatMessage) -> FrogLook {
        roster.first { $0.id == message.senderId }?.look ?? FrogLook(colorHex: message.senderColorHex)
    }

    /// A conversa está na tela, com o app aberto.
    func markAllSeen() {
        let unread = unreadMessages.map(\.id)
        guard !unread.isEmpty else { return }
        seenIds.formUnion(unread)
        if familySettings().showsSeen { sendReceipt(unread, stage: .seen) }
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
        authors[message.id] = localPlayerId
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
        let new = players.map(\.identity)
        // Vem uma lista em cada foto; só a que muda faz a tela redesenhar.
        if new != roster { roster = new }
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
            defer { rejoinIfLost(peer) }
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
        case .pulse(let peer, let pulse):
            pulseArrived(pulse, from: peer)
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
        clearTyping()
        roster = []
        if wasInRoom { onRoomClosed?() }
    }

    /// Devolve `false` se o envio falhou. Sem ninguém na sala não há o que falhar.
    @discardableResult
    private func send(_ packet: NetworkPacket, to peers: [Peer], reliable: Bool? = nil) -> Bool {
        guard let transport, !peers.isEmpty else { return true }
        do {
            let isReliable = reliable ?? packet.requiresReliableDelivery
            let modern = peers.filter(compactPeers.contains)
            if !modern.isEmpty { try transport.send(packet.encodedCompact(), to: modern, reliable: isReliable) }
            let others = peers.filter { !compactPeers.contains($0) }
            if !others.isEmpty { try transport.send(packet.encoded(), to: others, reliable: isReliable) }
            return true
        } catch {
            reportFailure(of: packet, error)
            return false
        }
    }

    private nonisolated static let log = Logger(subsystem: "com.lagoaparty.LagoaParty", category: "sala")
    static let lostSignalText = "Sinal fraco! Chegue mais perto dos amigos."

    /// A conversa mostra a falha no próprio balão; os sinais podem se perder em silêncio.
    /// O resto vira um aviso só, em palavras de criança: o erro técnico vai para o log.
    private func reportFailure(of packet: NetworkPacket, _ error: Error) {
        switch packet {
        case .chat, .chatSignal: break
        default:
            Self.log.error("Falha ao enviar pacote: \(error.localizedDescription, privacy: .public)")
            if let last = messages.last, last.text == Self.lostSignalText || delivery(of: last) == .failed { return }
            messages.append(.system(Self.lostSignalText))
        }
    }

    private func peerConnected(_ peer: Peer) {
        guard !connectedPeers.contains(peer) else { return }
        connectedPeers.append(peer)
        if role == .client, peer == hostPeer {
            let isResuming = isHoldingMatch
            isHoldingMatch = false
            status = .connected(hostName: peer.name)
            noteEntry()
            forgetLostRoom()
            stopJoining()
            if !isOnline { nearby.pauseBrowsing() }
            if isResuming { onMatchResumed?() } else { roster = [localPlayer] }
            introduceMyself(to: peer)
        }
        if role == .host {
            if !isOnline { diary.note("Um convidado conectou") }
            peerReturned()
            let isBack = heldSeats.contains { $0.peer == peer }
            announce("\(peer.name) \(isBack ? "voltou para a" : "entrou na") sala")
        }
    }

    private func peerDisconnected(_ peer: Peer, why: String = "o sistema avisou") {
        let wasConnected = connectedPeers.contains(peer)
        if wasConnected, !isOnline {
            let who = role == .host ? "um convidado" : peer == hostPeer ? "o anfitrião" : "outro convidado"
            diary.note("Perdeu a conexão com \(who): \(why). \(pulseText(of: peer))")
        }
        connectedPeers.removeAll { $0 == peer }
        pulses[peer] = nil
        updateSignal()
        if role == .client, peer == hostPeer {
            let dropped = "A sala foi fechada ou a conexão caiu."
            if isOnline {
                closeOnlineRoom(wasConnected ? dropped : "Não deu para entrar na sala. Tente de novo.")
                return
            }
            guard wasConnected else {
                joinFailed()
                return
            }
            // Ele avisou que ia sair: outro jogador já vai se apresentar.
            guard heirId == nil else { return }
            hostLost(peer, reason: dropped, holdsMatch: isPlaying())
        } else if role == .host, wasConnected {
            let player = peerPlayers.removeValue(forKey: peer)
            if let player { setTyping(false, player.id) }
            compactPeers.remove(peer)
            peerMissing()
            if let player, isMatchRunning {
                // Ele segue na lista, então os jogos não o tiram da partida.
                holdSeat(of: player, at: peer)
                announce("\(peer.name) perdeu o sinal. O lugar fica guardado um pouquinho.")
                return
            }
            rebuildHostRoster()
            announce("\(peer.name) saiu da sala")
        }
    }

    /// Com `holdsMatch`, o jogo continua na tela por um tempo: se a conexão voltar, é só seguir.
    private func hostLost(_ peer: Peer, reason: String, holdsMatch: Bool) {
        hostPeer = nil
        status = .failed(reason)
        lostAt = Date()
        if !holdsMatch { roster = [] }
        clearTyping()
        // Voltar pela conexão que caiu costuma falhar; a próxima entrada usa uma nova.
        nearby.resetConnection()
        connectedPeers = []
        clearPulses()
        waitForHost(Room(peer: peer, hostName: discoveredRooms.first { $0.peer == peer }?.hostName ?? peer.name))
        // A lista de salas é refeita: a que caiu só volta se aparecer de novo.
        discoveredRooms = []
        nearby.resumeBrowsing()
        if holdsMatch { holdMatch() } else { onRoomClosed?() }
    }

    private func holdMatch() {
        isHoldingMatch = true
        holdTask?.cancel()
        holdTask = Task { [weak self, matchHold] in
            try? await Task.sleep(for: matchHold)
            if !Task.isCancelled { self?.dropHeldMatch() }
        }
    }

    /// Não deu para voltar a tempo: fecha o jogo. A espera pela sala continua.
    private func dropHeldMatch() {
        holdTask?.cancel()
        guard isHoldingMatch else { return }
        isHoldingMatch = false
        roster = []
        diary.note("Não voltou a tempo para o jogo")
        onRoomClosed?()
    }

    // MARK: Sinal

    private func pulseArrived(_ pulse: LinkPulse, from peer: Peer) {
        guard !isOnline, connectedPeers.contains(peer) else { return }
        pulses[peer] = pulse
        updateSignal()
        if role == .host {
            updateAdvertising()
        } else if peer == hostPeer, pulse.silentBeats >= Self.lostBeats {
            peerDisconnected(peer, why: "silêncio de \(pulse.silentBeats) s")
        }
    }

    private func updateSignal() {
        let signals = pulses.values.map(LinkSignal.init)
        let new: LinkSignal? = signals.contains(.weak) ? .weak : signals.first
        guard new != signal else { return }
        if new == .weak {
            diary.note("Sinal fraco. \(pulses.keys.map(pulseText).joined(separator: " "))")
        } else if signal == .weak, new == .good {
            diary.note("Sinal bom de novo")
        }
        signal = new
    }

    private func clearPulses() {
        pulses = [:]
        signal = nil
    }

    private func pulseText(of peer: Peer) -> String {
        guard let pulse = pulses[peer] else { return "Sinal não medido." }
        let roundTrip = pulse.roundTrip.map { "\(Int($0 * 1000)) ms" } ?? "sem medida"
        return "Ida e volta: \(roundTrip), silêncio: \(pulse.silentBeats) s."
    }

    private func noteEntry() {
        guard !isOnline else { return }
        if let lostAt {
            diary.note("Voltou para a sala depois de \(Int(Date().timeIntervalSince(lostAt))) s")
        } else {
            diary.note("Entrou na sala")
        }
        lostAt = nil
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
        if let senderId = message.senderId { setTyping(false, senderId) }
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
            if localIsHost { relay(incoming, from: peer) } else { receiveFromHost(incoming) }
        case .chatSignal(let playerId, let signal):
            if localIsHost {
                relay(signal, by: playerId, from: peer)
            } else if isChatAllowed, playerId != localPlayerId {
                apply(signal, by: playerId)
            }
        case .hello(let playerId, let colorHex, let accessory, let readsCompact):
            if localIsHost, readsCompact == true { compactPeers.insert(peer) }
            registerPlayer(peer: peer, playerId: playerId, colorHex: colorHex, accessory: accessory)
        case .roomHandover(let heirId):
            hostIsLeaving(peer, heirId: heirId)
        case .roomTakeover(let playerId):
            newHostArrived(peer, playerId: playerId)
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
        case .frogWordState(let snapshot):
            updateRoster(from: snapshot.players)
            onGamePacket?(packet, peer)
        case .hangmanState(let snapshot):
            updateRoster(from: snapshot.players)
            onGamePacket?(packet, peer)
        case .playerJump, .startGame, .battleMove, .memoryFlip, .quizJump, .quizReady, .roomState, .roomMove, .danceHop, .raceJump, .tagMove, .hideSeekMove, .dragonflyTongue, .frogWordMove, .hangmanMove:
            onGamePacket?(packet, peer)
        }
    }

    // MARK: Conversa

    /// Host: assina a mensagem com nome, cor, id e hora de verdade e repassa. Cliente
    /// não se passa por evento do sistema nem pelo sapo de outro.
    private func relay(_ incoming: ChatMessage, from peer: Peer) {
        guard let player = peerPlayers[peer] else { return }
        // Reenvio de algo que já chegou: só confirma.
        if let author = authors[incoming.id] {
            if author == player.id { send(.chatSignal(playerId: localPlayerId, signal: .receipt(ids: [incoming.id], stage: .delivered)), to: [peer]) }
            return
        }
        if incoming.reaction != nil {
            guard canReact(player.id, after: Self.hostReactionCooldown, now: Date()) else { return }
        } else if !hostChatThrottle.allows(player.id, now: Date()) {
            send(.chatSignal(playerId: localPlayerId, signal: .receipt(ids: [incoming.id], stage: .held)), to: [peer])
            return
        }
        let message = ChatMessage(
            id: incoming.id,
            senderName: player.name,
            senderColorHex: player.colorHex,
            text: incoming.text,
            reaction: incoming.reaction,
            sticker: incoming.sticker,
            senderId: player.id
        )
        authors[message.id] = player.id
        send(.chat(message), to: connectedPeers.filter { $0 != peer })
        guard isChatAllowed else { return }
        receive(message)
        if message.reaction == nil { sendReceipt([message.id], stage: .delivered) }
    }

    /// Cliente: a hora é a deste aparelho, porque os relógios podem não bater.
    private func receiveFromHost(_ incoming: ChatMessage) {
        guard isChatAllowed || incoming.isSystemEvent, !messages.contains(where: { $0.id == incoming.id }) else { return }
        let message = ChatMessage(
            id: incoming.id,
            senderName: incoming.senderName,
            senderColorHex: incoming.senderColorHex,
            text: incoming.text,
            isSystemEvent: incoming.isSystemEvent,
            reaction: incoming.reaction,
            sticker: incoming.sticker,
            senderId: incoming.senderId
        )
        receive(message)
        if !message.isSystemEvent, message.reaction == nil { sendReceipt([message.id], stage: .delivered) }
    }

    private func sendSignal(_ signal: ChatSignal) {
        send(.chatSignal(playerId: localPlayerId, signal: signal))
    }

    /// No host o aviso vai direto a cada autor; no cliente, ao host, que entrega.
    private func sendReceipt(_ ids: [UUID], stage: ReceiptStage) {
        let last = Array(ids.suffix(ChatSignal.maxReceiptIds))
        if role == .host {
            deliverReceipt(last, stage: stage, by: localPlayerId)
        } else {
            sendSignal(.receipt(ids: last, stage: stage))
        }
    }

    /// Host: separa as mensagens por autor. Só o autor sabe quem viu.
    private func deliverReceipt(_ ids: [UUID], stage: ReceiptStage, by playerId: String) {
        let known = ids.prefix(ChatSignal.maxReceiptIds).filter { authors[$0] != nil && authors[$0] != playerId }
        for (author, ids) in Dictionary(grouping: known, by: { authors[$0]! }) {
            let signal = ChatSignal.receipt(ids: ids, stage: stage)
            if author == localPlayerId {
                apply(signal, by: playerId)
            } else {
                send(.chatSignal(playerId: playerId, signal: signal), toPlayer: author)
            }
        }
    }

    /// Host: confere de quem é o sinal e passa adiante.
    private func relay(_ signal: ChatSignal, by playerId: String, from peer: Peer) {
        guard peerPlayers[peer]?.id == playerId, hostSignalThrottle.allows(playerId, now: Date()) else { return }
        switch signal {
        case .receipt(let ids, let stage):
            // Só o host segura mensagem.
            guard stage != .held else { return }
            deliverReceipt(ids, stage: stage, by: playerId)
            return
        case .bubbleReaction(let messageId, _):
            guard authors[messageId] != nil else { return }
        case .typing:
            break
        }
        if isChatAllowed { apply(signal, by: playerId) }
        send(.chatSignal(playerId: playerId, signal: signal), to: connectedPeers.filter { $0 != peer })
    }

    private func apply(_ signal: ChatSignal, by playerId: String) {
        switch signal {
        case .typing(let isTyping):
            setTyping(isTyping, playerId)
        case .receipt(let ids, let stage):
            for id in ids where messages.contains(where: { $0.id == id && $0.isFrom(localPlayerId) }) {
                ledger.record(stage, of: id, by: playerId)
            }
        case .bubbleReaction(let messageId, let reaction):
            guard messages.contains(where: { $0.id == messageId && !$0.isSystemEvent }) else { return }
            ledger.react(reaction, to: messageId, by: playerId)
        }
    }

    private func setTyping(_ isTyping: Bool, _ playerId: String) {
        typingTasks.removeValue(forKey: playerId)?.cancel()
        guard isTyping else {
            if typingPlayers.contains(playerId) { typingPlayers.removeAll { $0 == playerId } }
            return
        }
        if !typingPlayers.contains(playerId) { typingPlayers.append(playerId) }
        typingTasks[playerId] = Task { [weak self] in
            try? await Task.sleep(for: Self.typingDuration)
            if !Task.isCancelled { self?.setTyping(false, playerId) }
        }
    }

    private func clearTyping() {
        typingTasks.values.forEach { $0.cancel() }
        typingTasks = [:]
        typingPlayers = []
        lastTypingSentAt = nil
    }

    private func slowDown() {
        isSlowedDown = true
        slowDownTask?.cancel()
        slowDownTask = Task { [weak self] in
            try? await Task.sleep(for: Self.slowDownDuration)
            if !Task.isCancelled { self?.isSlowedDown = false }
        }
    }

    private func clearChat() {
        messages = []
        ledger = ChatLedger()
        seenIds = []
        authors = [:]
        clearTyping()
        slowDownTask?.cancel()
        isSlowedDown = false
        chatThrottle.reset()
        hostChatThrottle.reset()
        bubbleThrottle.reset()
        hostSignalThrottle.reset()
    }

    // MARK: Anúncio da sala

    /// Host: a partida começou ou acabou. Anunciar a sala usa o Wi-Fi direto entre
    /// aparelhos, que disputa o rádio com o Wi-Fi da casa e atrasa o jogo. Por isso o
    /// anúncio para durante a partida.
    func matchChanged(isRunning: Bool) {
        guard role == .host, !isOnline else { return }
        isMatchRunning = isRunning
        if !isRunning {
            forgetMissingPeers()
            if !heldSeats.isEmpty {
                releaseSeats()
                rebuildHostRoster()
            }
        }
        updateAdvertising()
    }

    // MARK: Lugar guardado

    private func holdSeat(of player: PlayerState, at peer: Peer) {
        releaseSeat(of: peer)
        let expiry = Task { [weak self, seatHold] in
            try? await Task.sleep(for: seatHold)
            guard !Task.isCancelled, let self else { return }
            self.releaseSeat(of: peer)
            self.rebuildHostRoster()
            self.announce("\(peer.name) saiu da sala")
        }
        heldSeats.append(HeldSeat(peer: peer, player: player, expiry: expiry))
    }

    private func releaseSeat(of peer: Peer) {
        heldSeats.removeAll {
            guard $0.peer == peer else { return false }
            $0.expiry.cancel()
            return true
        }
    }

    private func releaseSeats() {
        heldSeats.forEach { $0.expiry.cancel() }
        heldSeats = []
    }

    /// Alguém caiu no meio da partida: volta a anunciar por um tempo, para ele achar a sala.
    private func peerMissing() {
        guard isMatchRunning else { return }
        missingPeers += 1
        missingTask?.cancel()
        missingTask = Task { [weak self] in
            try? await Task.sleep(for: Self.hostWait)
            guard !Task.isCancelled, let self else { return }
            self.forgetMissingPeers()
            self.updateAdvertising()
        }
        updateAdvertising()
    }

    private func peerReturned() {
        guard missingPeers > 0 else { return }
        missingPeers -= 1
        if missingPeers == 0 { forgetMissingPeers() }
        updateAdvertising()
    }

    private func forgetMissingPeers() {
        missingPeers = 0
        missingTask?.cancel()
        missingTask = nil
    }

    private func updateAdvertising() {
        let isSomeoneQuiet = pulses.values.contains { $0.silentBeats >= Self.quietBeats }
        let shouldAdvertise = !isMatchRunning || missingPeers > 0 || isSomeoneQuiet
        guard role == .host, !isOnline, shouldAdvertise != isAdvertising else { return }
        isAdvertising = shouldAdvertise
        if shouldAdvertise { nearby.resumeHosting() } else { nearby.pauseHosting() }
    }

    // MARK: Troca de anfitrião

    /// Host que está saindo: passa a sala para o próximo da lista. A sessão do Multipeer
    /// liga todos a todos, então ela continua de pé sem este aparelho.
    private func handOverRoom() -> Bool {
        guard role == .host, !isOnline,
              let heir = connectedPeers.lazy.compactMap({ self.peerPlayers[$0] }).first else { return false }
        return send(.roomHandover(heirId: heir.id), to: connectedPeers)
    }

    /// Convidado: o anfitrião avisou que está saindo.
    private func hostIsLeaving(_ host: Peer, heirId: String) {
        guard !isOnline else { return }
        if heirId == localPlayerId {
            takeOverRoom(from: host)
            return
        }
        self.heirId = heirId
        if let early = earlyTakeover, early.playerId == heirId {
            follow(early.peer)
            return
        }
        takeoverTask?.cancel()
        takeoverTask = Task { [weak self, takeoverWait] in
            try? await Task.sleep(for: takeoverWait)
            guard !Task.isCancelled, let self else { return }
            self.forgetHandover()
            // Ninguém assumiu (app antigo ou sinal perdido): vale o caminho de sala fechada.
            guard self.role == .client, !self.connectedPeers.contains(host) else { return }
            self.hostLost(host, reason: "A sala foi fechada ou a conexão caiu.", holdsMatch: false)
        }
    }

    private func takeOverRoom(from oldHost: Peer) {
        forgetHandover()
        connectedPeers.removeAll { $0 == oldHost }
        hostPeer = nil
        role = .host
        status = .hosting
        isMatchRunning = false
        isAdvertising = true
        // Para confirmar reenvios e levar o "visto" das mensagens de antes da troca.
        authors = Dictionary(messages.compactMap { message in message.senderId.map { (message.id, $0) } }) { first, _ in first }
        clearTyping()
        nearby.takeOverHosting(name: localName)
        send(.roomTakeover(playerId: localPlayerId))
        onHostChanged?()
        rebuildHostRoster()
        noteNewHost(from: oldHost, to: localName)
    }

    private func newHostArrived(_ peer: Peer, playerId: String) {
        guard playerId == heirId else {
            earlyTakeover = (peer, playerId)
            return
        }
        follow(peer)
    }

    private func follow(_ newHost: Peer) {
        forgetHandover()
        if let hostPeer {
            connectedPeers.removeAll { $0 == hostPeer }
            noteNewHost(from: hostPeer, to: newHost.name)
        }
        hostPeer = newHost
        status = .connected(hostName: newHost.name)
        clearTyping()
        onHostChanged?()
        introduceMyself(to: newHost)
    }

    /// Cada aparelho escreve o aviso por conta própria: o do novo anfitrião poderia chegar
    /// antes de o antigo dizer quem assume, e seria recusado.
    private func noteNewHost(from oldHost: Peer, to name: String) {
        messages.append(.system("\(oldHost.name) saiu. Agora a sala é de \(name)."))
    }

    private func introduceMyself(to host: Peer) {
        send(.hello(playerId: localPlayerId, colorHex: localColorHex, accessory: localAccessory, readsCompact: true), to: [host])
    }

    private func forgetHandover() {
        takeoverTask?.cancel()
        takeoverTask = nil
        heirId = nil
        earlyTakeover = nil
    }

    // MARK: Voltar para a sala

    /// O app saiu da tela: o iOS costuma cortar a rede local em seguida.
    func appLeft() {
        if showsRoom, !isOnline { diary.note("O app saiu da tela") }
    }

    /// O app voltou para a frente. Se a conexão caiu enquanto ele estava fora,
    /// procura a mesma sala; se ela não existe mais, diz isso claramente.
    func appReturned() {
        guard role == .client, !isOnline, let room = lostRoom, case .failed = status else { return }
        discoveredRooms = []
        status = .connecting(hostName: room.hostName)
        nearby.pauseBrowsing()
        nearby.resumeBrowsing()
        startLostRoomTimer(Self.returnSearch) { manager in
            manager.forgetLostRoom()
            // Já achou e está entrando: quem decide agora é a conexão.
            guard manager.hostPeer == nil else { return }
            manager.status = .failed("A sala de \(room.hostName) não está mais aberta.")
        }
    }

    private func waitForHost(_ room: Room) {
        lostRoom = room
        isWaitingForHost = true
        startLostRoomTimer(Self.hostWait) { $0.forgetLostRoom() }
    }

    private func startLostRoomTimer(_ duration: Duration, then action: @escaping @MainActor (MultipeerManager) -> Void) {
        lostRoomTask?.cancel()
        lostRoomTask = Task { [weak self] in
            try? await Task.sleep(for: duration)
            guard !Task.isCancelled, let self, !self.isInRoom else { return }
            action(self)
        }
    }

    private func rejoinIfLost(_ peer: Peer) {
        guard let lostRoom, lostRoom.peer == peer, hostPeer == nil else { return }
        join(lostRoom)
    }

    /// A sala ainda aparece por perto, mas a entrada falhou: tenta mais uma vez daqui a pouco.
    private func retryLostRoom() {
        Task { [weak self] in
            try? await Task.sleep(for: Self.rejoinPause)
            guard let self, let room = self.lostRoom, self.discoveredRooms.contains(where: { $0.peer == room.peer }) else { return }
            self.rejoinIfLost(room.peer)
        }
    }

    private func forgetLostRoom() {
        lostRoomTask?.cancel()
        lostRoomTask = nil
        lostRoom = nil
        isWaitingForHost = false
        dropHeldMatch()
    }

    // MARK: Jogadores

    /// Host: o cliente disse quem é. O nome vem do próprio aparelho conectado
    /// (o mesmo que assina o chat) e a cor precisa ser uma das do jogo.
    private func registerPlayer(peer: Peer, playerId: String, colorHex: String, accessory: FrogAccessory?) {
        guard role == .host, PlayerID.isValid(playerId) else { return }
        let takenByOther = playerId == localPlayerId
            || peerPlayers.contains { $0.key != peer && $0.value.id == playerId }
            || heldSeats.contains { $0.peer != peer && $0.player.id == playerId }
        // Um aparelho não troca de id no meio da sala.
        guard !takenByOther, peerPlayers[peer] == nil || peerPlayers[peer]?.id == playerId else { return }
        peerPlayers[peer] = PlayerState(
            id: playerId,
            name: Self.sanitizedName(peer.name),
            colorHex: FrogColor.validatedHex(colorHex),
            accessory: accessory
        )
        releaseSeat(of: peer)
        // Sala cheia: quem está aqui vale mais que o lugar guardado há mais tempo.
        while 1 + peerPlayers.count + heldSeats.count > Self.maxPlayers, let oldest = heldSeats.first {
            releaseSeat(of: oldest.peer)
        }
        rebuildHostRoster()
    }

    var localPlayer: PlayerState {
        PlayerState(id: localPlayerId, name: localName, colorHex: localColorHex, accessory: localAccessory)
    }

    /// Host: ele mesmo primeiro, depois os clientes na ordem em que entraram e quem
    /// está com o lugar guardado.
    private func rebuildHostRoster() {
        guard role == .host else { return }
        roster = [localPlayer] + connectedPeers.compactMap { peerPlayers[$0] } + heldSeats.map(\.player)
        onRosterChanged?()
    }

    nonisolated static func sanitizedName(_ name: String) -> String {
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        let clipped = String(trimmed.prefix(maxNameLength))
        return clipped.isEmpty ? "Sapo" : clipped
    }
}
