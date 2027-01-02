import SwiftUI

/// Palavra do Sapo: à esquerda as fileiras de palpites, à direita a dica, o recado e o
/// teclado. Cada um vê só as próprias letras; dos outros, o placar conta os palpites.
/// Mesma moldura da Forca, com o chat à direita quando há sala.
struct FrogWordArenaView: View {
    @Environment(MultipeerManager.self) private var multipeer
    let engine: FrogWordEngine
    let localPlayerId: String
    /// "Jogar de novo". Sem ela, o motor recomeça sozinho (treino).
    var onRestart: (() -> Void)? = nil
    /// Sozinho: guarda o tamanho de palavra escolhido. Sem ela (na sala), a escolha não aparece.
    var onChooseLength: ((Difficulty) -> Void)? = nil
    let onExit: () -> Void

    @State private var confirmingExit = false
    /// Letras do palpite que está sendo escrito.
    @State private var draft: [String] = []
    /// Recado curto quando o palpite não pôde ir.
    @State private var warning: String?

    var body: some View {
        GeometryReader { geo in
            HStack(alignment: .top, spacing: 0) {
                pond
                    .padding(12)
                    .frame(width: multipeer.showsRoom ? geo.size.width * 0.73 : geo.size.width)
                if multipeer.showsRoom {
                    ChatSidebarView()
                        .frame(width: geo.size.width * 0.27)
                }
            }
        }
        .background(Palette.cream.ignoresSafeArea())
        .overlay {
            if engine.phase == .finished {
                results.transition(.opacity)
            }
        }
        .animation(.easeOut(duration: 0.3), value: engine.phase)
        .task {
            if !engine.isMirror, engine.phase != .playing { engine.start() }
            Haptics.prepare()
            SoundManager.shared.setAmbient(engine.phase == .playing)
            SoundManager.shared.play(.start)
            while !Task.isCancelled {
                engine.tick(now: Date.timeIntervalSinceReferenceDate)
                try? await Task.sleep(for: .milliseconds(33))
            }
        }
        .onDisappear { SoundManager.shared.setAmbient(false) }
        .onChange(of: engine.guesses(of: localPlayerId)) { old, new in
            guard new.count > old.count, let last = new.last else { return }
            draft = []
            warning = nil
            react(to: last)
        }
        .onChange(of: engine.round) { _, _ in
            draft = []
            warning = nil
        }
        .onChange(of: engine.stage) { _, stage in
            if stage == .guessing { SoundManager.shared.play(.twinkle) }
        }
        .onChange(of: engine.lastResult?.serial) { _, _ in
            guard let result = engine.lastResult else { return }
            draft = []
            if result.points[localPlayerId] == nil { SoundManager.shared.play(.stageChime) }
            AccessibilityNotification.Announcement("A palavra era \(result.word)").post()
        }
        .onChange(of: engine.phase) { _, phase in
            SoundManager.shared.setAmbient(phase == .playing)
            guard phase == .finished else { return }
            SoundManager.shared.play(.fanfare)
            let best = engine.players.map(\.score).max() ?? 0
            Haptics.play(best > 0 && engine.player(localPlayerId)?.score == best ? .win : .finish)
        }
        .persistentSystemOverlays(.hidden)
    }

    /// Som, vibração e fala do palpite que acabou de ganhar cores.
    private func react(to guess: FrogWordGuess) {
        if guess.isSolved {
            SoundManager.shared.play(.firefly)
            Haptics.play(.perfect)
        } else if guess.marks.contains(where: { $0 != .absent }) {
            SoundManager.shared.play(.land(combo: 3))
            Haptics.play(.land(combo: 3))
        } else {
            SoundManager.shared.play(.splash)
            Haptics.play(.splash)
        }
        AccessibilityNotification.Announcement(guess.spoken).post()
    }

    // MARK: Lagoa

    private var pond: some View {
        ZStack {
            FrogWordWater()
            GeometryReader { geo in
                let compact = geo.size.height < 420
                VStack(spacing: compact ? 4 : 14) {
                    HStack(spacing: 8) {
                        FrogWordHUDView(engine: engine, localPlayerId: localPlayerId, isNarrow: geo.size.width < 500) { confirmingExit = true }
                        if onChooseLength != nil, engine.canChooseLength {
                            FrogWordLengthPicker(selected: engine.difficulty, onChoose: chooseLength)
                        }
                    }
                    if engine.player(localPlayerId) == nil {
                        Spacer(minLength: 0)
                        Pill(text: "Você está assistindo. Entra na próxima partida!")
                        Spacer(minLength: 0)
                    } else {
                        GeometryReader { area in
                            board(in: area.size, compact: compact)
                        }
                    }
                }
                .padding([.horizontal, .bottom], 10)
                // A sombra da moldura desce 5 pt a mais em cima.
                .padding(.top, 14)
            }

            ReactionLayer(topInset: 60, corner: .topLeading) { _ in nil }

            if confirmingExit { exitOverlay }
        }
        .clipShape(RoundedRectangle(cornerRadius: 26))
        .overlay(RoundedRectangle(cornerRadius: 26).stroke(Palette.wood, lineWidth: 12))
        .shadow(color: Palette.woodDark, radius: 0, y: 5)
    }

    private func board(in size: CGSize, compact: Bool) -> some View {
        // iPhone SE com o chat ao lado: teclado mais estreito e mais alto, para as casas crescerem.
        let narrow = size.width < 500
        let columns = narrow ? 6 : 7
        let gap: CGFloat = narrow ? 3 : (compact ? 4 : 8)
        let spacing: CGFloat = narrow ? 8 : 12
        let minKeyboard = CGFloat(columns) * FrogWordKeyboardView.minKey
        let keyboard = narrow ? minKeyboard : min(560, max(minKeyboard, size.width * 0.54))
        let letters = CGFloat(max(1, engine.length))
        let rows = CGFloat(FrogWordRules.chances)
        let tile = max(16, min(
            76,
            (size.width - keyboard - spacing - (letters - 1) * gap) / letters,
            (size.height - (rows - 1) * gap) / rows
        ))
        return HStack(spacing: spacing) {
            FrogWordGridView(
                guesses: engine.guesses(of: localPlayerId),
                draft: draft,
                length: engine.length,
                look: engine.canGuess(localPlayerId) ? engine.player(localPlayerId)?.look : nil,
                tile: tile,
                gap: gap
            )
            .id(engine.round)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            VStack(spacing: compact ? 6 : 16) {
                Spacer(minLength: 0)
                if engine.stage == .reveal, let result = engine.lastResult {
                    answer(result, compact: compact)
                } else {
                    messages(oneLine: narrow)
                }
                // Na tela estreita, a resposta só cabe no lugar do teclado.
                if !(narrow && engine.stage == .reveal) {
                    FrogWordKeyboardView(
                        engine: engine,
                        localPlayerId: localPlayerId,
                        isFull: draft.count == engine.length,
                        columns: columns,
                        compact: compact,
                        onLetter: type,
                        onDelete: { if !draft.isEmpty { draft.removeLast() } },
                        onSend: send
                    )
                }
                Spacer(minLength: 0)
            }
            .frame(width: keyboard)
        }
    }

    private func messages(oneLine: Bool) -> some View {
        let hint = engine.hint(for: localPlayerId)
        return VStack(spacing: 6) {
            if let hint, !oneLine {
                Label("Dica: \(hint)", systemImage: "lightbulb.fill")
                    .font(AppFont.body(15, weight: 800))
                    .foregroundStyle(Palette.ink)
                    .padding(.horizontal, 16)
                    .padding(.vertical, 6)
                    .background(Palette.gold, in: Capsule())
                    .accessibilityElement(children: .ignore)
                    .accessibilityLabel("Dica: \(hint)")
            }
            Pill(text: warning ?? (oneLine ? hint.map { "Dica: \($0) · \(status)" } : nil) ?? status)
        }
        .lineLimit(1)
        .minimumScaleFactor(oneLine ? 0.6 : 0.7)
    }

    private var status: String {
        let mine = engine.progress(of: localPlayerId)
        if mine.solved { return "Você descobriu! Espere os outros sapos" }
        if mine.isDone { return "Seus palpites acabaram. Espere os outros" }
        if mine.attempts == 0 { return "Escreva uma palavra de \(engine.length) letras" }
        let left = FrogWordRules.chances - mine.attempts
        return left == 1 ? "Último palpite, capriche!" : "Faltam \(left) palpites"
    }

    private func answer(_ result: FrogWordResult, compact: Bool) -> some View {
        VStack(spacing: 0) {
            Text("Era \(result.word)!")
                .font(AppFont.displayFixed(compact ? 26 : 40))
                .foregroundStyle(Palette.ink)
            Text(resultText(result))
                .font(AppFont.bodyFixed(compact ? 14 : 18, weight: 800))
                .foregroundStyle(Palette.inkSoft)
        }
        .lineLimit(1)
        .minimumScaleFactor(0.6)
        .padding(.horizontal, 22)
        .padding(.vertical, compact ? 4 : 12)
        .background(Palette.cream, in: RoundedRectangle(cornerRadius: 20))
        .overlay(RoundedRectangle(cornerRadius: 20).stroke(Palette.gold, lineWidth: 4))
        .accessibilityElement(children: .combine)
    }

    private func resultText(_ result: FrogWordResult) -> String {
        if let points = result.points[localPlayerId] {
            let isFirst = result.firstId == localPlayerId && engine.players.count > 1
            return isFirst ? "Você foi o primeiro: +\(points)" : "Você descobriu: +\(points)"
        }
        guard let firstId = result.firstId else {
            return engine.players.count > 1 ? "Ninguém descobriu desta vez" : "Quase! Vamos para outra"
        }
        return "\(engine.player(firstId)?.name ?? "Alguém") descobriu primeiro"
    }

    private func chooseLength(_ difficulty: Difficulty) {
        guard difficulty != engine.difficulty else { return }
        engine.chooseLength(difficulty)
        onChooseLength?(difficulty)
        draft = []
        warning = nil
        SoundManager.shared.play(.drip)
        AccessibilityNotification.Announcement("Nova palavra, de \(engine.length) letras").post()
    }

    // MARK: Teclado

    private func type(_ letter: String) {
        warning = nil
        guard draft.count < engine.length else { return refuse(nil) }
        draft.append(letter)
        SoundManager.shared.play(.drip)
    }

    private func send() {
        switch engine.submit(draft, by: localPlayerId) {
        case .incomplete: refuse("Faltam letras")
        case .repeated: refuse("Você já tentou essa")
        // `.busy`: o pedido anterior ainda está a caminho do anfitrião.
        case .checked, .solved, .requested, .busy, .notNow: break
        }
    }

    private func refuse(_ text: String?) {
        warning = text
        SoundManager.shared.play(.blocked)
        Haptics.play(.blocked)
        if let text { AccessibilityNotification.Announcement(text).post() }
    }

    private var exitOverlay: some View {
        ZStack {
            Color.black.opacity(0.35)
            VStack(spacing: 16) {
                Text("Sair da partida?")
                    .font(AppFont.display(32))
                    .foregroundStyle(Palette.ink)
                FeedbackToggles()
                Button("Continuar jogando") { confirmingExit = false }
                    .buttonStyle(ToyButtonStyle(kind: .primary))
                Button("Sair da partida", action: onExit)
                    .buttonStyle(ToyButtonStyle(kind: .secondary))
            }
            .frame(maxWidth: 380)
            .padding(28)
            .background(Palette.cream, in: RoundedRectangle(cornerRadius: 28))
            .overlay(RoundedRectangle(cornerRadius: 28).stroke(Palette.wood, lineWidth: 4))
        }
        .transition(.opacity)
    }

    // MARK: Fim

    private var results: some View {
        let playAgain: (() -> Void)? = engine.isMirror ? nil : {
            if let onRestart { onRestart() } else { engine.start() }
        }
        let count = engine.players.count
        return ResultsView(
            summary: RoundSummary(frogWordPlayers: engine.players, found: engine.found),
            subtitle: "Palavra · \(count > 1 ? "\(count) jogadores" : "treino") · \(FrogWordRules.title(for: engine.difficulty))",
            localPlayerId: localPlayerId,
            onPlayAgain: playAgain,
            playAgainNote: engine.isMirror ? "Esperando o anfitrião começar outra partida…" : "Na próxima, o jogo sorteia outras palavras.",
            onBackToLobby: onExit
        )
    }
}

// MARK: - Cores das letras

extension LetterMark {
    var fill: Color {
        switch self {
        case .correct: return Palette.goText
        case .misplaced: return Palette.gold
        case .absent: return Palette.lineStrong
        }
    }

    var edge: Color {
        switch self {
        case .correct: return Palette.padLight
        case .misplaced: return Palette.goldEdge
        case .absent: return Palette.wood
        }
    }

    var ink: Color {
        switch self {
        case .correct: return .white
        case .misplaced: return Palette.ink
        case .absent: return Palette.inkMid
        }
    }

    var spoken: String {
        switch self {
        case .correct: return "no lugar certo"
        case .misplaced: return "em outro lugar"
        case .absent: return "não tem"
        }
    }
}

private extension FrogWordGuess {
    var spoken: String {
        if isSolved { return "Você descobriu a palavra!" }
        return zip(letters, marks).map { "\($0) \($1.spoken)" }.joined(separator: ", ")
    }
}

// MARK: - Fileiras

/// Os palpites. A cor nunca vem sozinha: letra no lugar vira folha redonda, letra em
/// outro lugar leva setinhas, letra que não tem fica quadrada e apagada.
private struct FrogWordGridView: View {
    let guesses: [FrogWordGuess]
    let draft: [String]
    let length: Int
    /// O sapo espera na próxima casa vazia (`nil`: sem palpite para dar).
    let look: FrogLook?
    let tile: CGFloat
    let gap: CGFloat

    var body: some View {
        VStack(spacing: gap) {
            ForEach(0..<FrogWordRules.chances, id: \.self) { row in
                HStack(spacing: gap) {
                    ForEach(0..<length, id: \.self) { column in
                        cell(row: row, column: column)
                    }
                }
                .accessibilityElement(children: .ignore)
                .accessibilityLabel("Palpite \(row + 1)")
                .accessibilityValue(spoken(row))
            }
        }
    }

    private func cell(row: Int, column: Int) -> some View {
        let isCurrent = row == guesses.count && look != nil
        let guess = row < guesses.count ? guesses[row] : nil
        return FrogWordTile(
            letter: guess?.letters[column] ?? (isCurrent && column < draft.count ? draft[column] : nil),
            mark: guess?.marks[column],
            isCurrent: isCurrent,
            look: isCurrent && column == draft.count ? look : nil,
            column: column,
            side: tile
        )
    }

    private func spoken(_ row: Int) -> String {
        if row < guesses.count { return guesses[row].spoken }
        guard row == guesses.count, !draft.isEmpty else { return "vazio" }
        return draft.joined(separator: ", ")
    }
}

private struct FrogWordTile: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    let letter: String?
    let mark: LetterMark?
    let isCurrent: Bool
    let look: FrogLook?
    let column: Int
    let side: CGFloat
    /// Tamanho em que as setinhas cabem sem encostar na letra.
    private static let arrowsFrom: CGFloat = 40

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: mark == .correct ? side / 2 : side * 0.2)
        ZStack {
            shape.fill(mark?.fill ?? Palette.cream.opacity(letter != nil ? 1 : (isCurrent ? 0.45 : 0.18)))
            shape.strokeBorder(mark?.edge ?? Palette.cream.opacity(isCurrent ? 1 : 0.45), lineWidth: mark == .misplaced && side < Self.arrowsFrom ? 3 : 2)
            if let look {
                FrogView(look: look)
                    .frame(width: side * 0.7)
                    .transition(.scale(scale: 0.5).combined(with: .opacity))
            }
            if let letter {
                Text(letter)
                    .font(AppFont.displayFixed(side * (side < Self.arrowsFrom ? 0.72 : 0.62)))
                    .foregroundStyle(mark?.ink ?? Palette.ink)
            }
            // Em casa pequena as setinhas cobririam a letra; ali o contorno grosso faz o papel delas.
            if mark == .misplaced, side >= Self.arrowsFrom {
                Image(systemName: "arrow.left.arrow.right")
                    .font(.system(size: side * 0.2, weight: .black))
                    .foregroundStyle(Palette.ink)
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topTrailing)
                    .padding(side * 0.08)
            }
        }
        .frame(width: side, height: side)
        .animation(reduceMotion ? nil : .spring(duration: 0.35).delay(Double(column) * 0.1), value: mark)
        .animation(reduceMotion ? nil : .spring(duration: 0.2), value: look)
    }
}

// MARK: - Teclado

/// De A a Z, com apagar e enviar: 4 fileiras de 7 (5 de 6 na tela estreita). O vão entre as teclas também conta
/// como toque, então cada alvo tem pelo menos 44 pt.
private struct FrogWordKeyboardView: View {
    static let minKey: CGFloat = 44

    let engine: FrogWordEngine
    let localPlayerId: String
    let isFull: Bool
    let columns: Int
    let compact: Bool
    let onLetter: (String) -> Void
    let onDelete: () -> Void
    let onSend: () -> Void

    var body: some View {
        let enabled = engine.canGuess(localPlayerId)
        LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 0), count: columns), spacing: 0) {
            ForEach(HangmanWord.alphabet, id: \.self) { key in
                letterKey(key)
            }
            Button(action: onDelete) {
                cap(fill: Palette.creamDeep, edge: Palette.wood) {
                    Image(systemName: "delete.left.fill").foregroundStyle(Palette.ink)
                }
            }
            .accessibilityLabel("Apagar")
            Button(action: onSend) {
                cap(fill: isFull ? Palette.actionStrong : Palette.creamDeep, edge: isFull ? Palette.cream : Palette.wood) {
                    Image(systemName: "checkmark").foregroundStyle(isFull ? Color.white : Palette.inkSoft)
                }
            }
            .accessibilityLabel("Enviar palpite")
        }
        .font(.system(size: compact ? 17 : 24, weight: .heavy))
        .buttonStyle(PadPressStyle())
        .disabled(!enabled)
        .opacity(enabled ? 1 : 0.6)
    }

    private func letterKey(_ key: String) -> some View {
        let mark = engine.mark(of: key, for: localPlayerId)
        return Button { onLetter(key) } label: {
            cap(fill: mark?.fill ?? Palette.cream, edge: mark?.edge ?? Palette.wood) {
                Text(key)
                    .font(AppFont.displayFixed(compact ? 18 : 26))
                    .foregroundStyle(mark?.ink ?? Palette.ink)
                    .opacity(mark == .absent ? 0.6 : 1)
            }
        }
        .accessibilityLabel("Letra \(key)")
        .accessibilityValue(mark?.spoken ?? "")
    }

    private func cap(fill: Color, edge: Color, @ViewBuilder content: () -> some View) -> some View {
        content()
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(fill, in: RoundedRectangle(cornerRadius: 10))
            .overlay(RoundedRectangle(cornerRadius: 10).strokeBorder(edge, lineWidth: 2))
            .padding(2)
            .frame(height: compact ? 44 : 60)
            .contentShape(Rectangle())
    }
}

// MARK: - Tamanho da palavra

/// Sozinho, antes do primeiro palpite: quantas letras a palavra tem.
private struct FrogWordLengthPicker: View {
    let selected: Difficulty
    let onChoose: (Difficulty) -> Void

    var body: some View {
        HStack(spacing: 4) {
            Text("Letras")
                .font(AppFont.bodyFixed(15, weight: 800))
                .foregroundStyle(Palette.ink)
                .padding(.leading, 12)
                .padding(.trailing, 2)
                .accessibilityHidden(true)
            ForEach(Difficulty.allCases) { difficulty in
                let isSelected = difficulty == selected
                Button { onChoose(difficulty) } label: {
                    Text("\(FrogWordRules.length(for: difficulty))")
                        .font(AppFont.displayFixed(20))
                        .foregroundStyle(isSelected ? .white : Palette.ink)
                        .frame(width: 44, height: 44)
                        .background(isSelected ? Palette.goText : .white, in: Circle())
                        .overlay(Circle().strokeBorder(isSelected ? Palette.goShadow : Palette.line, lineWidth: 3))
                        .contentShape(Circle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Palavra de \(FrogWordRules.title(for: difficulty))")
                .accessibilityAddTraits(isSelected ? .isSelected : [])
            }
        }
        .fixedSize()
        .background(Palette.cream, in: Capsule())
    }
}

// MARK: - Água e emblema

private struct FrogWordWater: View {
    var body: some View {
        RadialGradient(
            colors: [Palette.waterLight, Palette.water, Palette.waterDeep],
            center: UnitPoint(x: 0.5, y: 0.35),
            startRadius: 0,
            endRadius: 700
        )
        .accessibilityHidden(true)
    }
}

/// Figura do jogo na lista: três letras com as três cores.
struct FrogWordEmblem: View {
    private static let letters: [(String, LetterMark)] = [("S", .correct), ("A", .misplaced), ("P", .absent)]

    var body: some View {
        GeometryReader { geo in
            let side = min(geo.size.width, geo.size.height)
            ZStack {
                Circle().fill(Palette.water)
                HStack(spacing: side * 0.03) {
                    ForEach(Self.letters, id: \.0) { letter, mark in
                        Text(letter)
                            .font(AppFont.displayFixed(side * 0.2))
                            .foregroundStyle(mark.ink)
                            .frame(width: side * 0.26, height: side * 0.26)
                            .background(mark.fill, in: RoundedRectangle(cornerRadius: mark == .correct ? side * 0.13 : side * 0.06))
                    }
                }
            }
            .frame(width: side, height: side)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .accessibilityHidden(true)
    }
}

// MARK: - Placar

private struct FrogWordHUDView: View {
    let engine: FrogWordEngine
    let localPlayerId: String
    /// iPhone SE com o chat ao lado: nem dois cartões cabem por extenso.
    let isNarrow: Bool
    let onExit: () -> Void

    @Environment(\.verticalSizeClass) private var verticalSizeClass
    private var compact: Bool { verticalSizeClass == .compact }
    /// iPhone com 3 ou mais jogadores e o chat ao lado: só cabem nomes curtos e números.
    private var isTight: Bool { compact && (isNarrow || engine.players.count > 2) }

    var body: some View {
        HStack(spacing: isTight ? 6 : 8) {
            Button(action: onExit) {
                Image(systemName: "pause.fill")
                    .font(.system(size: 20, weight: .bold))
                    .foregroundStyle(Palette.ink)
                    .frame(width: compact ? 44 : 48, height: compact ? 44 : 48)
                    .background(Palette.cream.opacity(0.92), in: Circle())
                    .overlay(Circle().stroke(.white, lineWidth: 3))
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Menu da partida")

            ForEach(engine.players) { player in
                FrogWordScoreCard(
                    player: player,
                    progress: engine.progress(of: player.id),
                    isLocal: player.id == localPlayerId,
                    compact: compact,
                    isTight: isTight,
                    crowded: compact && engine.players.count > 4
                )
            }
            Spacer(minLength: 0)
            badge(isTight ? "\(engine.round)/\(engine.roundCount)" : "\(engine.round) de \(engine.roundCount)", icon: isTight ? nil : "textformat.abc")
                .accessibilityLabel("Palavra \(engine.round) de \(engine.roundCount)")
            if engine.phase == .playing, engine.stage == .guessing, engine.hasClock {
                badge("\(engine.secondsLeft)", icon: "timer")
                    .accessibilityLabel("Faltam \(engine.secondsLeft) segundos")
            }
        }
    }

    private func badge(_ text: String, icon: String?) -> some View {
        HStack(spacing: isTight ? 4 : 6) {
            if let icon { Image(systemName: icon) }
            Text(text)
        }
        .font(AppFont.bodyFixed(15, weight: 800))
        .monospacedDigit()
        .foregroundStyle(.white)
        .lineLimit(1)
        .fixedSize()
        .padding(.horizontal, isTight ? 8 : 12)
        .frame(height: 40)
        .background(Palette.stagePill.opacity(0.88), in: Capsule())
        .accessibilityElement(children: .combine)
    }
}

/// Sapo, nome, pontos e quantos palpites já deu (ou o sinal de que descobriu).
private struct FrogWordScoreCard: View {
    let player: PlayerState
    let progress: FrogWordProgress
    let isLocal: Bool
    let compact: Bool
    let isTight: Bool
    let crowded: Bool

    var body: some View {
        HStack(spacing: isTight ? 4 : 8) {
            // Com 5 no iPhone falta largura: a borda na cor do sapo diz de quem é o cartão.
            if !crowded {
                FrogView(look: player.look, showsBelly: false)
                    .frame(width: isTight ? 20 : 30, height: 30)
            }
            VStack(alignment: .leading, spacing: compact ? -4 : 0) {
                Text(isLocal && !isTight ? "\(player.name) (você)" : player.name)
                    .font(AppFont.bodyFixed(13, weight: 800))
                    .foregroundStyle(Palette.ink.opacity(0.8))
                HStack(spacing: isTight ? 4 : 8) {
                    Text("\(player.score)")
                        .font(AppFont.displayFixed(20))
                        .contentTransition(.numericText())
                        .animation(.snappy, value: player.score)
                    Group {
                        if progress.solved {
                            Image(systemName: "checkmark.circle.fill").foregroundStyle(Palette.goText)
                        } else {
                            Text("\(progress.attempts)/\(FrogWordRules.chances)").foregroundStyle(Palette.inkSoft)
                        }
                    }
                    .font(AppFont.bodyFixed(13, weight: 800))
                    // O nome encolhe antes; a contagem de palpites aparece sempre.
                    .fixedSize()
                }
                .monospacedDigit()
                .foregroundStyle(Palette.ink)
            }
            .trimsBelowDigits(20)
            .lineLimit(1)
            .minimumScaleFactor(0.7)
        }
        .padding(.horizontal, isTight ? 6 : 10)
        .frame(maxWidth: isTight ? 120 : nil, minHeight: compact ? 44 : 52, alignment: .leading)
        .background(Palette.cream, in: RoundedRectangle(cornerRadius: crowded ? 12 : 16))
        .overlay(
            RoundedRectangle(cornerRadius: crowded ? 12 : 16)
                .stroke(progress.solved ? Palette.gold : Color(hex: player.colorHex), lineWidth: progress.solved ? 5 : 3)
        )
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(
            "\(player.name), \(player.score) \(player.score == 1 ? "ponto" : "pontos"), "
                + (progress.solved ? "descobriu a palavra" : "\(progress.attempts) de \(FrogWordRules.chances) palpites")
        )
    }
}

#Preview(traits: .landscapeLeft) {
    FrogWordArenaView(
        engine: FrogWordEngine(players: [PlayerState(id: "local", name: "Lucas", colorHex: FrogColor.esmeralda.hex)]),
        localPlayerId: "local",
        onExit: {}
    )
    .environment(MultipeerManager())
}
