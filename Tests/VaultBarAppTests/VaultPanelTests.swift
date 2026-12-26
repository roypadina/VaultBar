import AppKit
import PadinaDesignSystem
import SwiftUI
import XCTest
@testable import VaultBarApp
@testable import VaultBarCore

/// The panel under the menu bar icon and the unlock prompt's buttons: words, keys, contrast. Offscreen, made-up vaults, nothing is mounted.
@MainActor
final class VaultPanelTests: XCTestCase {
    private final class KeyWindow: NSWindow {
        override var isKeyWindow: Bool { true }
    }

    private let personal = Vault(name: "Personal", imagePath: "/Users/alice/Vaults/Personal.sparsebundle")
    private let work = Vault(name: "Work", imagePath: "/Users/alice/Vaults/Work.sparsebundle", readOnly: true)
    private var window: NSWindow?

    override func tearDown() async throws { window = nil }

    private func show(_ view: some View) {
        _ = NSApplication.shared
        let host = NSHostingView(rootView: view)
        let window = KeyWindow(contentRect: NSRect(origin: .zero, size: host.fittingSize), styleMask: [.titled], backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        window.contentView = host
        self.window = window
        settle()
    }

    private func settle() { RunLoop.main.run(until: Date().addingTimeInterval(0.1)) }

    private func press(_ characters: String, code: UInt16, _ flags: NSEvent.ModifierFlags = []) {
        let event = NSEvent.keyEvent(with: .keyDown, location: .zero, modifierFlags: flags, timestamp: 0, windowNumber: window!.windowNumber,
                                     context: nil, characters: characters, charactersIgnoringModifiers: characters, isARepeat: false, keyCode: code)!
        if !window!.performKeyEquivalent(with: event) { window!.sendEvent(event) }
        settle()
    }

    private func config(_ vaults: [Vault], default name: String?) -> Config {
        var config = Config.seed
        (config.vaults, config.defaultVault) = (vaults, name)
        return config
    }

    func test_words() {
        XCTAssertEqual(VaultPanelText.sentence(vaults: 0, unlocked: 0), "No vaults yet")
        XCTAssertEqual(VaultPanelText.sentence(vaults: 1, unlocked: 0), "Your vault is locked")
        XCTAssertEqual(VaultPanelText.sentence(vaults: 3, unlocked: 0), "All vaults are locked")
        XCTAssertEqual(VaultPanelText.sentence(vaults: 3, unlocked: 1), "1 vault is unlocked")
        XCTAssertEqual(VaultPanelText.sentence(vaults: 3, unlocked: 2), "2 vaults are unlocked")
        var auto = Config.seed.autoLock
        XCTAssertEqual(VaultPanelText.autoLock(auto), "Locks on sleep, screen lock, 15 min idle")
        XCTAssertTrue(VaultPanelText.paused(until: Date(), auto).hasSuffix("Sleep still locks."))
        auto = AutoLock(onSleep: false, onScreenLock: false, idleMinutes: 0)
        XCTAssertEqual(VaultPanelText.autoLock(auto), "Auto-lock is off")
        XCTAssertFalse(VaultPanelText.paused(until: Date(), auto).contains("Sleep"))
    }

    /// The mount says how it is open now; the setting only how it will open.
    func test_rowSaysStateAndMode() {
        XCTAssertEqual(VaultPanelText.row(personal, mount: nil, isDefault: true).spoken, "Personal, default vault, locked")
        XCTAssertEqual(VaultPanelText.row(work, mount: nil, isDefault: false).spoken, "Work, locked, opens read-only")
        XCTAssertEqual(VaultPanelText.row(work, mount: Mount(path: "/Volumes/Work", readOnly: true), isDefault: false).spoken, "Work, unlocked, read-only")
        XCTAssertEqual(VaultPanelText.row(work, mount: Mount(path: "/Volumes/Work", readOnly: false), isDefault: false).spoken, "Work, unlocked")
    }

    /// Return does what a click on the icon used to do: unlock or lock the default vault. The arrows pick another.
    func test_keys() {
        var done: [String] = []
        let controller = AppController(preview: config([personal, work], default: "Work"),
                                       mounted: [HDIUtil.resolve(personal.imagePath): Mount(path: "/Volumes/Personal", readOnly: false)])
        show(VaultPanelView(controller: controller) { done.append("\($0.rawValue) \($1.name)") })
        press("\r", code: 36)
        press("o", code: 31, .command)
        press("\u{F700}", code: 126, [.function, .numericPad])
        press("\r", code: 36)
        press("o", code: 31, .command)
        XCTAssertEqual(done, ["unlock Work", "open Work", "lock Personal", "open Personal"])
    }

    func test_promptKeys() {
        var done: [String] = []
        show(PromptButtons(cancel: { done.append("cancel") }, unlock: { done.append("unlock") }))
        press("\r", code: 36)
        press("\u{1b}", code: 53)
        XCTAssertEqual(done, ["unlock", "cancel"])
    }

    /// Every command of the right-click menu, also behind the panel's ⋯.
    func test_menuKeepsEveryCommand() {
        let controller = AppController(preview: config([personal], default: "Personal"))
        let titles = controller.makeMenu().items.map(\.title)
        for title in ["Unlock…", "Unlock Read-Only…", "Unlock & Open…", "Lock All", "Pause Auto-Lock for 1 Hour", "History", "New Vault…", "Add Existing Vault…",
                      "Settings…", "About VaultBar", "VaultBar Guide", "Quit VaultBar"] {
            XCTAssertTrue(titles.contains(title), title)
        }
    }

    /// When a click on the icon unlocks or locks the default vault, the panel's way in is the menu.
    func test_menuShowsThePanelOnlyWhenTheClickDoesNot() {
        var config = config([personal], default: "Personal")
        XCTAssertFalse(AppController(preview: config).makeMenu().items.contains { $0.title == "Show Panel" })
        config.iconClick = .defaultVault
        XCTAssertEqual(AppController(preview: config).makeMenu().items.first?.title, "Show Panel")
    }

    func test_accentIsReadable() { XCTAssertEqual(Theme.look.contrastProblems(), []) }
}
