import AppKit
import SwiftUI
import XCTest
import VaultBarCore
@testable import VaultBarApp

@MainActor
final class ScreenshotRenderTests: XCTestCase {
    func test_renderWelcome() throws {
        guard let dir = ProcessInfo.processInfo.environment["RENDER_WELCOME"] else {
            throw XCTSkip("set RENDER_WELCOME=<dir> to render")
        }
        _ = NSApplication.shared
        let controller = AppController(preview: .seed)
        let endpoint = UsageData.endpoint
        UsageData.endpoint = { "http://127.0.0.1:8787" }
        defer { UsageData.endpoint = endpoint }
        for dark in [false, true] {
            let file = dark ? "welcome-dark.png" : "welcome.png"
            let view = WelcomeView(controller: controller, onOpenSettings: {}, onDone: {})
            XCTAssertTrue(renderPNG(AnyView(view), dark: dark, to: URL(fileURLWithPath: dir).appendingPathComponent(file)))
        }
    }
}
