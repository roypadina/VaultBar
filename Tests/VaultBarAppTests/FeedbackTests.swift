import AppKit
import SwiftUI
import VaultBarCore
import XCTest
@testable import VaultBarApp

final class FeedbackPromptTests: XCTestCase {
    private let day: TimeInterval = 86400
    private let install = Date(timeIntervalSince1970: 1_800_000_000)

    private func may(_ s: FeedbackPromptState, days: Double, uses: Int = 20, other: Date? = nil) -> Bool {
        s.mayAsk(now: install.addingTimeInterval(days * day), installDate: install, uses: uses, otherCardShownAt: other)
    }

    func testFirstAskNeedsSevenDaysAndTenUses() {
        let s = FeedbackPromptState()
        XCTAssertFalse(may(s, days: 6.9))
        XCTAssertFalse(may(s, days: 8, uses: 9))
        XCTAssertTrue(may(s, days: 7, uses: 10))
    }

    func testSentBugHoldsTipAskUntilNewVersionOrThirtyDays() throws {
        var s = FeedbackPromptState()
        XCTAssertFalse(s.holdsSupportAsk(now: install, appVersion: "0.7.0"))
        s.recordBugSent(now: install, appVersion: "0.7.0")
        XCTAssertTrue(s.holdsSupportAsk(now: install.addingTimeInterval(29 * day), appVersion: "0.7.0"))
        XCTAssertFalse(s.holdsSupportAsk(now: install.addingTimeInterval(30 * day), appVersion: "0.7.0"))
        XCTAssertFalse(s.holdsSupportAsk(now: install.addingTimeInterval(day), appVersion: "0.7.1"))
        let decoded = try JSONDecoder().decode(FeedbackPromptState.self, from: JSONEncoder().encode(s))
        XCTAssertEqual(decoded, s)
        XCTAssertNil(try JSONDecoder().decode(FeedbackPromptState.self, from: Data("{}".utf8)).bugSentAt)
    }

    func testSixtyDaysBetweenAsksAndQuietAfterAnswers() {
        var s = FeedbackPromptState()
        let shown = install.addingTimeInterval(8 * day)
        s.recordShown(shown)
        s.record(.notNow, now: shown)
        XCTAssertFalse(may(s, days: 8 + 59))
        XCTAssertTrue(may(s, days: 8 + 60))
        s.record(.report(.bug), now: shown)
        XCTAssertFalse(may(s, days: 8 + 119))
        XCTAssertTrue(may(s, days: 8 + 120))
    }

    func testNeverIsForeverAndThreeAsksPerInstall() {
        var s = FeedbackPromptState()
        s.record(.never, now: install)
        XCTAssertFalse(may(s, days: 5000))
        s = FeedbackPromptState()
        for i in 0..<3 { s.recordShown(install.addingTimeInterval(Double(10 + i * 100) * day)) }
        XCTAssertFalse(may(s, days: 1000))
    }

    func testFourteenDaysAwayFromTheOtherCard() {
        let other = install.addingTimeInterval(10 * day)
        XCTAssertFalse(may(FeedbackPromptState(), days: 23.9, other: other))
        XCTAssertTrue(may(FeedbackPromptState(), days: 24, other: other))
    }

    func testGitHubFallbackStaysShortForHebrewAndEmoji() {
        let app = FeedbackApp(name: "VaultBar", slug: "vaultbar", repo: "roypadina/VaultBar")
        let url = FeedbackClient.githubURL(app, kind: .bug, title: "באג", details: String(repeating: "נעילה 🔒 ", count: 600), diagnostics: ["v1"])
        XCTAssertLessThanOrEqual(url.absoluteString.utf8.count, 6000)
        XCTAssertTrue(url.absoluteString.contains("what-happened="))
    }

    func testGitHubFallbackPrefillsTheTemplateField() {
        let app = FeedbackApp(name: "VaultBar", slug: "vaultbar", repo: "roypadina/VaultBar")
        let url = FeedbackClient.githubURL(app, kind: .feature, title: "Touch ID & more", details: "x", diagnostics: ["v1"])
        let items = URLComponents(url: url, resolvingAgainstBaseURL: false)!.queryItems!
        XCTAssertEqual(items.first { $0.name == "template" }?.value, "feature_request.yml")
        XCTAssertEqual(items.first { $0.name == "title" }?.value, "Touch ID & more")
        XCTAssertEqual(items.first { $0.name == "problem" }?.value, "x\n\nv1")
    }
}

@MainActor
final class UsageDataTests: XCTestCase {
    func testNeverSendsOrCountsUnderXCTest() {
        XCTAssertTrue(UsageData.blocked)
    }

    /// The report is the whole list of what is ever sent: this pins its keys and the settings snapshot's values.
    func testReportHoldsOnlyTheDocumentedKeys() throws {
        var config = Config.seed
        config.vaults = [Vault(name: "Secret Taxes", imagePath: "~/Private/taxes.sparsebundle", mountPoint: "~/Mounts/secret", hidden: true, readOnly: true)]
        config.defaultVault = "Secret Taxes"
        config.raycastScriptsDir = "~/Raycast-Scripts"
        let settings = AppController(preview: config).usageSettings()
        let report = UsageData.report(installDate: Date(timeIntervalSinceNow: -10 * 86400), settings: settings,
                                      counts: ["unlocks": 3], now: Date())
        XCTAssertEqual(Set(report.keys), ["app", "install", "day", "version", "build", "os", "arch", "lang",
                                          "installAge", "settings", "counts", "otherApps"])
        XCTAssertEqual(Set(settings.keys), ["vaults", "autoLockSleep", "autoLockScreen", "autoLockIdle", "panicHotkey", "panicForces",
                                            "launchAtLogin", "openAfterUnlock", "iconClick", "raycastScripts", "readOnlyVaults", "hiddenVaults",
                                            "privateMountFolders", "panicPreset", "defaultVault"])
        XCTAssertEqual(settings["vaults"], "1-2")
        XCTAssertEqual(settings["iconClick"], "panel")
        config.iconClick = .defaultVault
        XCTAssertEqual(AppController(preview: config).usageSettings()["iconClick"], "defaultVault") // ≤ 16 characters: the relay's limit
        XCTAssertEqual(settings["autoLockIdle"], "default")
        XCTAssertEqual(settings["raycastScripts"], "true")
        XCTAssertEqual(report["installAge"] as? String, "8-30")
        let text = String(data: try JSONSerialization.data(withJSONObject: report), encoding: .utf8)!
        for secret in ["Secret", "Taxes", "Private", "Mounts", "Raycast-Scripts", "sparsebundle"] {
            XCTAssertFalse(text.contains(secret), "\(secret) leaked into the usage report")
        }
        XCTAssertTrue(settings.values.allSatisfy { $0.count <= 12 }, "settings carry enums/bools/buckets only")
    }

    func testEveryLockReasonFeedsOneCounter() {
        XCTAssertEqual(AppController.lockCounter("user"), "locks")
        XCTAssertEqual(AppController.lockCounter("link"), "locks")
        XCTAssertEqual(AppController.lockCounter("lock all"), "locks")
        XCTAssertEqual(AppController.lockCounter("quit"), "locks")
        XCTAssertEqual(AppController.lockCounter("sleep"), "autoLocks")
        XCTAssertEqual(AppController.lockCounter("screen lock"), "autoLocks")
        XCTAssertEqual(AppController.lockCounter("idle 15 min"), "autoLocks")
        XCTAssertEqual(AppController.lockCounter("panic hotkey"), "panicLocks")
    }

    func testBuckets() {
        XCTAssertEqual(UsageData.bucket(0), "0")
        XCTAssertEqual(UsageData.bucket(4), "3-5")
        XCTAssertEqual(UsageData.bucket(50), "11+")
    }
}

@MainActor
final class FeedbackRenderTests: XCTestCase {
    /// Review renders of the card and form: `RENDER_FEEDBACK=<dir> swift test --filter FeedbackRenderTests` → PNGs in <dir>.
    func testRenderFeedback() throws {
        guard let path = ProcessInfo.processInfo.environment["RENDER_FEEDBACK"] else { throw XCTSkip("dev-only") }
        let dir = URL(fileURLWithPath: path, isDirectory: true)
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        let app = FeedbackApp(name: "VaultBar", slug: "vaultbar", repo: "roypadina/VaultBar", compiledEndpoint: "http://127.0.0.1:8787",
                              diagnostics: { ["Launch at login: on", "Login agent: loaded", "Vaults: 2"] },
                              supporterNote: "Tipped on Ko-fi? Add your Ko-fi name and your request goes to the front of my queue.")
        for dark in [false, true] {
            let mode = dark ? "dark" : "light"
            let card = FeedbackCardView(appName: "VaultBar", accent: Theme.feedback, onAccent: Theme.onSignal)
            try png(card, name: "card-\(mode)", dark: dark, dir: dir)
            for kind in FeedbackKind.allCases {
                let model = FeedbackFormModel(app: app, kind: kind)
                if kind == .bug { model.title = "Vault stays locked after wake"; model.details = "After the Mac wakes, the menu bar icon still shows locked." }
                try png(FeedbackForm(model: model), name: "form-\(kind.rawValue)-\(mode)", dark: dark, dir: dir)
            }
            let sent = FeedbackFormModel(app: app, kind: .bug)
            sent.phase = .sent(42, URL(string: "https://github.com/roypadina/VaultBar/issues/42")!)
            try png(FeedbackForm(model: sent), name: "form-sent-\(mode)", dark: dark, dir: dir)
            let failed = FeedbackFormModel(app: app, kind: .bug)
            failed.title = "Crash on wake"; failed.details = "x"; failed.phase = .failed(.offline)
            try png(FeedbackForm(model: failed), name: "form-failed-\(mode)", dark: dark, dir: dir)
        }
    }

    private func png(_ content: some View, name: String, dark: Bool, dir: URL) throws {
        let view = NSHostingView(rootView: content.background(Color(nsColor: .windowBackgroundColor)).environment(\.controlActiveState, .key))
        view.frame.size = view.fittingSize
        let window = NSWindow(contentRect: view.frame, styleMask: [.titled], backing: .buffered, defer: false)
        window.appearance = NSAppearance(named: dark ? .darkAqua : .aqua)
        window.contentView = view
        view.layoutSubtreeIfNeeded()
        let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: Int(view.bounds.width) * 2, pixelsHigh: Int(view.bounds.height) * 2,
                                   bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB,
                                   bytesPerRow: 0, bitsPerPixel: 0)!
        rep.size = view.bounds.size
        view.cacheDisplay(in: view.bounds, to: rep)
        try rep.representation(using: .png, properties: [:])!.write(to: dir.appendingPathComponent("\(name).png"))
    }
}
