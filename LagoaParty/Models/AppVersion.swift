import Foundation

/// Versão mostrada no lobby: os 4 primeiros caracteres do commit do build.
/// O arquivo é gravado por `scripts/gravar-commit.sh` a cada build.
enum AppVersion {
    static let unknown = "----"
    static let resourceName = "GitCommit"

    static let commit = commit(in: .main)

    static func commit(in bundle: Bundle) -> String {
        guard let url = bundle.url(forResource: resourceName, withExtension: "txt"),
              let text = try? String(contentsOf: url, encoding: .utf8) else { return unknown }
        return shortCommit(from: text)
    }

    /// Aceita só um hash hexadecimal de 4 caracteres ou mais; o resto vira `----`.
    static func shortCommit(from text: String) -> String {
        let hash = text.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        guard hash.count >= 4, hash.allSatisfy({ $0.isASCII && $0.isHexDigit }) else { return unknown }
        return String(hash.prefix(4))
    }
}
