import SwiftUI

/// Área dos responsáveis: uma conta na porta e, dentro, os avisos e a conversa.
struct FamilyAreaSheet: View {
    @State private var isAdult = false

    var body: some View {
        PickerSheet(title: "Área dos responsáveis", subtitle: nil, done: "Pronto") {
            if isAdult {
                FamilyOptions()
            } else {
                AdultGate { isAdult = true }
            }
        }
    }
}

/// Só passa quem acerta a conta. Errou, vem outra.
private struct AdultGate: View {
    let onPass: () -> Void
    @State private var question = AdultQuestion.random()
    @State private var answer = ""
    @State private var missed = false
    @FocusState private var isFocused: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Esta parte é para adultos. Para entrar, resolva a conta.")
                .font(AppFont.body(16, weight: 700))
                .foregroundStyle(Palette.inkMid)
            HStack(spacing: 12) {
                Text(question.text).font(AppFont.display(24, relativeTo: .title3))
                TextField("Resposta", text: $answer)
                    .keyboardType(.numberPad)
                    .focused($isFocused)
                    .font(AppFont.body(20, weight: 800))
                    .padding(.horizontal, 14)
                    .frame(width: 130, height: 48)
                    .background(.white, in: RoundedRectangle(cornerRadius: 14))
                    .overlay(RoundedRectangle(cornerRadius: 14).strokeBorder(Palette.lineStrong, lineWidth: 2))
                Button("Entrar", action: check)
                    .buttonStyle(ToyButtonStyle(kind: .primary, height: 48, fontSize: 20))
                    .fixedSize(horizontal: true, vertical: false)
                    .disabled(answer.isEmpty)
            }
            if missed {
                Text("Não é isso. Tente esta outra.")
                    .font(AppFont.body(15, weight: 800))
                    .foregroundStyle(Palette.actionDark)
            }
        }
        .onAppear { isFocused = true }
    }

    private func check() {
        if question.accepts(answer) {
            isFocused = false
            onPass()
        } else {
            missed = true
            answer = ""
            question = .random()
        }
    }
}

private struct FamilyOptions: View {
    @AppStorage(FamilySettings.reminderKey) private var remindsRoom = false
    @AppStorage(FamilySettings.quietStartKey) private var quietStart = FamilySettings.defaultQuietStart
    @AppStorage(FamilySettings.quietEndKey) private var quietEnd = FamilySettings.defaultQuietEnd
    @AppStorage(FamilySettings.seenKey) private var showsSeen = true
    @Environment(\.openURL) private var openURL
    @Environment(MultipeerManager.self) private var multipeer
    @Environment(\.scenePhase) private var scenePhase
    /// Os avisos do app estão desligados nos Ajustes do aparelho.
    @State private var isBlocked = false

    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            option(
                "Lembrete para voltar à sala", isOn: $remindsRoom,
                detail: "Se a criança sair do app no meio da sala, este aparelho mostra um único aviso, sem nomes nem mensagens."
            )
            if remindsRoom {
                if isBlocked {
                    VStack(alignment: .leading, spacing: 8) {
                        Text("Os avisos do Lagoa Party estão desligados nos Ajustes deste aparelho.")
                            .font(AppFont.body(15, weight: 700))
                            .foregroundStyle(Palette.actionDark)
                        Button("Abrir Ajustes") {
                            if let url = URL(string: UIApplication.openSettingsURLString) { openURL(url) }
                        }
                        .buttonStyle(ToyButtonStyle(kind: .secondary, height: 44, fontSize: 17))
                        .fixedSize(horizontal: true, vertical: false)
                    }
                }
                HStack(spacing: 8) {
                    Text("Sem avisos das")
                    hourPicker("Início do silêncio", selection: $quietStart)
                    Text("às")
                    hourPicker("Fim do silêncio", selection: $quietEnd)
                }
                .font(AppFont.body(16, weight: 700))
            }
            option(
                "Mostrar quem viu as mensagens", isOn: $showsSeen,
                detail: "Desligado, este aparelho não avisa quando viu uma mensagem e também não mostra quem viu as dele."
            )
            connectionDiary
        }
        .task(id: remindsRoom) { await reminderChanged() }
        .onChange(of: scenePhase) {
            guard scenePhase == .active else { return }
            Task { isBlocked = await RoomReminder.isBlocked() }
        }
    }

    private var connectionDiary: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Diário da conexão").font(AppFont.body(18, weight: 800))
            Text("Se o jogo cair, compartilhe o diário dos dois aparelhos com quem cuida do app. Ele só tem horários, quedas e a força do sinal, sem nomes nem mensagens.")
                .font(AppFont.body(15, weight: 600))
                .foregroundStyle(Palette.inkMid)
                .fixedSize(horizontal: false, vertical: true)
            if multipeer.diary.lines.isEmpty {
                Text("Ainda não há nada anotado.")
                    .font(AppFont.body(15, weight: 700))
                    .foregroundStyle(Palette.inkSoft)
            } else {
                ShareLink(item: multipeer.diary.report) {
                    Label("Compartilhar diário", systemImage: "square.and.arrow.up")
                }
                .buttonStyle(ToyButtonStyle(kind: .secondary, height: 44, fontSize: 17))
                .fixedSize(horizontal: true, vertical: false)
            }
        }
    }

    /// A permissão só é pedida aqui, quando um adulto liga o lembrete.
    private func reminderChanged() async {
        guard remindsRoom else { return }
        await RoomReminder.askPermission()
        isBlocked = await RoomReminder.isBlocked()
    }

    private func option(_ title: String, isOn: Binding<Bool>, detail: String) -> some View {
        Toggle(isOn: isOn) {
            VStack(alignment: .leading, spacing: 2) {
                Text(title).font(AppFont.body(18, weight: 800))
                Text(detail)
                    .font(AppFont.body(15, weight: 600))
                    .foregroundStyle(Palette.inkMid)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .tint(Palette.go)
    }

    private func hourPicker(_ title: String, selection: Binding<Int>) -> some View {
        Picker(title, selection: selection) {
            ForEach(0..<24, id: \.self) { Text("\($0)h").tag($0) }
        }
        .pickerStyle(.menu)
        .tint(Palette.actionDark)
        .frame(minHeight: 44)
    }
}

#Preview(traits: .landscapeLeft) {
    FamilyAreaSheet()
        .environment(MultipeerManager())
}
