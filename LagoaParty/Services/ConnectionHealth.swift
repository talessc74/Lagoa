import Foundation
#if canImport(Network)
import Network
#endif

/// Sem um Wi-Fi em comum, o iOS derruba a conexão direta que fica parada, e há jogos em
/// que ninguém manda nada por muitos segundos. Uma batida pequena mantém a conexão viva.
/// Cada batida pede uma resposta, e é assim que o app mede o sinal.
enum KeepAlive {
    static let interval: Duration = .seconds(1)
    /// Não são pacotes do jogo: versões anteriores do app não conseguem ler e ignoram.
    /// O 1 já é a marca do `CompactPacket`.
    private static let askMarker: UInt8 = 2
    private static let replyMarker: UInt8 = 3

    enum Beat: Equatable {
        /// Responda com estes bytes.
        case ask(reply: Data)
        /// Resposta a uma batida deste aparelho: segundos de ida e volta.
        case reply(roundTrip: TimeInterval)
        /// Batida de uma versão anterior, que não pede resposta.
        case old
    }

    /// A hora vai e volta sem ninguém mexer, então os relógios não precisam bater.
    static func ask(now: TimeInterval) -> Data {
        withUnsafeBytes(of: now.bitPattern.bigEndian) { Data([askMarker]) + $0 }
    }

    /// `nil`: é um pacote do jogo.
    static func read(_ data: Data, now: TimeInterval) -> Beat? {
        if data == Data([0]) { return .old }
        guard data.count == 9, let marker = data.first else { return nil }
        let body = data.dropFirst()
        switch marker {
        case askMarker:
            return .ask(reply: Data([replyMarker]) + body)
        case replyMarker:
            let sentAt = TimeInterval(bitPattern: body.reduce(UInt64(0)) { $0 << 8 | UInt64($1) })
            guard sentAt.isFinite else { return nil }
            return .reply(roundTrip: max(0, now - sentAt))
        default:
            return nil
        }
    }
}

/// Como está a conexão com um aparelho. Só existe para quem responde às batidas.
struct LinkPulse: Equatable, Sendable {
    private static let sampleCount = 5
    /// Batidas seguidas sem ouvir nada do outro lado. Com tudo bem, fica entre 0 e 1.
    /// Conta batidas, não segundos: o app parado em segundo plano não conta como silêncio.
    private(set) var silentBeats = 0
    private var samples: [TimeInterval] = []

    /// Ida e volta do meio entre as últimas: um atraso isolado não muda o aviso.
    var roundTrip: TimeInterval? {
        samples.isEmpty ? nil : samples.sorted()[samples.count / 2]
    }

    mutating func beat() { silentBeats += 1 }
    mutating func heard() { silentBeats = 0 }
    mutating func measured(_ roundTrip: TimeInterval) {
        samples = (samples + [roundTrip]).suffix(Self.sampleCount)
    }
}

/// O sinal do jeito que a tela mostra.
enum LinkSignal: Equatable {
    case good
    case weak

    static let weakRoundTrip: TimeInterval = 0.3
    static let weakSilence = 3

    init(_ pulse: LinkPulse) {
        let isSlow = (pulse.roundTrip ?? 0) > Self.weakRoundTrip
        self = pulse.silentBeats >= Self.weakSilence || isSlow ? .weak : .good
    }
}

/// O que aconteceu com a conexão neste aparelho, para achar a causa de uma queda depois
/// do jogo. Fica só no aparelho, sem nomes nem mensagens, até um adulto compartilhar.
@MainActor
final class ConnectionDiary {
    static let maxLines = 120
    private static let key = "connection.diary"

    private let defaults: UserDefaults?
    private(set) var lines: [String]
    private let isOnWifi: @MainActor () -> Bool?

    /// Sem `defaults`, as anotações somem com o app: os testes não mexem no diário de verdade.
    init(defaults: UserDefaults? = nil, isOnWifi: (@MainActor () -> Bool?)? = nil) {
        self.defaults = defaults
        lines = defaults?.stringArray(forKey: Self.key) ?? []
        // Pergunta já ao sistema, para a primeira anotação ter a resposta.
        if isOnWifi == nil { _ = WifiWatch.shared }
        self.isOnWifi = isOnWifi ?? { WifiWatch.shared.isOnWifi }
    }

    func note(_ text: String, now: Date = Date()) {
        let wifi = switch isOnWifi() {
        case true?: " [em Wi-Fi]"
        case false?: " [sem Wi-Fi]"
        case nil: ""
        }
        let line = "\(Self.clock.string(from: now)) \(text)\(wifi)"
        lines = Array((lines + [line]).suffix(Self.maxLines))
        defaults?.set(lines, forKey: Self.key)
    }

    /// Texto pronto para mandar a quem cuida do app.
    var report: String {
        (["Lagoa Party, versão \(AppVersion.commit)"] + lines).joined(separator: "\n")
    }

    private static let clock: DateFormatter = {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "pt_BR")
        formatter.dateFormat = "dd/MM HH:mm:ss"
        return formatter
    }()
}

/// Diz se este aparelho está numa rede Wi-Fi. Sem ela, o jogo usa a conexão direta.
@MainActor
final class WifiWatch {
    static let shared = WifiWatch()
    /// `nil` enquanto o sistema não respondeu.
    private(set) var isOnWifi: Bool?

    #if canImport(Network)
    private let monitor = NWPathMonitor(requiredInterfaceType: .wifi)

    private init() {
        monitor.pathUpdateHandler = { [weak self] path in
            let isOn = path.status == .satisfied
            Task { @MainActor in self?.isOnWifi = isOn }
        }
        monitor.start(queue: .main)
    }
    #endif
}
