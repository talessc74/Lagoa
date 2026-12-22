import Foundation
import Testing
@testable import LagoaParty

/// A simulação da Corrida não pode ensinar regra errada.
struct RacePreviewTests {
    @Test func verdeSoPulaNoQueAlcanca() {
        var col = 0
        for hop in RacePreview.greenHops {
            let leaf = col == 0 ? nil : RacePreview.greenLeaves[col - 1]
            let reach = leaf == .lotus ? RaceRules.lotusReach : RaceRules.reach
            let distance = RacePreview.greenX(hop.col, at: hop.at) - RacePreview.greenX(col, at: hop.at)
            #expect(distance <= reach, "\(col) → \(hop.col)")
            col = hop.col
        }
        #expect(col == RacePreview.greenLeaves.count + 1)
    }

    @Test func esperarACorrentezaFazDiferenca() {
        let begin = RacePreview.start(of: 1)
        #expect(RacePreview.greenX(2, at: begin) - 1 > RaceRules.reach)
        #expect(RacePreview.greenHops[1].at > begin)
    }

    @Test func azulCaiPorqueDemorouNaRachada() {
        let last = RacePreview.blueHops.last
        #expect(last.map { RacePreview.blueLeaves[$0.col - 1] } == .cracked)
        let waited = RacePreview.blueSinks - (last?.at ?? 0) - HopTrack.hopDuration
        #expect(waited >= RaceRules(difficulty: .calm).sinkDelay)
    }

    @Test func layoutAchaAFolhaTocada() {
        let course = RaceCourse(rules: RaceRules(difficulty: .calm), columns: [[.firm, .firm], [.firm, .firm]])
        let layout = RaceLayout(size: CGSize(width: 800, height: 270), camera: 0)
        for row in 0..<2 {
            let spot = RaceSpot(1, row)
            let center = layout.point(x: 1, y: Double(row))
            #expect(layout.target(at: center, from: .start, on: course, clock: 0) == spot)
        }
        // Alvo grande para dedo de criança, mesmo no iPhone deitado.
        #expect(layout.leafRadius * 2 >= 60)
        #expect(layout.target(at: CGPoint(x: 5, y: 5), from: .start, on: course, clock: 0) == nil)
    }
}

@MainActor
struct RacePickerTests {
    @Test func sozinhoCorreContraOComputadorENaSalaPrecisaDeDois() {
        #expect(GamePickerView.action(for: .race, in: .solo) == .play)
        #expect(GamePickerView.note(for: .race, in: .solo) == "Você contra o computador")
        #expect(GamePickerView.note(for: .race, in: .room(playerCount: 1)) == "Precisa de 2 sapinhos na sala")
        #expect(GamePickerView.note(for: .race, in: .room(playerCount: 4)) == nil)
    }

    @Test func resultadoMostraTempoOuQuantoFaltou() {
        let course = RaceCourse(rules: RaceRules(difficulty: .calm), columns: [[.firm, .firm], [.firm, .firm]])
        var racer = Racer(id: "ana")
        #expect(RaceResultsCard.result(of: racer, on: course) == "faltaram 3 pulos")
        racer.spot = RaceSpot(2, 0)
        #expect(RaceResultsCard.result(of: racer, on: course) == "faltou 1 pulo")
        racer.finishedAt = 12.44
        #expect(RaceResultsCard.result(of: racer, on: course) == "12,4 s")
    }
}
