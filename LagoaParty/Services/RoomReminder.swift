import Foundation
import os
import SwiftUI
import UserNotifications

/// O único aviso do sistema que o app manda: um lembrete, neste aparelho, para quem
/// saiu no meio de uma sala local. Não leva nome nem mensagem de ninguém.
@MainActor
enum RoomReminder {
    private static let id = "room.reminder"
    /// Tempo para uma saída rápida (ver a hora, trocar a música) não virar aviso.
    private static let delay: TimeInterval = 10
    private nonisolated static let log = Logger(subsystem: "com.lagoaparty.LagoaParty", category: "lembrete")

    static func askPermission() async {
        do {
            _ = try await UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound])
        } catch {
            log.error("Permissão de avisos: \(error.localizedDescription)")
        }
    }

    static func isBlocked() async -> Bool {
        await UNUserNotificationCenter.current().notificationSettings().authorizationStatus == .denied
    }

    /// Agenda o lembrete. O mesmo id faz um substituir o outro: nunca há dois.
    static func schedule(isInNearbyRoom: Bool, now: Date = Date()) {
        let hour = Calendar.current.component(.hour, from: now.addingTimeInterval(delay))
        guard FamilySettings.load().shouldRemind(isInNearbyRoom: isInNearbyRoom, hour: hour) else { return }
        let content = UNMutableNotificationContent()
        content.title = "Lagoa Party"
        content.body = "Você saiu da lagoa. Toque para voltar."
        content.sound = .default
        let trigger = UNTimeIntervalNotificationTrigger(timeInterval: delay, repeats: false)
        UNUserNotificationCenter.current().add(UNNotificationRequest(identifier: id, content: content, trigger: trigger)) { error in
            if let error { log.error("Lembrete não agendado: \(error.localizedDescription)") }
        }
    }

    static func cancel() {
        let center = UNUserNotificationCenter.current()
        center.removePendingNotificationRequests(withIdentifiers: [id])
        center.removeDeliveredNotifications(withIdentifiers: [id])
    }
}

/// Saiu do app no meio da sala: agenda o lembrete. Voltou: tira o lembrete e procura a sala.
/// Na sala, a tela não apaga sozinha: apagada, o iOS corta a conexão.
struct RoomPresence: ViewModifier {
    @Environment(MultipeerManager.self) private var multipeer
    @Environment(\.scenePhase) private var scenePhase
    @State private var wasAway = false

    func body(content: Content) -> some View {
        content.onChange(of: multipeer.needsScreenOn, initial: true) { _, needsScreenOn in
            UIApplication.shared.isIdleTimerDisabled = needsScreenOn
        }
        .onChange(of: scenePhase) {
            switch scenePhase {
            case .background:
                wasAway = true
                multipeer.appLeft()
                RoomReminder.schedule(isInNearbyRoom: multipeer.isInRoom && !multipeer.isOnline)
            case .active where wasAway:
                wasAway = false
                RoomReminder.cancel()
                multipeer.appReturned()
            default:
                break
            }
        }
    }
}
