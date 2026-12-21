import CoreGraphics
import Foundation
import Testing
import UIKit
@testable import LagoaParty

// MARK: - Sons

struct SoundSynthTests {
    @Test func pentatonicaSobeEmOitavas() {
        #expect(abs(Pentatonic.frequency(step: 0) - 261.63) < 0.01)
        #expect(abs(Pentatonic.frequency(step: 5) - 523.26) < 0.05)
        #expect(abs(Pentatonic.frequency(step: -5) - 130.815) < 0.05)
        // Mi = 4 semitons acima de dó; lá = 9.
        #expect(abs(Pentatonic.frequency(step: 2) - 261.63 * pow(2, 4.0 / 12)) < 0.01)
        #expect(abs(Pentatonic.frequency(step: 4) - 261.63 * pow(2, 9.0 / 12)) < 0.01)
    }

    @Test func notaDoPousoSobeComOCombo() {
        let steps = (1...10).map { Pentatonic.landingStep(combo: $0) }
        #expect(steps == Array(5...14))
        #expect(Pentatonic.landingStep(combo: 0) == 5)
        #expect(Pentatonic.landingStep(combo: 99) == 14)
    }

    static let allEffects: [SoundEffect] = [
        .jump, .boing, .land(combo: 1), .land(combo: 10), .centerLand(combo: 3), .firefly, .splash,
        .blocked, .drip, .wobble, .tick(final: false), .tick(final: true), .stageChime, .fanfare, .twinkle, .start,
        .messageSent, .messageReceived,
    ]

    @Test(arguments: allEffects)
    func todoSomTemAudioSemEstourar(_ effect: SoundEffect) {
        let samples = SoundSynth.samples(for: effect)
        #expect(!samples.isEmpty)
        #expect(samples.count < Int(SoundSynth.sampleRate * 2.5))
        let peak = samples.map(abs).max() ?? 0
        #expect(peak > 0.1)
        #expect(peak <= 0.71)
        #expect(samples.allSatisfy { $0.isFinite })
        // Termina em silêncio (sem estalo no fim).
        #expect(abs(samples.last ?? 1) < 0.01)
    }

    @Test func somEhDeterministico() {
        #expect(SoundSynth.samples(for: .splash) == SoundSynth.samples(for: .splash))
    }

    @Test func fundoDaLagoaFechaOLoopSemSaltoEFicaBaixinho() {
        let loop = SoundSynth.ambientPond(duration: 4)
        #expect(loop.count == Int(4 * SoundSynth.sampleRate))
        let jump = abs((loop.first ?? 0) - (loop.last ?? 0))
        #expect(jump < 0.05)
        let peak = loop.map(abs).max() ?? 0
        #expect(peak > 0.05)
        #expect(peak < 0.95)
        #expect(loop.allSatisfy { $0.isFinite })
    }

    @Test func coaxarPulsa() {
        let croak = SoundSynth.croak(pitch: 200, pulses: 4)
        #expect(!croak.isEmpty)
        // Entre um pulso e outro o som quase some.
        let gap = Int(SoundSynth.sampleRate / 28)
        #expect(abs(croak[gap]) < 0.05)
        #expect((croak.map(abs).max() ?? 0) > 0.9)
    }
}

// MARK: - Acontecimentos para som e vibração

struct FeedbackFrameTests {
    typealias Frog = FeedbackFrame.Frog

    private func frog(score: Int = 0, combo: Int = 0, jumping: Bool = false, water: Bool = false, pad: Int = 0,
                      center: Int = 0, fireflies: Int = 0, elastic: Bool = false) -> Frog {
        Frog(score: score, combo: combo, isJumping: jumping, isInWater: water, padId: pad,
             centerLandings: center, fireflies: fireflies, jumpFromElastic: elastic)
    }

    private func frame(_ frogs: [String: Frog], phase: GamePhase = .playing, seconds: Int = 100, stage: MatchStage = .calm,
                       pads: Set<Int> = [0, 1, 2], sinking: Set<Int> = [], fireflies: Set<Int> = [], paused: Bool = false) -> FeedbackFrame {
        FeedbackFrame(phase: phase, isPaused: paused, secondsRemaining: seconds, stage: stage, frogs: frogs,
                      padIds: pads, sinkingPads: sinking, fireflyPads: fireflies)
    }

    @Test func primeiroQuadroNaoTocaNada() {
        #expect(frame(["a": frog()]).events(since: nil, localPlayerId: "a").isEmpty)
    }

    @Test func puloEPousoDoSapoLocal() {
        let before = frame(["a": frog(pad: 0)])
        let air = frame(["a": frog(jumping: true, pad: 1)])
        #expect(air.events(since: before, localPlayerId: "a") == [.jump(local: true, elastic: false)])
        let landed = frame(["a": frog(score: 25, combo: 1, pad: 1, center: 1)])
        #expect(landed.events(since: air, localPlayerId: "a") == [.land(local: true, combo: 1, center: true, firefly: false)])
    }

    @Test func puloDaFlorDeLotusEDeOutroSapo() {
        let before = frame(["b": frog()])
        let air = frame(["b": frog(jumping: true, elastic: true)])
        #expect(air.events(since: before, localPlayerId: "a") == [.jump(local: false, elastic: true)])
    }

    @Test func vagaLumeConta() {
        let before = frame(["a": frog(jumping: true)])
        let after = frame(["a": frog(score: 110, combo: 1, fireflies: 1)])
        #expect(after.events(since: before, localPlayerId: "a") == [.land(local: true, combo: 1, center: false, firefly: true)])
    }

    @Test func pousoRepetidoNaoPontuaMasFazBarulhinho() {
        let before = frame(["a": frog(score: 10, jumping: true)])
        let after = frame(["a": frog(score: 10)])
        #expect(after.events(since: before, localPlayerId: "a") == [.softLand(local: true)])
    }

    @Test func folhaAfundaComOSapoUmSplashSo() {
        let before = frame(["a": frog(pad: 2)], sinking: [2])
        let after = frame(["a": frog(water: true, pad: -1)], pads: [0, 1])
        #expect(after.events(since: before, localPlayerId: "a") == [.fall(local: true)])
    }

    @Test func folhaVaziaAfundando() {
        let before = frame(["a": frog(pad: 0)], sinking: [2])
        let after = frame(["a": frog(pad: 0)], pads: [0, 1])
        #expect(after.events(since: before, localPlayerId: "a") == [.padSank])
    }

    @Test func avisoQuandoAFolhaDoSapoLocalVaiAfundar() {
        let before = frame(["a": frog(pad: 2)])
        let after = frame(["a": frog(pad: 2)], sinking: [2])
        #expect(after.events(since: before, localPlayerId: "a") == [.sinking(underLocal: true)])
        #expect(after.events(since: before, localPlayerId: "b") == [.sinking(underLocal: false)])
    }

    @Test func contagemNosUltimosCincoSegundos() {
        let frogs = ["a": frog()]
        #expect(frame(frogs, seconds: 6).events(since: frame(frogs, seconds: 7), localPlayerId: "a").isEmpty)
        #expect(frame(frogs, seconds: 5).events(since: frame(frogs, seconds: 6), localPlayerId: "a") == [.countdown(5)])
        #expect(frame(frogs, seconds: 1).events(since: frame(frogs, seconds: 2), localPlayerId: "a") == [.countdown(1)])
    }

    @Test func faseNovaEVagaLumeNovo() {
        let frogs = ["a": frog()]
        let after = frame(frogs, stage: .current, fireflies: [1])
        #expect(after.events(since: frame(frogs), localPlayerId: "a") == [.fireflyAppeared, .stage(.current)])
    }

    @Test func fimDePartidaSabeQuemGanhou() {
        let before = frame(["a": frog(score: 50), "b": frog(score: 30)], seconds: 1)
        let after = frame(["a": frog(score: 50), "b": frog(score: 30)], phase: .finished, seconds: 0)
        #expect(after.events(since: before, localPlayerId: "a") == [.finished(localWon: true)])
        #expect(after.events(since: before, localPlayerId: "b") == [.finished(localWon: false)])
    }

    @Test func rodadaNovaSoAvisaQueComecou() {
        let ended = frame(["a": frog(score: 50)], phase: .finished, seconds: 0)
        let restarted = frame(["a": frog(score: 0)], seconds: 120)
        #expect(restarted.events(since: ended, localPlayerId: "a") == [.started])
    }

    @MainActor
    @Test func quadroDoMotorReconhecePuloDaFlorDeLotus() {
        var config = GameConfig()
        config.spawnInterval = 10_000
        let engine = GameEngine(players: [PlayerState(id: "a", name: "A", colorHex: FrogColor.esmeralda.hex)], config: config, seed: 1)
        let step = 0.2 / PondGeometry.aspect
        engine.start(pads: [
            LilyPad(id: 0, position: CGPoint(x: 0.3, y: 0.5), radius: 0.06, type: .elastic),
            LilyPad(id: 1, position: CGPoint(x: 0.3 + step, y: 0.5), radius: 0.06, type: .normal),
        ], startPadIds: [0])
        let before = FeedbackFrame(engine: engine)
        #expect(engine.jump(playerId: "a", to: 1) == .jumped)
        let after = FeedbackFrame(engine: engine)
        #expect(after.events(since: before, localPlayerId: "a") == [.jump(local: true, elastic: true)])
    }
}

// MARK: - Pódio

struct RoundSummaryTests {
    private func player(_ id: String, _ score: Int) -> PlayerState {
        PlayerState(id: id, name: id, colorHex: FrogColor.esmeralda.hex, score: score)
    }

    @Test func ordemDoPodioEEmpate() {
        let summary = RoundSummary(players: [player("Téo", 90), player("Bia", 150), player("Lucas", 90), player("Ana", 10)], stats: [:])
        #expect(summary.placements.map(\.player.name) == ["Bia", "Lucas", "Téo", "Ana"])
        #expect(summary.placements.map(\.rank) == [1, 2, 2, 4])
        // Desenho: 2º à esquerda, 1º no meio, 3º à direita; o 4º fica embaixo.
        #expect(summary.podium.map(\.player.name) == ["Lucas", "Bia", "Téo"])
        #expect(summary.others.map(\.player.name) == ["Ana"])
    }

    @Test func podioComUmOuDoisJogadores() {
        #expect(RoundSummary(players: [player("Bia", 10)], stats: [:]).podium.map(\.player.name) == ["Bia"])
        #expect(RoundSummary(players: [player("Bia", 10), player("Téo", 20)], stats: [:]).podium.map(\.player.name) == ["Bia", "Téo"])
    }

    @Test func destaquesDaRodada() {
        let players = [player("Bia", 100), player("Lucas", 80), player("Téo", 60)]
        let stats = [
            "Bia": PlayerStats(jumps: 10, bestCombo: 5, centerLandings: 2, fireflies: 3),
            "Lucas": PlayerStats(jumps: 10, bestCombo: 7, centerLandings: 4, fireflies: 0),
            "Téo": PlayerStats(jumps: 10, bestCombo: 3, centerLandings: 4, fireflies: 0),
        ]
        let highlights = RoundSummary(players: players, stats: stats).highlights
        #expect(highlights.map(\.kind) == [.bestCombo, .fireflyHunter, .precision])
        #expect(highlights[0].names == "Lucas")
        #expect(highlights[0].valueText == "x7")
        #expect(highlights[1].names == "Bia")
        // Empate na precisão: os dois levam.
        #expect(highlights[2].names == "Lucas e Téo")
        #expect(highlights[2].detail == "Lucas e Téo · pulos no centro")
    }

    @Test func semDestaqueQuandoNinguemFez() {
        let stats = ["Bia": PlayerStats(jumps: 3, bestCombo: 1, centerLandings: 0, fireflies: 0)]
        #expect(RoundSummary(players: [player("Bia", 30)], stats: stats).highlights.isEmpty)
    }
}

// MARK: - Fontes

struct FontTests {
    @Test func fontesDoDesignSystemEstaoNoApp() {
        let display = AppFont.uiFont(family: AppFont.displayFamily, weight: 800, size: 20)
        let body = AppFont.uiFont(family: AppFont.bodyFamily, weight: 700, size: 20)
        #expect(display?.familyName == "Baloo 2")
        #expect(body?.familyName == "Nunito")
    }

    @Test func pesoDaFonteVariavelMuda() throws {
        let regular = try #require(AppFont.uiFont(family: AppFont.displayFamily, weight: 400, size: 40))
        let heavy = try #require(AppFont.uiFont(family: AppFont.displayFamily, weight: 800, size: 40))
        let text = "Lagoa Party" as NSString
        let regularWidth = text.size(withAttributes: [.font: regular]).width
        let heavyWidth = text.size(withAttributes: [.font: heavy]).width
        #expect(heavyWidth > regularWidth)
    }
}
