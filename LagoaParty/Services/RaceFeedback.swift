import Foundation

/// O que mudou na corrida entre dois quadros e merece som ou vibração.
/// Olha só o estado, então vale igual no host e no cliente.
enum RaceEvent: Equatable {
    case countdown(Int)
    case go
    case hop(long: Bool)
    case land(RaceLeaf)
    case fall
    case arrived(place: Int)
    /// Outro sapo chegou à flor.
    case rivalArrived
    case finished

    static func events(
        from old: RaceGame, at oldClock: TimeInterval, to new: RaceGame, at clock: TimeInterval, localId: String
    ) -> [RaceEvent] {
        // Pista diferente: rodada nova, nada para comparar.
        guard old.course == new.course else { return [] }
        var events: [RaceEvent] = []
        if oldClock < 0 {
            if clock >= 0 {
                events.append(.go)
            } else if secondsLeft(oldClock) != secondsLeft(clock) {
                events.append(.countdown(secondsLeft(clock)))
            }
        }
        if let before = old.racer(localId), let after = new.racer(localId) {
            // Primeiro o pouso, depois o pulo: os dois podem cair no mesmo quadro.
            if after.spot != before.spot, before.swimsUntil == nil {
                if after.finishedAt != nil {
                    events.append(.arrived(place: new.placements.first { $0.id == localId }?.rank ?? 1))
                } else if let leaf = new.course.leaf(at: after.spot) {
                    events.append(.land(leaf))
                }
            }
            if let jump = after.jump, jump != before.jump { events.append(.hop(long: jump.isLong)) }
            if after.falls > before.falls { events.append(.fall) }
        }
        let arrivedBefore = Set(old.racers.filter { $0.finishedAt != nil }.map(\.id))
        if new.racers.contains(where: { $0.id != localId && $0.finishedAt != nil && !arrivedBefore.contains($0.id) }) {
            events.append(.rivalArrived)
        }
        if new.isFinished, !old.isFinished { events.append(.finished) }
        return events
    }

    /// "3, 2, 1" a partir do relógio negativo.
    static func secondsLeft(_ clock: TimeInterval) -> Int { Int((-clock).rounded(.up)) }
}
