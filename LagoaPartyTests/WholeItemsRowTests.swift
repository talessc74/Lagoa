import CoreGraphics
import Testing
@testable import LagoaParty

/// Os atalhos da conversa aparecem inteiros em qualquer iPhone deitado.
struct WholeItemsRowTests {
    /// Do iPhone SE (667 pt, sem recorte) ao Pro Max, já sem as áreas seguras:
    /// painel fixo de 27% e painel que abre por cima.
    private static let panels: [CGFloat] = [667, 712, 724, 734, 750, 832].flatMap { width in
        [width * 0.27 - 16, min(320, width * 0.44) - 24]
    }

    @Test(arguments: panels)
    func emojisAndPhrasesFitWhole(panel: CGFloat) {
        let emojis = WholeItemsLayout(count: 6, available: panel - 47, minWidth: 44, spacing: 3)
        let phrases = WholeItemsLayout(count: 4, available: panel, minWidth: 76, spacing: 8)
        let rows: [(WholeItemsLayout, CGFloat, CGFloat, CGFloat)] = [(emojis, panel - 47, 3, 44), (phrases, panel, 8, 76)]
        for (layout, available, spacing, minWidth) in rows {
            let used = CGFloat(layout.visible) * layout.itemWidth + CGFloat(layout.visible - 1) * spacing
            #expect(abs(used - available) < 0.01)
            #expect(layout.itemWidth >= minWidth)
            #expect(layout.visible >= 2)
        }
    }

    @Test func dotsFollowTheRow() {
        let layout = WholeItemsLayout(count: 6, available: 138, minWidth: 44, spacing: 3)
        #expect(layout.visible == 3)
        #expect(layout.pages == 2)
        #expect(layout.page(first: 0) == 0)
        #expect(layout.page(first: 3) == 1)
    }

    @Test func noDotsWhenEverythingFits() {
        let layout = WholeItemsLayout(count: 4, available: 400, minWidth: 76, spacing: 8)
        #expect(layout.visible == 4)
        #expect(layout.pages == 1)
        #expect(layout.page(first: 0) == 0)
    }
}
