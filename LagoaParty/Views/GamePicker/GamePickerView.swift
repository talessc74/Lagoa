import SwiftUI

/// Tela de escolha: a lista de jogos à esquerda e, à direita, a simulação do
/// jogo tocado. Tocar na lista só mostra; quem começa é o botão grande.
/// Sem sala aberta, ela é a tela inicial do app e ganha a barra com sapo e salas.
struct GamePickerView: View {
    enum Place: Equatable {
        /// Tela inicial: sozinho neste aparelho, sem sala aberta.
        case solo
        /// Escolhendo o jogo da sala.
        case room(playerCount: Int)
        /// Somando um jogo à lista de próximos da sala.
        case nextUp(playerCount: Int)
    }

    /// O que o botão grande faz com o jogo escolhido.
    enum Action: Equatable {
        case play
        case createRoom
        case chooseForRoom
        case addToQueue
    }

    private enum Sheet: Identifiable {
        case frog, rules
        var id: Self { self }
    }

    let place: Place
    let isActive: Bool
    /// Aviso de conexão que falhou (só na tela inicial).
    let notice: String?
    let onAction: (Action, GameMode) -> Void
    let onJoinRoom: () -> Void
    let onPlayOnline: (() -> Void)?
    let onBack: () -> Void

    @State private var selected: GameMode
    @State private var sheet: Sheet?

    /// `onJoinRoom` vale na tela inicial; `onBack`, na sala.
    init(
        initial: GameMode, place: Place, isActive: Bool = true, notice: String? = nil,
        onAction: @escaping (Action, GameMode) -> Void,
        onJoinRoom: @escaping () -> Void = {}, onPlayOnline: (() -> Void)? = nil,
        onBack: @escaping () -> Void = {}
    ) {
        self.place = place
        self.isActive = isActive
        self.notice = notice
        self.onAction = onAction
        self.onJoinRoom = onJoinRoom
        self.onPlayOnline = onPlayOnline
        self.onBack = onBack
        _selected = State(initialValue: initial)
    }

    var body: some View {
        GeometryReader { geo in
            let compact = geo.size.height < 520
            VStack(alignment: .leading, spacing: compact ? 8 : 20) {
                if place == .solo {
                    homeBar(compact: compact)
                }
                HStack(alignment: .top, spacing: compact ? 14 : 28) {
                    VStack(alignment: .leading, spacing: compact ? 8 : 20) {
                        if place != .solo {
                            header(compact: compact)
                        }
                        gameList(compact: compact)
                    }
                    .frame(width: min(360, geo.size.width * 0.34))
                    detail(compact: compact)
                }
            }
            .padding(.horizontal, compact ? 12 : 32)
            .padding(.vertical, compact ? 10 : 28)
        }
        .foregroundStyle(Palette.ink)
        .background(Palette.cream.ignoresSafeArea())
        .sheet(item: $sheet) { sheet in
            switch sheet {
            case .frog: FrogSheet()
            case .rules: HowToPlaySheet(info: selected.info)
            }
        }
    }

    // MARK: Tela inicial

    @ViewBuilder
    private func homeBar(compact: Bool) -> some View {
        PickerHomeBar(
            compact: compact,
            onEditFrog: { sheet = .frog },
            onCreateRoom: { onAction(.createRoom, selected) },
            onJoinRoom: onJoinRoom,
            onPlayOnline: onPlayOnline
        )
        if let notice {
            Label(notice, systemImage: "wifi.exclamationmark")
                .font(AppFont.body(compact ? 15 : 18, weight: 700))
                .foregroundStyle(Palette.actionDark)
                .lineLimit(3)
        }
    }

    // MARK: Lista

    private func header(compact: Bool) -> some View {
        HStack(spacing: compact ? 8 : 14) {
            Button(action: onBack) {
                Image(systemName: "chevron.left")
                    .font(.system(size: compact ? 18 : 24, weight: .heavy))
                    .foregroundStyle(Palette.actionDark)
                    .frame(width: compact ? 44 : 56, height: compact ? 44 : 56)
                    .background(.white, in: Circle())
                    .overlay(Circle().strokeBorder(Palette.action, lineWidth: 3))
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Voltar")
            Text("Escolha o jogo")
                .font(AppFont.display(compact ? 23 : 34, relativeTo: .title))
                .lineLimit(1)
                .minimumScaleFactor(0.6)
                .accessibilityAddTraits(.isHeader)
        }
    }

    private func gameList(compact: Bool) -> some View {
        ScrollViewReader { proxy in
            ScrollView {
                VStack(spacing: compact ? 8 : 14) {
                    ForEach(place == .solo ? GameMode.allCases : GameMode.roomGames) { game in
                        GameTile(info: game.info, selected: game == selected, compact: compact) {
                            guard game != selected else { return }
                            selected = game
                            SoundManager.shared.play(.drip)
                        }
                        .id(game)
                    }
                }
                .padding(.bottom, 6)
            }
            .scrollBounceBehavior(.basedOnSize)
            .onAppear { proxy.scrollTo(selected) }
        }
    }

    // MARK: Simulação e botão

    private func detail(compact: Bool) -> some View {
        let info = selected.info
        let action = Self.action(for: selected, in: place)
        return VStack(spacing: compact ? 10 : 20) {
            GamePreviewView(info: info, compact: compact, isActive: isActive && sheet == nil)
                // Jogo novo, simulação do começo.
                .id(selected)
            HStack(spacing: compact ? 10 : 20) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(info.tagline)
                        .font(AppFont.display(compact ? 17 : 26, relativeTo: .title3))
                        .lineLimit(2)
                        .minimumScaleFactor(0.7)
                    if let note = Self.note(for: selected, in: place) {
                        Text(note)
                            .font(AppFont.body(compact ? 14 : 18, weight: 700))
                            .foregroundStyle(Palette.inkSoft)
                            .lineLimit(1)
                            .minimumScaleFactor(0.7)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                howToPlayButton(compact: compact)
                Button {
                    onAction(action, selected)
                } label: {
                    Label(Self.title(of: action), systemImage: Self.icon(of: action))
                }
                .buttonStyle(ToyButtonStyle(kind: action == .createRoom ? .primary : .go, height: compact ? 54 : 76, fontSize: compact ? 22 : 32))
                .frame(width: compact ? 168 : 240)
            }
            .padding(.bottom, 6)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private func howToPlayButton(compact: Bool) -> some View {
        Button {
            sheet = .rules
        } label: {
            VStack(spacing: 2) {
                Image(systemName: "questionmark.circle.fill")
                    .font(.system(size: compact ? 22 : 30, weight: .bold))
                Text("Como jogar")
                    .font(AppFont.body(compact ? 14 : 18, weight: 800))
                    .lineLimit(1)
            }
            .foregroundStyle(Palette.actionDark)
            .padding(.horizontal, 6)
            .frame(minHeight: compact ? 54 : 76)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .fixedSize(horizontal: true, vertical: false)
        .accessibilityLabel("Como jogar \(selected.info.title)")
    }

    // MARK: Regras da tela

    static func action(for game: GameMode, in place: Place) -> Action {
        switch place {
        case .room: return .chooseForRoom
        case .nextUp: return .addToQueue
        case .solo: return game.info.solo == .needsFriends ? .createRoom : .play
        }
    }

    /// Uma linha curta quando há algo a saber antes de tocar no botão.
    static func note(for game: GameMode, in place: Place) -> String? {
        let info = game.info
        switch place {
        case .solo:
            switch info.solo {
            case .alone: return nil
            case .againstComputer: return "Você contra o computador"
            case .needsFriends: return "Chame mais alguém para jogar"
            }
        case .room(let playerCount), .nextUp(let playerCount):
            if playerCount < info.players.lowerBound { return "Precisa de \(info.players.lowerBound) sapinhos na sala" }
            if playerCount > info.players.upperBound { return "Só \(info.players.upperBound) jogam por vez" }
            return nil
        }
    }

    static func title(of action: Action) -> String {
        switch action {
        case .play: return "Jogar"
        case .createRoom: return "Criar sala"
        case .chooseForRoom: return "Escolher"
        case .addToQueue: return "Pôr na lista"
        }
    }

    private static func icon(of action: Action) -> String {
        switch action {
        case .play: return "play.fill"
        case .createRoom: return "person.2.fill"
        case .chooseForRoom: return "checkmark"
        case .addToQueue: return "plus"
        }
    }
}

/// Cartão de um jogo na lista.
private struct GameTile: View {
    let info: GameInfo
    let selected: Bool
    let compact: Bool
    let onTap: () -> Void

    var body: some View {
        Button(action: onTap) {
            HStack(spacing: compact ? 10 : 16) {
                GameEmblemView(emblem: info.emblem)
                    .frame(width: compact ? 44 : 72, height: compact ? 44 : 72)
                VStack(alignment: .leading, spacing: 0) {
                    Text(info.title)
                        .font(AppFont.display(compact ? 17 : 24, relativeTo: .headline))
                        .lineLimit(1)
                        .minimumScaleFactor(0.65)
                    Label(info.playersText, systemImage: info.players.upperBound == 1 ? "person.fill" : "person.2.fill")
                        .font(AppFont.body(compact ? 14 : 18, weight: 800))
                        .foregroundStyle(Palette.inkSoft)
                }
                Spacer(minLength: 0)
            }
            .padding(.horizontal, compact ? 10 : 16)
            .frame(maxWidth: .infinity, minHeight: compact ? 62 : 104)
            .background(selected ? Color(hex: "#F1F8EE") : .white, in: RoundedRectangle(cornerRadius: 20))
            .overlay(
                RoundedRectangle(cornerRadius: 20)
                    .strokeBorder(selected ? Palette.goShadow : Palette.line, lineWidth: selected ? 5 : 3)
            )
            .contentShape(RoundedRectangle(cornerRadius: 20))
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(info.title)
        .accessibilityValue(info.playersSpoken)
        .accessibilityHint("Mostra a simulação")
        .accessibilityAddTraits(selected ? [.isButton, .isSelected] : .isButton)
        .accessibilityAction { onTap() }
    }
}

struct GameEmblemView: View {
    let emblem: GameEmblem

    var body: some View {
        switch emblem {
        case .pad(let type): PadSwatch(type: type)
        case .surprisedFrog: SurprisedFrog(look: FrogLook(colorHex: FrogColor.ciano.hex)).padding(4)
        case .figure(let figure): MemoryFigureView(figure: figure).accessibilityHidden(true)
        case .question: QuestionLeaf()
        case .leafDance: LeafDanceEmblem()
        case .crocodile: CrocFaceView().padding(4)
        case .hiddenFirefly: HiddenFireflyEmblem()
        case .dragonfly: DragonflyEmblem(kind: .common)
        case .frogWord: FrogWordEmblem()
        case .hangman: HangmanEmblem()
        case .trail: TrailEmblem()
        }
    }
}

#Preview("Tela inicial", traits: .landscapeLeft) {
    GamePickerView(initial: .versus, place: .solo, onAction: { _, _ in })
}

#Preview("Na sala", traits: .landscapeLeft) {
    GamePickerView(initial: .battle, place: .room(playerCount: 3), onAction: { _, _ in }, onBack: {})
}
