import Foundation
import Testing
@testable import LagoaParty

struct AppVersionTests {
    @Test func usaOsQuatroPrimeirosCaracteresDoCommit() {
        #expect(AppVersion.shortCommit(from: "1321f1e") == "1321")
        #expect(AppVersion.shortCommit(from: "BBDA\n") == "bbda")
    }

    @Test(arguments: ["", "----\n", "12", "zzzz", "fatal: not a git repository"])
    func semCommitValidoMostraTracos(_ text: String) {
        #expect(AppVersion.shortCommit(from: text) == "----")
    }

    @Test func pacoteSemArquivoMostraTracos() throws {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString + ".bundle")
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: folder) }
        let bundle = try #require(Bundle(url: folder))
        #expect(AppVersion.commit(in: bundle) == "----")
    }

    /// A fase de build tem de deixar o arquivo dentro do app, com ou sem git.
    @Test func oBuildGravaOArquivoNoApp() {
        #expect(Bundle.main.url(forResource: AppVersion.resourceName, withExtension: "txt") != nil)
    }
}
