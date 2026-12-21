import CoreGraphics
import Foundation
import Testing
@testable import LagoaParty

/// Etapa 3: host (autoridade) e cliente (espelho) conversando por fotos do estado.
@MainActor
struct MultiplayerEngineTests {

    nonisolated private static let quiet: GameConfig = {
        var config = GameConfig()
        config.spawnInterval = 10_000
        return config
    }()

    private func frog(_ id: String) -> PlayerState {
        PlayerState(id: id, name: id, colorHex: "#2EAD5B")
    }

    /// Host com três folhas em linha (0,2 de altura entre elas) e os sapos dados.
    private func hostEngine(players: [String] = ["host", "cli"], startPadIds: [Int] = [0, 2]) -> GameEngine {
        let engine = GameEngine(players: players.map(frog), config: Self.quiet, seed: 1)
        let step = 0.2 / PondGeometry.aspect
        let pads = (0..<3).map { LilyPad(id: $0, position: CGPoint(x: 0.3 + CGFloat($0) * step, y: 0.5), radius: 0.06, type: .normal) }
        engine.start(pads: pads, startPadIds: startPadIds)
        return engine
    }

    /// Cliente espelhando o host, guardando os pedidos de pulo que mandaria.
    private func mirror(of host: GameEngine, requests: Box<[(Int, CGPoint)]>) -> GameEngine {
        let client = GameEngine(players: [], isMirror: true)
        client.onJumpRequest = { requests.value.append(($0, $1)) }
        client.apply(host.snapshot(matchId: 1, sequence: 1))
        return client
    }

    final class Box<T> {
        var value: T
        init(_ value: T) { self.value = value }
    }

    // MARK: Espelho

    @Test func mirrorShowsExactlyTheHostState() {
        let host = hostEngine()
        host.jump(playerId: "host", to: 1)
        host.advance(by: 0.1)
        let client = mirror(of: host, requests: Box([]))
        #expect(client.players == host.players)
        #expect(client.pads == host.pads)
        #expect(client.clock == host.clock)
        #expect(client.jumps == host.jumps)
        #expect(client.secondsRemaining == host.secondsRemaining)
        #expect(client.phase == .playing)
    }

    @Test func mirrorTapSendsRequestInsteadOfJumping() {
        let host = hostEngine()
        let requests = Box<[(Int, CGPoint)]>([])
        let client = mirror(of: host, requests: requests)
        let target = client.pad(1)!.position
        let tap = CGPoint(x: target.x + 0.01, y: target.y)

        #expect(client.handleTap(playerId: "cli", at: tap) == .requested)
        #expect(requests.value.count == 1)
        #expect(requests.value.first?.0 == 1)
        #expect(abs((requests.value.first?.1.x ?? 0) - 0.01) < 0.0001)
        // Quem decide é o host: o espelho não mexe no sapo nem pontua.
        #expect(client.player("cli")?.currentPadId == 2)
        #expect(client.player("cli")?.isJumping == false)
        #expect(client.player("cli")?.score == 0)
    }

    @Test func mirrorDoesNotRepeatARequestWhileWaitingForTheHost() {
        let host = hostEngine()
        let requests = Box<[(Int, CGPoint)]>([])
        let client = mirror(of: host, requests: requests)
        client.jump(playerId: "cli", to: 1)
        #expect(client.jump(playerId: "cli", to: 1) == .busy)
        #expect(requests.value.count == 1)
        client.advance(by: GameEngine.jumpRequestTimeout + 0.05)
        #expect(client.jump(playerId: "cli", to: 1) == .requested)
        #expect(requests.value.count == 2)
    }

    @Test func mirrorRejectsLocallyWhatTheHostWouldReject() {
        // cli em 2 e host em 1: a folha 1 está ocupada e a 0 está longe demais.
        let host = hostEngine(startPadIds: [1, 2])
        let requests = Box<[(Int, CGPoint)]>([])
        let client = mirror(of: host, requests: requests)
        #expect(client.jump(playerId: "cli", to: 1) == .occupied)
        #expect(client.jump(playerId: "cli", to: 0) == .tooFar)
        #expect(requests.value.isEmpty)
        #expect(client.effects.contains { $0.kind == .shake(playerId: "cli") && $0.id < 0 })
    }

    @Test func mirrorCannotStartOrPauseTheMatch() {
        let host = hostEngine()
        let client = mirror(of: host, requests: Box([]))
        let before = client.pads
        client.start()
        client.togglePause()
        #expect(client.pads == before)
        #expect(client.isPaused == false)
    }

    @Test func mirrorOnlyMovesTheClockBetweenSnapshots() {
        let host = hostEngine()
        host.jump(playerId: "host", to: 1)
        let client = mirror(of: host, requests: Box([]))
        client.advance(by: 0.2)
        #expect(abs(client.clock - 0.2) < 0.0001)
        // O sapo do host segue o arco, mas o pouso (e os pontos) só vêm do host.
        #expect(client.player("host")?.position != host.pad(0)?.position)
        client.advance(by: 1)
        #expect(client.player("host")?.isJumping == true)
        #expect(client.player("host")?.score == 0)
    }

    @Test func mirrorFollowsHostPauseAndFinish() {
        let host = hostEngine()
        let client = mirror(of: host, requests: Box([]))
        host.togglePause()
        client.apply(host.snapshot(matchId: 1, sequence: 2))
        #expect(client.isPaused)
        client.advance(by: 1)
        #expect(client.clock == host.clock)

        host.togglePause()
        host.advance(by: Self.quiet.duration + 1)
        client.apply(host.snapshot(matchId: 1, sequence: 3))
        #expect(client.phase == .finished)
        #expect(client.stats == host.stats)
    }

    // MARK: Host

    @Test func remoteJumpUsesTheHostRules() {
        let host = hostEngine()
        #expect(host.remoteJump(playerId: "cli", to: 1, aimOffset: .zero) == .jumped)
        #expect(host.remoteJump(playerId: "host", to: 1, aimOffset: .zero) == .occupied)
        host.advance(by: host.config.jumpDuration + 0.05)
        #expect(host.player("cli")?.score == Scoring.landing + Scoring.centerBonus)
    }

    @Test func remoteJumpAimFarFromTheCenterGetsNoBonus() {
        let host = hostEngine()
        host.remoteJump(playerId: "cli", to: 1, aimOffset: CGPoint(x: 0.05, y: 0))
        host.advance(by: host.config.jumpDuration + 0.05)
        #expect(host.player("cli")?.score == Scoring.landing)
    }

    @Test func remoteJumpIgnoresInvalidAim() {
        let host = hostEngine()
        #expect(host.remoteJump(playerId: "cli", to: 1, aimOffset: CGPoint(x: CGFloat.nan, y: .infinity)) == .jumped)
        #expect(host.remoteJump(playerId: "cli", to: 99, aimOffset: .zero) == .busy)
    }

    @Test func clientJumpRoundTripThroughTheNetworkPacket() throws {
        let host = hostEngine()
        let requests = Box<[(Int, CGPoint)]>([])
        let client = mirror(of: host, requests: requests)
        client.jump(playerId: "cli", to: 1)

        // Pedido vai pela "rede"…
        let (padId, offset) = try #require(requests.value.first)
        let packet = try NetworkPacket.decode(NetworkPacket.playerJump(playerId: "cli", targetPadId: padId, aimOffset: offset).encoded())
        guard case .playerJump(let playerId, let target, let aim) = packet else {
            Issue.record("pacote errado")
            return
        }
        #expect(host.remoteJump(playerId: playerId, to: target, aimOffset: aim) == .jumped)
        host.advance(by: host.config.jumpDuration + 0.05)

        // …e a foto volta.
        let snapshotPacket = try NetworkPacket.decode(NetworkPacket.stateUpdate(host.snapshot(matchId: 1, sequence: 2)).encoded())
        guard case .stateUpdate(let snapshot) = snapshotPacket else {
            Issue.record("pacote errado")
            return
        }
        client.apply(snapshot)
        #expect(client.player("cli")?.currentPadId == 1)
        #expect(client.player("cli")?.score == host.player("cli")?.score)
    }

    @Test func eventsBumpTheRevision() {
        let host = hostEngine()
        let start = host.revision
        host.jump(playerId: "host", to: 1)
        #expect(host.revision > start)
        let afterJump = host.revision
        host.togglePause()
        #expect(host.revision > afterJump)
    }

    @Test func leavingPlayerFreesThePad() {
        let host = hostEngine(startPadIds: [0, 1])
        #expect(host.jump(playerId: "host", to: 1) == .occupied)
        host.removePlayer("cli")
        #expect(host.player("cli") == nil)
        #expect(host.jump(playerId: "host", to: 1) == .jumped)
    }

    @Test func playersCanOnlyChangeOutsideAMatch() {
        let host = hostEngine()
        host.setPlayers([frog("x")])
        #expect(host.players.map(\.id) == ["host", "cli"])
        host.advance(by: Self.quiet.duration + 1)
        host.setPlayers([frog("x")])
        host.start()
        #expect(host.players.map(\.id) == ["x"])
    }

    @Test func fourFrogsStartOnDifferentPads() {
        for seed in UInt64(1)...20 {
            let engine = GameEngine(players: ["a", "b", "c", "d"].map(frog), seed: seed)
            engine.start()
            let pads = Set(engine.players.map(\.currentPadId))
            #expect(pads.count == 4, "semente \(seed)")
        }
    }
}
