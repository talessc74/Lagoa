import Foundation
import Observation

/// Trilha do Sapo (regras em `Design/TrilhaDoSapo.md`), por enquanto para um jogador.
/// Guarda a corrida, o relógio e a pausa; a física fica em `TrailRun`.
@MainActor
@Observable
final class TrailEngine: Identifiable {
    enum Phase { case playing, finished }

    /// Depois de encostar na flor, a festa dura isto antes do resultado.
    static let celebration: TimeInterval = 1.4

    let id = UUID()
    let player: PlayerState
    let difficulty: Difficulty

    private(set) var phase = Phase.playing
    private(set) var isPaused = false
    /// Muda a cada quadro; quem desenha é a linha do tempo da tela.
    @ObservationIgnored private(set) var run: TrailRun
    @ObservationIgnored var input = TrailInput()

    @ObservationIgnored private var lastNow: TimeInterval?
    @ObservationIgnored private var leftover = 0.0

    init(player: PlayerState, difficulty: Difficulty, level: TrailLevel? = nil) {
        self.player = player.identity
        self.difficulty = difficulty
        run = level.map { TrailRun(level: $0, difficulty: difficulty) } ?? Self.newRun(difficulty)
    }

    /// A trilha não acaba sozinha: quem joga diz quando chega.
    func finish() {
        isPaused = false
        input = TrailInput()
        phase = .finished
    }

    private static func newRun(_ difficulty: Difficulty) -> TrailRun {
        TrailRun(seed: TrailMaker.newSeed(), difficulty: difficulty)
    }

    /// Recomeçar também é partida nova: o caminho muda.
    func restart() {
        run = Self.newRun(difficulty)
        input = TrailInput()
        leftover = 0
        isPaused = false
        phase = .playing
    }

    func setPaused(_ paused: Bool) {
        guard phase == .playing else { return }
        isPaused = paused
        input = TrailInput()
    }

    /// Devolve o que aconteceu desde o último quadro.
    @discardableResult
    func tick(now: TimeInterval) -> [TrailEvent] {
        defer { lastNow = now }
        guard let lastNow else { return [] }
        return advance(by: min(max(0, now - lastNow), 0.1))
    }

    @discardableResult
    func advance(by delta: TimeInterval) -> [TrailEvent] {
        guard !isPaused, phase == .playing else { return [] }
        leftover += delta
        while leftover >= TrailRun.step {
            leftover -= TrailRun.step
            run.advance(input)
        }
        if let arrival = run.finishedAt, run.clock >= arrival + Self.celebration { phase = .finished }
        return run.takeEvents()
    }
}
