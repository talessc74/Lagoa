import CoreGraphics
import Foundation
import Testing
@testable import LagoaParty

/// Equilíbrio da Disputa: ir atrás do vaga-lume ganha de pular sem mirar.
@MainActor
struct FireflyBalanceTests {

    /// Pula sem parar numa folha qualquer ao alcance.
    private func jumpAnywhere(_ playerId: String, in engine: GameEngine, using rng: inout SeededGenerator) {
        if let pad = reachable(playerId, in: engine).randomElement(using: &rng) {
            engine.jump(playerId: playerId, to: pad.id)
        }
    }

    /// Vai folha a folha até o vaga-lume e só pula nele depois que pousa.
    private func chaseFirefly(_ playerId: String, in engine: GameEngine) {
        guard let me = engine.player(playerId),
              let target = engine.fireflies.first?.targetPadId.flatMap({ engine.pad($0) }) else { return }
        let options = reachable(playerId, in: engine)
        if options.contains(where: { $0.id == target.id }) {
            if target.hasFirefly { engine.jump(playerId: playerId, to: target.id) }
            return
        }
        func left(from point: CGPoint) -> CGFloat { PondGeometry.distance(point, target.position) }
        let closer = options.filter { $0.type != .unstable && left(from: $0.position) < left(from: me.position) }
        if let next = closer.min(by: { left(from: $0.position) < left(from: $1.position) }) {
            engine.jump(playerId: playerId, to: next.id)
        }
    }

    private func reachable(_ playerId: String, in engine: GameEngine) -> [LilyPad] {
        guard let me = engine.player(playerId) else { return [] }
        return engine.pads.filter {
            $0.id != me.currentPadId && !engine.isOccupied($0.id, excluding: playerId)
                && PondGeometry.distance($0.position, me.position) <= engine.reach(for: playerId)
        }
    }

    @Test(arguments: Difficulty.allCases, [UInt64(1), 2, 3])
    func quemCacaOVagaLumeGanhaDeQuemPulaSemMirar(_ difficulty: Difficulty, _ seed: UInt64) {
        let players = ["cacador", "pulador"].map { PlayerState(id: $0, name: $0, colorHex: "#2EAD5B") }
        let config = GameConfig(settings: MatchSettings(mode: .versus, duration: 120, difficulty: difficulty))
        let engine = GameEngine(players: players, config: config, seed: seed)
        var rng = SeededGenerator(seed: seed)
        engine.start()
        while engine.phase == .playing {
            // O pulador decide quatro vezes por segundo; o caçador, com calma, duas.
            jumpAnywhere("pulador", in: engine, using: &rng)
            chaseFirefly("cacador", in: engine)
            engine.advance(by: 0.25)
            jumpAnywhere("pulador", in: engine, using: &rng)
            engine.advance(by: 0.25)
        }
        let hunter = engine.player("cacador")!
        let jumper = engine.player("pulador")!
        #expect(engine.stats["pulador"]!.jumps > 2 * engine.stats["cacador"]!.jumps)
        #expect(hunter.score > jumper.score)
    }
}
