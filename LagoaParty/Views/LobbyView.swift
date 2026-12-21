import SwiftUI

/// Tela 1: identidade, criar/entrar em sala, quem está na sala e chat.
struct LobbyView: View {
    @Environment(MultipeerManager.self) private var multipeer
    @Environment(MatchController.self) private var match
    @AppStorage("playerName") private var playerName = ""
    @AppStorage("frogColor") private var frogColor = FrogColor.esmeralda
    @State private var practiceEngine: GameEngine?

    var body: some View {
        ZStack {
            LinearGradient(
                colors: [Color(hex: "#FFE8C7"), Color(hex: "#F6C99B")],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )
            .ignoresSafeArea()

            if multipeer.isInRoom {
                roomView
            } else if multipeer.role == .client {
                roomBrowser
            } else {
                identityForm
            }
        }
        .fullScreenCover(item: arenaEngine) { engine in
            if engine === practiceEngine {
                GameArenaView(engine: engine, localPlayerId: Self.practicePlayerId) {
                    practiceEngine = nil
                }
            } else {
                GameArenaView(
                    engine: engine,
                    localPlayerId: match.localPlayerId,
                    onRestart: match.isHost ? { match.startMatch() } : nil,
                    onExit: { match.closeArena() }
                )
            }
        }
    }

    /// A arena mostra o treino ou a partida em rede (uma de cada vez).
    private var arenaEngine: Binding<GameEngine?> {
        Binding(
            get: { practiceEngine ?? match.engine },
            set: { newValue in
                guard newValue == nil else { return }
                if practiceEngine != nil {
                    practiceEngine = nil
                } else if match.engine != nil {
                    match.closeArena()
                }
            }
        )
    }

    // MARK: Treino local (Etapa 2)

    private static let practicePlayerId = "local"

    private func startPractice() {
        let player = PlayerState(
            id: Self.practicePlayerId,
            name: MultipeerManager.sanitizedName(playerName),
            colorHex: frogColor.hex
        )
        practiceEngine = GameEngine(players: [player])
    }

    // MARK: Identidade

    private var identityForm: some View {
        VStack(spacing: 20) {
            Text("Lagoa Party")
                .font(.system(size: 40, weight: .heavy, design: .rounded))

            TextField("Seu nome", text: $playerName)
                .textFieldStyle(.roundedBorder)
                .textInputAutocapitalization(.words)
                .autocorrectionDisabled()
                .frame(maxWidth: 320)

            HStack(spacing: 16) {
                ForEach(FrogColor.allCases) { color in
                    Button {
                        frogColor = color
                    } label: {
                        Circle()
                            .fill(Color(hex: color.hex))
                            .frame(width: 44, height: 44)
                            .overlay(
                                Circle().stroke(.primary, lineWidth: frogColor == color ? 3 : 0)
                            )
                    }
                    .accessibilityLabel(color.displayName)
                    .accessibilityAddTraits(frogColor == color ? .isSelected : [])
                }
            }

            HStack(spacing: 16) {
                Button("Criar sala") {
                    multipeer.startHosting(name: playerName, colorHex: frogColor.hex)
                }
                .buttonStyle(.borderedProminent)

                Button("Entrar em sala") {
                    multipeer.startBrowsing(name: playerName, colorHex: frogColor.hex)
                }
                .buttonStyle(.bordered)
            }
            .controlSize(.large)

            Button {
                startPractice()
            } label: {
                Label("Treinar sozinho", systemImage: "leaf.fill")
            }
            .buttonStyle(.bordered)

            if case .failed(let reason) = multipeer.status {
                Text(reason)
                    .font(.footnote)
                    .foregroundStyle(.red)
                    .multilineTextAlignment(.center)
                    .frame(maxWidth: 420)
            }
        }
        .padding()
    }

    // MARK: Procurar salas

    private var roomBrowser: some View {
        VStack(spacing: 16) {
            Text("Salas por perto")
                .font(.title2.weight(.bold))

            if case .failed(let reason) = multipeer.status {
                Text(reason)
                    .font(.footnote)
                    .foregroundStyle(.red)
                    .multilineTextAlignment(.center)
                    .frame(maxWidth: 420)
            }

            if multipeer.discoveredRooms.isEmpty {
                ProgressView("Procurando salas na rede…")
            } else {
                ForEach(multipeer.discoveredRooms) { room in
                    Button {
                        multipeer.join(room)
                    } label: {
                        Label("Sala de \(room.hostName)", systemImage: "person.3.fill")
                            .frame(minWidth: 260)
                    }
                    .buttonStyle(.borderedProminent)
                    .disabled(isConnecting)
                }
            }

            if case .connecting(let hostName) = multipeer.status {
                ProgressView("Entrando na sala de \(hostName)…")
            }

            Button("Voltar") { multipeer.leave() }
                .buttonStyle(.bordered)
        }
        .padding()
    }

    private var isConnecting: Bool {
        if case .connecting = multipeer.status { return true }
        return false
    }

    // MARK: Sala com chat

    private var roomView: some View {
        GeometryReader { geo in
            HStack(spacing: 0) {
                playersPanel
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                ChatSidebarView()
                    .frame(width: max(260, geo.size.width * 0.27))
            }
        }
    }

    private var playersPanel: some View {
        VStack(spacing: 16) {
            Text(roomTitle)
                .font(.title2.weight(.bold))

            Text("\(multipeer.roster.count) de \(MultipeerManager.maxPlayers) jogadores")
                .foregroundStyle(.secondary)

            VStack(alignment: .leading, spacing: 8) {
                ForEach(multipeer.roster) { player in
                    HStack(spacing: 10) {
                        Circle()
                            .fill(Color(hex: player.colorHex))
                            .frame(width: 18, height: 18)
                        Text(player.id == multipeer.localPlayerId ? "\(player.name) (você)" : player.name)
                    }
                    .accessibilityElement(children: .combine)
                }
            }

            if multipeer.role == .host {
                Button {
                    match.startMatch()
                } label: {
                    Label("Iniciar partida", systemImage: "play.fill")
                }
                .buttonStyle(.borderedProminent)
                .controlSize(.large)
            } else if match.canRejoin {
                Button {
                    match.rejoin()
                } label: {
                    Label("Voltar para a partida", systemImage: "arrow.uturn.backward")
                }
                .buttonStyle(.borderedProminent)
                .controlSize(.large)
            } else {
                Text("Esperando o host começar a partida…")
                    .foregroundStyle(.secondary)
            }

            Button("Sair da sala", role: .destructive) { multipeer.leave() }
                .buttonStyle(.bordered)
        }
        .padding()
    }

    private var roomTitle: String {
        switch multipeer.status {
        case .connected(let hostName): return "Sala de \(hostName)"
        default: return "Sua sala"
        }
    }
}

#Preview(traits: .landscapeLeft) {
    let multipeer = MultipeerManager()
    LobbyView()
        .environment(multipeer)
        .environment(MatchController(multipeer: multipeer))
}
