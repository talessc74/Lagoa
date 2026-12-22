import SwiftUI

/// Tela 1: identidade, criar/entrar em sala, quem está na sala e chat.
struct LobbyView: View {
    @Environment(MultipeerManager.self) private var multipeer
    @Environment(MatchController.self) private var match
    @AppStorage("playerName") private var playerName = ""
    @AppStorage("frogColor") private var frogColor = FrogColor.esmeralda
    @State private var practiceEngine: GameEngine?
    @State private var practiceBattle: BattleEngine?
    @State private var practiceMemory: MemoryEngine?
    /// Tela de escolha aberta (sozinho ou como anfitrião da sala).
    @State private var isChoosingGame = false
    @AppStorage(MatchSettingsKeys.mode) private var matchMode = GameMode.versus
    @AppStorage(MatchSettingsKeys.duration) private var matchDuration = 120
    @AppStorage(MatchSettingsKeys.difficulty) private var matchDifficulty = Difficulty.breeze

    var body: some View {
        ZStack {
            Palette.cream.ignoresSafeArea()
            WaterHills()
                .frame(height: 170)
                .frame(maxHeight: .infinity, alignment: .bottom)
                .ignoresSafeArea()
                .allowsHitTesting(false)

            if isChoosingGame, multipeer.role != .client {
                gamePicker
            } else if multipeer.isInRoom {
                roomView
            } else if multipeer.role == .client {
                roomBrowser
            } else {
                identityForm
            }
        }
        // Som do chat (aqui, uma vez só, vale para o lobby e para a arena).
        .onChange(of: multipeer.messages.last?.id) { _, id in
            guard id != nil, let message = multipeer.messages.last, !message.isSystemEvent else { return }
            let mine = message.senderName == multipeer.localName
            SoundManager.shared.play(mine ? .messageSent : .messageReceived)
        }
        // Criou, entrou ou saiu de uma sala: a escolha que estava aberta não vale mais.
        .onChange(of: multipeer.role) { isChoosingGame = false }
        .fullScreenCover(item: arena) { arena in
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
            }
        }
    }

    /// O que a tela cheia mostra: a lagoa, a Batalha dos Sapos ou o jogo da memória.
    private enum Arena: Identifiable {
        case pond(GameEngine)
        case battle(BattleEngine)
        case memory(MemoryEngine)

        var id: UUID {
            switch self {
            case .pond(let engine): return engine.id
            case .battle(let engine): return engine.id
            case .memory(let engine): return engine.id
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
                if let battle = match.battle { return .battle(battle) }
                if let engine = match.engine { return .pond(engine) }
                if let memory = match.memory { return .memory(memory) }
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
                } else if match.engine != nil || match.battle != nil || match.memory != nil {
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
            colorHex: frogColor.hex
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

    // MARK: Escolha do jogo

    private var gamePicker: some View {
        GamePickerView(
            initial: matchMode,
            place: multipeer.isInRoom ? .room(playerCount: multipeer.roster.count) : .solo,
            isActive: arena.wrappedValue == nil,
            onAction: { action, game in
                matchMode = game
                switch action {
                case .play:
                    // A escolha continua aberta por baixo: ao sair do jogo, dá para trocar.
                    startPractice(of: game)
                case .createRoom:
                    multipeer.startHosting(name: playerName, colorHex: frogColor.hex)
                case .chooseForRoom:
                    isChoosingGame = false
                }
            },
            onBack: { isChoosingGame = false }
        )
    }

    private func startPractice(of game: GameMode) {
        switch game {
        case .versus, .team: startPractice()
        case .battle: startBattlePractice()
        case .memory: startMemoryPractice()
        }
    }

    // MARK: Identidade

    private var identityForm: some View {
        GeometryReader { geo in
            let compact = geo.size.height < 520
            ScrollView {
                VStack(alignment: .leading, spacing: compact ? 12 : 24) {
                    LobbyHeader(compact: compact)
                    HStack(alignment: .top, spacing: compact ? 14 : 24) {
                        frogCard(compact: compact)
                            .frame(width: min(400, geo.size.width * 0.42))
                        practiceCard(compact: compact)
                    }
                }
                .padding(.horizontal, compact ? 20 : 40)
                .padding(.vertical, compact ? 12 : 32)
                .frame(minHeight: geo.size.height, alignment: .top)
            }
            .scrollBounceBehavior(.basedOnSize)
        }
    }

    private func frogCard(compact: Bool) -> some View {
        VStack(alignment: .leading, spacing: compact ? 10 : 16) {
            Text("Seu sapo")
                .font(AppFont.display(26, relativeTo: .title2))
                .accessibilityAddTraits(.isHeader)
            if !compact {
                ZStack(alignment: .bottom) {
                    RoundedRectangle(cornerRadius: 20).fill(Color(hex: "#E3F2E8"))
                    PadSwatch(type: .normal)
                        .frame(width: 180, height: 44)
                        .padding(.bottom, 8)
                    FrogView(colorHex: frogColor.hex)
                        .frame(width: 104)
                        .padding(.bottom, 20)
                }
                .frame(height: 120)
            }
            VStack(alignment: .leading, spacing: 6) {
                Text("Seu nome").font(AppFont.body(15, weight: 800))
                TextField("Seu nome", text: $playerName)
                    .font(AppFont.body(18, weight: 700))
                    .textInputAutocapitalization(.words)
                    .autocorrectionDisabled()
                    .padding(.horizontal, 14)
                    .frame(minHeight: 48)
                    .background(Color(hex: "#FFFBF4"), in: RoundedRectangle(cornerRadius: 14))
                    .overlay(RoundedRectangle(cornerRadius: 14).strokeBorder(Palette.lineStrong, lineWidth: 2))
            }
            VStack(alignment: .leading, spacing: 8) {
                Text("Cor do sapo").font(AppFont.body(15, weight: 800))
                LazyVGrid(columns: [GridItem(.flexible(), spacing: 8), GridItem(.flexible(), spacing: 8)], spacing: 8) {
                    ForEach(FrogColor.allCases) { color in
                        colorButton(color)
                    }
                }
            }
            HStack(spacing: 10) {
                Button("Criar sala") {
                    multipeer.startHosting(name: playerName, colorHex: frogColor.hex)
                }
                .buttonStyle(ToyButtonStyle(kind: .primary))
                Button("Entrar em sala") {
                    multipeer.startBrowsing(name: playerName, colorHex: frogColor.hex)
                }
                .buttonStyle(ToyButtonStyle(kind: .secondary))
            }
            .padding(.top, 4)

            if case .failed(let reason) = multipeer.status {
                Text(reason)
                    .font(AppFont.body(14, weight: 700))
                    .foregroundStyle(Palette.actionDark)
            }
        }
        .foregroundStyle(Palette.ink)
        .toyCard(padding: compact ? 16 : 24)
    }

    private func colorButton(_ color: FrogColor) -> some View {
        let selected = frogColor == color
        return Button {
            frogColor = color
        } label: {
            HStack(spacing: 10) {
                Circle().fill(Color(hex: color.hex)).frame(width: 24, height: 24)
                Text(color.displayName)
                    .font(AppFont.body(14, weight: selected ? 800 : 700))
                    .lineLimit(2)
                    .multilineTextAlignment(.leading)
                    .minimumScaleFactor(0.8)
                Spacer(minLength: 0)
            }
            .foregroundStyle(Palette.ink)
            .padding(.horizontal, 12)
            .frame(minHeight: 48)
            .background(selected ? Color(hex: "#F1F8EE") : .white, in: RoundedRectangle(cornerRadius: 14))
            .overlay(RoundedRectangle(cornerRadius: 14).strokeBorder(selected ? Palette.ink : Palette.line, lineWidth: selected ? 3 : 2))
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(selected ? .isSelected : [])
    }

    private func practiceCard(compact: Bool) -> some View {
        VStack(alignment: .leading, spacing: compact ? 10 : 16) {
            Text("Folhas da lagoa")
                .font(AppFont.display(26, relativeTo: .title2))
                .accessibilityAddTraits(.isHeader)
            VStack(alignment: .leading, spacing: compact ? 6 : 10) {
                legendRow(.normal, title: "Comum", detail: "Firme. +10 por pouso, +15 no centro.")
                legendRow(.unstable, title: "Rachada", detail: "Afunda logo depois que você pisa.")
                legendRow(.elastic, title: "Flor-de-lótus", detail: "Mola: o próximo pulo vai mais longe.")
                legendRow(.golden, title: "Vaga-lume", detail: "Voa e pousa numa folha. Chegue lá antes dele voar: +100.")
            }
            Text("Pule de novo em menos de 3,5 s para subir o combo até x10.")
                .font(AppFont.body(14, weight: 600))
                .foregroundStyle(Palette.inkSoft)
            Spacer(minLength: 0)
            FeedbackToggles()
            Button {
                isChoosingGame = true
            } label: {
                Label("Escolher jogo", systemImage: "play.fill")
            }
            .buttonStyle(ToyButtonStyle(kind: .go, height: compact ? 52 : 60, fontSize: compact ? 20 : 24))
        }
        .foregroundStyle(Palette.ink)
        .frame(maxWidth: .infinity, alignment: .leading)
        .toyCard(padding: compact ? 16 : 24)
    }

    private func legendRow(_ type: PadType, title: String, detail: String) -> some View {
        HStack(spacing: 12) {
            PadSwatch(type: type).frame(width: 44, height: 44)
            VStack(alignment: .leading, spacing: 0) {
                Text(title).font(AppFont.body(16, weight: 800))
                Text(detail).font(AppFont.body(14, weight: 600)).foregroundStyle(Palette.inkMid)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .accessibilityElement(children: .combine)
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

            if multipeer.discoveredRooms.isEmpty {
                ProgressView {
                    Text("Procurando salas na rede…").font(AppFont.body(16, weight: 700))
                }
                .tint(Palette.ink)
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

    private var isConnecting: Bool {
        if case .connecting = multipeer.status { return true }
        return false
    }

    // MARK: Sala com chat

    private var roomView: some View {
        GeometryReader { geo in
            HStack(spacing: 0) {
                playersPanel(compact: geo.size.height < 520)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                ChatSidebarView()
                    .frame(width: max(260, geo.size.width * 0.27))
            }
        }
    }

    private func playersPanel(compact: Bool) -> some View {
        VStack(alignment: .leading, spacing: compact ? 10 : 20) {
            HStack(alignment: .firstTextBaseline) {
                Text(roomTitle)
                    .font(AppFont.display(compact ? 22 : 26, relativeTo: .title2))
                    .accessibilityAddTraits(.isHeader)
                Spacer()
                Text("\(multipeer.roster.count) de \(MultipeerManager.maxPlayers) jogadores")
                    .font(AppFont.body(15, weight: 800))
                    .foregroundStyle(Palette.inkSoft)
            }

            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 12), count: MultipeerManager.maxPlayers), spacing: 12) {
                ForEach(multipeer.roster) { player in
                    playerSlot(player, compact: compact)
                }
                ForEach(multipeer.roster.count..<MultipeerManager.maxPlayers, id: \.self) { _ in
                    emptySlot(compact: compact)
                }
            }

            if multipeer.role == .host {
                MatchSettingsPanel(
                    mode: matchMode,
                    duration: $matchDuration,
                    difficulty: $matchDifficulty,
                    compact: compact,
                    playerCount: multipeer.roster.count,
                    onChooseGame: { isChoosingGame = true }
                )
            }

            Spacer(minLength: 0)

            HStack(spacing: 18) {
                if multipeer.role == .host {
                    Button {
                        match.startMatch(settings: MatchSettings(
                            mode: matchMode,
                            duration: MatchSettings.durations.contains(matchDuration) ? matchDuration : 120,
                            difficulty: matchDifficulty
                        ))
                    } label: {
                        Label("Iniciar partida", systemImage: "play.fill")
                    }
                    .buttonStyle(ToyButtonStyle(kind: .go, height: compact ? 52 : 64, fontSize: compact ? 21 : 26))
                    .disabled(matchMode == .battle && !BattleEngine.canStart(playerCount: multipeer.roster.count))
                    if compact {
                        Button("Sair da sala") { multipeer.leave() }
                            .buttonStyle(ToyButtonStyle(kind: .secondary, height: 52, fontSize: 17))
                            .frame(maxWidth: 180)
                    } else {
                        Text("Dá para começar sozinho para testar, ou esperar os irmãos.")
                            .font(AppFont.body(14, weight: 600))
                            .foregroundStyle(Palette.inkSoft)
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
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
            }

            if !(compact && multipeer.role == .host) {
                Button("Sair da sala") { multipeer.leave() }
                    .buttonStyle(ToyButtonStyle(kind: .secondary, height: 48, fontSize: 17))
                    .frame(maxWidth: 220)
            }
        }
        .foregroundStyle(Palette.ink)
        .toyCard(padding: compact ? 16 : 24)
        .padding(compact ? 12 : 24)
    }

    private func playerSlot(_ player: PlayerState, compact: Bool) -> some View {
        let isLocal = player.id == multipeer.localPlayerId
        // O anfitrião é sempre o primeiro da lista que vem do host.
        let isHostPlayer = multipeer.role == .host ? isLocal : (!isLocal && player.id == multipeer.roster.first?.id)
        return VStack(spacing: 6) {
            FrogView(colorHex: player.colorHex, showsBelly: false)
                .frame(width: compact ? 44 : 64)
            Text(isLocal ? "\(player.name) (você)" : player.name)
                .font(AppFont.body(17, weight: 800))
                .lineLimit(1)
                .minimumScaleFactor(0.7)
            Text(isHostPlayer ? "Anfitrião" : "Pronto")
                .font(AppFont.body(13, weight: 800, relativeTo: .caption))
                .foregroundStyle(isHostPlayer ? .white : Palette.inkMid)
                .padding(.horizontal, 10)
                .padding(.vertical, 3)
                .background(isHostPlayer ? Palette.goText : Palette.sand, in: Capsule())
        }
        .padding(.vertical, compact ? 8 : 14)
        .padding(.horizontal, 8)
        .frame(maxWidth: .infinity)
        .background(Color(hex: player.colorHex).opacity(0.14), in: RoundedRectangle(cornerRadius: 20))
        .accessibilityElement(children: .combine)
    }

    private func emptySlot(compact: Bool) -> some View {
        VStack(spacing: 6) {
            Image(systemName: "dot.radiowaves.left.and.right")
                .font(.system(size: compact ? 22 : 30, weight: .semibold))
                .foregroundStyle(Color(hex: "#B08866"))
            Text("Procurando…").font(AppFont.body(15, weight: 800))
            Text("vaga livre").font(AppFont.body(13, weight: 600)).foregroundStyle(Palette.inkSoft)
        }
        .foregroundStyle(Color(hex: "#8A6446"))
        .padding(.vertical, compact ? 8 : 14)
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

/// Título do lobby com o sapinho.
private struct LobbyHeader: View {
    let compact: Bool

    var body: some View {
        HStack(spacing: 14) {
            FrogView(colorHex: FrogColor.esmeralda.hex).frame(width: compact ? 44 : 64)
            VStack(alignment: .leading, spacing: 2) {
                Text("Lagoa Party")
                    .font(AppFont.display(compact ? 32 : 44, relativeTo: .largeTitle))
                    .accessibilityAddTraits(.isHeader)
                Text("Pule de folha em folha com seus irmãos")
                    .font(AppFont.body(16, weight: 600))
                    .foregroundStyle(Palette.inkSoft)
            }
            Spacer(minLength: 0)
            // Commit do build, para conferir se o aparelho está com a versão certa.
            Text("versão \(AppVersion.commit)")
                .font(AppFont.body(13, weight: 600, relativeTo: .caption))
                .foregroundStyle(Palette.inkSoft)
                .lineLimit(1)
                .fixedSize()
                .frame(maxHeight: .infinity, alignment: .top)
        }
        .fixedSize(horizontal: false, vertical: true)
        .foregroundStyle(Palette.ink)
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
