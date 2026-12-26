import SwiftUI

/// Forca da Lagoa: a palavra em tracinhos, a ponte de folhas (as chances) e o
/// teclado, tudo só deste jogador. Quem escolhe escreve a palavra no próprio aparelho;
/// os outros chutam letras, um de cada vez, e dos outros só aparece quantas acharam.
/// Quem escolheu vê as letras de cada um. Mesma moldura do Esconde-esconde, com o chat
/// à direita quando há sala.
struct HangmanArenaView: View {
    @Environment(MultipeerManager.self) private var multipeer
    let engine: HangmanEngine
    let localPlayerId: String
    /// "Jogar de novo". Sem ela, o motor recomeça sozinho (treino).
    var onRestart: (() -> Void)? = nil
    let onExit: () -> Void

    @State private var confirmingExit = false

    var body: some View {
        GeometryReader { geo in
            // No topo: se a coluna ao lado passar da altura (teclado aberto), o campo do chat não desce junto.
            HStack(alignment: .top, spacing: 0) {
                pond
                    .padding(12)
                    .frame(width: multipeer.isInRoom ? geo.size.width * 0.73 : geo.size.width)
                if multipeer.isInRoom {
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
        // Só os chutes deste jogador fazem som: o dos outros é segredo.
        .onChange(of: engine.misses(of: localPlayerId)) { old, new in
            guard new > old else { return }
            SoundManager.shared.play(.splash)
            Haptics.play(.splash)
        }
        .onChange(of: engine.guessed(by: localPlayerId).count) { old, new in
            guard new > old, let last = engine.guessed(by: localPlayerId).last,
                  let hit = engine.wasHit(last, by: localPlayerId) else { return }
            if hit {
                SoundManager.shared.play(.land(combo: 4))
                Haptics.play(.land(combo: 4))
            }
            AccessibilityNotification.Announcement(hit ? "Tem \(last)!" : "Não tem \(last). Uma folha afundou").post()
        }
        .onChange(of: engine.stage) { _, stage in
            if stage == .guessing { SoundManager.shared.play(.twinkle) }
        }
        .onChange(of: engine.turnId) { _, turnId in
            guard turnId == localPlayerId, engine.guessers.count > 1 else { return }
            SoundManager.shared.play(.stageChime)
            AccessibilityNotification.Announcement("Sua vez de chutar uma letra").post()
        }
        .onChange(of: engine.lastResult?.serial) { _, _ in
            guard let result = engine.lastResult else { return }
            let mine = (result.solverId ?? result.chooserId) == localPlayerId
            SoundManager.shared.play(result.solverId == nil ? .splash : .firefly)
            if mine { Haptics.play(.perfect) }
            AccessibilityNotification.Announcement(resultText(result)).post()
        }
        .onChange(of: engine.phase) { _, phase in
            SoundManager.shared.setAmbient(phase == .playing)
            guard phase == .finished else { return }
            SoundManager.shared.play(.fanfare)
            let best = engine.players.map(\.score).max() ?? 0
            Haptics.play(best > 0 && engine.player(localPlayerId)?.score == best ? .win : .finish)
        }
        .statusBarHidden()
        .persistentSystemOverlays(.hidden)
    }

    private var isLocalChooser: Bool { engine.chooserId == localPlayerId }
    private var isLocalTurn: Bool { engine.turnId == localPlayerId }
    /// Quem escolheu e quem assiste não chutam: veem um cartão de cada um.
    private var isLocalGuesser: Bool { engine.guessers.contains { $0.id == localPlayerId } }
    /// Sala com 5: quatro adivinhando ao mesmo tempo, e no iPhone tudo encolhe para caber.
    private var isCrowded: Bool { engine.guessers.count > 3 }

    // MARK: Lagoa

    private var pond: some View {
        ZStack {
            DayWater()
            GeometryReader { geo in
                let compact = geo.size.height < 420
                let isChoosing = engine.phase == .playing && engine.stage == .choosing
                // iPhone com o teclado aberto: só cabe o formulário, que mostra o relógio.
                let tight = isChoosing && isLocalChooser && geo.size.height < 240
                // No iPhone a conta é justa: sem folga, a última fileira de letras entrava na moldura.
                VStack(spacing: compact ? (isChoosing ? 6 : 2) : 14) {
                    if !tight {
                        HangmanHUDView(engine: engine, localPlayerId: localPlayerId) { confirmingExit = true }
                    }
                    if isChoosing {
                        choosing(compact: compact, tight: tight)
                        Spacer(minLength: 0)
                    } else {
                        Spacer(minLength: 0)
                        board(width: geo.size.width - 20, compact: compact)
                        Spacer(minLength: 0)
                    }
                }
                .padding([.horizontal, .bottom], 10)
                // A sombra da moldura desce 5 pt a mais em cima e escurecia o topo dos cartões.
                .padding(.top, 14)
            }

            if engine.phase == .playing, engine.stage == .reveal, let result = engine.lastResult {
                Text(resultText(result))
                    .font(AppFont.display(28))
                    .foregroundStyle(.white)
                    .lineLimit(1)
                    .minimumScaleFactor(0.6)
                    .padding(.horizontal, 26)
                    .padding(.vertical, 10)
                    .background(result.solverId == nil ? Palette.actionStrong : Palette.goShadow, in: Capsule())
                    .overlay(Capsule().stroke(Palette.cream, lineWidth: 4))
                    // Fora do fundo: palavra comprida encolhe antes de entrar na moldura.
                    .padding(.horizontal, 16)
                    // Embaixo, sobre o teclado já sem uso: a palavra e as folhas ficam à mostra.
                    .padding(.bottom, 16)
                    .frame(maxHeight: .infinity, alignment: .bottom)
                    .transition(.scale(scale: 0.6).combined(with: .opacity))
                    .allowsHitTesting(false)
            }

            // Na Forca os sapos não ficam na lagoa: todos falam do canto.
            ReactionLayer(topInset: 60, corner: .topLeading) { _ in nil }

            if confirmingExit { exitOverlay }
        }
        .animation(.spring(duration: 0.3), value: engine.stage)
        .clipShape(RoundedRectangle(cornerRadius: 26))
        .overlay(RoundedRectangle(cornerRadius: 26).stroke(Palette.wood, lineWidth: 12))
        .shadow(color: Palette.woodDark, radius: 0, y: 5)
    }

    @ViewBuilder
    private func choosing(compact: Bool, tight: Bool) -> some View {
        if isLocalChooser {
            HangmanWordForm(engine: engine, localPlayerId: localPlayerId, compact: compact, tight: tight)
        } else if engine.player(localPlayerId) == nil {
            Pill(text: "Você está assistindo. Entra na próxima partida!")
        } else if let chooser = engine.chooser {
            Pill(text: "\(chooser.name) está escolhendo a palavra. Não vale olhar!")
        } else {
            Pill(text: "O computador está escolhendo uma palavra…")
        }
    }

    private func board(width: CGFloat, compact: Bool) -> some View {
        VStack(spacing: compact ? 6 : 14) {
            HangmanSlotsView(
                pattern: engine.pattern(for: localPlayerId),
                word: engine.stage == .reveal ? nil : engine.word(for: localPlayerId),
                width: width,
                compact: compact
            )
            if isLocalGuesser {
                HStack(spacing: compact ? 6 : 16) {
                    HangmanBridgeView(
                        chances: engine.chances,
                        misses: engine.misses(of: localPlayerId),
                        frog: engine.player(localPlayerId)?.look ?? .standard,
                        fell: engine.isOut(localPlayerId),
                        compact: compact,
                        crowded: isCrowded
                    )
                    // No iPhone falta altura; no iPad, com 8 folhas, falta largura.
                    let chips = compact ? AnyLayout(HStackLayout(spacing: isCrowded ? 4 : 6)) : AnyLayout(VStackLayout(spacing: 6))
                    chips {
                        ForEach(engine.guessers.filter { $0.id != localPlayerId }) { player in
                            HangmanFoundChip(player: player, found: engine.found(by: player.id), total: engine.letterTotal, compact: compact, crowded: isCrowded)
                        }
                    }
                }
            } else {
                HStack(alignment: .top, spacing: compact ? 8 : 16) {
                    ForEach(engine.guessers) { player in
                        HangmanFoundCard(
                            player: player,
                            found: engine.found(by: player.id),
                            total: engine.letterTotal,
                            isTurn: player.id == engine.turnId,
                            compact: compact,
                            crowded: isCrowded,
                            letters: isLocalChooser ? letters(of: player.id) : nil,
                            leaves: max(0, engine.chances - engine.misses(of: player.id))
                        )
                    }
                }
            }
            HStack(spacing: 8) {
                if let hint = engine.hint {
                    Label("Dica: \(hint)", systemImage: "lightbulb.fill")
                        .font(AppFont.body(15, weight: 800))
                        .foregroundStyle(Palette.cream)
                        .lineLimit(1)
                        .padding(.horizontal, 16)
                        .padding(.vertical, 8)
                        .background(Palette.ink.opacity(0.82), in: Capsule())
                        .accessibilityLabel("Dica: \(hint)")
                }
                if let hint = turnHint {
                    // No iPhone, ao lado de uma dica comprida, sobra pouca largura.
                    Pill(text: hint)
                        .lineLimit(1)
                        .minimumScaleFactor(0.8)
                }
            }
            if isLocalGuesser {
                HangmanKeyboardView(engine: engine, localPlayerId: localPlayerId, compact: compact)
                    .frame(maxWidth: min(width, 720))
            }
        }
    }

    /// Os chutes de um jogador, para quem escolheu a palavra.
    private func letters(of playerId: String) -> [HangmanGuessedLetter] {
        engine.guessed(by: playerId).map {
            HangmanGuessedLetter(key: $0, hit: engine.wasHit($0, by: playerId) ?? false)
        }
    }

    private var turnHint: String? {
        guard engine.phase == .playing, engine.stage == .guessing else { return nil }
        guard engine.player(localPlayerId) != nil else { return "Você está assistindo. Entra na próxima partida!" }
        if isLocalChooser {
            return "Se ninguém descobrir: +\(HangmanScoring.escape)"
        }
        if engine.isOut(localPlayerId) { return "Sem folhas. Espere a próxima!" }
        if isLocalTurn {
            return engine.guessers.count > 1 ? "Sua vez! Ninguém vê sua letra" : "Toque numa letra"
        }
        guard let turn = engine.turnPlayer else { return nil }
        return "Vez de \(turn.name)"
    }

    private func resultText(_ result: HangmanResult) -> String {
        if let solverId = result.solverId {
            let who = solverId == localPlayerId ? "Você" : name(solverId)
            return "\(who) descobriu: \(result.word)!"
        }
        guard let chooserId = result.chooserId else { return "Tchibum! Era \(result.word)" }
        let who = chooserId == localPlayerId ? "Você" : name(chooserId)
        return "Tchibum! Era \(result.word). \(who) +\(HangmanScoring.escape)"
    }

    private func name(_ playerId: String) -> String {
        engine.player(playerId)?.name ?? "Alguém"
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
        let note: String
        if engine.isMirror {
            note = "Esperando o anfitrião começar outra partida…"
        } else if count > 1 {
            note = "Na próxima, outro jogador começa escolhendo."
        } else {
            note = "O computador escolhe outras palavras."
        }
        return ResultsView(
            summary: RoundSummary(hangmanPlayers: engine.players, hits: engine.hits),
            subtitle: "Forca · \(count > 1 ? "\(count) jogadores" : "treino") · \(HangmanRules.title(for: engine.difficulty))",
            localPlayerId: localPlayerId,
            onPlayAgain: playAgain,
            playAgainNote: note,
            onBackToLobby: onExit
        )
    }
}

// MARK: - Escolher a palavra

/// Só no aparelho de quem escolhe: a palavra secreta, a dica e o "Sortear".
private struct HangmanWordForm: View {
    let engine: HangmanEngine
    let localPlayerId: String
    let compact: Bool
    /// Teclado aberto no iPhone: duas linhas, para os botões ficarem acima dele.
    let tight: Bool

    private enum Field { case word, hint }

    @Environment(\.verticalSizeClass) private var verticalSizeClass
    @State private var word = ""
    @State private var hint = ""
    @State private var showsError = false
    @FocusState private var focus: Field?

    private var isValid: Bool { HangmanWord.sanitized(word) != nil }

    var body: some View {
        VStack(spacing: tight ? 6 : (compact ? 8 : 12)) {
            if !tight {
                Text("Você escolhe! Não deixe ninguém ver.")
                    .font(AppFont.display(compact ? 20 : 26))
                    .foregroundStyle(Palette.ink)
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
            }
            HStack(spacing: 10) {
                field("Palavra secreta", text: $word)
                    .focused($focus, equals: .word)
                    .onSubmit(send)
                field("Dica (se quiser)", text: $hint)
                    .focused($focus, equals: .hint)
                    .frame(maxWidth: 220)
            }
            if showsError, !tight {
                Text("Use de \(HangmanWord.minLetters) a \(HangmanWord.maxLength) letras, sem números.")
                    .font(AppFont.body(14, weight: 800))
                    .foregroundStyle(Palette.actionDark)
            }
            HStack(spacing: tight ? 8 : 10) {
                if tight {
                    if focus != nil { closeKeyboardButton }
                    tightNote.frame(maxWidth: .infinity)
                }
                Button {
                    engine.chooseRandom(by: localPlayerId)
                } label: {
                    Label("Sortear", systemImage: "dice.fill")
                }
                .buttonStyle(ToyButtonStyle(kind: .secondary, height: compact ? 44 : 52))
                .frame(maxWidth: tight ? 140 : .infinity)
                .accessibilityHint("O jogo escolhe uma palavra e uma dica")
                Button(action: send) {
                    Label("Pronto", systemImage: "checkmark")
                }
                .buttonStyle(ToyButtonStyle(kind: .go, height: compact ? 44 : 52))
                .frame(maxWidth: tight ? 140 : .infinity)
                .disabled(!isValid)
            }
        }
        .frame(maxWidth: 560)
        .toyCard(radius: 24, padding: tight ? 8 : (compact ? 12 : 20))
        // No iPhone o teclado só abre no toque, para "Sortear" e a explicação aparecerem antes.
        .onAppear { if verticalSizeClass != .compact { focus = .word } }
        .onChange(of: word) { _, _ in showsError = false }
    }

    private var closeKeyboardButton: some View {
        Button { focus = nil } label: {
            Image(systemName: "keyboard.chevron.compact.down")
                .font(.system(size: 16, weight: .heavy))
                .foregroundStyle(Palette.ink)
                .frame(width: 44, height: 44)
                .background(.white, in: Circle())
                .overlay(Circle().strokeBorder(Palette.lineStrong, lineWidth: 2))
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Fechar teclado")
    }

    /// Com o placar escondido, o tempo (ou o erro) aparece aqui.
    @ViewBuilder
    private var tightNote: some View {
        if showsError {
            Text("De \(HangmanWord.minLetters) a \(HangmanWord.maxLength) letras, sem números.")
                .font(AppFont.bodyFixed(13, weight: 800))
                .foregroundStyle(Palette.actionDark)
                .lineLimit(2)
                .minimumScaleFactor(0.8)
        } else {
            Label("\(engine.secondsLeft)", systemImage: "timer")
                .font(AppFont.bodyFixed(15, weight: 800))
                .monospacedDigit()
                .foregroundStyle(Palette.ink)
                .accessibilityLabel("Faltam \(engine.secondsLeft) segundos")
        }
    }

    private func field(_ title: String, text: Binding<String>) -> some View {
        TextField(title, text: text)
            .font(AppFont.display(compact ? 20 : 24))
            .foregroundStyle(Palette.ink)
            .textInputAutocapitalization(.characters)
            .autocorrectionDisabled()
            .submitLabel(.done)
            .padding(.horizontal, 14)
            .frame(height: compact ? 44 : 52)
            .background(Palette.sand, in: RoundedRectangle(cornerRadius: 14))
            .overlay(RoundedRectangle(cornerRadius: 14).strokeBorder(Palette.lineStrong, lineWidth: 2))
    }

    private func send() {
        if engine.choose(word: word, hint: hint, by: localPlayerId) == .invalidWord {
            showsError = true
            SoundManager.shared.play(.blocked)
            Haptics.play(.blocked)
        }
    }
}

// MARK: - Palavra, ponte e teclado

/// Os tracinhos da palavra. Quem escolheu vê as letras que faltam, apagadinhas.
private struct HangmanSlotsView: View {
    let pattern: [String?]
    /// A palavra inteira (só para quem escolheu).
    let word: String?
    let width: CGFloat
    let compact: Bool

    var body: some View {
        let count = max(1, pattern.count)
        let tile = min(compact ? 40 : 54, (width - CGFloat(count - 1) * 6) / CGFloat(count))
        let letters = word.map { $0.map { String($0) } }
        HStack(spacing: 6) {
            ForEach(Array(pattern.enumerated()), id: \.offset) { index, slot in
                let isLetter = slot.map { $0.first.flatMap(HangmanWord.key(of:)) != nil } ?? true
                if !isLetter {
                    Text(slot ?? "")
                        .font(AppFont.displayFixed(tile * 0.7))
                        .foregroundStyle(Palette.cream)
                        .frame(width: tile * 0.6)
                } else {
                    VStack(spacing: 2) {
                        Text(slot ?? letters?[safe: index] ?? " ")
                            .font(AppFont.displayFixed(tile * 0.72))
                            .foregroundStyle(slot == nil ? Palette.cream.opacity(0.4) : Palette.cream)
                            .contentTransition(.numericText())
                            .animation(.spring(duration: 0.3), value: slot)
                            .frame(height: tile * 0.9)
                        Capsule()
                            .fill(Palette.cream)
                            .frame(width: tile * 0.85, height: 4)
                    }
                    .frame(width: tile)
                }
            }
        }
        .lineLimit(1)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Palavra")
        .accessibilityValue(spoken)
    }

    private var spoken: String {
        pattern.map { $0 ?? "tracinho" }.joined(separator: ", ")
    }
}

private extension Array {
    subscript(safe index: Int) -> Element? { indices.contains(index) ? self[index] : nil }
}

/// Quantas letras outro jogador já achou, sem dizer quais. Fica ao lado da ponte.
private struct HangmanFoundChip: View {
    let player: PlayerState
    let found: Int
    let total: Int
    let compact: Bool
    let crowded: Bool

    var body: some View {
        let frogSize: CGFloat = compact ? (crowded ? 16 : 20) : 28
        HStack(spacing: compact ? 4 : 8) {
            FrogView(look: player.look, showsBelly: false)
                .frame(width: frogSize, height: frogSize)
            // No iPhone só cabem os números; o nome está no placar, com o mesmo sapo.
            if !compact {
                Text(player.name)
                    .font(AppFont.bodyFixed(15, weight: 800))
                    .lineLimit(1)
                    .frame(maxWidth: 90)
            }
            Text(compact ? "\(found)/\(total)" : "\(found) de \(total)")
                .font(AppFont.bodyFixed(compact ? 14 : 16, weight: 800))
                .monospacedDigit()
                .fixedSize()
                .contentTransition(.numericText())
                .animation(.snappy, value: found)
        }
        .foregroundStyle(Palette.ink)
        .padding(.horizontal, compact ? 5 : 12)
        .frame(height: compact ? 30 : 42)
        .background(Palette.cream, in: Capsule())
        .overlay(Capsule().stroke(Color(hex: player.colorHex), lineWidth: 2))
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(player.name) achou \(found) de \(total) letras")
    }
}

private struct HangmanGuessedLetter: Identifiable {
    let key: String
    let hit: Bool
    var id: String { key }
}

/// O mesmo, em tamanho grande, para quem escolheu a palavra ou está assistindo.
/// Quem escolheu vê também as letras chutadas e as folhas que restam.
private struct HangmanFoundCard: View {
    let player: PlayerState
    let found: Int
    let total: Int
    let isTurn: Bool
    let compact: Bool
    let crowded: Bool
    /// `nil` para quem só está assistindo.
    let letters: [HangmanGuessedLetter]?
    let leaves: Int

    var body: some View {
        VStack(spacing: compact ? 2 : 6) {
            FrogView(look: player.look, showsBelly: false)
                .frame(width: compact ? 34 : 60, height: compact ? 34 : 60)
            Text(player.name)
                .font(AppFont.bodyFixed(compact ? 13 : 16, weight: 800))
                .foregroundStyle(Palette.ink.opacity(0.8))
                .lineLimit(1)
                .minimumScaleFactor(0.7)
            Text("\(found) de \(total)")
                .font(AppFont.displayFixed(compact ? 22 : 34))
                .monospacedDigit()
                .foregroundStyle(Palette.ink)
                .lineLimit(1)
                .contentTransition(.numericText())
                .animation(.snappy, value: found)
            if let letters {
                Label("\(leaves)", systemImage: "leaf.fill")
                    .font(AppFont.bodyFixed(compact ? 12 : 15, weight: 800))
                    .foregroundStyle(Palette.ink.opacity(0.8))
                chips(letters)
            }
        }
        .padding(compact ? (crowded ? 6 : 8) : 16)
        .frame(width: compact ? (crowded ? 102 : 116) : 170)
        .background(Palette.cream, in: RoundedRectangle(cornerRadius: 18))
        .overlay(
            RoundedRectangle(cornerRadius: 18)
                .stroke(isTurn ? Palette.gold : Color(hex: player.colorHex), lineWidth: isTurn ? 5 : 3)
        )
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(player.name) achou \(found) de \(total) letras" + (isTurn ? ", é a vez dele" : ""))
        .accessibilityValue(spoken)
    }

    /// Verde se a letra está na palavra, cinza se não, como no teclado.
    private func chips(_ letters: [HangmanGuessedLetter]) -> some View {
        let side: CGFloat = compact ? (crowded ? 13 : 15) : 22
        let columns = Array(repeating: GridItem(.fixed(side), spacing: 2), count: 6)
        return LazyVGrid(columns: columns, spacing: 2) {
            ForEach(letters) { letter in
                Text(letter.key)
                    .font(AppFont.displayFixed(side * 0.7))
                    .foregroundStyle(letter.hit ? Color.white : Palette.ink.opacity(0.55))
                    .frame(width: side, height: side)
                    .background(letter.hit ? Palette.go : Palette.lineStrong, in: RoundedRectangle(cornerRadius: 4))
            }
        }
    }

    private var spoken: String {
        guard let letters else { return "" }
        let hits = letters.filter(\.hit).map(\.key).joined(separator: ", ")
        let misses = letters.filter { !$0.hit }.map(\.key).joined(separator: ", ")
        return "Acertou \(hits.isEmpty ? "nenhuma" : hits). Errou \(misses.isEmpty ? "nenhuma" : misses). Folhas: \(leaves)"
    }
}

/// As chances deste jogador: uma folha por letra errada que ainda cabe. O sapo espera na última.
private struct HangmanBridgeView: View {
    let chances: Int
    let misses: Int
    let frog: FrogLook
    /// As folhas acabaram e o sapo caiu na água.
    let fell: Bool
    let compact: Bool
    let crowded: Bool

    var body: some View {
        let size: CGFloat = compact ? (crowded ? 26 : 32) : 52
        HStack(spacing: compact ? (crowded ? 2 : 4) : 8) {
            ForEach(0..<chances, id: \.self) { index in
                let sunk = index < misses
                ZStack {
                    Circle()
                        .strokeBorder(Palette.cream.opacity(sunk ? 0.55 : 0), lineWidth: 2)
                        .scaleEffect(sunk ? 1 : 0.4)
                    PadSwatch(type: .normal)
                        .rotationEffect(.degrees(Double((index * 47) % 360)))
                        .scaleEffect(sunk ? 0.3 : 1)
                        .opacity(sunk ? 0 : 1)
                    if index == chances - 1 {
                        FrogView(look: frog)
                            .frame(width: size * 0.7)
                            .offset(y: fell ? size * 0.25 : -size * 0.28)
                            .opacity(fell ? 0.5 : 1)
                    }
                }
                .frame(width: size, height: size)
                .animation(.easeIn(duration: 0.45), value: sunk)
            }
        }
        .animation(.spring(duration: 0.4), value: fell)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Folhas da ponte")
        .accessibilityValue("\(max(0, chances - misses)) de \(chances)")
    }
}

/// Teclado de A a Z, em 3 fileiras para cada tecla ter pelo menos 44 pt:
/// verde se a letra que ele chutou estava na palavra, cinza se não.
private struct HangmanKeyboardView: View {
    let engine: HangmanEngine
    let localPlayerId: String
    let compact: Bool

    var body: some View {
        let columns = Array(repeating: GridItem(.flexible(), spacing: compact ? 4 : 6), count: 9)
        LazyVGrid(columns: columns, spacing: compact ? 4 : 6) {
            ForEach(HangmanWord.alphabet, id: \.self) { key in
                keyButton(key)
            }
        }
    }

    private func keyButton(_ key: String) -> some View {
        let state = engine.wasHit(key, by: localPlayerId)
        let refusal = engine.refusal(guess: key, by: localPlayerId)
        let fill: Color = state.map { $0 ? Palette.go : Palette.lineStrong } ?? Palette.cream
        return Button {
            if engine.guess(key, by: localPlayerId) == .repeated {
                SoundManager.shared.play(.blocked)
                Haptics.play(.blocked)
            }
        } label: {
            Text(key)
                .font(AppFont.displayFixed(compact ? 18 : 24))
                .foregroundStyle(state == true ? Color.white : Palette.ink.opacity(state == false ? 0.45 : 1))
                .frame(maxWidth: .infinity, minHeight: compact ? 44 : 52)
                .background(fill, in: RoundedRectangle(cornerRadius: 10))
                .overlay(RoundedRectangle(cornerRadius: 10).strokeBorder(Palette.wood, lineWidth: 2))
                .contentShape(RoundedRectangle(cornerRadius: 10))
        }
        .buttonStyle(PadPressStyle())
        // Letra repetida continua tocável, para o toque responder.
        .disabled(refusal == .notNow)
        .opacity(refusal == .notNow && state == nil ? 0.6 : 1)
        .accessibilityLabel("Letra \(key)")
        .accessibilityValue(state.map { $0 ? "tem na palavra" : "não tem" } ?? "")
    }
}

// MARK: - Água e emblema

/// Água da lagoa de dia, como nas outras arenas.
private struct DayWater: View {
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

/// Figura do jogo na lista: folha com uma palavra pela metade.
struct HangmanEmblem: View {
    var body: some View {
        GeometryReader { geo in
            let side = min(geo.size.width, geo.size.height)
            ZStack {
                Circle().fill(Palette.water)
                PadSwatch(type: .normal)
                    .frame(width: side * 0.86, height: side * 0.86)
                Text("A_A")
                    .font(AppFont.displayFixed(side * 0.3))
                    .foregroundStyle(Palette.ink)
                    .offset(y: side * 0.02)
            }
            .frame(width: side, height: side)
            .clipShape(Circle())
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .accessibilityHidden(true)
    }
}

// MARK: - Placar

private struct HangmanHUDView: View {
    let engine: HangmanEngine
    let localPlayerId: String
    let onExit: () -> Void

    @Environment(\.verticalSizeClass) private var verticalSizeClass
    private var compact: Bool { verticalSizeClass == .compact }
    /// iPhone com 3 ou mais jogadores e o chat ao lado, ou iPad com 5: só cabem nomes curtos e números.
    private var isTight: Bool { engine.players.count > (compact ? 2 : 4) }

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
                HangmanScoreCard(
                    player: player,
                    isLocal: player.id == localPlayerId,
                    isChooser: player.id == engine.chooserId,
                    isTurn: player.id == engine.turnId,
                    compact: compact,
                    isTight: isTight,
                    crowded: compact && engine.players.count > 4
                )
            }
            Spacer(minLength: 0)
            badge(isTight ? "\(engine.round)/\(engine.roundCount)" : "\(engine.round) de \(engine.roundCount)", icon: isTight ? nil : "textformat.abc")
                .accessibilityLabel("Rodada \(engine.round) de \(engine.roundCount)")
            if showsClock {
                badge("\(engine.secondsLeft)", icon: "timer")
                    .accessibilityLabel("Faltam \(engine.secondsLeft) segundos")
            }
        }
    }

    private var showsClock: Bool {
        guard engine.phase == .playing else { return false }
        switch engine.stage {
        case .choosing: return engine.chooserId != nil
        case .guessing: return engine.hasTurnClock
        case .reveal: return false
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

private struct HangmanScoreCard: View {
    let player: PlayerState
    let isLocal: Bool
    let isChooser: Bool
    let isTurn: Bool
    let compact: Bool
    let isTight: Bool
    /// iPhone com 5: o nome ocupa a largura toda, e o sapo desce para o lado dos pontos.
    let crowded: Bool

    var body: some View {
        Group {
            if crowded {
                VStack(alignment: .leading, spacing: -4) {
                    name
                    HStack(spacing: 3) {
                        icon(size: 16).frame(width: 16, height: 16)
                        score
                    }
                }
                .trimsBelowDigits(20)
            } else {
                HStack(spacing: isTight ? 4 : 8) {
                    icon(size: 18).frame(width: isTight ? 20 : 30, height: 30)
                    VStack(alignment: .leading, spacing: compact ? -4 : 0) {
                        name
                        score
                    }
                    .trimsBelowDigits(20)
                }
            }
        }
        .padding(.horizontal, crowded ? 7 : (isTight ? 6 : 10))
        .frame(maxWidth: isTight ? 120 : nil, minHeight: compact ? 44 : 52, alignment: .leading)
        .background(Palette.cream, in: RoundedRectangle(cornerRadius: crowded ? 12 : 16))
        .overlay(
            RoundedRectangle(cornerRadius: crowded ? 12 : 16)
                .stroke(isTurn ? Palette.gold : Color(hex: player.colorHex), lineWidth: isTurn ? 5 : 3)
        )
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(
            "\(player.name), \(player.score) \(player.score == 1 ? "ponto" : "pontos")"
                + (isChooser ? ", escolheu a palavra" : "") + (isTurn ? ", é a vez dele" : "")
        )
    }

    @ViewBuilder
    private func icon(size: CGFloat) -> some View {
        if isChooser {
            Image(systemName: "pencil")
                .font(.system(size: size, weight: .bold))
                .foregroundStyle(Palette.ink)
        } else {
            FrogView(look: player.look, showsBelly: false)
        }
    }

    private var name: some View {
        Text(isLocal && !isTight ? "\(player.name) (você)" : player.name)
            .font(AppFont.bodyFixed(13, weight: 800))
            .foregroundStyle(Palette.ink.opacity(0.8))
            .lineLimit(1)
            .minimumScaleFactor(crowded ? 0.6 : 0.7)
    }

    private var score: some View {
        Text("\(player.score)")
            .font(AppFont.displayFixed(20))
            .monospacedDigit()
            .foregroundStyle(Palette.ink)
            .lineLimit(1)
            .minimumScaleFactor(0.7)
            .contentTransition(.numericText())
            .animation(.snappy, value: player.score)
    }
}

#Preview(traits: .landscapeLeft) {
    HangmanArenaView(
        engine: HangmanEngine(players: [PlayerState(id: "local", name: "Lucas", colorHex: FrogColor.esmeralda.hex)]),
        localPlayerId: "local",
        onExit: {}
    )
    .environment(MultipeerManager())
}
