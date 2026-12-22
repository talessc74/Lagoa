import Foundation
@preconcurrency import GameKit
import UIKit

/// Sala pela internet com o Game Center (GKMatch em tempo real). Só entra quem foi
/// convidado: não há sorteio de desconhecidos.
///
/// Desligado por `FeatureFlags.onlinePlay`. Passos para ligar em `Design/JogoOnline.md`.
@MainActor
final class GameCenterTransport: NSObject, OnlineTransport {
    /// O modo rápido é para mensagens pequenas, e a Apple não publica o limite. Este valor
    /// costuma caber num pacote só da internet; acima dele vai com entrega garantida.
    private static let maxUnreliableBytes = 1200

    var onEvent: ((TransportEvent) -> Void)?

    private var match: GKMatch?
    private var session: OnlineSession?
    private var players: [Peer: GKPlayer] = [:]
    private var matchmaker: GKMatchmakerViewController?

    /// O jogador pediu a sala e ainda espera (entrar na conta, convidar, conectar).
    private var wantsRoom = false
    private var signInScreen: UIViewController?
    private var signInAnswered = false
    private var invite: GKInvite?

    var playerName: String { GKLocalPlayer.local.alias }
    var allowsChat: Bool { !GKLocalPlayer.local.isPersonalizedCommunicationRestricted }

    // MARK: - Entrar na conta

    func prepare() {
        GKLocalPlayer.local.authenticateHandler = { [weak self] screen, error in
            DispatchQueue.main.async {
                MainActor.assumeIsolated { self?.signInChanged(screen: screen, error: error) }
            }
        }
    }

    private func signInChanged(screen: UIViewController?, error: Error?) {
        signInAnswered = true
        // A tela de entrar na conta só aparece quando o jogador pede o jogo online.
        signInScreen = screen
        if GKLocalPlayer.local.isAuthenticated {
            GKLocalPlayer.local.register(self)
        }
        if wantsRoom { continueOpening() }
    }

    // MARK: - Sala

    func openRoom() {
        wantsRoom = true
        // Sem resposta do Game Center ainda, `signInChanged` continua daqui.
        if signInAnswered { continueOpening() }
    }

    private func continueOpening() {
        guard matchmaker == nil, match == nil else { return }
        guard GKLocalPlayer.local.isAuthenticated else {
            if let screen = signInScreen {
                signInScreen = nil
                present(screen)
            } else {
                fail("Para jogar online, entre no Game Center em Ajustes e tente de novo.")
            }
            return
        }
        guard !GKLocalPlayer.local.isMultiplayerGamingRestricted else {
            fail("O jogo online está bloqueado neste aparelho. Peça ajuda a um adulto.")
            return
        }
        guard let screen = makeMatchmaker() else {
            fail("O Game Center não abriu. Tente de novo.")
            return
        }
        screen.matchmakerDelegate = self
        matchmaker = screen
        present(screen)
    }

    private func makeMatchmaker() -> GKMatchmakerViewController? {
        if let invite { return GKMatchmakerViewController(invite: invite) }
        let request = GKMatchRequest()
        request.minPlayers = 2
        request.maxPlayers = MultipeerManager.maxPlayers
        request.inviteMessage = "Vem jogar na lagoa comigo!"
        let screen = GKMatchmakerViewController(matchRequest: request)
        screen?.matchmakingMode = .inviteOnly
        return screen
    }

    private func start(_ match: GKMatch) {
        let session = OnlineSession(
            openedRoom: invite == nil,
            transmit: { [weak self] data, peers, reliable in
                try self?.transmit(data, to: peers, reliable: reliable)
            },
            onEvent: { [weak self] in self?.onEvent?($0) }
        )
        invite = nil
        self.match = match
        self.session = session
        match.delegate = self
        GKMatchmaker.shared().finishMatchmaking(for: match)
        checkEveryoneConnected()
    }

    private func checkEveryoneConnected() {
        guard let match, match.expectedPlayerCount == 0 else { return }
        session?.everyoneConnected(match.players.map(register))
    }

    @discardableResult
    private func register(_ player: GKPlayer) -> Peer {
        if let known = players.keys.first(where: { $0.id == player.gamePlayerID }) { return known }
        let peer = Peer(id: player.gamePlayerID, name: player.alias)
        players[peer] = player
        return peer
    }

    func stop() {
        wantsRoom = false
        invite = nil
        closeMatchmaker()
        match?.delegate = nil
        match?.disconnect()
        match = nil
        session = nil
        players = [:]
    }

    private func fail(_ reason: String) {
        stop()
        onEvent?(.failed(reason))
    }

    // MARK: - Envio

    func send(_ data: Data, to peers: [Peer], reliable: Bool) throws {
        try session?.send(data, to: peers, reliable: reliable)
    }

    /// As fotos do jogo são JSON e encolhem bastante. Na internet isso faz diferença.
    private func transmit(_ data: Data, to peers: [Peer], reliable: Bool) throws {
        guard let match else { return }
        let packed = try (data as NSData).compressed(using: .zlib) as Data
        let isFast = !reliable && packed.count <= Self.maxUnreliableBytes
        try match.send(packed, to: peers.compactMap { players[$0] }, dataMode: isFast ? .unreliable : .reliable)
    }

    private func received(_ packed: Data, from player: GKPlayer) {
        guard packed.count <= NetworkPacket.maxPayloadBytes,
              let data = try? (packed as NSData).decompressed(using: .zlib) as Data else { return }
        session?.receive(data, from: register(player))
    }

    // MARK: - Telas

    private func present(_ screen: UIViewController) {
        let windows = UIApplication.shared.connectedScenes.compactMap { ($0 as? UIWindowScene)?.keyWindow }
        guard var top = windows.first?.rootViewController else {
            fail("O Game Center não abriu. Tente de novo.")
            return
        }
        while let next = top.presentedViewController, !next.isBeingDismissed { top = next }
        top.present(screen, animated: true)
    }

    private func closeMatchmaker() {
        matchmaker?.dismiss(animated: true)
        matchmaker = nil
    }
}

// MARK: - Avisos do Game Center
// Como no Multipeer, tudo vai para a main queue em ordem de chegada antes de tocar
// no estado, e avisos de uma partida que já acabou são ignorados.

extension GameCenterTransport: GKMatchDelegate {
    nonisolated func match(_ match: GKMatch, player: GKPlayer, didChange state: GKPlayerConnectionState) {
        DispatchQueue.main.async {
            MainActor.assumeIsolated {
                guard match === self.match else { return }
                if state == .disconnected { self.session?.disconnected(self.register(player)) }
                self.checkEveryoneConnected()
            }
        }
    }

    nonisolated func match(_ match: GKMatch, didReceive data: Data, fromRemotePlayer player: GKPlayer) {
        DispatchQueue.main.async {
            MainActor.assumeIsolated {
                guard match === self.match else { return }
                self.received(data, from: player)
            }
        }
    }

    nonisolated func match(_ match: GKMatch, didFailWithError error: Error?) {
        DispatchQueue.main.async {
            MainActor.assumeIsolated {
                guard match === self.match else { return }
                self.fail("A conexão com os outros jogadores caiu.")
            }
        }
    }
}

extension GameCenterTransport: GKMatchmakerViewControllerDelegate {
    nonisolated func matchmakerViewController(_ viewController: GKMatchmakerViewController, didFind match: GKMatch) {
        DispatchQueue.main.async {
            MainActor.assumeIsolated {
                guard viewController === self.matchmaker else { return }
                self.closeMatchmaker()
                self.start(match)
            }
        }
    }

    nonisolated func matchmakerViewControllerWasCancelled(_ viewController: GKMatchmakerViewController) {
        DispatchQueue.main.async {
            MainActor.assumeIsolated {
                guard viewController === self.matchmaker else { return }
                self.stop()
                self.onEvent?(.cancelled)
            }
        }
    }

    nonisolated func matchmakerViewController(_ viewController: GKMatchmakerViewController, didFailWithError error: Error) {
        DispatchQueue.main.async {
            MainActor.assumeIsolated {
                guard viewController === self.matchmaker else { return }
                self.fail("Não deu para juntar os jogadores. Confira a internet e tente de novo.")
            }
        }
    }
}

extension GameCenterTransport: GKLocalPlayerListener {
    nonisolated func player(_ player: GKPlayer, didAccept invite: GKInvite) {
        DispatchQueue.main.async {
            MainActor.assumeIsolated {
                // Sai do que estiver aberto; a tela inicial abre a sala em seguida.
                self.stop()
                self.invite = invite
                self.onEvent?(.invited)
            }
        }
    }
}
