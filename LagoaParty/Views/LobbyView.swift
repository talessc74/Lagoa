import SwiftUI

/// Tela 1: escolha do jogo (sem sala), salas por perto, quem está na sala e chat.
struct LobbyView: View {
    @Environment(MultipeerManager.self) private var multipeer
    @Environment(MatchController.self) private var match
    @AppStorage("playerName") private var playerName = ""
    @AppStorage("frogColor") private var frogColor = FrogColor.esmeralda
    @AppStorage("frogAccessory") private var frogAccessory: FrogAccessory?
    @State private var practiceEngine: GameEngine?
    @State private var practiceBattle: BattleEngine?
    @State private var practiceMemory: MemoryEngine?
    @State private var practiceQuiz: QuizEngine?
    @State private var practiceDance: LeafDanceEngine?
    @State private var practiceRace: RaceEngine?
    @State private var practiceTag: TagEngine?
    @State private var practiceHideSeek: HideSeekEngine?
    @State private var practiceDragonfly: DragonflyEngine?
    @State private var practiceFrogWord: FrogWordEngine?
    @State private var practiceHangman: HangmanEngine?
    @State private var practiceTrail: TrailEngine?
    /// Escolhendo um jogo na sala (qualquer jogador pode).
    @State private var roomPicking: RoomPicking?
    @AppStorage(MatchSettingsKeys.mode) private var matchMode = GameMode.versus
    @AppStorage(MatchSettingsKeys.duration) private var matchDuration = 120
    @AppStorage(MatchSettingsKeys.difficulty) private var matchDifficulty = Difficulty.breeze
    /// Palavra do Sapo sozinho: tamanho escolhido dentro do jogo. `nil`: segue o ritmo dos ajustes.
    @AppStorage(MatchSettingsKeys.frogWordSolo) private var frogWordSoloDifficulty: Difficulty?

    var body: some View {
        ZStack {
            Palette.cream.ignoresSafeArea()
            WaterHills()
                .frame(height: 170)
                .frame(maxHeight: .infinity, alignment: .bottom)
                .ignoresSafeArea()
                .allowsHitTesting(false)

            if multipeer.isInRoom {
                if let roomPicking {
                    roomGamePicker(roomPicking)
                } else {
                    roomView
                }
                RoomVoteOverlay()
            } else if multipeer.isOnline {
                onlineGathering
            } else if multipeer.role == .client {
                roomBrowser
            } else {
                home
            }
        }
        // Som do chat (aqui, uma vez só, vale para o lobby e para a arena).
        .onChange(of: multipeer.messages.last?.id) { _, id in
            guard id != nil, let message = multipeer.messages.last, !message.isSystemEvent else { return }
            let mine = message.isFrom(multipeer.localPlayerId)
            SoundManager.shared.play(mine ? .messageSent : .messageReceived)
            if !mine, message.reaction == nil {
                AccessibilityNotification.Announcement("\(message.senderName): \(message.text)").post()
            }
        }
        .modifier(RoomGameSync(picking: $roomPicking, savedMode: $matchMode))
        // Aceitou o convite de um amigo: fecha o jogo aberto e entra na sala dele.
        .task(id: multipeer.hasInvite) {
            guard multipeer.hasInvite else { return }
            if arena.wrappedValue != nil {
                arena.wrappedValue = nil
                // A tela do Game Center só abre depois que a do jogo terminou de fechar.
                try? await Task.sleep(for: .seconds(0.8))
            }
            multipeer.startOnline(colorHex: frogColor.hex, accessory: frogAccessory)
        }
        .fullScreenCover(isPresented: isArenaPresented) {
            ZStack {
                Palette.cream.ignoresSafeArea()
                if let arena = arena.wrappedValue {
                    // Quando a lista passa para o próximo jogo, só o conteúdo troca:
                    // a tela cheia continua aberta.
                    RoomArenaFrame { arenaView(arena) }
                        .id(arena.id)
                }
            }
        }
    }

    private var isArenaPresented: Binding<Bool> {
        Binding(
            get: { arena.wrappedValue != nil },
            set: { if !$0 { arena.wrappedValue = nil } }
        )
    }

    @ViewBuilder
    private func arenaView(_ arena: Arena) -> some View {
        switch arena {
        case .pond(let engine) where engine === practiceEngine:
            GameArenaView(engine: engine, localPlayerId: Self.practicePlayerId) {
                practiceEngine = nil
            }
        case .pond(let engine):
            GameArenaView(
                engine: engine,
                localPlayerId: match.localPlayerId,
                onRestart: match.isHost ? { match.startMatch() } : nil,
                onExit: { match.closeArena() }
            )
        case .battle(let engine) where engine === practiceBattle:
            BattleArenaView(engine: engine, onRestart: { engine.rematch(difficulty: matchDifficulty) }) {
                practiceBattle = nil
            }
        case .battle(let engine):
            BattleArenaView(
                engine: engine,
                onRestart: match.isHost ? { match.startMatch() } : nil,
                onExit: { match.closeArena() }
            )
        case .memory(let engine) where engine === practiceMemory:
            MemoryArenaView(engine: engine, localPlayerId: Self.practicePlayerId) {
                practiceMemory = nil
            }
        case .memory(let engine):
            MemoryArenaView(
                engine: engine,
                localPlayerId: match.localPlayerId,
                onRestart: match.isHost ? { match.startMatch() } : nil,
                onExit: { match.closeArena() }
            )
        case .quiz(let engine) where engine === practiceQuiz:
            QuizArenaView(engine: engine) { practiceQuiz = nil }
        case .quiz(let engine):
            QuizArenaView(
                engine: engine,
                onRestart: match.isHost ? { match.startMatch() } : nil,
                onExit: { match.closeArena() }
            )
        case .dance(let engine) where engine === practiceDance:
            LeafDanceArenaView(
                engine: engine,
                localPlayerId: Self.practicePlayerId,
                isPractice: true,
                onRestart: { engine.rematch() },
                onExit: { practiceDance = nil }
            )
        case .dance(let engine):
            LeafDanceArenaView(
                engine: engine,
                localPlayerId: match.localPlayerId,
                onRestart: match.isHost ? { match.startMatch() } : nil,
                onExit: { match.closeArena() }
            )
        case .race(let engine) where engine === practiceRace:
            RaceArenaView(engine: engine, onRestart: { engine.restartPractice(difficulty: matchDifficulty) }) {
                practiceRace = nil
            }
        case .race(let engine):
            RaceArenaView(
                engine: engine,
                onRestart: match.isHost ? { match.startMatch() } : nil,
                onExit: { match.closeArena() }
            )
        case .tag(let engine) where engine === practiceTag:
            TagArenaView(engine: engine, onRestart: {
                engine.restart(players: [practicePlayer], difficulty: matchDifficulty, duration: matchDuration)
            }) {
                practiceTag = nil
            }
        case .tag(let engine):
            TagArenaView(
                engine: engine,
                onRestart: match.isHost ? { match.startMatch() } : nil,
                onExit: { match.closeArena() }
            )
        case .hideSeek(let engine) where engine === practiceHideSeek:
            HideSeekArenaView(engine: engine, localPlayerId: Self.practicePlayerId) {
                practiceHideSeek = nil
            }
        case .hideSeek(let engine):
            HideSeekArenaView(
                engine: engine,
                localPlayerId: match.localPlayerId,
                onRestart: match.isHost ? { match.startMatch() } : nil,
                onExit: { match.closeArena() }
            )
        case .dragonfly(let engine) where engine === practiceDragonfly:
            DragonflyArenaView(engine: engine, localPlayerId: Self.practicePlayerId) {
                practiceDragonfly = nil
            }
        case .dragonfly(let engine):
            DragonflyArenaView(
                engine: engine,
                localPlayerId: match.localPlayerId,
                onRestart: match.isHost ? { match.startMatch() } : nil,
                onExit: { match.closeArena() }
            )
        case .frogWord(let engine) where engine === practiceFrogWord:
            FrogWordArenaView(
                engine: engine,
                localPlayerId: Self.practicePlayerId,
                onChooseLength: { frogWordSoloDifficulty = $0 },
                onExit: { practiceFrogWord = nil }
            )
        case .frogWord(let engine):
            FrogWordArenaView(
                engine: engine,
                localPlayerId: match.localPlayerId,
                onRestart: match.isHost ? { match.startMatch() } : nil,
                onExit: { match.closeArena() }
            )
        case .hangman(let engine) where engine === practiceHangman:
            HangmanArenaView(engine: engine, localPlayerId: Self.practicePlayerId) {
                practiceHangman = nil
            }
        case .hangman(let engine):
            HangmanArenaView(
                engine: engine,
                localPlayerId: match.localPlayerId,
                onRestart: match.isHost ? { match.startMatch() } : nil,
                onExit: { match.closeArena() }
            )
        case .trail(let engine):
            TrailArenaView(engine: engine) { practiceTrail = nil }
        }
    }

    /// O que a tela cheia mostra: a lagoa ou a arena de um dos outros jogos.
    private enum Arena: Identifiable {
        case pond(GameEngine)
        case battle(BattleEngine)
        case memory(MemoryEngine)
        case quiz(QuizEngine)
        case dance(LeafDanceEngine)
        case race(RaceEngine)
        case tag(TagEngine)
        case hideSeek(HideSeekEngine)
        case dragonfly(DragonflyEngine)
        case frogWord(FrogWordEngine)
        case hangman(HangmanEngine)
        case trail(TrailEngine)

        var id: UUID {
            switch self {
            case .pond(let engine): return engine.id
            case .battle(let engine): return engine.id
            case .memory(let engine): return engine.id
            case .quiz(let engine): return engine.id
            case .dance(let engine): return engine.id
            case .race(let engine): return engine.id
            case .tag(let engine): return engine.id
            case .hideSeek(let engine): return engine.id
            case .dragonfly(let engine): return engine.id
            case .frogWord(let engine): return engine.id
            case .hangman(let engine): return engine.id
            case .trail(let engine): return engine.id
            }
        }
    }

    /// A arena mostra o treino ou a partida em rede (uma de cada vez).
    private var arena: Binding<Arena?> {
        Binding(
            get: {
                if let practiceEngine { return .pond(practiceEngine) }
                if let practiceBattle { return .battle(practiceBattle) }
                if let practiceMemory { return .memory(practiceMemory) }
                if let practiceQuiz { return .quiz(practiceQuiz) }
                if let practiceDance { return .dance(practiceDance) }
                if let practiceRace { return .race(practiceRace) }
                if let practiceTag { return .tag(practiceTag) }
                if let practiceHideSeek { return .hideSeek(practiceHideSeek) }
                if let practiceDragonfly { return .dragonfly(practiceDragonfly) }
                if let practiceFrogWord { return .frogWord(practiceFrogWord) }
                if let practiceHangman { return .hangman(practiceHangman) }
                if let practiceTrail { return .trail(practiceTrail) }
                if let battle = match.battle { return .battle(battle) }
                if let engine = match.engine { return .pond(engine) }
                if let memory = match.memory { return .memory(memory) }
                if let quiz = match.quiz { return .quiz(quiz) }
                if let dance = match.dance { return .dance(dance) }
                if let race = match.race { return .race(race) }
                if let tag = match.tag { return .tag(tag) }
                if let hideSeek = match.hideSeek { return .hideSeek(hideSeek) }
                if let dragonfly = match.dragonfly { return .dragonfly(dragonfly) }
                if let frogWord = match.frogWord { return .frogWord(frogWord) }
                if let hangman = match.hangman { return .hangman(hangman) }
                return nil
            },
            set: { newValue in
                guard newValue == nil else { return }
                if practiceEngine != nil {
                    practiceEngine = nil
                } else if practiceBattle != nil {
                    practiceBattle = nil
                } else if practiceMemory != nil {
                    practiceMemory = nil
                } else if practiceQuiz != nil {
                    practiceQuiz = nil
                } else if practiceDance != nil {
                    practiceDance = nil
                } else if practiceRace != nil {
                    practiceRace = nil
                } else if practiceTag != nil {
                    practiceTag = nil
                } else if practiceHideSeek != nil {
                    practiceHideSeek = nil
                } else if practiceDragonfly != nil {
                    practiceDragonfly = nil
                } else if practiceFrogWord != nil {
                    practiceFrogWord = nil
                } else if practiceHangman != nil {
                    practiceHangman = nil
                } else if practiceTrail != nil {
                    practiceTrail = nil
                } else if match.isArenaOpen {
                    match.closeArena()
                }
            }
        )
    }

    // MARK: Treino local (Etapa 2)

    private static let practicePlayerId = "local"

    private var practicePlayer: PlayerState {
        PlayerState(
            id: Self.practicePlayerId,
            name: MultipeerManager.sanitizedName(playerName),
            colorHex: frogColor.hex,
            accessory: frogAccessory
        )
    }

    private func startPractice() {
        practiceEngine = GameEngine(players: [practicePlayer])
    }

    /// Batalha dos Sapos contra o computador, no tamanho de lagoa escolhido nos ajustes.
    private func startBattlePractice() {
        practiceBattle = BattleEngine(players: [practicePlayer], localPlayerId: Self.practicePlayerId, difficulty: matchDifficulty, mode: .practice)
    }

    /// Jogo da memória sozinho, com o número de pares escolhido nos ajustes.
    private func startMemoryPractice() {
        practiceMemory = MemoryEngine(players: [practicePlayer], difficulty: matchDifficulty)
    }

    /// Quiz do Brejo sozinho, no nível escolhido nos ajustes.
    private func startQuizPractice() {
        practiceQuiz = QuizEngine(players: [practicePlayer], localPlayerId: Self.practicePlayerId, difficulty: matchDifficulty)
    }

    /// Dança das Folhas contra três sapos do computador, no ritmo escolhido nos ajustes.
    private func startDancePractice() {
        practiceDance = LeafDanceEngine.practice(player: practicePlayer, difficulty: matchDifficulty)
    }

    /// Corrida contra os sapos do computador, na pista escolhida nos ajustes.
    private func startRacePractice() {
        practiceRace = RaceEngine(players: [practicePlayer], localPlayerId: Self.practicePlayerId, difficulty: matchDifficulty, mode: .practice)
    }

    /// Pega-pega do Jacaré com sapos do computador, no tempo e no ritmo dos ajustes.
    private func startTagPractice() {
        practiceTag = TagEngine(
            players: [practicePlayer], localPlayerId: Self.practicePlayerId,
            difficulty: matchDifficulty, duration: matchDuration, mode: .practice
        )
    }

    /// Esconde-esconde sozinho: o computador esconde o vaga-lume.
    private func startHideSeekPractice() {
        practiceHideSeek = HideSeekEngine(players: [practicePlayer], difficulty: matchDifficulty)
    }

    /// Pesca de Libélulas sozinho, com o tempo e o ritmo escolhidos nos ajustes.
    private func startDragonflyPractice() {
        practiceDragonfly = DragonflyEngine(
            players: [practicePlayer],
            settings: MatchSettings(mode: .dragonfly, duration: matchDuration, difficulty: matchDifficulty)
        )
    }

    /// Palavra do Sapo sozinho, sem relógio, com o último tamanho de palavra escolhido no próprio jogo.
    private func startFrogWordPractice() {
        practiceFrogWord = FrogWordEngine(players: [practicePlayer], difficulty: frogWordSoloDifficulty ?? matchDifficulty)
    }

    /// Forca sozinho: o computador escolhe as palavras, do tamanho escolhido nos ajustes.
    private func startHangmanPractice() {
        practiceHangman = HangmanEngine(players: [practicePlayer], difficulty: matchDifficulty)
    }

    /// Trilha do Sapo, no ritmo escolhido nos ajustes.
    private func startTrailPractice() {
        practiceTrail = TrailEngine(player: practicePlayer, difficulty: matchDifficulty)
    }

    // MARK: Escolha do jogo

    /// Tela inicial: os jogos com a simulação, e o sapo e as salas na barra de cima.
    private var home: some View {
        GamePickerView(
            initial: matchMode,
            place: .solo,
            isActive: arena.wrappedValue == nil,
            notice: connectionNotice,
            onAction: { action, game in
                matchMode = game
                switch action {
                case .play, .chooseForRoom, .addToQueue:
                    startPractice(of: game)
                case .createRoom:
                    multipeer.startHosting(name: playerName, colorHex: frogColor.hex, accessory: frogAccessory)
                }
            },
            onJoinRoom: { multipeer.startBrowsing(name: playerName, colorHex: frogColor.hex, accessory: frogAccessory) },
            onPlayOnline: multipeer.canPlayOnline ? { multipeer.startOnline(colorHex: frogColor.hex, accessory: frogAccessory) } : nil
        )
    }

    private func roomGamePicker(_ picking: RoomPicking) -> some View {
        let count = multipeer.roster.count
        return GamePickerView(
            initial: roomMode,
            place: picking == .nextUp ? .nextUp(playerCount: count) : .room(playerCount: count),
            isActive: arena.wrappedValue == nil,
            onAction: { _, game in
                match.ask(picking == .nextUp ? .enqueue(game) : .choose(game))
                roomPicking = nil
            },
            onBack: { roomPicking = nil }
        )
    }

    private var connectionNotice: String? {
        guard case .failed(let reason) = multipeer.status else { return nil }
        return reason
    }

    private func startPractice(of game: GameMode) {
        switch game {
        case .versus, .team: startPractice()
        case .battle: startBattlePractice()
        case .memory: startMemoryPractice()
        case .quiz: startQuizPractice()
        case .leafDance: startDancePractice()
        case .race: startRacePractice()
        case .trail: startTrailPractice()
        case .tag: startTagPractice()
        case .hideSeek: startHideSeekPractice()
        case .dragonfly: startDragonflyPractice()
        case .frogWord: startFrogWordPractice()
        case .hangman: startHangmanPractice()
        }
    }

    // MARK: Procurar salas

    private var roomBrowser: some View {
        VStack(spacing: 16) {
            Text("Salas por perto")
                .font(AppFont.display(28, relativeTo: .title))
                .accessibilityAddTraits(.isHeader)

            if case .failed(let reason) = multipeer.status {
                Text(reason)
                    .font(AppFont.body(14, weight: 700))
                    .foregroundStyle(Palette.actionDark)
                    .multilineTextAlignment(.center)
            }

            if multipeer.isWaitingForHost, !isConnecting {
                Text("Se ela voltar, você entra sozinho.")
                    .font(AppFont.body(14, weight: 700))
                    .foregroundStyle(Palette.inkMid)
            }

            if multipeer.discoveredRooms.isEmpty, !isConnecting {
                ProgressView {
                    Text("Procurando salas na rede…").font(AppFont.body(16, weight: 700))
                }
                .tint(Palette.ink)
                // Durante a partida a sala não é anunciada, para o Wi-Fi ficar livre.
                Text("Se os amigos já estão jogando, a sala aparece quando a partida acabar.")
                    .font(AppFont.body(14, weight: 700))
                    .foregroundStyle(Palette.inkMid)
                    .multilineTextAlignment(.center)
            } else {
                ForEach(multipeer.discoveredRooms) { room in
                    Button {
                        multipeer.join(room)
                    } label: {
                        Label("Sala de \(room.hostName)", systemImage: "person.3.fill")
                    }
                    .buttonStyle(ToyButtonStyle(kind: .primary))
                    .disabled(isConnecting)
                }
            }

            if case .connecting(let hostName) = multipeer.status {
                ProgressView {
                    Text("Entrando na sala de \(hostName)…").font(AppFont.body(16, weight: 700))
                }
                .tint(Palette.ink)
            }

            Button("Voltar") { multipeer.leave() }
                .buttonStyle(ToyButtonStyle(kind: .secondary))
        }
        .foregroundStyle(Palette.ink)
        .frame(width: 380)
        .toyCard()
    }

    // MARK: Jogar online

    /// Enquanto os amigos entram, ou quando não deu certo.
    private var onlineGathering: some View {
        VStack(spacing: 16) {
            Text("Jogar online")
                .font(AppFont.display(28, relativeTo: .title))
                .accessibilityAddTraits(.isHeader)
            if case .failed(let reason) = multipeer.status {
                Text(reason)
                    .font(AppFont.body(16, weight: 700))
                    .foregroundStyle(Palette.actionDark)
                    .multilineTextAlignment(.center)
            } else {
                ProgressView {
                    Text("Juntando os amigos na lagoa…").font(AppFont.body(16, weight: 700))
                }
                .tint(Palette.ink)
            }
            Button("Voltar") { multipeer.leave() }
                .buttonStyle(ToyButtonStyle(kind: .secondary))
        }
        .foregroundStyle(Palette.ink)
        .frame(width: 380)
        .toyCard()
    }

    private var isConnecting: Bool {
        if case .connecting = multipeer.status { return true }
        return false
    }

    // MARK: Sala com chat

    private var roomView: some View {
        GeometryReader { geo in
            // No topo: se a coluna ao lado passar da altura (teclado aberto), o campo do chat não desce junto.
            HStack(alignment: .top, spacing: 0) {
                playersPanel(compact: geo.size.height < 520)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                ChatSidebarView(isOnScreen: arena.wrappedValue == nil)
                    .frame(width: max(260, geo.size.width * 0.27))
            }
        }
    }

    /// Jogo da próxima partida nesta sala.
    private var roomMode: GameMode { match.room?.game ?? matchMode }

    private func playersPanel(compact: Bool) -> some View {
        VStack(alignment: .leading, spacing: compact ? 7 : 20) {
            HStack(alignment: .firstTextBaseline) {
                Text(roomTitle)
                    .font(AppFont.display(compact ? 22 : 26, relativeTo: .title2))
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
                    .accessibilityAddTraits(.isHeader)
                Spacer()
                if let signal = multipeer.signal { SignalMark(signal: signal) }
                Text("\(multipeer.roster.count) de \(MultipeerManager.maxPlayers) jogadores")
                    .font(AppFont.body(15, weight: 800))
                    .foregroundStyle(Palette.inkSoft)
                    .fixedSize()
            }

            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: compact ? 6 : 10), count: MultipeerManager.maxPlayers), spacing: 12) {
                ForEach(multipeer.roster) { player in
                    playerSlot(player, compact: compact)
                }
                // Online ninguém entra depois que a sala abriu.
                if !multipeer.isOnline {
                    ForEach(multipeer.roster.count..<MultipeerManager.maxPlayers, id: \.self) { _ in
                        emptySlot(compact: compact)
                    }
                }
            }

            if multipeer.role == .host {
                MatchSettingsPanel(
                    mode: roomMode,
                    duration: $matchDuration,
                    difficulty: $matchDifficulty,
                    compact: compact,
                    playerCount: multipeer.roster.count,
                    onChooseGame: { roomPicking = .roomGame }
                )
            } else if let game = match.room?.game {
                guestGamePanel(game, compact: compact)
            }
            NextGamesStrip(compact: compact, isNarrow: compact) { roomPicking = .nextUp }

            Spacer(minLength: 0)

            HStack(spacing: 18) {
                if multipeer.role == .host {
                    Button {
                        match.startMatch(settings: MatchSettings(
                            mode: roomMode,
                            duration: MatchSettings.durations.contains(matchDuration) ? matchDuration : 120,
                            difficulty: matchDifficulty
                        ))
                    } label: {
                        Label("Iniciar partida", systemImage: "play.fill")
                    }
                    .buttonStyle(ToyButtonStyle(kind: .go, height: compact ? 52 : 64, fontSize: compact ? 21 : 26))
                    .disabled(!MatchController.canStart(roomMode, playerCount: multipeer.roster.count))
                    if !compact, !multipeer.isOnline {
                        Text("Dá para começar sozinho para testar, ou esperar os irmãos.")
                            .font(AppFont.body(14, weight: 600))
                            .foregroundStyle(Palette.inkSoft)
                            .fixedSize(horizontal: false, vertical: true)
                            .frame(width: 190, alignment: .leading)
                    }
                } else if match.canRejoin {
                    Button {
                        match.rejoin()
                    } label: {
                        Label("Voltar para a partida", systemImage: "arrow.uturn.backward")
                    }
                    .buttonStyle(ToyButtonStyle(kind: .go, height: compact ? 52 : 64, fontSize: compact ? 21 : 24))
                } else {
                    Text("Esperando o anfitrião começar a partida…")
                        .font(AppFont.body(17, weight: 700))
                        .foregroundStyle(Palette.inkSoft)
                        .lineLimit(2)
                        .minimumScaleFactor(0.8)
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
                // No iPhone não sobra altura para mais uma linha: sair fica ao lado.
                if compact {
                    Button("Sair da sala") { multipeer.leave() }
                        .buttonStyle(ToyButtonStyle(kind: .secondary, height: 52, fontSize: 17))
                        .frame(maxWidth: 180)
                }
            }

            if !compact {
                Button("Sair da sala") { multipeer.leave() }
                    .buttonStyle(ToyButtonStyle(kind: .secondary, height: 48, fontSize: 17))
                    .frame(maxWidth: 220)
            }
        }
        .foregroundStyle(Palette.ink)
        .toyCard(padding: compact ? 16 : 24)
        .padding(compact ? 12 : 24)
    }

    /// Quem entrou na sala vê o jogo escolhido e também pode trocar.
    private func guestGamePanel(_ game: GameMode, compact: Bool) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            if !compact {
                Text("Jogo da sala")
                    .font(AppFont.display(20, relativeTo: .title3))
                    .accessibilityAddTraits(.isHeader)
            }
            RoomGameButton(mode: game, compact: compact) { roomPicking = .roomGame }
            if !compact {
                Text("Todo mundo da sala pode trocar o jogo. Quem começa a partida é o anfitrião.")
                    .font(AppFont.body(14, weight: 600))
                    .foregroundStyle(Palette.inkSoft)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    private func playerSlot(_ player: PlayerState, compact: Bool) -> some View {
        let isLocal = player.id == multipeer.localPlayerId
        // O anfitrião é sempre o primeiro da lista que vem do host.
        let isHostPlayer = multipeer.role == .host ? isLocal : (!isLocal && player.id == multipeer.roster.first?.id)
        return VStack(spacing: compact ? 3 : 6) {
            FrogView(look: player.look, showsBelly: false)
                .frame(width: compact ? 44 : 64)
                .modifier(FrogSpeech(playerId: player.id))
            Text(isLocal ? (compact ? "Você" : "\(player.name) (você)") : player.name)
                .font(AppFont.body(17, weight: 800))
                .lineLimit(1)
                .minimumScaleFactor(0.7)
            Text(isHostPlayer ? "Anfitrião" : "Pronto")
                .font(AppFont.body(13, weight: 800, relativeTo: .caption))
                .lineLimit(1)
                .minimumScaleFactor(0.7)
                .foregroundStyle(isHostPlayer ? .white : Palette.inkMid)
                .padding(.horizontal, compact ? 6 : 10)
                .padding(.vertical, 3)
                .background(isHostPlayer ? Palette.goText : Palette.sand, in: Capsule())
        }
        .padding(.vertical, compact ? 8 : 14)
        .padding(.horizontal, compact ? 4 : 8)
        .frame(maxWidth: .infinity)
        .background(Color(hex: player.colorHex).opacity(0.14), in: RoundedRectangle(cornerRadius: 20))
        .accessibilityElement(children: .combine)
    }

    private func emptySlot(compact: Bool) -> some View {
        VStack(spacing: 6) {
            Image(systemName: "dot.radiowaves.left.and.right")
                .font(.system(size: compact ? 22 : 30, weight: .semibold))
                .foregroundStyle(Color(hex: "#B08866"))
            Text("Procurando…")
                .font(AppFont.body(compact ? 13 : 15, weight: 800))
                .lineLimit(1)
                .minimumScaleFactor(0.7)
            Text("vaga livre")
                .font(AppFont.body(13, weight: 600))
                .lineLimit(1)
                .minimumScaleFactor(0.7)
                .foregroundStyle(Palette.inkSoft)
        }
        .foregroundStyle(Color(hex: "#8A6446"))
        .padding(.vertical, compact ? 8 : 14)
        .padding(.horizontal, compact ? 4 : 10)
        .frame(maxWidth: .infinity, minHeight: compact ? 96 : 130)
        .overlay(RoundedRectangle(cornerRadius: 20).strokeBorder(Palette.lineStrong, style: StrokeStyle(lineWidth: 3, dash: [8, 6])))
        .accessibilityElement(children: .combine)
    }

    private var roomTitle: String {
        switch multipeer.status {
        case .connected(let hostName): return "Sala de \(hostName)"
        default: return "Quem já chegou na lagoa"
        }
    }
}

/// Para que o jogador abriu a tela de escolha na sala.
private enum RoomPicking {
    case roomGame
    case nextUp
}

/// Mantém a escolha do jogo da sala em dia com a sala e com o que o aparelho guarda.
private struct RoomGameSync: ViewModifier {
    @Environment(MultipeerManager.self) private var multipeer
    @Environment(MatchController.self) private var match
    @Binding var picking: RoomPicking?
    @Binding var savedMode: GameMode

    private var isHosting: Bool { multipeer.role == .host && multipeer.isInRoom }

    func body(content: Content) -> some View {
        content
            // Criou, entrou ou saiu de uma sala: a escolha que estava aberta não vale mais.
            .onChange(of: multipeer.isInRoom) { picking = nil }
            // A partida começou enquanto este jogador escolhia.
            .onChange(of: match.isArenaOpen) { _, isOpen in
                if isOpen { picking = nil }
            }
            // A sala nova abre com o último jogo deste aparelho.
            .onChange(of: isHosting) { _, hosting in
                if hosting { match.openRoom(with: savedMode) }
            }
            // O anfitrião guarda o jogo da sala, também quando outro jogador escolheu.
            .onChange(of: match.room?.game) { _, game in
                if isHosting, let game { savedMode = game }
            }
    }
}

/// Ondinhas verdes no pé do lobby (como no mockup).
private struct WaterHills: View {
    var body: some View {
        Canvas { context, size in
            let w = size.width
            let h = size.height
            var back = Path()
            back.move(to: CGPoint(x: 0, y: h * 0.6))
            back.addQuadCurve(to: CGPoint(x: w * 0.5, y: h * 0.55), control: CGPoint(x: w * 0.25, y: h * 0.35))
            back.addQuadCurve(to: CGPoint(x: w, y: h * 0.5), control: CGPoint(x: w * 0.75, y: h * 0.7))
            back.addLine(to: CGPoint(x: w, y: h))
            back.addLine(to: CGPoint(x: 0, y: h))
            context.fill(back, with: .color(Color(hex: "#CDE8D8")))
            var front = Path()
            front.move(to: CGPoint(x: 0, y: h * 0.8))
            front.addQuadCurve(to: CGPoint(x: w, y: h * 0.72), control: CGPoint(x: w * 0.5, y: h * 0.6))
            front.addLine(to: CGPoint(x: w, y: h))
            front.addLine(to: CGPoint(x: 0, y: h))
            context.fill(front, with: .color(Color(hex: "#B5DCC6")))
        }
        .accessibilityHidden(true)
    }
}

/// Folhinha de exemplo de cada tipo (legenda e prévia do sapo).
struct PadSwatch: View {
    let type: PadType

    var body: some View {
        Canvas { context, size in
            let radius = min(size.width, size.height) / 2 * 0.92
            context.translateBy(x: size.width / 2, y: size.height / 2)
            context.scaleBy(x: size.width / min(size.width, size.height), y: 1)
            PadDrawing.draw(type, radius: radius, in: &context)
        }
        .accessibilityHidden(true)
    }
}

/// Desenho da folha de cada tipo, centrado na origem (legenda e simulações).
enum PadDrawing {
    static func draw(_ type: PadType, radius: CGFloat, in context: inout GraphicsContext) {
        var leaf = Path()
        leaf.move(to: .zero)
        leaf.addArc(center: .zero, radius: radius, startAngle: .degrees(20), endAngle: .degrees(-20), clockwise: false)
        leaf.closeSubpath()
        let (light, base, rim): (Color, Color, Color) = {
            switch type {
            case .normal: return (Palette.padLight, Palette.padBase, Palette.padRim)
            case .unstable: return (Color(hex: "#F2E38A"), Palette.leafUnstable, Palette.leafUnstableRim)
            case .elastic: return (Color(hex: "#D6F2A6"), Palette.leafLight, Palette.padRim)
            case .golden: return (Palette.leafGoldenLight, Palette.leafGolden, Palette.leafGoldenRim)
            case .giant: return (Palette.leafGiantLight, Palette.leafGiant, Palette.leafGiantRim)
            }
        }()
        context.fill(leaf, with: .radialGradient(Gradient(colors: [light, base]), center: CGPoint(x: -radius * 0.25, y: -radius * 0.25), startRadius: 0, endRadius: radius * 1.1))
        context.stroke(leaf, with: .color(rim), lineWidth: max(1.5, radius * 0.08))
        switch type {
        case .unstable:
            var crack = Path()
            crack.move(to: CGPoint(x: -radius * 0.2, y: -radius * 0.2))
            crack.addLine(to: CGPoint(x: radius * 0.15, y: 0))
            crack.addLine(to: CGPoint(x: -radius * 0.05, y: radius * 0.3))
            crack.addLine(to: CGPoint(x: radius * 0.3, y: radius * 0.5))
            context.stroke(crack, with: .color(Palette.crack), style: StrokeStyle(lineWidth: max(1.5, radius * 0.08), lineCap: .round))
        case .elastic, .giant:
            let petal = radius * 0.5
            for index in 0..<6 {
                var layer = context
                layer.rotate(by: .degrees(Double(index) * 60))
                let rect = CGRect(x: -petal * 0.32, y: -petal, width: petal * 0.64, height: petal)
                layer.fill(Path(ellipseIn: rect), with: .color(Palette.petal))
            }
            context.fill(Path(ellipseIn: CGRect(x: -petal * 0.3, y: -petal * 0.3, width: petal * 0.6, height: petal * 0.6)), with: .color(Palette.pollen))
        case .golden:
            let glow = radius * 0.55
            context.fill(Path(ellipseIn: CGRect(x: -glow, y: -radius * 0.5 - glow, width: glow * 2, height: glow * 2)),
                         with: .radialGradient(Gradient(colors: [Palette.glow, Palette.glow.opacity(0)]), center: CGPoint(x: 0, y: -radius * 0.5), startRadius: 0, endRadius: glow))
            let body = radius * 0.16
            context.fill(Path(ellipseIn: CGRect(x: -body, y: -radius * 0.5 - body, width: body * 2, height: body * 2)), with: .color(Palette.firefly))
        case .normal:
            break
        }
    }
}

#Preview(traits: .landscapeLeft) {
    let multipeer = MultipeerManager()
    LobbyView()
        .environment(multipeer)
        .environment(MatchController(multipeer: multipeer))
}
