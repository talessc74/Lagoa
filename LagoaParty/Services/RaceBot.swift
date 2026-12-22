import Foundation

/// Sapo do computador na Corrida da Lagoa. Joga com as mesmas regras de uma
/// pessoa: só pula no que alcança, cai se demora e espera a correnteza.
struct RaceBot {
    /// Tempo parado em cada folha antes de pular.
    let reaction: ClosedRange<TimeInterval>
    /// Chance de pular em qualquer folha sem olhar se ela é boa.
    let carelessness: Double

    init(difficulty: Difficulty) {
        switch difficulty {
        case .calm:
            reaction = 0.9...1.9
            carelessness = 0.5
        case .breeze:
            reaction = 0.55...1.25
            carelessness = 0.3
        case .current:
            reaction = 0.25...0.75
            carelessness = 0.15
        }
    }

    func pause<G: RandomNumberGenerator>(using rng: inout G) -> TimeInterval {
        .random(in: reaction, using: &rng)
    }

    /// Escolhe entre as folhas que já alcança; `nil` se não há nenhuma.
    func choose<G: RandomNumberGenerator>(from targets: [RaceSpot], on course: RaceCourse, using rng: inout G) -> RaceSpot? {
        if Double.random(in: 0..<1, using: &rng) < carelessness { return targets.randomElement(using: &rng) }
        func value(_ spot: RaceSpot) -> Double {
            let leaf = course.leaf(at: spot)
            return Double(spot.col) + (leaf == .lotus ? 0.5 : leaf == .cracked ? -0.5 : 0)
        }
        let best = targets.map(value).max()
        return targets.filter { value($0) == best }.randomElement(using: &rng)
    }
}
