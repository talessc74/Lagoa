import SwiftUI

/// Tela 1 (versão da Etapa 1): identidade, criar/entrar em sala e chat de teste.
struct LobbyView: View {
    @Environment(MultipeerManager.self) private var multipeer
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
        .fullScreenCover(item: $practiceEngine) { engine in
            GameArenaView(engine: engine, localPlayerId: Self.practicePlayerId) {
                practiceEngine = nil
            }
        }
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

            // Por enquanto o cliente só enxerga o host; a lista completa chega
            // pelo stateUpdate na Etapa 3.
            if multipeer.role == .host {
                Text("\(multipeer.playerNames.count) de \(MultipeerManager.maxPlayers) jogadores")
                    .foregroundStyle(.secondary)
            }

            VStack(alignment: .leading, spacing: 8) {
                ForEach(multipeer.playerNames, id: \.self) { name in
                    Label(name == multipeer.localName ? "\(name) (você)" : name, systemImage: "person.fill")
                }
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
    LobbyView()
        .environment(MultipeerManager())
}
