import SwiftUI
import Testing
import UIKit
@testable import LagoaParty

/// A barra de status fica oculta no app todo, sem cada tela precisar pedir.
@MainActor
struct StatusBarTests {
    private func activeScene() async throws -> UIWindowScene {
        for _ in 0..<50 {
            let scenes = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }
            if let scene = scenes.first(where: { $0.activationState == .foregroundActive }) { return scene }
            try await Task.sleep(for: .milliseconds(100))
        }
        return try #require(nil as UIWindowScene?, "O app não ficou ativo")
    }

    @Test func hiddenWhenTheAppOpens() async throws {
        let manager = try #require(try await activeScene().statusBarManager)
        #expect(manager.isStatusBarHidden)
    }

    @Test(arguments: [UIModalPresentationStyle.fullScreen, .pageSheet, .formSheet])
    func hiddenOverAScreenThatDoesNotAskForIt(style: UIModalPresentationStyle) async throws {
        let scene = try await activeScene()
        let window = UIWindow(windowScene: scene)
        let root = UIViewController()
        window.rootViewController = root
        window.makeKeyAndVisible()
        defer { window.isHidden = true }

        let screen = UIHostingController(rootView: Text("Tela nova"))
        screen.modalPresentationStyle = style
        await withCheckedContinuation { done in
            root.present(screen, animated: false) { done.resume() }
        }

        #expect(root.presentedViewController === screen)
        #expect(try #require(scene.statusBarManager).isStatusBarHidden)
    }
}
