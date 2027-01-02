import SwiftUI

/// "Próximos": a lista de jogos da sala, com os botões de somar um jogo e abrir votação.
/// Aparece na sala e no fim de cada partida, igual para todos os jogadores.
struct NextGamesStrip: View {
    @Environment(MatchController.self) private var match
    let compact: Bool
    /// Na sala do iPhone o chat ocupa parte da largura: com jogos na lista, os botões ficam só com o ícone.
    var isNarrow = false
    let onAdd: () -> Void

    var body: some View {
        if let room = match.room {
            HStack(spacing: compact ? 8 : 12) {
                Text(title(room))
                    .font(AppFont.display(compact ? 16 : 20, relativeTo: .headline))
                    .foregroundStyle(room.secondsToNext == nil ? Palette.ink : Palette.goText)
                    .monospacedDigit()
                    .fixedSize()
                games(room)
                let iconOnly = isNarrow && !room.queue.isEmpty
                button("Somar jogo", icon: "plus", iconOnly: iconOnly, action: onAdd)
                if room.allowsVote(byHost: match.isHost) {
                    button("Votação", icon: "hand.raised.fill", iconOnly: iconOnly) { match.ask(.openVote) }
                        // Fechou a partida e os outros ainda jogam: a votação espera.
                        .disabled(match.canRejoin)
                        .opacity(match.canRejoin ? 0.45 : 1)
                }
            }
            .frame(minHeight: 44)
        }
    }

    private func title(_ room: RoomState) -> String {
        room.secondsToNext.map { "Próximo em \($0) s" } ?? "Próximos"
    }

    @ViewBuilder
    private func games(_ room: RoomState) -> some View {
        if room.queue.isEmpty {
            Text(compact ? "Lista vazia" : "Ponha jogos na lista: acabou um, começa o outro.")
                .font(AppFont.body(compact ? 14 : 15, weight: 700))
                .foregroundStyle(Palette.inkSoft)
                .lineLimit(2)
                .minimumScaleFactor(0.8)
                .frame(maxWidth: .infinity, alignment: .leading)
        } else {
            // Com nome, se couber; senão, só o desenho; em último caso, a lista rola.
            ViewThatFits(in: .horizontal) {
                chips(room.queue, showsName: true)
                chips(room.queue, showsName: false)
                ScrollView(.horizontal) {
                    chips(room.queue, showsName: false).padding(.trailing, 24)
                }
                .scrollIndicators(.hidden)
                // A borda some aos poucos: é o sinal de que há mais jogos para o lado.
                .mask {
                    HStack(spacing: 0) {
                        Color.black
                        LinearGradient(colors: [.black, .clear], startPoint: .leading, endPoint: .trailing)
                            .frame(width: 24)
                    }
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    private func chips(_ games: [GameMode], showsName: Bool) -> some View {
        HStack(spacing: 8) {
            ForEach(games) { game in
                chip(game, showsName: showsName)
            }
        }
    }

    /// Tocar tira o jogo da lista.
    private func chip(_ game: GameMode, showsName: Bool) -> some View {
        Button {
            match.ask(.dequeue(game))
        } label: {
            HStack(spacing: 6) {
                GameEmblemView(emblem: game.info.emblem).frame(width: 28, height: 28)
                if showsName {
                    Text(game.title).font(AppFont.body(15, weight: 800)).lineLimit(1).fixedSize()
                }
                Image(systemName: "xmark")
                    .font(.system(size: 11, weight: .heavy))
                    .foregroundStyle(Palette.inkSoft)
            }
            .foregroundStyle(Palette.ink)
            .padding(.horizontal, showsName ? 12 : 8)
            .frame(minHeight: 44)
            .background(.white, in: Capsule())
            .overlay(Capsule().strokeBorder(Palette.line, lineWidth: 3))
            .contentShape(Capsule())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(game.info.title)
        .accessibilityHint("Tira da lista de próximos")
    }

    private func button(_ title: String, icon: String, iconOnly: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Group {
                if iconOnly {
                    Image(systemName: icon)
                } else {
                    Label(title, systemImage: icon)
                }
            }
            .font(AppFont.body(compact ? 14 : 16, weight: 800))
            .lineLimit(1)
            .foregroundStyle(Palette.actionDark)
            .padding(.horizontal, compact ? 10 : 14)
            .frame(minWidth: 44, minHeight: 44)
            .background(.white, in: Capsule())
            .overlay(Capsule().strokeBorder(Palette.action, lineWidth: 3))
            .contentShape(Capsule())
        }
        .buttonStyle(.plain)
        .fixedSize()
        .accessibilityLabel(title)
    }
}

/// Recado do fim de partida. Com a contagem da lista correndo, ninguém espera o anfitrião.
struct NextMatchNote: View {
    /// Opcional: no treino e nas prévias pode não haver sala.
    @Environment(MatchController.self) private var match: MatchController?
    let text: String

    var body: some View {
        Text(match?.room?.secondsToNext == nil ? text : "O próximo jogo da lista já vai começar!")
    }
}

/// Moldura das arenas: no fim da partida em rede, a lista de próximos aparece embaixo
/// do pódio, para ninguém precisar sair da sala.
struct RoomArenaFrame<Content: View>: View {
    @Environment(MultipeerManager.self) private var multipeer
    @Environment(MatchController.self) private var match
    @Environment(\.verticalSizeClass) private var verticalSizeClass
    @ViewBuilder let content: Content
    @State private var isAdding = false

    private var compact: Bool { verticalSizeClass == .compact }

    var body: some View {
        ZStack {
            VStack(spacing: 0) {
                content.frame(maxWidth: .infinity, maxHeight: .infinity)
                if match.isMatchOver {
                    NextGamesStrip(compact: compact) { isAdding = true }
                        .padding(.horizontal, compact ? 12 : 32)
                        .padding(.vertical, compact ? 4 : 12)
                        .background(Palette.creamDeep.ignoresSafeArea())
                }
            }
            if isAdding, match.isMatchOver {
                GamePickerView(
                    initial: match.room?.game ?? .versus,
                    place: .nextUp(playerCount: multipeer.roster.count),
                    onAction: { _, game in
                        match.ask(.enqueue(game))
                        isAdding = false
                    },
                    onBack: { isAdding = false }
                )
            }
            if match.isMatchOver { RoomVoteOverlay() }
        }
        .modifier(ChatOverArena())
        .overlay { ArenaSignal() }
        // Começou outra partida: a escolha aberta não vale mais.
        .onChange(of: match.isMatchOver) { isAdding = false }
    }
}

/// Votação aberta: cada um toca no jogo que quer; o sapinho aparece no cartão.
struct RoomVoteOverlay: View {
    @Environment(MultipeerManager.self) private var multipeer
    @Environment(MatchController.self) private var match

    var body: some View {
        if let vote = match.room?.vote {
            GeometryReader { geo in
                let compact = geo.size.height < 520
                VStack(spacing: compact ? 8 : 20) {
                    HStack {
                        Text("Qual é o próximo jogo?")
                            .font(AppFont.display(compact ? 24 : 38, relativeTo: .title))
                            .accessibilityAddTraits(.isHeader)
                        Spacer(minLength: 8)
                        Label("\(vote.secondsLeft)", systemImage: "timer")
                            .font(AppFont.display(compact ? 22 : 30, relativeTo: .title2))
                            .monospacedDigit()
                            .foregroundStyle(vote.secondsLeft <= 5 ? Palette.actionDark : Palette.inkMid)
                            .accessibilityLabel("Faltam \(vote.secondsLeft) segundos")
                    }
                    Text(vote.votes[multipeer.localPlayerId] == nil
                        ? "Toque no jogo que você quer." : "Voto anotado! Dá para mudar até acabar.")
                        .font(AppFont.body(compact ? 14 : 18, weight: 700))
                        .foregroundStyle(Palette.inkSoft)
                        .frame(maxWidth: .infinity, alignment: .leading)
                    LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: compact ? 8 : 14), count: 5), spacing: compact ? 8 : 14) {
                        ForEach(GameMode.roomGames) { game in
                            tile(game, vote: vote, compact: compact)
                        }
                    }
                    Spacer(minLength: 0)
                }
                .padding(.horizontal, compact ? 16 : 40)
                .padding(.vertical, compact ? 10 : 32)
            }
            .foregroundStyle(Palette.ink)
            .background(Palette.cream.ignoresSafeArea())
        }
    }

    private func tile(_ game: GameMode, vote: RoomVote, compact: Bool) -> some View {
        let isMine = vote.votes[multipeer.localPlayerId] == game
        let voters = multipeer.roster.filter { vote.votes[$0.id] == game }
        let canPlay = MatchController.canStart(game, playerCount: multipeer.roster.count)
        return Button {
            match.ask(.vote(game))
        } label: {
            VStack(spacing: compact ? 2 : 8) {
                GameEmblemView(emblem: game.info.emblem)
                    .frame(width: compact ? 42 : 80, height: compact ? 42 : 80)
                Text(game.title)
                    .font(AppFont.display(compact ? 16 : 22, relativeTo: .headline))
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
                HStack(spacing: 4) {
                    ForEach(voters) { player in
                        FrogView(colorHex: player.colorHex, showsBelly: false).frame(width: compact ? 22 : 34)
                    }
                }
                .frame(height: compact ? 22 : 34)
            }
            .padding(compact ? 6 : 12)
            .frame(maxWidth: .infinity)
            .background(isMine ? Color(hex: "#F1F8EE") : .white, in: RoundedRectangle(cornerRadius: 20))
            .overlay(
                RoundedRectangle(cornerRadius: 20)
                    .strokeBorder(isMine ? Palette.goShadow : Palette.line, lineWidth: isMine ? 5 : 3)
            )
            .contentShape(RoundedRectangle(cornerRadius: 20))
        }
        .buttonStyle(.plain)
        .disabled(!canPlay)
        .opacity(canPlay ? 1 : 0.45)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(game.info.title)
        .accessibilityValue(canPlay ? "\(voters.count) \(voters.count == 1 ? "voto" : "votos")" : "Precisa de mais jogadores")
        .accessibilityAddTraits(isMine ? [.isButton, .isSelected] : .isButton)
        .accessibilityAction { match.ask(.vote(game)) }
    }
}
