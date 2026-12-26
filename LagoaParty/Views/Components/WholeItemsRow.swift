import SwiftUI

/// Quantos botões cabem inteiros numa fileira, e com que largura.
struct WholeItemsLayout: Equatable {
    let visible: Int
    let itemWidth: CGFloat
    /// Quantas vezes a fileira passa de lado até mostrar todos.
    let pages: Int
    private let count: Int

    init(count: Int, available: CGFloat, minWidth: CGFloat, spacing: CGFloat) {
        let fitting = Int((available + spacing) / (minWidth + spacing))
        visible = max(1, min(count, fitting))
        itemWidth = max(0, (available - CGFloat(visible - 1) * spacing) / CGFloat(visible))
        pages = max(1, (count + visible - 1) / visible)
        self.count = count
    }

    /// Página em que está a fileira quando `first` é o primeiro botão à vista.
    func page(first: Int) -> Int {
        let last = count - visible
        guard last > 0 else { return 0 }
        let progress = Double(min(max(first, 0), last)) / Double(last)
        return Int((progress * Double(pages - 1)).rounded())
    }
}

/// Fileira de botões que nunca corta nenhum na borda: mostra só os que cabem
/// inteiros, para sempre no começo de um, e as bolinhas avisam que há mais ao lado.
struct WholeItemsRow<Item, ID: Hashable, Content: View>: View {
    let items: [Item]
    let id: KeyPath<Item, ID>
    let minWidth: CGFloat
    let spacing: CGFloat
    let height: CGFloat
    /// Recebe o item e a largura que ele deve ocupar.
    let content: (Item, CGFloat) -> Content

    /// Quanto a fileira já andou para o lado.
    @State private var scrolled: CGFloat = 0

    init(
        _ items: [Item], id: KeyPath<Item, ID>, minWidth: CGFloat, spacing: CGFloat, height: CGFloat,
        @ViewBuilder content: @escaping (Item, CGFloat) -> Content
    ) {
        self.items = items
        self.id = id
        self.minWidth = minWidth
        self.spacing = spacing
        self.height = height
        self.content = content
    }

    var body: some View {
        GeometryReader { geo in
            let layout = WholeItemsLayout(count: items.count, available: geo.size.width, minWidth: minWidth, spacing: spacing)
            ScrollView(.horizontal) {
                HStack(alignment: .top, spacing: spacing) {
                    ForEach(items, id: id) { content($0, layout.itemWidth) }
                }
                .scrollTargetLayout()
                // No alto: centrada, a sombra dos botões passava da borda de baixo e saía cortada.
                .frame(height: height, alignment: .top)
                .onGeometryChange(for: CGFloat.self) { -$0.frame(in: .scrollView).minX } action: { scrolled = $0 }
            }
            .scrollIndicators(.hidden)
            .scrollTargetBehavior(.viewAligned)
            .scrollDisabled(layout.pages == 1)
            // Na folga entre as fileiras, para a conversa não perder altura.
            .overlay(alignment: .bottom) {
                if layout.pages > 1 { dots(layout).offset(y: 7) }
            }
        }
        .frame(height: height)
    }

    private func dots(_ layout: WholeItemsLayout) -> some View {
        let current = layout.page(first: Int((scrolled / (layout.itemWidth + spacing)).rounded()))
        return HStack(spacing: 4) {
            ForEach(0..<layout.pages, id: \.self) { page in
                Circle()
                    .fill(page == current ? Palette.inkSoft : Palette.lineStrong)
                    .frame(width: 5, height: 5)
            }
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}
