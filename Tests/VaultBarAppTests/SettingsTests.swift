import AppKit
import SwiftUI
import XCTest
@testable import VaultBarApp
@testable import VaultBarCore

/// The Settings page, offscreen with made-up vaults: nothing is saved, nothing is mounted.
@MainActor
final class SettingsTests: XCTestCase {
    /// Security and privacy words stay on the page: a caption longer than two lines would fold behind "More".
    func test_noExplanationFoldsBehindMore() {
        _ = NSApplication.shared
        NSApp.accessibilitySetValue(true, forAttribute: NSAccessibility.Attribute(rawValue: "AXEnhancedUserInterface"))
        let endpoint = UsageData.endpoint
        UsageData.endpoint = { "http://127.0.0.1:9" } // so the Usage Data group and its words are there; XCTest never sends
        defer { UsageData.endpoint = endpoint }
        var config = Config.seed
        config.vaults = [Vault(name: "Personal", imagePath: "/Users/alice/Vaults/Personal.sparsebundle")]
        let host = NSHostingView(rootView: SettingsRoot(controller: AppController(preview: config)).frame(width: 520, height: 1600))
        let window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 520, height: 1600), styleMask: [.titled], backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        window.contentView = host
        RunLoop.main.run(until: Date().addingTimeInterval(0.5))

        var buttons: [String] = []
        func walk(_ element: Any, _ depth: Int) {
            guard depth < 40, let object = element as? NSObject else { return }
            func value(_ name: String) -> Any? {
                object.responds(to: NSSelectorFromString(name)) ? object.perform(NSSelectorFromString(name))?.takeUnretainedValue() : nil
            }
            if value("accessibilityRole") as? String == "AXButton" { buttons.append(value("accessibilityLabel") as? String ?? "") }
            (value("accessibilityChildren") as? [Any] ?? []).forEach { walk($0, depth + 1) }
        }
        walk(host, 0)
        XCTAssertTrue(buttons.contains("Add Existing…"), "the page's buttons were not read: \(buttons)")
        XCTAssertFalse(buttons.contains("More"), "an explanation folded: \(buttons)")
        window.contentView = nil
    }
}
