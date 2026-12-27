import AppKit
import SwiftUI
import XCTest
@testable import VaultBarApp
@testable import VaultBarCore

/// The panel's buttons, the unlock prompt and repeated locking. Offscreen: dialogs, activation, windows, Finder and
/// notifications are replaced for the length of each test. Tests that mount make their own vaults in a temp folder:
/// `VAULTBAR_E2E=1 swift test --filter PanelQA`.
@MainActor
final class PanelQATests: XCTestCase {
    private var restore: [() -> Void] = []
    private var dialogs: [String] = []
    private var opened: [URL] = []
    private var vaults: [Vault] = []
    /// What happens while a dialog is up, before it is answered.
    private var whileAsking: (() -> Void)?
    private var reply = NSApplication.ModalResponse.alertSecondButtonReturn
    private var root = ""
    private var window: NSWindow?
    private let password = "invented-\(UUID().uuidString)"

    override func setUp() async throws {
        _ = NSApplication.shared
        NSApp.accessibilitySetValue(true, forAttribute: NSAccessibility.Attribute(rawValue: "AXEnhancedUserInterface"))
        let nothing: @convention(block) (AnyObject, AnyObject?) -> Void = { _, _ in }
        for name in ["makeKeyAndOrderFront:", "orderFront:"] { stub(NSWindow.self, name, nothing) }
        let none: @convention(block) (AnyObject) -> Void = { _ in }
        stub(NSApplication.self, "activate", none)
        stub(NSApplication.self, "activateIgnoringOtherApps:", { let block: @convention(block) (AnyObject, Bool) -> Void = { _, _ in }; return block }())
        // Every dialog answers with `reply`: its second button (Cancel) unless a test says otherwise.
        let modal: @convention(block) (NSAlert) -> Int = { [unowned self] alert in
            MainActor.assumeIsolated {
                self.dialogs.append(alert.messageText)
                let reply = self.reply
                self.reply = .alertSecondButtonReturn // only the first dialog gets a test's own answer
                self.whileAsking?()
                self.whileAsking = nil
                return reply.rawValue
            }
        }
        stub(NSAlert.self, "runModal", modal)
        let finder: @convention(block) (AnyObject, URL) -> Bool = { [unowned self] _, url in
            MainActor.assumeIsolated { self.opened.append(url) }
            return true
        }
        stub(NSWorkspace.self, "openURL:", finder)
        // No bundle id: the app then leaves the notification centre (and its permission prompt) alone.
        let original = class_getInstanceMethod(Bundle.self, NSSelectorFromString("bundleIdentifier"))!
        typealias Getter = @convention(c) (Bundle, Selector) -> NSString?
        let call = unsafeBitCast(method_getImplementation(original), to: Getter.self)
        let identifier: @convention(block) (Bundle) -> NSString? = { bundle in
            bundle === Bundle.main ? nil : call(bundle, NSSelectorFromString("bundleIdentifier"))
        }
        stub(Bundle.self, "bundleIdentifier", identifier)
    }

    override func tearDown() async throws {
        for vault in vaults {
            if let mountPoint = HDIUtil.mounted().mountPoint(of: vault) { _ = HDIUtil.detach(mountPoint, force: true) }
        }
        if !root.isEmpty { try? FileManager.default.removeItem(atPath: root) }
        window = nil
        restore.forEach { $0() }
        restore = []
    }

    private func stub(_ type: AnyClass, _ selector: String, _ block: Any) {
        let method = class_getInstanceMethod(type, NSSelectorFromString(selector))!
        let old = method_setImplementation(method, imp_implementationWithBlock(block))
        restore.append { method_setImplementation(method, old) }
    }

    // MARK: helpers

    private func wait(_ seconds: Double) async { try? await Task.sleep(for: .seconds(seconds)) }

    private func until(_ what: String, _ condition: () -> Bool) async {
        for _ in 0..<90 where !condition() { await wait(1) } // seldom: polling `hdiutil info` slows a forced eject
        XCTAssertTrue(condition(), "timed out: \(what)")
    }

    private func config(_ vaults: [Vault]) -> Config {
        var config = Config.seed
        (config.vaults, config.defaultVault, config.openAfterUnlock) = (vaults, vaults.first?.name, false)
        return config
    }

    /// An invented encrypted vault in a temp folder, hidden from Finder, mounted only on a folder next to it.
    private func makeVault(_ name: String) throws -> Vault {
        try XCTSkipUnless(ProcessInfo.processInfo.environment["VAULTBAR_E2E"] == "1", "set VAULTBAR_E2E=1")
        if root.isEmpty {
            root = (ProcessInfo.processInfo.environment["VBQA_ROOT"] ?? NSTemporaryDirectory()) + "/vbqa-\(UUID().uuidString.prefix(8))"
            try FileManager.default.createDirectory(atPath: root, withIntermediateDirectories: true)
        }
        let image = "\(root)/\(name).sparsebundle"
        let result = HDIUtil.create(imagePath: image, volumeName: "vbqa\(name)", sizeGB: 1, secret: Secret(password))
        XCTAssertTrue(result.ok, result.output)
        let vault = Vault(name: name, imagePath: image, mountPoint: "\(root)/mnt-\(name)", hidden: true)
        vaults.append(vault)
        return vault
    }

    private func mount(_ vault: Vault) throws {
        XCTAssertNil(MountFolder.prepare(vault.expandedMountPoint!))
        let result = HDIUtil.attach(vault.expandedPath, mountPoint: vault.expandedMountPoint, hidden: true, secret: Secret(password))
        XCTAssertTrue(result.ok, result.output)
    }

    private func isMounted(_ vault: Vault) -> Bool { HDIUtil.mounted().mountPoint(of: vault) != nil }

    private func history(_ controller: AppController) -> [String] { controller.history.events.map(\.text) }

    // MARK: panel buttons

    private func show(_ view: some View) async {
        let host = NSHostingView(rootView: view)
        let window = NSWindow(contentRect: NSRect(origin: .zero, size: host.fittingSize), styleMask: [.titled], backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        window.contentView = host
        self.window = window
        await wait(0.3)
    }

    private func buttons() -> [String: NSObject] {
        var found: [String: NSObject] = [:]
        func walk(_ element: Any, _ depth: Int) {
            guard depth < 40, let object = element as? NSObject else { return }
            func value(_ name: String) -> Any? {
                object.responds(to: NSSelectorFromString(name)) ? object.perform(NSSelectorFromString(name))?.takeUnretainedValue() : nil
            }
            if value("accessibilityRole") as? String == "AXButton" {
                let label = [value("accessibilityLabel") as? String, value("accessibilityTitle") as? String].compactMap { $0 }.first { !$0.isEmpty }
                if let label { found[label] = object }
            }
            (value("accessibilityChildren") as? [Any] ?? []).forEach { walk($0, depth + 1) }
        }
        walk(window!.contentView!, 0)
        return found
    }

    /// PQ-01: every card button acts once, on its own vault; the buttons follow each vault's state.
    func test_eachButtonActsOnceOnItsOwnVault() async {
        let one = Vault(name: "Alpha", imagePath: "/Users/alice/Vaults/Alpha.sparsebundle")
        let two = Vault(name: "Beta", imagePath: "/Users/alice/Vaults/Beta.sparsebundle", readOnly: true)
        var done: [String] = []
        var config = config([one, two])
        let controller = AppController(preview: config, mounted: [HDIUtil.resolve(one.imagePath): Mount(path: "/Volumes/Alpha", readOnly: false)])
        await show(VaultPanelView(controller: controller) { done.append("\($0.rawValue) \($1.name)") })
        for label in ["Lock Alpha", "Open Alpha in Finder", "Unlock Beta read-only", "Unlock Beta and open it"] {
            guard let button = buttons()[label] else { XCTFail("no button \(label): \(buttons().keys.sorted())"); continue }
            _ = button.perform(NSSelectorFromString("accessibilityPerformPress"))
            await wait(0.1)
        }
        XCTAssertEqual(done, ["lock Alpha", "open Alpha", "unlock Beta", "open Beta"])
        XCTAssertNil(buttons()["Lock Beta"])
        XCTAssertNil(buttons()["Unlock Alpha"])

        config.openAfterUnlock = true // Unlock… opens it too, so there is no second button
        await show(VaultPanelView(controller: AppController(preview: config)) { _, _ in })
        XCTAssertNotNil(buttons()["Unlock Alpha"])
        XCTAssertNil(buttons()["Unlock Alpha and open it"])
    }

    /// PQ-02: a button of a panel that is closing does nothing (the second click of a double click).
    func test_closedPanelButtonsDoNothing() async throws {
        let vault = try makeVault("Gamma")
        try mount(vault)
        let controller = AppController(preview: config([vault]))
        controller.refresh()
        controller.panelPerform(.lock, on: vault)
        controller.panelLockAll()
        await wait(1)
        XCTAssertTrue(isMounted(vault))
        XCTAssertEqual(history(controller), [])
    }

    // MARK: unlock prompt

    private func views<T: NSView>(_ type: T.Type, in view: NSView) -> [T] {
        (view as? T).map { [$0] } ?? view.subviews.flatMap { views(type, in: $0) }
    }

    /// PQ-03: the title and the mode handed on always agree, by switch and by ⌘R.
    func test_readOnlySwitchMatchesTitle() {
        let panel = PasswordPanel()
        panel.configure(vault: "Delta", readOnly: true, message: "m")
        let mode = views(NSSegmentedControl.self, in: panel.contentView!)[0]
        XCTAssertEqual(mode.selectedSegment, 1)
        XCTAssertEqual(panel.title, "Unlock Delta — Read-Only")
        let commandR = NSEvent.keyEvent(with: .keyDown, location: .zero, modifierFlags: .command, timestamp: 0, windowNumber: panel.windowNumber,
                                        context: nil, characters: "r", charactersIgnoringModifiers: "r", isARepeat: false, keyCode: 15)!
        XCTAssertTrue(panel.performKeyEquivalent(with: commandR))
        XCTAssertEqual(mode.selectedSegment, 0)
        XCTAssertEqual(panel.title, "Unlock Delta — Read & Write")
        mode.selectedSegment = 1
        _ = mode.sendAction(mode.action, to: mode.target)
        XCTAssertEqual(panel.title, "Unlock Delta — Read-Only")
        panel.configure(vault: "Delta", readOnly: false, message: "m") // the next prompt starts from its own choice
        XCTAssertEqual(mode.selectedSegment, 0)
    }

    /// PQ-04: cancel and submit both leave no password in the field, its editor or undo.
    func test_promptKeepsNoPassword() {
        for cancel in [true, false] {
            let panel = PasswordPanel()
            panel.configure(vault: "Epsilon", readOnly: false, message: "m")
            let field = views(NSSecureTextField.self, in: panel.contentView!)[0]
            panel.makeFirstResponder(field)
            let editor = field.currentEditor() as? NSTextView
            XCTAssertNotNil(editor)
            editor?.insertText(password, replacementRange: NSRange(location: 0, length: 0))
            XCTAssertEqual(field.stringValue, password)
            if cancel { panel.cancelOperation(nil) } else { _ = field.sendAction(field.action, to: field.target) }
            XCTAssertEqual(field.stringValue, "")
            XCTAssertEqual(editor?.string ?? "", "")
            XCTAssertFalse(panel.undoManager?.canUndo ?? false)
        }
    }

    private func type(_ text: String, into vault: Vault) async -> Bool {
        func panel() -> PasswordPanel? {
            NSApp.windows.compactMap { $0 as? PasswordPanel }.first { $0.title.hasPrefix("Unlock \(vault.name) ") }
        }
        await wait(0.5) // the prompt is asked on the next run-loop turn, on the same window as the last one
        await until("prompt for \(vault.name)") { panel() != nil }
        guard let panel = panel() else { return false }
        let field = views(NSSecureTextField.self, in: panel.contentView!)[0]
        field.stringValue = text
        _ = field.sendAction(field.action, to: field.target)
        return true
    }

    /// PQ-05: a wrong password asks again in the same mode, cancel leaves nothing open; then read-only mounts read-only.
    func test_failedAndCancelledUnlockLeaveNothingOpen() async throws {
        let vault = try makeVault("Zeta")
        let controller = AppController(preview: config([vault]))
        controller.perform(.unlock, on: vault, reason: "user", readOnly: true)
        guard await type("wrong", into: vault) else { return }
        func panel() -> PasswordPanel { NSApp.windows.compactMap { $0 as? PasswordPanel }.first { $0.title.hasPrefix("Unlock Zeta ") }! }
        await wait(3)
        XCTAssertEqual(panel().title, "Unlock Zeta — Read-Only")
        XCTAssertFalse(isMounted(vault))
        panel().cancelOperation(nil)
        await wait(0.5)
        XCTAssertFalse(isMounted(vault))
        XCTAssertFalse(FileManager.default.fileExists(atPath: vault.expandedMountPoint!))
        XCTAssertFalse(Tool.run("/usr/bin/hdiutil", ["info"]).stdout.contains(root), "an image is still attached")
        XCTAssertEqual(dialogs, [])

        controller.perform(.unlock, on: vault, reason: "user", readOnly: true)
        guard await type(password, into: vault) else { return }
        await until("unlocked") { !history(controller).isEmpty }
        XCTAssertEqual(HDIUtil.mounted().mount(of: vault)?.readOnly, true)
        XCTAssertThrowsError(try "x".write(toFile: vault.expandedMountPoint! + "/new", atomically: false, encoding: .utf8))
        XCTAssertFalse(history(controller).joined().contains(password))
    }

    // MARK: locking twice

    /// PQ-06: a double click on the icon (default vault setting) locks once.
    func test_doubleClickLocksOnce() async throws {
        let vault = try makeVault("Eta")
        let controller = AppController(preview: config([vault]))
        for _ in 0..<3 {
            try mount(vault)
            let before = history(controller).count
            controller.perform(.toggle, on: vault, reason: "user")
            await wait(0.1)
            controller.perform(.toggle, on: vault, reason: "user")
            await wait(3)
            XCTAssertEqual(history(controller).suffix(from: before), ["Locked Eta (user)"])
            XCTAssertFalse(isMounted(vault))
        }
        XCTAssertEqual(dialogs, [])
    }

    /// PQ-07: Lock All twice (Option double click) locks each of two vaults once.
    func test_lockAllTwiceLocksEachOnce() async throws {
        let one = try makeVault("Theta"), two = try makeVault("Iota")
        try mount(one)
        try mount(two)
        let controller = AppController(preview: config([one, two]))
        controller.perform(NSSelectorFromString("lockAll"))
        await wait(0.1)
        controller.perform(NSSelectorFromString("lockAll"))
        await wait(5)
        XCTAssertEqual(history(controller).sorted(), ["Locked Iota (lock all)", "Locked Theta (lock all)"])
        XCTAssertEqual(dialogs, [])
    }

    /// PQ-08: a busy vault asks "force lock?" once, and stays unlocked on Cancel.
    func test_busyVaultAsksOnce() async throws {
        let vault = try makeVault("Kappa")
        try mount(vault)
        let file = vault.expandedMountPoint! + "/open.txt"
        try "x".write(toFile: file, atomically: false, encoding: .utf8)
        let handle = try XCTUnwrap(FileHandle(forReadingAtPath: file))
        defer { try? handle.close() }
        let controller = AppController(preview: config([vault]))
        controller.perform(.lock, on: vault, reason: "user")
        await wait(0.1)
        controller.perform(.lock, on: vault, reason: "user")
        await until("the question") { !dialogs.isEmpty }
        await wait(20)
        XCTAssertEqual(dialogs, ["Vault busy — force lock?"])
        XCTAssertTrue(isMounted(vault))
        dialogs = []
        controller.perform(.lock, on: vault, reason: "user") // after Cancel, Lock still works
        await until("asked again") { !dialogs.isEmpty }
    }

    /// PQ-09: the panic hotkey pressed twice reports one lock, not "still unlocked".
    func test_panicTwiceReportsOneLock() async throws {
        let vault = try makeVault("Lambda")
        let controller = AppController(preview: config([vault]))
        for _ in 0..<3 {
            try mount(vault)
            let before = history(controller).count
            controller.panicLock()
            await wait(0.1)
            controller.panicLock()
            await wait(3)
            XCTAssertEqual(history(controller).suffix(from: before), ["Force-locked Lambda (panic hotkey)"])
            XCTAssertFalse(isMounted(vault))
        }
    }

    // MARK: idle auto-lock under a message

    /// PQ-30: the idle check runs while a message or a menu is open, and nothing queued for later (the next dialog, the
    /// prompt) opens from inside it.
    func test_idleCheckRunsUnderAMessage() {
        for mode in [RunLoop.Mode.modalPanel, .eventTracking] {
            let vault = Vault(name: "Alpha", imagePath: "/Users/alice/Vaults/Alpha.sparsebundle")
            let controller = AppController(preview: config([vault]))
            controller.idleTime = { 3600 }
            controller.perform(.unlock, on: vault, reason: "user") // the idle check cancels it, which shows it ran
            var openedEarly = false
            RunLoop.main.perform(inModes: [.default]) { openedEarly = true }
            let timer = controller.startTicking(every: 0.05)
            let end = Date().addingTimeInterval(5)
            while Date() < end, history(controller).isEmpty { RunLoop.main.run(mode: mode, before: Date().addingTimeInterval(0.1)) }
            XCTAssertEqual(history(controller), ["Unlock of Alpha cancelled: idle 15 min"], mode.rawValue)
            for _ in 0..<5 { controller.refresh() } // each runs hdiutil on the main thread, as every tick does
            timer.invalidate()
            XCTAssertFalse(openedEarly, mode.rawValue)
            RunLoop.main.run(mode: .default, before: Date()) // leave nothing queued for the next test
        }
        XCTAssertEqual(dialogs, [])
    }

    // MARK: keys and missing image

    private final class KeyWindow: NSWindow {
        override var isKeyWindow: Bool { true }
    }

    /// PQ-10: with more vaults than fit (the scrolling layout) the arrows stop at the ends and Return acts on the card they reached.
    func test_keysInTheScrollingPanel() async {
        let many = (1...6).map { Vault(name: "V\($0)", imagePath: "/Users/alice/Vaults/V\($0).sparsebundle") }
        var done: [String] = []
        var config = config(many)
        config.defaultVault = "V5"
        let mounted = [HDIUtil.resolve(many[3].imagePath): Mount(path: "/Volumes/V4", readOnly: false)]
        let host = NSHostingView(rootView: VaultPanelView(controller: AppController(preview: config, mounted: mounted), room: 500) { done.append("\($0.rawValue) \($1.name)") })
        let window = KeyWindow(contentRect: NSRect(origin: .zero, size: host.fittingSize), styleMask: [.titled], backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        window.contentView = host
        self.window = window
        await wait(0.3)
        func press(_ characters: String, _ code: UInt16, _ flags: NSEvent.ModifierFlags = []) async {
            let event = NSEvent.keyEvent(with: .keyDown, location: .zero, modifierFlags: flags, timestamp: 0, windowNumber: window.windowNumber,
                                         context: nil, characters: characters, charactersIgnoringModifiers: characters, isARepeat: false, keyCode: code)!
            if !window.performKeyEquivalent(with: event) { window.sendEvent(event) }
            await wait(0.2)
        }
        await press("\r", 36)
        await press("\u{F700}", 126, [.function, .numericPad])
        await press("\r", 36)
        for _ in 0..<8 { await press("\u{F701}", 125, [.function, .numericPad]) }
        await press("\r", 36)
        XCTAssertEqual(done, ["unlock V5", "lock V4", "unlock V6"])
    }

    /// PQ-11: a vault whose image is gone says so after the password, and leaves no mount folder behind.
    func test_missingImageFailsCleanly() async throws {
        let vault = Vault(name: "Mu", imagePath: "/private/tmp/vbqa-none/Mu.sparsebundle",
                          mountPoint: NSTemporaryDirectory() + "vbqa-mnt-\(UUID().uuidString)", hidden: true)
        let controller = AppController(preview: config([vault]))
        controller.perform(.unlock, on: vault, reason: "user")
        guard await type(password, into: vault) else { return }
        await until("the failure") { !dialogs.isEmpty }
        XCTAssertEqual(dialogs, ["Couldn't unlock Mu"])
        XCTAssertFalse(FileManager.default.fileExists(atPath: vault.expandedMountPoint!))
        XCTAssertEqual(history(controller), [])
    }

    // MARK: only a repeat that asks for nothing new is dropped

    /// An open file makes a clean detach fail with "busy".
    private func holdOpen(_ vault: Vault) throws -> FileHandle {
        let file = vault.expandedMountPoint! + "/open.txt"
        try "x".write(toFile: file, atomically: false, encoding: .utf8)
        return try XCTUnwrap(FileHandle(forReadingAtPath: file))
    }

    /// PQ-12: Lock All while one vault is locking still locks the others, and that one once.
    func test_lockAllDuringOneLock() async throws {
        let one = try makeVault("Nu"), two = try makeVault("Xi")
        try mount(one)
        try mount(two)
        let controller = AppController(preview: config([one, two]))
        controller.perform(.lock, on: one, reason: "user")
        await wait(0.1)
        controller.perform(NSSelectorFromString("lockAll"))
        await wait(4)
        XCTAssertEqual(history(controller).sorted(), ["Locked Nu (user)", "Locked Xi (lock all)"])
        XCTAssertEqual(dialogs, [])
    }

    /// PQ-13: a panic during an ordinary lock takes it over: the busy vault is forced, the other one locked, no question.
    func test_panicDuringALockTakesOver() async throws {
        let one = try makeVault("Omicron"), two = try makeVault("Pi")
        try mount(one)
        try mount(two)
        let handle = try holdOpen(one)
        defer { try? handle.close() }
        let controller = AppController(preview: config([one, two]))
        controller.perform(.lock, on: one, reason: "user")
        controller.panicLock() // at once, so the lock is certainly still running
        let start = Date()
        await until("both reported") { history(controller).count >= 2 } // no `hdiutil info` polling: it slows a forced eject
        print("PQ-13 panic took \(String(format: "%.1f", Date().timeIntervalSince(start)))s")
        await wait(1)
        XCTAssertEqual(history(controller).sorted(), ["Force-locked Omicron (panic hotkey)", "Force-locked Pi (panic hotkey)"])
        XCTAssertEqual(dialogs, [])
        XCTAssertFalse(isMounted(one))
        XCTAssertFalse(isMounted(two))
    }

    /// PQ-14: a panic pressed while "force lock?" is up works at once, not after the answer.
    func test_panicWhileTheQuestionIsUp() async throws {
        let one = try makeVault("Rho"), two = try makeVault("Sigma")
        try mount(one)
        try mount(two)
        let handle = try holdOpen(one)
        defer { try? handle.close() }
        let controller = AppController(preview: config([one, two]))
        var lockedWhileAsking = false
        whileAsking = { [unowned self] in
            Task { @MainActor in controller.panicLock() } // as the hotkey's handler does
            let end = Date().addingTimeInterval(15)
            while Date() < end, isMounted(one) || isMounted(two) { RunLoop.current.run(mode: .modalPanel, before: Date().addingTimeInterval(0.2)) }
            lockedWhileAsking = !isMounted(one) && !isMounted(two)
        }
        controller.perform(.lock, on: one, reason: "user")
        await until("the question") { !dialogs.isEmpty }
        await wait(3)
        XCTAssertTrue(lockedWhileAsking)
        XCTAssertEqual(dialogs, ["Vault busy — force lock?"])
    }

    /// PQ-15: after Cancel the next panic works at once.
    func test_panicAfterACancelledQuestion() async throws {
        let vault = try makeVault("Tau")
        try mount(vault)
        let handle = try holdOpen(vault)
        defer { try? handle.close() }
        let controller = AppController(preview: config([vault]))
        controller.perform(.lock, on: vault, reason: "user")
        await until("the question") { !dialogs.isEmpty }
        await wait(0.3)
        controller.panicLock()
        await until("force-locked") { !isMounted(vault) }
    }

    /// PQ-16: a screen-lock or idle lock is never dropped because the user is already locking.
    func test_autoLockDuringAUserLock() async throws {
        let vault = try makeVault("Upsilon")
        try mount(vault)
        let handle = try holdOpen(vault)
        defer { try? handle.close() }
        let controller = AppController(preview: config([vault]))
        controller.perform(.lock, on: vault, reason: "user")
        await wait(0.1)
        controller.autoLock(.sleep, reason: "screen lock", forceAfter: 1) // .sleep: force without asking whether the user is back
        await until("force-locked") { !isMounted(vault) }
    }

    /// PQ-17: with "Panic hotkey forces" off, a panic during a lock still locks everything once, with no false alarm.
    func test_gentlePanicDuringALock() async throws {
        let one = try makeVault("Phi"), two = try makeVault("Chi")
        var config = config([one, two])
        config.panicForces = false
        let controller = AppController(preview: config)
        for _ in 0..<3 {
            try mount(one)
            try mount(two)
            let before = history(controller).count
            controller.perform(.lock, on: one, reason: "user")
            await wait(0.1)
            controller.panicLock()
            await wait(4)
            XCTAssertEqual(history(controller).suffix(from: before).count, 2, "\(history(controller).suffix(from: before))")
            XCTAssertFalse(history(controller).contains { $0.hasPrefix("Couldn't") })
            XCTAssertFalse(isMounted(one))
            XCTAssertFalse(isMounted(two))
        }
        XCTAssertEqual(dialogs, [])
    }

    /// PQ-18: a gentle panic while the question is up does not throw away the "Force Lock" the user then answers.
    func test_forceLockAnswerStandsAfterAGentlePanic() async throws {
        let vault = try makeVault("Psi")
        try mount(vault)
        let handle = try holdOpen(vault)
        defer { try? handle.close() }
        var config = config([vault])
        config.panicForces = false
        let controller = AppController(preview: config)
        reply = .alertFirstButtonReturn // Force Lock
        whileAsking = {
            Task { @MainActor in controller.panicLock() }
            let end = Date().addingTimeInterval(2) // modal mode only, as behind a real dialog
            while Date() < end { RunLoop.current.run(mode: .modalPanel, before: Date().addingTimeInterval(0.2)) }
        }
        controller.perform(.lock, on: vault, reason: "user")
        await until("force-locked") { history(controller).contains("Force-locked Psi (user)") }
        XCTAssertFalse(isMounted(vault))
    }

    // MARK: a lock asked for during an unlock wins

    /// Every way to ask for a lock while a vault is being unlocked.
    private func lockRequests(_ controller: AppController, _ vault: Vault) -> [(String, () -> Void)] {
        [("lock all", { controller.perform(NSSelectorFromString("lockAll")) }),
         ("panic hotkey", { controller.panicLock() }),
         ("screen lock", { controller.autoLock(.screenLock, reason: "screen lock", forceAfter: 30) }),
         ("idle", { controller.autoLock(.idle, reason: "idle 15 min", forceAfter: 60) }),
         ("sleep", { controller.lockForSleep() }),
         ("lock", { controller.perform(.lock, on: vault, reason: "link") })]
    }

    private func promptPanel(_ vault: Vault) -> PasswordPanel? {
        NSApp.windows.compactMap { $0 as? PasswordPanel }.first { $0.title.hasPrefix("Unlock \(vault.name) ") }
    }

    /// PQ-19: with the password already sent, the vault is locked again as soon as it opens, and never shown in Finder.
    func test_lockDuringAttachWins() async throws {
        let vault = try makeVault("Omega")
        let controller = AppController(preview: config([vault]))
        for index in 0..<6 {
            controller.perform(.open, on: vault, reason: "user") // unlock and open
            guard await type(password, into: vault) else { return }
            let (name, lock) = lockRequests(controller, vault)[index]
            lock() // at once: `hdiutil attach` has not even started
            await wait(5)
            XCTAssertFalse(isMounted(vault), name)
            XCTAssertTrue(history(controller).last?.contains("during its unlock") == true, "\(name): \(history(controller).suffix(3))")
            XCTAssertEqual(opened, [], name)
        }
        XCTAssertEqual(dialogs, [])
        XCTAssertFalse(history(controller).contains { $0.hasPrefix("Unlocked") || $0.hasPrefix("Couldn't") }, "\(history(controller))")

        controller.perform(.unlock, on: vault, reason: "user") // a new unlock works as usual
        guard await type(password, into: vault) else { return }
        await until("unlocked") { history(controller).last == "Unlocked Omega" }
        XCTAssertTrue(isMounted(vault))
    }

    /// PQ-20: with no password entered yet, the prompt closes, what was typed is gone and nothing opens.
    func test_lockWithThePromptUpClosesIt() async throws {
        let vault = try makeVault("Alef")
        let controller = AppController(preview: config([vault]))
        for index in 0..<6 {
            controller.perform(.unlock, on: vault, reason: "user")
            await wait(0.5)
            guard let panel = promptPanel(vault) else { return XCTFail("no prompt") }
            let field = views(NSSecureTextField.self, in: panel.contentView!)[0]
            field.stringValue = password
            let (name, lock) = lockRequests(controller, vault)[index]
            lock()
            XCTAssertEqual(field.stringValue, "", name)
            field.stringValue = password // a late Return on the closed prompt
            _ = field.sendAction(field.action, to: field.target)
            await wait(3)
            XCTAssertFalse(isMounted(vault), name)
        }
        controller.perform(.unlock, on: vault, reason: "user")
        controller.perform(NSSelectorFromString("lockAll")) // before the prompt is even up
        await wait(0.5)
        if let panel = promptPanel(vault) {
            let field = views(NSSecureTextField.self, in: panel.contentView!)[0]
            field.stringValue = password
            _ = field.sendAction(field.action, to: field.target)
            await wait(3)
        }
        XCTAssertFalse(isMounted(vault))
        XCTAssertFalse(FileManager.default.fileExists(atPath: vault.expandedMountPoint!))
    }

    /// PQ-21: a wrong password after a lock request asks no more; a lock of another vault leaves the unlock alone.
    func test_lockDuringAWrongPasswordAndOfAnotherVault() async throws {
        let vault = try makeVault("Bet"), other = try makeVault("Gimel")
        let controller = AppController(preview: config([vault, other]))
        controller.perform(.unlock, on: vault, reason: "user")
        guard await type("wrong", into: vault) else { return }
        controller.perform(NSSelectorFromString("lockAll"))
        await wait(3)
        XCTAssertTrue(history(controller).last?.contains("during its unlock") == true, "\(history(controller))")
        _ = await type(password, into: vault) // the closed prompt takes nothing
        await wait(3)
        XCTAssertFalse(isMounted(vault))

        controller.perform(.unlock, on: vault, reason: "user")
        guard await type(password, into: vault) else { return }
        controller.perform(.lock, on: other, reason: "link")
        await until("unlocked") { history(controller).last == "Unlocked Bet" }
        XCTAssertTrue(isMounted(vault))
    }

    /// PQ-22: sleep during a running lock reports one lock and no failure.
    func test_sleepDuringALock() async throws {
        let vault = try makeVault("Dalet")
        try mount(vault)
        let controller = AppController(preview: config([vault]))
        controller.perform(.lock, on: vault, reason: "user")
        controller.lockForSleep()
        await wait(4)
        XCTAssertEqual(history(controller), ["Force-locked Dalet (sleep)"])
        XCTAssertEqual(dialogs, [])
    }

    // MARK: an open alert holds nothing up

    /// Whether a task (as the panic hotkey and the auto-locks start) runs while the dialog is up.
    private func tasksRunWhileAsking() -> () -> Bool {
        var ran = false, ranBeforeTheAnswer = false
        whileAsking = {
            Task { @MainActor in ran = true }
            let end = Date().addingTimeInterval(2)
            while !ran, Date() < end { RunLoop.current.run(mode: .modalPanel, before: Date().addingTimeInterval(0.1)) }
            ranBeforeTheAnswer = ran
        }
        return { ranBeforeTheAnswer }
    }

    /// PQ-23: "Couldn't unlock" and the bad-link alerts.
    func test_alertsHoldNothingUp() async throws {
        let missing = Vault(name: "He", imagePath: "/private/tmp/vbqa-none/He.sparsebundle",
                            mountPoint: NSTemporaryDirectory() + "vbqa-mnt-\(UUID().uuidString)", hidden: true)
        let controller = AppController(preview: config([missing]))
        var ran = tasksRunWhileAsking()
        controller.perform(.unlock, on: missing, reason: "user")
        guard await type(password, into: missing) else { return }
        await until("the failure") { !dialogs.isEmpty }
        await wait(3)
        XCTAssertTrue(ran(), "Couldn't unlock")

        for link in ["vaultbar://nonsense/x", "vaultbar://lock/Nobody"] {
            dialogs = []
            ran = tasksRunWhileAsking()
            controller.application(NSApplication.shared, open: [URL(string: link)!])
            await until(link) { !dialogs.isEmpty }
            await wait(3)
            XCTAssertTrue(ran(), link)
        }
    }

    /// PQ-24: `vaultbar lock` of a vault that reads as locked asks a running app (it may be unlocking it) and never starts one.
    func test_commandLineLockAsksOnlyARunningApp() {
        let vault = Vault(name: "Vav", imagePath: "/private/tmp/vbqa-none/Vav.sparsebundle")
        for running in [true, false] {
            var sent: [String] = []
            let code = CommandLineTool.run(["lock", "Vav"], config: config([vault]), appRunning: { running }) { sent.append($0); return true }
            XCTAssertEqual(code, 0)
            XCTAssertEqual(sent, running ? ["vaultbar://lock/Vav"] : [], "running: \(running)")
        }
    }

    /// PQ-25: the vault ejected by someone else while the lock runs (a second detach, Finder) is locked, not a failure.
    func test_ejectedByAnotherDuringALock() async throws {
        let vault = try makeVault("Zayin")
        try mount(vault)
        let controller = AppController(preview: config([vault]))
        controller.perform(.lock, on: vault, reason: "user")
        XCTAssertTrue(HDIUtil.detach(vault.expandedMountPoint!, force: false).ok) // before the lock's own detach starts
        await wait(4)
        XCTAssertEqual(history(controller), ["Locked Zayin (user)"])
        XCTAssertEqual(dialogs, [])
    }

    // MARK: quitting while a vault is opening

    private func quit(_ controller: AppController) -> (reply: NSApplication.TerminateReply, seconds: TimeInterval) {
        let start = Date()
        let reply = controller.applicationShouldTerminate(NSApp)
        return (reply, Date().timeIntervalSince(start))
    }

    /// PQ-26: the quit waits for the opening to end and locks that vault before the app goes.
    func test_quitDuringAttachLocksFirst() async throws {
        let vault = try makeVault("Het")
        let controller = AppController(preview: config([vault]))
        controller.perform(.open, on: vault, reason: "user")
        guard await type(password, into: vault) else { return }
        await wait(0.05) // `hdiutil attach` is running
        let (reply, seconds) = quit(controller)
        XCTAssertEqual(reply, .terminateNow)
        XCTAssertFalse(isMounted(vault))
        XCTAssertLessThan(seconds, controller.quitWait + 1)
        XCTAssertTrue(history(controller).contains("Force-locked Het (quit)"), "\(history(controller))")
        XCTAssertEqual(dialogs, [])
        await wait(3)
        XCTAssertFalse(isMounted(vault))
        XCTAssertEqual(opened, [])
    }

    /// PQ-27: with no password sent yet the prompt closes and the quit goes ahead.
    func test_quitWithThePromptUpClosesIt() async throws {
        let vault = try makeVault("Tet")
        let controller = AppController(preview: config([vault]))
        controller.perform(.unlock, on: vault, reason: "user")
        await wait(0.5)
        XCTAssertEqual(quit(controller).reply, .terminateNow)
        _ = await type(password, into: vault) // a late Return on the closed prompt
        await wait(3)
        XCTAssertFalse(isMounted(vault))
    }

    private func logOutEvent() {
        let event = NSAppleEventDescriptor(eventClass: AEEventClass(kCoreEventClass), eventID: AEEventID(kAEQuitApplication),
                                           targetDescriptor: nil, returnID: AEReturnID(kAutoGenerateReturnID), transactionID: AETransactionID(kAnyTransactionID))
        event.setAttribute(NSAppleEventDescriptor(enumCode: OSType(kAELogOut)), forKeyword: AEKeyword(kAEQuitReason))
        let current: @convention(block) (AnyObject) -> NSAppleEventDescriptor? = { _ in event }
        stub(NSAppleEventManager.self, "currentAppleEvent", current)
    }

    /// An opening that doesn't end: `hdiutil` stands in as a sleep, nothing is mounted.
    private func hangingUnlock(_ name: String) async -> AppController? {
        let vault = Vault(name: name, imagePath: "/private/tmp/vbqa-none/\(name).sparsebundle")
        let controller = AppController(preview: config([vault]))
        controller.quitWait = 2
        controller.attachImage = { _, _, _, _, _ in
            Thread.sleep(forTimeInterval: 6)
            return ToolResult(status: 1, stdout: "", output: "stub")
        }
        controller.perform(.unlock, on: vault, reason: "user")
        guard await type(password, into: vault) else { return nil }
        await wait(0.05)
        return controller
    }

    /// PQ-28: after a few seconds the quit does what it does for an open vault: it asks, and says which.
    func test_quitGivesUpAndAsks() async throws {
        guard let controller = await hangingUnlock("Yod") else { return }
        reply = .alertFirstButtonReturn // Lock All & Quit: it can't be locked yet, so the app stays
        var answer = quit(controller)
        XCTAssertEqual(answer.reply, .terminateCancel)
        XCTAssertEqual(dialogs, ["Quit VaultBar?"])
        XCTAssertLessThan(answer.seconds, 4)
        XCTAssertGreaterThan(answer.seconds, 1.5)
        reply = .alertSecondButtonReturn // Quit
        answer = quit(controller)
        XCTAssertEqual(answer.reply, .terminateNow)
        await wait(7) // let the stand-in end
    }

    /// PQ-29: a log-out or restart is never held longer than that, and never asked.
    func test_logOutIsNotHeld() async throws {
        guard let controller = await hangingUnlock("Kaf") else { return }
        logOutEvent()
        let answer = quit(controller)
        XCTAssertEqual(answer.reply, .terminateNow)
        XCTAssertLessThan(answer.seconds, 4)
        XCTAssertEqual(dialogs, [])
        await wait(7)
    }

    // MARK: a vault whose file is gone

    private func folder() throws -> String {
        let path = NSTemporaryDirectory() + "vbqa-gone-\(UUID().uuidString.prefix(8))"
        try FileManager.default.createDirectory(atPath: path, withIntermediateDirectories: true)
        addTeardownBlock { chmod(path, 0o700); try? FileManager.default.removeItem(atPath: path) }
        return path
    }

    /// An invented vault whose image is an empty stand-in file, or nothing at all.
    private func standIn(_ name: String, in folder: String, there: Bool) -> Vault {
        let vault = Vault(name: name, imagePath: "\(folder)/\(name).sparsebundle")
        if there { FileManager.default.createFile(atPath: vault.imagePath, contents: nil) }
        return vault
    }

    private func looking(_ config: Config, mounted: [String: Mount] = [:]) -> AppController {
        let controller = AppController(preview: config, mounted: mounted)
        controller.imageIsGone = { $0.imageIsGone }
        return controller
    }

    /// M-01: gone means the file system says so. Not downloaded, or not allowed to look, is not gone.
    func test_goneMeansNothingThere() throws {
        let dir = try folder()
        XCTAssertFalse(standIn("Here", in: dir, there: true).imageIsGone)
        XCTAssertTrue(standIn("Nowhere", in: dir, there: false).imageIsGone)
        XCTAssertTrue(Vault(name: "Disk", imagePath: "/Volumes/vbqa-not-connected/V.sparsebundle").imageIsGone)
        FileManager.default.createFile(atPath: dir + "/.Cloud.dmg.icloud", contents: nil) // iCloud's placeholder
        XCTAssertFalse(Vault(name: "Cloud", imagePath: dir + "/Cloud.dmg").imageIsGone)
        let closed = try folder()
        let hidden = standIn("Hidden", in: closed, there: true)
        chmod(closed, 0o000)
        XCTAssertFalse(hidden.imageIsGone)
    }

    /// M-02: `vaultbar status` says missing, and keeps every other word.
    func test_statusSaysMissing() throws {
        let dir = try folder()
        let config = config([standIn("Here", in: dir, there: true), standIn("Gone", in: dir, there: false)])
        XCTAssertEqual(CLI.statusText(config, mounted: [:], isGone: { $0.imageIsGone }), "Here (default): locked\nGone: missing")
        let json = CLI.statusJSON(config, mounted: [:], isGone: { $0.imageIsGone })
        XCTAssertEqual(json.components(separatedBy: #""missing" : true"#).count, 2)
        XCTAssertEqual(json.components(separatedBy: #""unlocked" : false"#).count, 3)
    }

    /// M-03: it comes back by itself, and an unlocked vault is never missing.
    func test_missingComesAndGoes() throws {
        let dir = try folder()
        let gone = standIn("Gone", in: dir, there: false), open = standIn("Open", in: dir, there: false)
        let controller = looking(config([gone, open]))
        controller.refresh()
        XCTAssertEqual(controller.missing, ["Gone", "Open"])
        FileManager.default.createFile(atPath: gone.imagePath, contents: nil)
        controller.refresh()
        XCTAssertEqual(controller.missing, ["Open"])
    }

    func test_unlockedVaultIsNeverMissing() throws {
        let vault = try makeVault("Lamed")
        try mount(vault)
        let controller = looking(config([vault]))
        try FileManager.default.moveItem(atPath: vault.imagePath, toPath: vault.imagePath + ".moved")
        controller.refresh()
        XCTAssertEqual(controller.missing, [])
    }

    /// M-04: the card says Missing, offers no unlock, and Return does nothing.
    func test_panelOfAMissingVault() async throws {
        let dir = try folder()
        let gone = standIn("Gone", in: dir, there: false), here = standIn("Here", in: dir, there: true)
        XCTAssertEqual(VaultPanelText.row(gone, mount: nil, isDefault: true, missing: true).spoken, "Gone, default vault, missing")
        XCTAssertEqual(VaultPanelText.sentence(vaults: 1, unlocked: 0, missing: 1), "Your vault is missing")
        XCTAssertEqual(VaultPanelText.sentence(vaults: 2, unlocked: 0, missing: 1), "1 vault is missing")
        XCTAssertEqual(VaultPanelText.sentence(vaults: 2, unlocked: 0, missing: 2), "All vaults are missing")
        XCTAssertEqual(VaultPanelText.sentence(vaults: 2, unlocked: 1, missing: 1), "1 vault is unlocked")
        let controller = looking(config([gone, here]))
        controller.refresh()
        var done: [String] = []
        let host = NSHostingView(rootView: VaultPanelView(controller: controller) { done.append("\($0.rawValue) \($1.name)") })
        let window = KeyWindow(contentRect: NSRect(origin: .zero, size: host.fittingSize), styleMask: [.titled], backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        window.contentView = host
        self.window = window
        await wait(0.3)
        XCTAssertNil(buttons()["Unlock Gone"])
        XCTAssertNil(buttons()["Unlock Gone and open it"])
        XCTAssertNotNil(buttons()["Unlock Here"])
        XCTAssertNotNil(buttons()["Show the folder of Gone in Finder"], "\(buttons().keys.sorted())")
        let event = NSEvent.keyEvent(with: .keyDown, location: .zero, modifierFlags: [], timestamp: 0, windowNumber: window.windowNumber,
                                     context: nil, characters: "\r", charactersIgnoringModifiers: "\r", isARepeat: false, keyCode: 36)!
        if !window.performKeyEquivalent(with: event) { window.sendEvent(event) }
        await wait(0.2)
        XCTAssertEqual(done, [])
        _ = buttons()["Show the folder of Gone in Finder"]?.perform(NSSelectorFromString("accessibilityPerformPress"))
        await wait(0.3)
        XCTAssertEqual(opened.map(\.path), [dir])
    }

    /// M-05: the menu says Missing and offers no unlock for it.
    func test_menuOfAMissingVault() throws {
        let dir = try folder()
        let controller = looking(config([standIn("Gone", in: dir, there: false)]))
        let titles = controller.makeMenu().items.map(\.title)
        XCTAssertTrue(titles.contains("Gone (default) — Missing"), "\(titles)")
        XCTAssertFalse(titles.contains { $0.hasPrefix("Unlock") }, "\(titles)")
        XCTAssertTrue(titles.contains("Show Its Folder in Finder"), "\(titles)")
        XCTAssertTrue(titles.contains { $0.hasPrefix("No file at ") }, "\(titles)")
    }

    /// M-06: one click, a link or a script on a missing vault says so and asks for no password.
    func test_noPasswordForAMissingVault() async throws {
        let dir = try folder()
        let vault = standIn("Mem", in: dir, there: false)
        let controller = looking(config([vault]))
        for action in [VaultAction.toggle, .unlock, .open] {
            dialogs = []
            controller.perform(action, on: vault, reason: "link")
            await wait(0.5)
            XCTAssertEqual(dialogs, ["Mem is missing"], action.rawValue)
            XCTAssertNil(promptPanel(vault), action.rawValue)
        }
        reply = .alertFirstButtonReturn // Show in Finder
        controller.perform(.unlock, on: vault, reason: "link")
        await wait(0.5)
        XCTAssertEqual(opened.map(\.path), [dir])
    }

    /// M-07: the icon marks a missing vault, unless something more urgent is showing.
    func test_iconState() {
        XCTAssertEqual(AppController.iconState(unlocked: false, paused: false, missing: true).badge, "missing")
        XCTAssertEqual(AppController.iconState(unlocked: false, paused: false, missing: true).words, "a vault is missing")
        XCTAssertEqual(AppController.iconState(unlocked: true, paused: false, missing: true).badge, "menubar-unlocked")
        XCTAssertEqual(AppController.iconState(unlocked: false, paused: true, missing: true).badge, "menubar-paused")
        XCTAssertEqual(AppController.iconState(unlocked: false, paused: false, missing: false).words, "vaults locked")
        XCTAssertNil(AppController.iconState(unlocked: false, paused: false, missing: false).badge)
        XCTAssertEqual(AppController.iconState(unlocked: true, paused: true, missing: false).words, "a vault is unlocked, auto-lock paused")
    }
}
