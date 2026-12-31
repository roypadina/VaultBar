import AppKit
import OSLog
import ServiceManagement
import SwiftUI
import UniformTypeIdentifiers
import VaultBarCore

/// Lock events only: vault name + reason. Never a password.
let log = Logger(subsystem: "com.padina.vaultbar", category: "lock")

enum OnBusy {
    case ask
    case forceAfter(TimeInterval, AutoLockTrigger)
}

@MainActor
final class AppController: NSObject, NSApplicationDelegate, ObservableObject {
    @Published private(set) var config = Config.seed
    // Not @Published: both are written on every 30 s tick, and the panel and windows need a redraw only when they change.
    private(set) var mounted: [String: Mount] = [:] { willSet { if newValue != mounted { objectWillChange.send() } } }
    /// Lock / unlock events for the menu's "Last:" line and the History window. Memory only.
    @Published private(set) var history = EventLog()
    /// Why the login agent couldn't be installed (nil: fine); shown under the Settings toggle.
    @Published private(set) var loginAgentProblem: String?
    private var statusItem: NSStatusItem?
    /// An unlock from the request to the answer of `hdiutil attach`: the prompt is up, or the password is on its way.
    @MainActor private final class PendingUnlock {
        let vault: Vault
        var attaching = false
        /// Left when `hdiutil attach` returns, so a quit can wait for it without the main actor.
        let opening = DispatchGroup()
        /// The lock asked for after the password was sent: the vault is locked again as soon as it opens.
        var stoppedBy: String?
        init(_ vault: Vault) { self.vault = vault }
    }
    private var pendingUnlock: PendingUnlock?
    /// How long a quit waits for a vault that is opening.
    var quitWait: TimeInterval = 5
    var imageIsGone: (Vault) -> Bool = { $0.imageIsGone }
    /// Vaults that aren't mounted and whose image file isn't there; `refresh` looks again, so one comes back by itself.
    private(set) var missing: Set<String> = [] { willSet { if newValue != missing { objectWillChange.send() } } }
    /// How long nobody has typed or moved the mouse, for the idle check; tests replace it.
    lazy var idleTime: () -> TimeInterval = { [unowned self] in idleSeconds() }
    /// `hdiutil attach`; tests replace it with one that hangs.
    var attachImage: @Sendable (String, String?, Bool, Bool, Secret) -> ToolResult = {
        HDIUtil.attach($0, mountPoint: $1, hidden: $2, readOnly: $3, secret: $4)
    }
    private var prompting: Bool { pendingUnlock != nil }
    private var pendingForce = Set<String>()
    /// Vaults with a user's lock, or a forced one (panic), in progress: only a repeat that asks for nothing new is dropped.
    private var locking = Set<String>()
    private var forcing = Set<String>()
    /// Forced locks per vault so far (panic, sleep): a clean lock that one has overtaken stands down.
    private var takeovers: [String: Int] = [:]
    private(set) var pause = AutoLockPause() { willSet { if newValue.until != pause.until { objectWillChange.send() } } }
    private var screenLocked = false
    /// attach / detach / create calls still running (see `background`)
    private var inFlight = 0
    /// Vaults whose private mount folder was just created for an unlock that hasn't finished.
    private var attaching = Set<String>()
    private var windows: [String: NSWindow] = [:]
    private lazy var passwordPanel = PasswordPanel()
    /// The panel under the menu bar icon.
    private lazy var vaultPanel = VaultPopover(controller: self)

    /// This copy was started by the login agent (see `LoginAgent`).
    private let isAgentInstance = Instance.isAgentCopy
    /// The login agent's launchd job is loaded (checked after `applyLoginItem`).
    private var loginAgentLoaded = false
    /// A hand-off or update takeover in progress (see `Succession`); this copy keeps running until it completes.
    private var succession: Task<Void, Never>?
    private var nextSuccessionAttempt = Date.distantPast
    /// Installing or removing the login agent; no hand-off until it's done.
    private var registering = false
    /// The Ko-fi support card is on screen: mirrored in the menu (the card never takes keyboard focus).
    private var supportPromptShowing = false
    /// The feedback card ("tell me what's missing") is on screen: mirrored in the menu too.
    private var feedbackCardShowing = false
    /// The Report a Bug / Request a Feature window, while open: holds the hand-off so a typed report isn't lost.
    private weak var feedbackWindow: NSWindow?
    /// The pending try ~10 s after the last lock by the user.
    private var supportPromptTask: Task<Void, Never>?
    /// The panic hotkey's last use: no support card right after it.
    private var panicAt = Date.distantPast

    override init() { super.init() }

    /// For rendering views with demo data (see `--render-settings`); never saved.
    init(preview: Config, mounted: [String: Mount] = [:], pausedUntil: Date? = nil) {
        super.init()
        config = preview
        imageIsGone = { _ in false } // made-up paths
        self.mounted = mounted
        if let pausedUntil { pause.start(duration: pausedUntil.timeIntervalSinceNow) }
    }

    // MARK: Launch

    /// Config loads here, before any vaultbar:// URL that launched the app is delivered.
    func applicationWillFinishLaunching(_ notification: Notification) {
        do {
            if let loaded = try Config.load() {
                config = loaded
            } else {
                try config.save()
            }
        } catch {
            alertNow("VaultBar can't read its config", "\(Config.url.path)\n\n\(error.localizedDescription)\n\nFix or delete the file, then reopen VaultBar.")
            exit(0) // not 1: the LaunchAgent would restart straight into the same alert
        }
        if let problem = config.validate() {
            alertNow("VaultBar config is invalid", "\(Config.url.path)\n\n\(problem)")
            exit(0)
        }
    }

    func applicationDidFinishLaunching(_ notification: Notification) {
        // Guide: launchd started this copy (login, a KeepAlive restart after a crash) or it took over from another copy
        // (`predecessor` in main.swift: the relaunch after a brew upgrade, the supervised copy after a hand-off): open
        // nothing, show "New" in the menu.
        let quietLaunch = isAgentInstance || Instance.isSMAppServiceCopy || predecessor != nil
        // Ran before: Welcome was shown (since 0.3.0) or vaults were added (older installs). Read before Welcome writes it.
        let existingInstall = UserDefaults.standard.bool(forKey: "didShowWelcome") || !config.vaults.isEmpty
        // Only the app proper (the CLI and --render-* paths exit before this); the headless test variant stays offline.
        if Bundle.main.bundleIdentifier != nil, !Instance.isHeadless { _ = Updates.controller }
        installMainMenu()
        setUpFeedback()
        if !Instance.isHeadless {
            let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
            item.button?.target = self
            item.button?.action = #selector(statusItemClicked)
            item.button?.sendAction(on: [.leftMouseUp, .rightMouseUp])
            statusItem = item
        }
        let loginItem = applyLoginItem()
        Task {
            await loginItem.value
            try? await Task.sleep(for: .seconds(2))
            handOffIfIdle()
        }

        let workspace = NSWorkspace.shared.notificationCenter
        workspace.addObserver(forName: NSWorkspace.willSleepNotification, object: nil, queue: .main) { _ in
            MainActor.assumeIsolated { self.lockForSleep() }
        }
        for name in [NSWorkspace.didMountNotification, NSWorkspace.didUnmountNotification] {
            // Covers mounts and ejects from anywhere (Terminal hdiutil, Finder Eject); once more a second later
            // in case hdiutil info lags the notification.
            // An eject outside VaultBar leaves the private mount folder behind: remove it here too.
            workspace.addObserver(forName: name, object: nil, queue: .main) { _ in
                MainActor.assumeIsolated {
                    self.refresh()
                    self.removeStaleMountFolders()
                    Task {
                        try? await Task.sleep(for: .seconds(1))
                        self.refresh()
                        self.removeStaleMountFolders()
                    }
                }
            }
        }
        DistributedNotificationCenter.default().addObserver(
            forName: .init("com.apple.screenIsLocked"), object: nil, queue: .main
        ) { _ in
            MainActor.assumeIsolated {
                self.screenLocked = true
                self.supportPromptMakeWay()
                if self.pause.shouldAutoLock(.screenLock, settings: self.config.autoLock) {
                    self.autoLock(.screenLock, reason: "screen lock", forceAfter: 30)
                }
            }
        }
        DistributedNotificationCenter.default().addObserver(
            forName: .init("com.apple.screenIsUnlocked"), object: nil, queue: .main
        ) { _ in
            MainActor.assumeIsolated { self.screenLocked = false }
        }
        startTicking(every: 30)
        refresh()
        removeStaleMountFolders() // a crash or force quit can leave one behind
        setUpNotifications()
        applyPanicHotkey()
        syncScripts() // idempotent; brings scripts added in an update without pressing Regenerate
        // Ko-fi card: its first-ask clock starts at the first launch of the version that ships it.
        if UserDefaults.standard.object(forKey: Self.supportInstallDateKey) == nil {
            UserDefaults.standard.set(Date(), forKey: Self.supportInstallDateKey)
        }
        showWelcomeOnce()
        if !Instance.isHeadless { GuideLauncher.start(existingInstall: existingInstall, quietLaunch: quietLaunch) } // waits for Welcome
    }

    // MARK: Succession (always one copy running)

    /// Started by Finder, `open` or a link while the login agent is enabled: once idle, let launchd run the
    /// supervised copy instead (it restarts after a crash). A `vaultbar://` action that launched this copy finishes
    /// here first. This copy exits only after the agent copy has acknowledged and is alive; if launchd doesn't
    /// start it within 20 s, this copy stays and tries again later.
    private func handOffIfIdle() {
        guard succession == nil, !registering, Date() >= nextSuccessionAttempt,
              canHandOff(isAgent: isAgentInstance, handOffDisabled: CommandLine.arguments.contains("--no-handoff"),
                         launchAtLogin: config.launchAtLogin, agentEnabled: loginAgentLoaded,
                         activity: activity) else { return }
        succession = Task {
            let service = LoginAgent.service
            _ = await handOver(timeout: Succession.handOffTimeout, what: "hand-off to the login agent") { elapsed, done in
                if let at = Succession.handOffKickstarts.first(where: { $0 <= elapsed && !done.contains($0) }) {
                    let result = await self.run("/bin/launchctl", ["kickstart", service])
                    log.notice("hand-off: launchctl kickstart \(service, privacy: .public) (exit \(result.status))")
                    return at
                }
                return nil
            }
            succession = nil
        }
    }

    /// The version this process runs, read at launch; nil without a bundle (`swift run`).
    private let runningVersion = AppController.version(of: Bundle.main.bundleURL)

    private static func version(of bundle: URL) -> String? {
        guard let info = NSDictionary(contentsOf: bundle.appendingPathComponent("Contents/Info.plist")),
              let short = info["CFBundleShortVersionString"] as? String else { return nil }
        return "\(short) (\(info["CFBundleVersion"] as? String ?? "?"))"
    }

    /// An upgrade (brew) replaced the bundle under this process: once idle, start the new copy and exit only after
    /// it has acknowledged and is alive (it then refreshes the login agent and hands off). While the bundle can't
    /// be read (mid-move), keep running and check again on the next tick.
    private func relaunchIfUpdated() {
        guard succession == nil, let runningVersion, Date() >= nextSuccessionAttempt else { return }
        let onDisk = Self.version(of: Bundle.main.bundleURL)
        guard shouldRelaunchForUpdate(running: runningVersion, onDisk: onDisk, activity: activity), let onDisk else { return }
        log.notice("update detected \(runningVersion, privacy: .public) → \(onDisk, privacy: .public)")
        let bundle = Bundle.main.bundlePath
        succession = Task {
            _ = await handOver(timeout: Succession.updateTimeout, what: "update to \(onDisk)") { _, done in
                guard done.isEmpty else { return nil }
                let result = await self.run("/usr/bin/open", ["-n", bundle])
                log.notice("update: started the new copy (open exit \(result.status))")
                return 0
            }
            succession = nil
        }
    }

    /// The predecessor side of `Succession`: write the marker, `start` the successor (called every 200 ms with the
    /// elapsed time and the start times already used; returns the time it used, if any), and exit 0 as soon as the
    /// successor has acknowledged and is alive and nothing is in progress here. Returns false after `timeout`.
    private func handOver(timeout: TimeInterval, what: String,
                          start: (TimeInterval, Set<TimeInterval>) async -> TimeInterval?) async -> Bool {
        let began = Date()
        Instance.remove("handoff-ack")
        Instance.write("handoff", Succession.markerText(pid: getpid(), date: began))
        var started = Set<TimeInterval>()
        while Date().timeIntervalSince(began) < timeout {
            if let used = await start(Date().timeIntervalSince(began), started) { started.insert(used) }
            let ack = Instance.read("handoff-ack").flatMap(Succession.parseAck)
            if let ack, Succession.mayExit(ack: ack, myPID: getpid(), successorAlive: Instance.isAlive(ack.successor),
                                           activity: activity) {
                log.notice("\(what, privacy: .public): pid \(ack.successor) is taking over, exiting")
                // exit() posts no willTerminate, so clear UsageData's running flag here: a hand-off is not a crash.
                UserDefaults.standard.removeObject(forKey: "usageDataRunning")
                UserDefaults.standard.synchronize()
                exit(0)
            }
            try? await Task.sleep(for: .milliseconds(200))
        }
        Instance.remove("handoff")
        Instance.remove("handoff-ack")
        nextSuccessionAttempt = Date().addingTimeInterval(120)
        log.error("\(what, privacy: .public): no successor within \(Int(timeout)) s; staying, will retry in 2 min")
        return false
    }

    private var activity: Activity {
        Activity(prompting: prompting, inFlight: inFlight, pendingForce: pendingForce.count, paused: pause.isActive(),
                 uiOpen: NSApp.modalWindow != nil || statusItem?.menu != nil || vaultPanel.isOpen || !windows.isEmpty || supportPromptShowing
                    || feedbackCardShowing || feedbackWindow != nil || GuideWindow.isShowing || guideWaiting)
    }

    /// The guide planned to open by itself and hasn't yet (it waits 3 s, then for Welcome): a hand-off now would
    /// leave it to the quiet agent copy, which opens nothing. False once it opened or nothing is due any more.
    private var guideWaiting: Bool {
        GuideLauncher.openedThisLaunch && GuideLauncher.openedAt == nil
            && (GuideLauncher.store.tourDue || GuideLauncher.hasPendingNews)
    }

    /// What the guide waits for (`GuideApp.isBusy`): Welcome, the Ko-fi card, the password prompt, the status menu, an
    /// alert or a sheet. Not `activity`: that counts the guide itself.
    var guideBusy: Bool {
        windows["welcome"] != nil || supportPromptShowing || feedbackCardShowing || feedbackWindow != nil || prompting || statusItem?.menu != nil || vaultPanel.isOpen
            || NSApp.modalWindow != nil || NSApp.windows.contains { $0.attachedSheet != nil }
    }

    /// A tool run off the main thread that, unlike `background`, doesn't count as work in progress.
    private func run(_ path: String, _ args: [String]) async -> ToolResult {
        await Task.detached { Tool.run(path, args) }.value
    }

    /// Quitting with a vault unlocked leaves it unguarded, so ask. Logout/restart/shutdown carry a quit reason
    /// (macOS unmounts everything then anyway) and go through without asking.
    func applicationShouldTerminate(_ sender: NSApplication) -> NSApplication.TerminateReply {
        let opening = lockOpeningVault()
        if Updates.relaunching { return .terminateNow } // Sparkle is installing an update: a prompt would stall it
        if NSAppleEventManager.shared().currentAppleEvent?.attributeDescriptor(forKeyword: AEKeyword(kAEQuitReason)) != nil {
            return .terminateNow
        }
        refresh()
        let unlocked = config.vaults.filter { mountPoint($0) != nil || $0 == opening }
        guard !unlocked.isEmpty else { return .terminateNow }
        vaultPanel.close()
        NSApp.activate()
        let alert = NSAlert()
        alert.messageText = "Quit VaultBar?"
        alert.informativeText = "Auto-lock stops while VaultBar is closed.\n\nUnlocked: \(unlocked.map(\.name).joined(separator: ", "))"
        alert.addButton(withTitle: "Lock All & Quit")
        alert.addButton(withTitle: "Quit")
        alert.addButton(withTitle: "Cancel") // Esc
        switch alert.runModal() {
        case .alertFirstButtonReturn:
            refresh() // the vault that was opening may be open by now
            for vault in unlocked {
                guard let mountPoint = mountPoint(vault) else {
                    if vault == opening { return .terminateCancel } // can't lock it yet: stay, it locks when it opens
                    continue
                }
                var result = HDIUtil.detach(mountPoint, force: false)
                if result.isBusy, confirm("Vault busy — force lock?",
                                          "\(vault.name) is in use. Unsaved changes in open apps may be lost.", "Force Lock") {
                    result = HDIUtil.detach(mountPoint, force: true)
                }
                guard result.ok else { // still unlocked: stay running so auto-lock keeps guarding it
                    refresh()
                    return .terminateCancel
                }
                locked(vault, at: mountPoint, reason: "quit", forced: false)
            }
            return .terminateNow
        case .alertSecondButtonReturn:
            return .terminateNow
        default:
            return .terminateCancel
        }
    }

    /// A quit while a vault is opening counts as a lock request: the prompt closes, or the opening is waited for and
    /// the vault locked. Returns the vault if that isn't done after `quitWait`: the quit then treats it as an open one.
    private func lockOpeningVault() -> Vault? {
        guard let unlock = pendingUnlock else { return nil }
        stopUnlock(by: "quit")
        guard unlock.attaching else { return nil }
        final class Outcome: @unchecked Sendable { var known = false, lockedAt: String? } // read after `done` only
        let vault = unlock.vault, opening = unlock.opening, outcome = Outcome(), done = DispatchSemaphore(value: 0)
        DispatchQueue.global(qos: .userInitiated).async {
            opening.wait()
            if let mounted = HDIUtil.mountedIfKnown() {
                outcome.known = true
                if let mountPoint = mounted.mountPoint(of: vault), HDIUtil.detach(mountPoint, force: true).ok {
                    outcome.lockedAt = mountPoint
                }
            }
            done.signal()
        }
        guard done.wait(timeout: .now() + quitWait) == .success, outcome.known else { return vault }
        if let mountPoint = outcome.lockedAt { locked(vault, at: mountPoint, reason: "quit", forced: true) }
        return nil // if the detach failed it is mounted, and the quit sees it like any open vault
    }

    func applicationWillTerminate(_ notification: Notification) {
        // Turned off while running as the agent copy: removing it earlier would have stopped this process.
        if !config.launchAtLogin, isAgentInstance { LoginAgent.remove() }
    }

    func application(_ application: NSApplication, open urls: [URL]) {
        for url in urls {
            Task { self.handle(url) }
        }
    }

    /// Opening VaultBar again from Finder or Raycast gets Settings: a hidden or crowded-out icon is no dead end.
    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        if !flag { showSettings() }
        if !Instance.isHeadless { GuideLauncher.userOpenedApp() } // opens what a quiet launch held back
        return false
    }

    // MARK: State

    func refresh() {
        mounted = HDIUtil.mounted()
        missing = Set(config.vaults.filter { mountPoint($0) == nil && imageIsGone($0) }.map(\.name))
        let anyUnlocked = config.vaults.contains { mountPoint($0) != nil }
        let paused = pause.isActive()
        let (badge, state) = Self.iconState(unlocked: anyUnlocked, paused: paused, missing: !missing.isEmpty)
        let image = statusImage(badge: badge)
            // `swift run` has no bundle resources
            ?? NSImage(systemSymbolName: badge == "missing" ? "questionmark.folder"
                        : (anyUnlocked ? "lock.open" : "lock") + (paused ? ".trianglebadge.exclamationmark" : ".fill"),
                       accessibilityDescription: nil)
        image?.accessibilityDescription = "VaultBar: \(state)"
        statusItem?.button?.image = image
        statusItem?.button?.setAccessibilityHelp((config.iconClick == .panel ? "Opens your vaults." : "Unlocks or locks the default vault.")
            + " Right-click or Control-click for the menu.")
        // No toolTip: on macOS 27 a status-item tooltip can stick on screen and follow the pointer (stray banner).
    }

    private func mountPoint(_ vault: Vault) -> String? { mounted.mountPoint(of: vault) }

    /// A locked vault must not have a private mount folder (`rmdir`: only empty ones go).
    private func removeStaleMountFolders() {
        for folder in MountFolder.stale(vaults: config.vaults, mounted: mounted, attaching: attaching) {
            MountFolder.remove(folder)
        }
    }

    /// What the menu bar icon shows: a paused auto-lock or an open vault matters more than a missing one.
    static func iconState(unlocked: Bool, paused: Bool, missing: Bool) -> (badge: String?, words: String) {
        let words = unlocked ? "a vault is unlocked" : missing ? "a vault is missing" : "vaults locked"
        return (paused ? "menubar-paused" : unlocked ? "menubar-unlocked" : missing ? "missing" : nil,
                words + (paused ? ", auto-lock paused" : ""))
    }

    /// An orange question mark where the other badges sit.
    private static func missingBadge(size: NSSize) -> NSImage {
        NSImage(size: size, flipped: false) { rect in
            let symbol = NSImage(systemSymbolName: "questionmark.circle.fill", accessibilityDescription: nil)?
                .withSymbolConfiguration(.init(paletteColors: [.white, .systemOrange]))
            symbol?.draw(in: NSRect(x: rect.maxX - 10, y: rect.minY, width: 10, height: 10))
            return true
        }
    }

    /// Locked: the template notebook. Unlocked / paused / missing: the notebook in the menu bar's text colour plus a
    /// colour badge (amber open padlock / orange warning / orange question mark), so it stands out.
    private func statusImage(badge: String?) -> NSImage? {
        guard let badge else {
            let locked = NSImage(named: "menubar-locked")
            locked?.isTemplate = true
            return locked
        }
        guard let notebook = NSImage(named: "menubar-notebook"),
              let color = badge == "missing" ? Self.missingBadge(size: notebook.size) : NSImage(named: badge) else { return nil }
        let image = NSImage(size: notebook.size, flipped: false) { rect in
            notebook.draw(in: rect)
            NSColor.labelColor.set() // resolved for the menu bar's current appearance at draw time
            rect.fill(using: .sourceAtop)
            color.draw(in: rect)
            return true
        }
        image.isTemplate = false
        return image
    }

    // MARK: Status item + menu

    @objc private func statusItemClicked() {
        // Control-click must open the menu like a right-click. Use the live modifier state as well as the event's:
        // the status button's mouse-up doesn't reliably carry the Control flag.
        let event = NSApp.currentEvent
        let flags = (event?.modifierFlags ?? []).union(NSEvent.modifierFlags)
        let right = event?.type == .rightMouseUp || event?.type == .rightMouseDown || (event?.buttonNumber ?? 0) == 1
        let defaultVault = config.vault(named: nil)
        switch StatusClick.action(rightButton: right, control: flags.contains(.control), option: flags.contains(.option),
                                  setting: config.iconClick, hasDefault: defaultVault != nil) {
        case .menu: showMenu()
        case .lockAll: lockAll() // ⌥-click: clean, asks before forcing
        case .toggleDefault:
            if vaultPanel.closesOnThisClick { return vaultPanel.close() } // opened from the menu: this click only puts it away
            if let defaultVault { perform(.toggle, on: defaultVault, reason: "user") }
        case .panel:
            if passwordPanel.isVisible { return passwordPanel.makeKeyAndOrderFront(nil) } // asking already: bring it back
            if let button = statusItem?.button { vaultPanel.toggle(under: button) }
        }
    }

    private func showMenu() {
        vaultPanel.close()
        // Attach the menu only for this click, so a left-click keeps opening the panel.
        statusItem?.menu = makeMenu()
        statusItem?.button?.performClick(nil)
        statusItem?.menu = nil
    }

    /// Every command: the icon's right-click menu, also behind the panel's ⋯.
    func makeMenu() -> NSMenu {
        refresh()
        let menu = NSMenu()
        menu.autoenablesItems = false // Lock All is enabled by hand
        if supportPromptShowing { // the receipt card is mouse-only; same three answers here
            menu.addItem(.sectionHeader(title: "Support VaultBar"))
            for (tag, title) in ["Tip a Coffee on Ko-fi ☕", "Ask Me in 2 Weeks", "Don't Ask Again"].enumerated() {
                let item = menuItem(title, #selector(answerSupportMenu(_:)))
                item.tag = tag // index into supportAnswers
                menu.addItem(item)
            }
            menu.addItem(.separator())
        }
        if feedbackCardShowing { // the feedback card is mouse-only; same four answers here
            menu.addItem(.sectionHeader(title: "Feedback for VaultBar"))
            for (tag, title) in ["Report a Bug…", "Request a Feature…", "Not Now", "Don't Ask Again"].enumerated() {
                let item = menuItem(title, #selector(answerFeedbackMenu(_:)))
                item.tag = tag // index into feedbackAnswers
                menu.addItem(item)
            }
            menu.addItem(.separator())
        }
        if config.iconClick == .defaultVault, !vaultPanel.isOpen { // the click does something else, so the panel's way in is here
            menu.addItem(menuItem("Show Panel", #selector(showPanel)))
            menu.addItem(.separator())
        }
        for vault in config.vaults {
            let mount = mounted.mount(of: vault)
            let gone = missing.contains(vault.name)
            let state = mount.map { $0.readOnly ? "Unlocked (read-only)" : "Unlocked" } ?? (gone ? "Missing" : "Locked")
            let header = NSMenuItem(
                title: "\(vault.name)\(vault.name == config.defaultVault ? " (default)" : "") — \(state)",
                action: nil, keyEquivalent: "")
            header.image = NSImage(systemSymbolName: mount != nil ? "lock.open.fill" : gone ? "questionmark.folder.fill" : "lock.fill",
                                   accessibilityDescription: nil)
            header.isEnabled = false
            menu.addItem(header)
            if mount != nil {
                menu.addItem(command("Lock", .lock, vault))
                menu.addItem(command("Open in Finder", .open, vault))
            } else if gone { // nothing to unlock: where it should be, and that folder if it is there
                let path = vault.imagePath
                let why = NSMenuItem(title: "No file at " + (path.count > 60 ? "\(path.prefix(24))…\(path.suffix(34))" : path),
                                     action: nil, keyEquivalent: "")
                why.isEnabled = false
                why.indentationLevel = 1
                menu.addItem(why)
                if folder(of: vault) != nil {
                    let show = menuItem("Show Its Folder in Finder", #selector(menuShowFolder(_:)))
                    show.representedObject = vault.name
                    show.indentationLevel = 1
                    menu.addItem(show)
                }
            } else {
                // ⌥ swaps "Unlock…" for the other mode.
                menu.addItem(command(vault.isReadOnly ? "Unlock Read-Only…" : "Unlock…", .unlock, vault))
                menu.addItem(command(vault.isReadOnly ? "Unlock Read-Write…" : "Unlock Read-Only…", .unlock, vault,
                                     readOnly: !vault.isReadOnly, alternate: true))
                menu.addItem(command("Unlock & Open…", .open, vault))
            }
        }
        if config.vaults.isEmpty {
            let empty = NSMenuItem(title: "No vaults yet", action: nil, keyEquivalent: "")
            empty.isEnabled = false
            menu.addItem(empty)
        }
        menu.addItem(.separator())
        if !config.vaults.isEmpty {
            let lockAllItem = menuItem("Lock All", #selector(lockAll))
            lockAllItem.isEnabled = config.vaults.contains { mountPoint($0) != nil }
            menu.addItem(lockAllItem)
            menu.addItem(menuItem(pause.isActive() ? pauseTitle : "Pause Auto-Lock for 1 Hour", #selector(togglePause)))
        }
        if let last = history.last {
            let item = NSMenuItem(title: "Last: \(last.text), \(last.date.formatted(date: .omitted, time: .shortened))",
                                  action: nil, keyEquivalent: "")
            item.isEnabled = false
            menu.addItem(item)
        }
        menu.addItem(menuItem("History", #selector(showHistory)))
        menu.addItem(.separator())
        let update = menuItem(Updates.menuTitle, #selector(checkForUpdates))
        update.isEnabled = Updates.canCheck
        menu.addItem(update)
        menu.addItem(menuItem("New Vault…", #selector(newVault)))
        menu.addItem(menuItem("Add Existing Vault…", #selector(addExisting)))
        menu.addItem(menuItem("Settings…", #selector(showSettings), key: ","))
        menu.addItem(.separator())
        let bug = menuItem(FeedbackKind.bug.menuTitle, #selector(reportBug))
        bug.keyEquivalentModifierMask = [] // no modifier, so ⌥ swaps in the alternate below
        menu.addItem(bug)
        let feedbackPreview = menuItem("Show Feedback Prompt Now", #selector(previewFeedbackCard)) // hold ⌥; never recorded
        feedbackPreview.keyEquivalentModifierMask = .option
        feedbackPreview.isAlternate = true
        menu.addItem(feedbackPreview)
        menu.addItem(menuItem(FeedbackKind.feature.menuTitle, #selector(requestFeature)))
        menu.addItem(.separator())
        menu.addItem(menuItem("About VaultBar", #selector(showAbout)))
        let guide = menuItem("VaultBar Guide", #selector(showGuide))
        guide.keyEquivalentModifierMask = [] // no modifier, so ⌥ swaps in the alternate below
        menu.addItem(guide)
        let allNews = menuItem("Show All What's New Pages", #selector(showAllNews)) // hold ⌥; unreleased pages too, for review
        allNews.keyEquivalentModifierMask = .option
        allNews.isAlternate = true
        menu.addItem(allNews)
        if GuideLauncher.hasNews {
            let news = menuItem("What's New in VaultBar", #selector(showNews))
            if GuideLauncher.hasPendingNews { news.badge = NSMenuItemBadge(string: "New") }
            menu.addItem(news)
        }
        let koFi = menuItem("Support on Ko-fi ☕", #selector(openKoFi))
        koFi.keyEquivalentModifierMask = [] // no modifier, so ⌥ swaps in the alternate below
        menu.addItem(koFi)
        let preview = menuItem("Show Support Prompt Now", #selector(previewSupportPrompt)) // hold ⌥; never recorded
        preview.keyEquivalentModifierMask = .option
        preview.isAlternate = true
        menu.addItem(preview)
        menu.addItem(.separator())
        menu.addItem(menuItem("Quit VaultBar", #selector(NSApplication.terminate(_:)), key: "q", target: NSApp))
        return menu
    }

    /// On the next turn: the status menu has finished closing then.
    @objc private func showPanel() {
        DispatchQueue.main.async { if let button = self.statusItem?.button { self.vaultPanel.open(under: button) } }
    }

    @objc func checkForUpdates() { Updates.check() }
    func closePanelForUpdate() { vaultPanel.close() }
    @objc private func showGuide() { supportPromptMakeWay(); GuideWindow.showTour() }
    @objc private func showNews() { supportPromptMakeWay(); GuideWindow.showNews() }
    @objc private func showAllNews() { supportPromptMakeWay(); GuideWindow.showAllNews() }

    private func menuItem(_ title: String, _ action: Selector, key: String = "", target: AnyObject? = nil) -> NSMenuItem {
        let item = NSMenuItem(title: title, action: action, keyEquivalent: key)
        item.target = target ?? self
        return item
    }

    private func command(_ title: String, _ action: VaultAction, _ vault: Vault, readOnly: Bool? = nil,
                         alternate: Bool = false) -> NSMenuItem {
        let item = menuItem(title, #selector(menuPerform(_:)))
        item.representedObject = VaultRequest(action: action, name: vault.name, readOnly: readOnly)
        item.indentationLevel = 1
        item.keyEquivalentModifierMask = alternate ? .option : []
        item.isAlternate = alternate
        return item
    }

    @objc private func menuShowFolder(_ sender: NSMenuItem) {
        if let name = sender.representedObject as? String, let vault = config.vault(named: name) { showFolder(vault) }
    }

    /// The folder a missing vault's file should be in; nil when that isn't there either.
    func folder(of vault: Vault) -> URL? {
        let folder = URL(fileURLWithPath: vault.expandedPath).deletingLastPathComponent()
        var isFolder: ObjCBool = false
        return FileManager.default.fileExists(atPath: folder.path, isDirectory: &isFolder) && isFolder.boolValue ? folder : nil
    }

    func showFolder(_ vault: Vault) {
        vaultPanel.close()
        if let folder = folder(of: vault) { NSWorkspace.shared.open(folder) }
    }

    /// An unlock asked for a vault whose file is gone: say why instead of asking for its password.
    private func sayMissing(_ vault: Vault) {
        supportPromptMakeWay()
        let title = "\(vault.name) is missing", text = VaultPanelText.whyMissing(vault)
        guard folder(of: vault) != nil else { return alert(title, text) }
        Task { if await ask(title, text, "Show in Finder", cancel: "OK") { showFolder(vault) } }
    }

    @objc private func menuPerform(_ sender: NSMenuItem) {
        guard let request = sender.representedObject as? VaultRequest, let vault = config.vault(named: request.name) else { return }
        vaultPanel.close()
        perform(request.action, on: vault, reason: "user", readOnly: request.readOnly)
    }

    /// A button on a vault's card. The panel closes first, and a second click while it does is dropped.
    func panelPerform(_ action: VaultAction, on vault: Vault) {
        guard vaultPanel.isOpen else { return }
        vaultPanel.close()
        perform(action, on: vault, reason: "user")
    }

    func panelLockAll() { if vaultPanel.isOpen { lockAll() } }

    @objc private func lockAll() {
        vaultPanel.close()
        stopUnlock(by: "lock all")
        refresh()
        for vault in config.vaults { lock(vault, reason: "lock all", onBusy: .ask) }
    }

    /// Global hotkey: lock every vault now; busy ones are forced unless "Panic hotkey forces" is off.
    func panicLock() {
        panicAt = Date()
        stopUnlock(by: "panic hotkey")
        refresh()
        for vault in config.vaults {
            guard config.panicForces else {
                lock(vault, reason: "panic hotkey", onBusy: .ask, panic: true)
                continue
            }
            if let mountPoint = mountPoint(vault) { forceNow(vault, mountPoint, reason: "panic hotkey") }
        }
    }

    /// Force-detaches now, taking over a clean lock that is running; nothing if the vault is already being forced.
    private func forceNow(_ vault: Vault, _ mountPoint: String, reason: String, note: String? = nil) {
        guard startForced(vault) else { return }
        Task {
            defer { forcing.remove(vault.name) }
            var result = await background { HDIUtil.detach(mountPoint, force: true) }
            refresh()
            if !result.ok, !isGone(vault) { // the lock this one took over may still be ejecting it
                try? await Task.sleep(for: .seconds(1))
                result = await background { HDIUtil.detach(mountPoint, force: true) }
                refresh()
            }
            if result.ok || isGone(vault) {
                locked(vault, at: mountPoint, reason: reason, forced: true)
                if let note { record(note) }
            } else {
                lockFailed(vault, reason: reason, notify: true)
            }
        }
    }

    /// False when the vault is already being forced.
    private func startForced(_ vault: Vault) -> Bool {
        guard forcing.insert(vault.name).inserted else { return false }
        takeovers[vault.name, default: 0] += 1
        return true
    }

    /// A lock asked for while a vault is being unlocked wins over the unlock. `name` nil: whichever vault it is.
    private func stopUnlock(_ name: String? = nil, by reason: String) {
        guard let unlock = pendingUnlock, name == nil || name == unlock.vault.name else { return }
        if unlock.attaching {
            unlock.stoppedBy = reason
        } else { // no password sent yet: close the prompt, nothing opens
            pendingUnlock = nil
            passwordPanel.cancelOperation(nil)
            record("Unlock of \(unlock.vault.name) cancelled: \(reason)")
        }
    }

    /// Not mounted, as told by `hdiutil info`: when it can't tell, the vault doesn't count as locked.
    private func isGone(_ vault: Vault) -> Bool { HDIUtil.mountedIfKnown().map { $0.mountPoint(of: vault) == nil } ?? false }

    // MARK: URL scheme

    private func handle(_ url: URL) {
        guard let request = VaultURL.parse(url) else {
            alert("Unknown VaultBar link", url.absoluteString)
            return
        }
        if request.action == .lockAll { return lockAll() }
        guard let vault = config.vault(named: request.name) else {
            alert(request.name.isEmpty ? "No default vault is set" : "No vault named \"\(request.name)\"", "Check VaultBar Settings.")
            return
        }
        perform(request.action, on: vault, reason: "link", readOnly: request.readOnly)
    }

    // MARK: Unlock / lock / open

    /// `readOnly`: a one-off choice (⌥ menu item, `?readonly=`); nil uses the vault's own setting.
    func perform(_ action: VaultAction, on vault: Vault, reason: String, readOnly: Bool? = nil) {
        if action == .lock { stopUnlock(vault.name, by: "lock") }
        refresh()
        switch action.step(unlocked: mountPoint(vault) != nil, openAfterUnlock: config.openAfterUnlock) {
        case .nothing: break
        case .lock: lock(vault, reason: reason, onBusy: .ask)
        case .openInFinder: openInFinder(vault)
        case .promptUnlock(let thenOpen):
            if missing.contains(vault.name) { return sayMissing(vault) }
            unlock(vault, thenOpen: thenOpen, readOnly: readOnly ?? vault.isReadOnly)
        }
    }

    private func openInFinder(_ vault: Vault) {
        if let mountPoint = mountPoint(vault) { NSWorkspace.shared.open(URL(fileURLWithPath: mountPoint)) }
    }

    private func unlock(_ vault: Vault, thenOpen: Bool, readOnly: Bool, error: String? = nil) {
        supportPromptMakeWay()
        guard !prompting else {
            if passwordPanel.isVisible { passwordPanel.makeKeyAndOrderFront(nil) } // asked twice: bring it back
            return
        }
        let unlock = PendingUnlock(vault)
        pendingUnlock = unlock
        // Default run-loop mode: runs after a status menu has finished closing, so it can't take focus back.
        RunLoop.main.perform(inModes: [.default]) {
            MainActor.assumeIsolated {
                guard self.pendingUnlock === unlock else { return } // locked before the prompt was up
                self.passwordPanel.ask(vault: vault.name, readOnly: readOnly,
                                       message: error ?? "Enter the vault password.") { secret, chosenReadOnly in
                    self.attach(unlock, secret, thenOpen: thenOpen, readOnly: chosenReadOnly) // a retry keeps it
                }
            }
        }
    }

    private func attach(_ unlock: PendingUnlock, _ secret: Secret?, thenOpen: Bool, readOnly: Bool) {
        let vault = unlock.vault
        guard pendingUnlock === unlock else { secret?.wipe(); return }
        guard let secret, !secret.isEmpty else {
            secret?.wipe()
            pendingUnlock = nil
            return
        }
        // A private mount folder exists only while the vault is unlocked: created here, removed after lock.
        let folder = vault.expandedMountPoint
        attaching.insert(vault.name)
        if let folder, let problem = MountFolder.prepare(folder) {
            attaching.remove(vault.name)
            secret.wipe()
            pendingUnlock = nil
            alert("Couldn't unlock \(vault.name)", problem)
            return
        }
        let path = vault.expandedPath, hidden = vault.isHidden
        unlock.attaching = true
        let attachImage = attachImage, opening = unlock.opening
        opening.enter()
        // Started here, not inside the task below: a quit that blocks the main actor must still see it end.
        let attachment = Task.detached { () -> ToolResult in
            defer { opening.leave() }
            return attachImage(path, folder, hidden, readOnly, secret)
        }
        inFlight += 1
        Task {
            let result = await attachment.value
            inFlight -= 1
            secret.wipe()
            pendingUnlock = nil
            attaching.remove(vault.name)
            refresh()
            if let reason = unlock.stoppedBy { // never opened, locked again at once, no second prompt
                if result.ok, !isGone(vault) {
                    let note = "Locked \(vault.name) again: \(reason) came during its unlock"
                    if let mountPoint = mountPoint(vault) ?? folder { forceNow(vault, mountPoint, reason: reason, note: note) }
                    else { lockFailed(vault, reason: reason, notify: true) }
                } else { // it didn't open, or sleep has already locked it
                    if let folder { MountFolder.remove(folder) }
                    record("Unlock of \(vault.name) stopped: \(reason) came during its unlock")
                }
                return
            }
            if result.ok {
                log.notice("unlocked \(vault.name, privacy: .public)\(readOnly ? " read-only" : "", privacy: .public)")
                record("Unlocked \(vault.name)\(readOnly ? " (read-only)" : "")")
                UsageData.count("unlocks")
                UserDefaults.standard.set(UserDefaults.standard.integer(forKey: Self.supportUnlocksKey) + 1,
                                          forKey: Self.supportUnlocksKey)
                requestNotificationPermission()
                if thenOpen { openInFinder(vault) }
                return
            }
            if let folder { MountFolder.remove(folder) }
            if result.isAuthError {
                self.unlock(vault, thenOpen: thenOpen, readOnly: readOnly, error: "Wrong password. Try again.")
            } else {
                self.alert("Couldn't unlock \(vault.name)", result.output)
            }
        }
    }

    /// After every successful detach: remove the private mount folder (the one it was actually mounted on, in case
    /// the setting changed while unlocked) and record it.
    private func locked(_ vault: Vault, at mountPoint: String, reason: String, forced: Bool, notify: Bool = false) {
        if !mountPoint.hasPrefix("/Volumes/") { MountFolder.remove(mountPoint) }
        if let folder = vault.expandedMountPoint { MountFolder.remove(folder) }
        log.notice("\(forced ? "force-locked" : "locked", privacy: .public) \(vault.name, privacy: .public): \(reason, privacy: .public)")
        record("\(forced ? "Force-locked" : "Locked") \(vault.name) (\(reason))")
        UsageData.count(Self.lockCounter(reason))
        UserDefaults.standard.set(UserDefaults.standard.integer(forKey: Self.supportAllLocksKey) + 1,
                                  forKey: Self.supportAllLocksKey)
        if notify { self.notify("A vault was locked (\(reason)).") }
    }

    private func lockFailed(_ vault: Vault, reason: String, notify: Bool) {
        log.error("lock failed \(vault.name, privacy: .public): \(reason, privacy: .public)")
        record("Couldn't lock \(vault.name) (\(reason))")
        if notify { self.notify("Couldn't lock a vault. It is still unlocked.") }
    }

    func record(_ text: String) { history.add(text) }

    /// Clean detach. Busy: ask (user action) or force after a grace period (auto-lock). A second user lock of a vault
    /// that is being locked is dropped; screen lock and idle locks never are.
    private func lock(_ vault: Vault, reason: String, onBusy: OnBusy, panic: Bool = false) {
        guard let mountPoint = mountPoint(vault) else { return }
        if case .forceAfter = onBusy, pendingForce.contains(vault.name) { return }
        let asks = if case .ask = onBusy { true } else { false }
        if panic {
            guard startForced(vault) else { return }
        } else if asks {
            guard !forcing.contains(vault.name), locking.insert(vault.name).inserted else { return }
        }
        let takeoversBefore = takeovers[vault.name, default: 0]
        Task {
            defer { if panic { forcing.remove(vault.name) } else if asks { locking.remove(vault.name) } }
            var result = await background { HDIUtil.detach(mountPoint, force: false) }
            refresh()
            // Someone else may be ejecting it (a panic that took over, Finder): look again before calling it a failure.
            if !result.ok, !result.isBusy, !isGone(vault) {
                try? await Task.sleep(for: .seconds(1))
                result = await background { HDIUtil.detach(mountPoint, force: false) }
                refresh()
            }
            // A forced lock since this one began owns the outcome, unless it has already failed.
            @MainActor func overtaken() -> Bool {
                takeovers[vault.name, default: 0] != takeoversBefore && (result.ok || forcing.contains(vault.name) || isGone(vault))
            }
            if overtaken() { return }
            let automatic = if case .forceAfter = onBusy { true } else { false }
            if result.ok || (!result.isBusy && isGone(vault)) {
                locked(vault, at: mountPoint, reason: reason, forced: false, notify: automatic)
                if !automatic { userLocked() }
                return
            }
            guard result.isBusy else {
                lockFailed(vault, reason: reason, notify: automatic)
                if !automatic { alert("Couldn't lock \(vault.name)", result.output) }
                return
            }
            switch onBusy {
            case .ask:
                let force = await ask("Vault busy — force lock?",
                                      "\(vault.name) is in use. Unsaved changes in open apps may be lost.", "Force Lock")
                // Force Lock stands unless a forcing panic has the vault or it is already locked.
                if force, !(config.panicForces && overtaken()), !isGone(vault) {
                    await forceLock(vault, mountPoint, reason: reason, notify: false)
                }
            case .forceAfter(let delay, let trigger):
                pendingForce.insert(vault.name)
                log.notice("\(vault.name, privacy: .public) busy, forcing in \(Int(delay))s: \(reason, privacy: .public)")
                record("\(vault.name) is in use, force-locking in \(Int(delay)) s (\(reason))")
                if trigger == .idle { // the user may be right there, watching rather than typing
                    notify("Force-locking a vault in \(Int(delay)) s. It is still in use.", keepUnlockedAction: true)
                }
                try? await Task.sleep(for: .seconds(delay))
                pendingForce.remove(vault.name)
                if pause.isActive() {
                    log.notice("force lock skipped, auto-lock paused: \(vault.name, privacy: .public)")
                    return
                }
                guard trigger.shouldForce(screenLocked: screenLocked, idleSeconds: idleSeconds(),
                                          idleMinutes: config.autoLock.idleMinutes, paused: false) else {
                    log.notice("force lock cancelled, user returned: \(vault.name, privacy: .public)")
                    return
                }
                refresh()
                if self.mountPoint(vault) != nil { await forceLock(vault, mountPoint, reason: reason, notify: true) }
            }
        }
    }

    /// Dialogs asked for from a task are opened by the run loop instead: a modal dialog inside a task holds up every
    /// other task, the panic hotkey and the auto-locks included, until it is answered.
    private func fromRunLoop(_ dialog: @escaping @MainActor @Sendable () -> Void) {
        RunLoop.main.perform(inModes: [.default]) { MainActor.assumeIsolated(dialog) }
        CFRunLoopWakeUp(CFRunLoopGetMain()) // the block alone doesn't wake an idle run loop
    }

    /// `confirm`, for callers inside a task.
    private func ask(_ title: String, _ text: String, _ ok: String, cancel: String = "Cancel") async -> Bool {
        await withCheckedContinuation { answer in
            fromRunLoop { answer.resume(returning: self.confirm(title, text, ok, cancel: cancel)) }
        }
    }

    private func forceLock(_ vault: Vault, _ mountPoint: String, reason: String, notify: Bool) async {
        supportPromptTask?.cancel() // a forced lock is no success moment, even inside Lock All
        let result = await background { HDIUtil.detach(mountPoint, force: true) }
        refresh()
        if result.ok {
            locked(vault, at: mountPoint, reason: reason, forced: true, notify: notify)
        } else {
            lockFailed(vault, reason: reason, notify: true)
        }
    }

    // MARK: Auto-lock

    /// Runs synchronously so the detach finishes before the Mac sleeps.
    func lockForSleep() {
        supportPromptMakeWay() // the user is leaving: drop a pending try, fade a card on screen (= snooze)
        guard pause.shouldAutoLock(.sleep, settings: config.autoLock) else { return } // ignores the pause
        stopUnlock(by: "sleep")
        refresh()
        for vault in config.vaults {
            guard let mountPoint = mountPoint(vault) else { continue }
            takeovers[vault.name, default: 0] += 1 // a clean lock still running stands down
            var result = HDIUtil.detach(mountPoint, force: true)
            if !result.ok, !isGone(vault) { // that lock may still be ejecting it
                Thread.sleep(forTimeInterval: 1)
                result = HDIUtil.detach(mountPoint, force: true)
            }
            if result.ok || isGone(vault) {
                locked(vault, at: mountPoint, reason: "sleep", forced: true)
            } else {
                lockFailed(vault, reason: "sleep", notify: true)
            }
        }
        refresh()
    }

    /// Common modes: idle auto-lock must also work while a message or a menu is open.
    @discardableResult
    func startTicking(every interval: TimeInterval) -> Timer {
        let timer = Timer(timeInterval: interval, repeats: true) { _ in
            MainActor.assumeIsolated { self.tick() }
        }
        RunLoop.main.add(timer, forMode: .common)
        return timer
    }

    /// Every 30 s, and when a pause runs out. Can run inside a modal dialog: it must open no dialog itself.
    private func tick() {
        if pause.expire() {
            log.notice("auto-lock pause expired")
            record("Auto-lock pause ended")
            refresh()
        }
        refresh()
        removeStaleMountFolders() // backstop for an eject the notifications missed
        checkIdle()
        relaunchIfUpdated()
        handOffIfIdle()
        UsageData.sendIfDue(installDate: UserDefaults.standard.object(forKey: Self.supportInstallDateKey) as? Date,
                            settings: usageSettings())
    }

    private func checkIdle() {
        if pause.shouldAutoLock(.idle, settings: config.autoLock, idleSeconds: idleTime()) {
            autoLock(.idle, reason: "idle \(config.autoLock.idleMinutes) min", forceAfter: 60)
        }
    }

    /// Keyboard/mouse only, so a local agent working in a vault doesn't count as activity.
    private func idleSeconds(_ type: CGEventType = CGEventType(rawValue: ~0)!) -> TimeInterval {
        CGEventSource.secondsSinceLastEventType(.combinedSessionState, eventType: type)
    }

    private var pauseTitle: String {
        "Resume Auto-Lock (Paused Until \(pause.until?.formatted(date: .omitted, time: .shortened) ?? ""))"
    }

    @objc func togglePause() {
        if pause.isActive() {
            pause.resume()
            log.notice("auto-lock resumed")
            record("Auto-lock resumed")
            refresh()
            checkIdle()
            return
        }
        pauseAutoLock(minutes: 60)
    }

    func pauseAutoLock(minutes: Int) {
        pause.start(duration: TimeInterval(minutes * 60))
        log.notice("auto-lock paused for \(minutes) min")
        record("Auto-lock paused for \(minutes) min")
        refresh()
        Task {
            try? await Task.sleep(for: .seconds(minutes * 60))
            tick() // ends the pause on time; a no-op if it was resumed (or restarted and not yet due)
        }
    }

    /// The pre-force notification's "Keep unlocked 15 min"; never shortens a longer pause.
    func keepUnlocked() {
        if let until = pause.until, pause.isActive(), until > Date().addingTimeInterval(15 * 60) { return }
        pauseAutoLock(minutes: 15)
    }

    func autoLock(_ trigger: AutoLockTrigger, reason: String, forceAfter delay: TimeInterval) {
        supportPromptTask?.cancel() // screen lock or idle: the user isn't there
        stopUnlock(by: reason)
        refresh()
        for vault in config.vaults { lock(vault, reason: reason, onBusy: .forceAfter(delay, trigger)) }
    }

    // MARK: Config

    /// Validates, saves, and regenerates Raycast scripts when the vault list changed. Returns the problem, if any.
    @discardableResult
    func update(_ change: (inout Config) -> Void) -> String? {
        var next = config
        change(&next)
        if let problem = next.validate() {
            alert("Can't save that", problem)
            return problem
        }
        do {
            try next.save()
        } catch {
            alert("Couldn't save \(Config.url.path)", error.localizedDescription)
            return error.localizedDescription
        }
        let old = config
        config = next
        if old.raycastScriptsDir != next.raycastScriptsDir, let oldDirectory = old.raycastDirectory {
            try? Raycast.sync([], in: oldDirectory) // removes only the scripts VaultBar wrote there
        }
        if old.vaults != next.vaults || old.raycastScriptsDir != next.raycastScriptsDir { syncScripts() }
        if old.launchAtLogin != next.launchAtLogin { applyLoginItem() }
        if old.panicHotkey != next.panicHotkey { applyPanicHotkey() }
        refresh()
        return nil
    }

    func binding<T>(_ keyPath: WritableKeyPath<Config, T>) -> Binding<T> {
        Binding(get: { self.config[keyPath: keyPath] }, set: { value in self.update { $0[keyPath: keyPath] = value } })
    }

    func syncScripts(announce: Bool = false) {
        guard let directory = config.raycastDirectory else { return }
        do {
            try Raycast.sync(config.vaults, in: directory)
            if announce { alert("Raycast scripts updated", "\(config.vaults.count * 3) scripts in \(directory.path)") }
        } catch {
            log.error("raycast scripts: \(error.localizedDescription, privacy: .public)")
            if announce { alert("Couldn't write Raycast scripts", error.localizedDescription) }
        }
    }

    /// Launch and the Settings toggle: install (or remove) the login agent, and retire the login items of older
    /// versions. The agent copy never reloads its own job; turning it off there takes effect at quit.
    @discardableResult
    private func applyLoginItem() -> Task<Void, Never> {
        // 0.1.0 used a plain login item; keeping it too would start two copies at login.
        if SMAppService.mainApp.status == .enabled {
            do { try SMAppService.mainApp.unregister() } catch {
                log.error("old login item: \(error.localizedDescription, privacy: .public)")
            }
        }
        let on = config.launchAtLogin, isAgent = isAgentInstance, executable = Bundle.main.executablePath ?? ""
        registering = true
        return Task {
            let problem = await Task.detached { () -> String? in
                if on { return isAgent ? nil : LoginAgent.install(executable: executable) }
                if !isAgent { LoginAgent.remove() }
                return nil
            }.value
            await LoginAgent.removeSMAppServiceAgent()
            loginAgentLoaded = await Task.detached { LoginAgent.isLoaded }.value
            loginAgentProblem = problem
            if let problem {
                log.error("login agent: \(problem, privacy: .public)")
            } else {
                let what = !on ? "removed" : isAgent ? "running this copy" : "installed"
                log.notice("login agent \(what, privacy: .public) (loaded: \(self.loginAgentLoaded))")
            }
            registering = false
        }
    }

    func rename(_ vault: Vault, to newName: String) -> Bool {
        let name = newName.trimmingCharacters(in: .whitespaces)
        guard name != vault.name else { return true }
        return update { config in
            if let index = config.vaults.firstIndex(of: vault) { config.vaults[index].name = name }
            if config.defaultVault == vault.name { config.defaultVault = name }
        } == nil
    }

    /// Only the config entry goes; the image file is never touched.
    func remove(_ vault: Vault) {
        update { config in
            config.vaults.removeAll { $0 == vault }
            if config.defaultVault == vault.name { config.defaultVault = config.vaults.first?.name }
        }
    }

    @discardableResult
    private func add(_ vault: Vault) -> String? {
        update { config in
            config.vaults.append(vault)
            if config.defaultVault == nil { config.defaultVault = vault.name }
        }
    }

    // MARK: Add / create

    @objc func addExisting() {
        supportPromptMakeWay()
        // Forceful: a user action (status menu, Settings), and on macOS 14+ the front app can refuse activate() (panel behind).
        NSApp.activate(ignoringOtherApps: true)
        let panel = NSOpenPanel()
        panel.message = "Choose an encrypted .sparsebundle or .dmg"
        panel.allowedContentTypes = ["sparsebundle", "dmg"].compactMap { UTType(filenameExtension: $0) }
        panel.canChooseDirectories = false
        guard panel.runModal() == .OK, let url = panel.url else { return }
        if config.vaults.contains(where: { HDIUtil.resolve($0.imagePath) == HDIUtil.resolve(url.path) }) {
            alert("Already in VaultBar", url.path)
            return
        }
        guard HDIUtil.isEncrypted(url.path) else {
            alert("Not an encrypted disk image", "\(url.lastPathComponent) isn't encrypted, so VaultBar won't manage it.")
            return
        }
        let base = url.deletingPathExtension().lastPathComponent
        var name = base
        var n = 2
        while config.vaults.contains(where: { Raycast.slug($0.name) == Raycast.slug(name) }) {
            name = "\(base) \(n)"
            n += 1
        }
        add(Vault(name: name, imagePath: NSString(string: url.path).abbreviatingWithTildeInPath))
    }

    /// Returns an error message, or nil on success.
    func createVault(name: String, volumeName: String, folder: URL, sizeGB: Int, secret: Secret) async -> String? {
        defer { secret.wipe() }
        let path = folder.appendingPathComponent("\(volumeName).sparsebundle").path
        if FileManager.default.fileExists(atPath: path) { return "\(path) already exists." }
        let result = await background {
            HDIUtil.create(imagePath: path, volumeName: volumeName, sizeGB: sizeGB, secret: secret)
        }
        guard result.ok else { return result.output.isEmpty ? "diskutil failed (\(result.status))" : result.output }
        if let problem = add(Vault(name: name, imagePath: NSString(string: path).abbreviatingWithTildeInPath)) {
            return problem
        }
        let command = "sudo mdutil -i off \"/Volumes/\(volumeName)\""
        if await ask("\(name) created",
                   "Stop Spotlight indexing it once: unlock the vault, then run in Terminal:\n\n\(command)",
                   "Copy Command", cancel: "Done") {
            NSPasteboard.general.clearContents()
            NSPasteboard.general.setString(command, forType: .string)
        }
        return nil
    }

    func chooseRaycastFolder() {
        NSApp.activate()
        let panel = NSOpenPanel()
        panel.canChooseDirectories = true
        panel.canChooseFiles = false
        panel.canCreateDirectories = true
        panel.message = "Folder for VaultBar's Raycast Script Commands (your Raycast script directory)"
        guard panel.runModal() == .OK, let url = panel.url else { return }
        update { $0.raycastScriptsDir = NSString(string: url.path).abbreviatingWithTildeInPath }
    }

    // MARK: Windows

    @objc func showAbout() {
        showWindow("about", "About VaultBar", AboutView())
    }

    func showWelcome() {
        showWindow("welcome", "Welcome", WelcomeView(
            controller: self,
            onOpenSettings: { [weak self] in self?.showSettings(); self?.windows["welcome"]?.close() }, // Settings first: no Dock blink
            onDone: { [weak self] in self?.windows["welcome"]?.close() }))
    }

    /// First launch (also the first one after updating from a version without it): shown once, never in the headless
    /// test variant. Goes through `showWindow` so `activity.uiOpen` holds the hand-off to the login-agent copy.
    private func showWelcomeOnce() {
        guard !Instance.isHeadless, !UserDefaults.standard.bool(forKey: "didShowWelcome") else { return }
        UserDefaults.standard.set(true, forKey: "didShowWelcome")
        showWelcome()
    }

    @objc private func openKoFi() {
        NSWorkspace.shared.open(AboutView.koFi)
    }

    // MARK: Ko-fi support card (UserDefaults; counting starts with the version that ships the card)

    private static let supportInstallDateKey = "supportInstallDate"
    private static let supportLocksKey = "supportVaultLocks"
    private static let supportAllLocksKey = "supportAllLocks" // every lock, auto and forced too: the receipt row
    private static let supportUnlocksKey = "supportUnlocks"
    private static let supportPromptKey = "supportPrompt"
    private static let supportAnswers: [SupportPromptState.Answer] = [.support, .snooze, .never] // menu mirror tags
    static var appVersion: String { Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "0" }

    private var supportPrompt: SupportPromptState {
        get {
            UserDefaults.standard.data(forKey: Self.supportPromptKey)
                .flatMap { try? JSONDecoder().decode(SupportPromptState.self, from: $0) } ?? SupportPromptState()
        }
        set { UserDefaults.standard.set(try? JSONEncoder().encode(newValue), forKey: Self.supportPromptKey) }
    }

    /// The success moment: the user locked a vault cleanly (never auto-lock, sleep or a forced lock). Counted, then
    /// the card gets one try ~10 s later; Lock All restarts the wait per vault, so it is one try after the last.
    private func userLocked() {
        let defaults = UserDefaults.standard
        defaults.set(defaults.integer(forKey: Self.supportLocksKey) + 1, forKey: Self.supportLocksKey)
        supportPromptTask?.cancel()
        supportPromptTask = Task {
            try? await Task.sleep(for: .seconds(10))
            guard !Task.isCancelled else { return }
            maybeShowSupportPrompt()
        }
    }

    /// One try per lock; a guard that fails drops this chance, the next lock tries again.
    private func maybeShowSupportPrompt(now: Date = Date()) {
        refresh()
        // Not now: VaultBar's own UI or work in progress, a vault (still or again) unlocked, just after the panic
        // hotkey, nobody at the desk, a call, or not settled (typing, a mouse button held, a menu open).
        guard !Instance.isHeadless, !supportPromptShowing, !feedbackCardShowing, activity.isIdle,
              !config.vaults.contains(where: { mountPoint($0) != nil }),
              !GuideWindow.isShowing, !GuideLauncher.quietForSupport(now: now),
              now.timeIntervalSince(panicAt) > 60, !screenLocked, idleSeconds() < 5, !SupportPanel.micInUse(),
              idleSeconds(.keyDown) > 2, NSEvent.pressedMouseButtons == 0,
              RunLoop.main.currentMode != .eventTracking, !SupportPanel.menuOpen(),
              !NSApp.windows.contains(where: { $0.isVisible && $0.canBecomeMain }),
              let installDate = UserDefaults.standard.object(forKey: Self.supportInstallDateKey) as? Date
        else { return }
        // Feedback card first (it asks for words, not money); the two cards stay ≥ 14 days apart.
        let locks = UserDefaults.standard.integer(forKey: Self.supportLocksKey)
        if feedbackPrompt.mayAsk(now: now, installDate: installDate, uses: locks, otherCardShownAt: supportPrompt.shownAt.max()) {
            feedbackPrompt.recordShown(now)
            return presentFeedbackCard()
        }
        if let feedbackShown = feedbackPrompt.shownAt.max(), now < feedbackShown.addingTimeInterval(14 * 86400) { return }
        if feedbackPrompt.holdsSupportAsk(now: now, appVersion: Self.appVersion) { return }
        guard supportPrompt.mayAsk(now: now, installDate: installDate, vaultLocks: locks, appVersion: Self.appVersion)
        else { return }
        supportPrompt.recordShown(now)
        presentSupportPrompt()
    }

    // MARK: Feedback card + usage data

    private static let feedbackPromptKey = "feedbackPrompt"
    private static let feedbackAnswers: [FeedbackPromptState.Answer] = [.report(.bug), .report(.feature), .notNow, .never] // menu mirror tags

    private var feedbackPrompt: FeedbackPromptState {
        get {
            UserDefaults.standard.data(forKey: Self.feedbackPromptKey)
                .flatMap { try? JSONDecoder().decode(FeedbackPromptState.self, from: $0) } ?? FeedbackPromptState()
        }
        set { UserDefaults.standard.set(try? JSONEncoder().encode(newValue), forKey: Self.feedbackPromptKey) }
    }

    /// Wires the kit: the report form (what it attaches), the relay, the daily usage report. Called once at launch.
    private func setUpFeedback() {
        FeedbackWindow.app = FeedbackApp(
            name: "VaultBar", slug: "vaultbar", repo: "roypadina/VaultBar",
            diagnostics: { [weak self] in
                guard let self else { return [] }
                return ["Launch at login: \(config.launchAtLogin ? "on" : "off")",
                        "Login agent: \(loginAgentLoaded ? "loaded" : "not loaded")",
                        "Vaults: \(config.vaults.count)"]
            },
            present: { [weak self] window in
                guard let self else { return }
                feedbackWindow = window
                vaultPanel.close()
                supportPromptTask?.cancel()
                if supportPromptShowing { SupportPanel.respond(.snooze); SupportPanel.close() } // not the feedback card: it may be what opened this
                AccessoryWindows.shared.show(window)
            },
            supporterNote: "Tipped on Ko-fi? Add your Ko-fi name and your request goes to the front of my queue.",
            onBugSent: { [weak self] in self?.feedbackPrompt.recordBugSent(now: Date(), appVersion: Self.appVersion) })
        UsageData.slug = "vaultbar"
        UsageData.endpoint = { FeedbackWindow.app.endpoint }
        if Instance.isHeadless { UsageData.blocked = true }
        UsageData.start()
    }

    @objc private func reportBug() { FeedbackWindow.show(.bug) }
    @objc private func requestFeature() { FeedbackWindow.show(.feature) }
    @objc private func previewFeedbackCard() { presentFeedbackCard(record: false) } // hold ⌥; never recorded

    /// `record: false` = the ⌥ menu preview: the real card, but the ask bookkeeping stays untouched.
    private func presentFeedbackCard(record: Bool = true) {
        guard !feedbackCardShowing, !supportPromptShowing else { return }
        feedbackCardShowing = true
        FeedbackCardPanel.show(appName: "VaultBar", accent: Theme.feedback, onAccent: Theme.onSignal,
                               hasRelay: !FeedbackWindow.app.endpoint.isEmpty,
                               giveUp: { [weak self] in (self?.idleSeconds() ?? 0) > 120 || SupportPanel.micInUse() },
                               onAnswer: { [weak self] answer in self?.answerFeedbackCard(answer, record: record) },
                               onClosed: { [weak self] in self?.feedbackCardShowing = false })
    }

    private func answerFeedbackCard(_ answer: FeedbackPromptState.Answer, record: Bool) {
        if case .report(let kind) = answer { FeedbackWindow.show(kind) }
        guard record else { return }
        let name = switch answer { case .report: "feedbackCard_report"; case .notNow: "feedbackCard_notNow"; case .never: "feedbackCard_never" }
        UsageData.count(name)
        feedbackPrompt.record(answer, now: Date())
    }

    @objc private func answerFeedbackMenu(_ sender: NSMenuItem) {
        FeedbackCardPanel.answer(Self.feedbackAnswers[sender.tag])
    }

    /// Which usage counter a lock feeds: auto-lock (sleep, screen lock, idle), the panic hotkey, or the user's own.
    static func lockCounter(_ reason: String) -> String {
        switch reason {
        case "panic hotkey": "panicLocks"
        case "sleep", "screen lock": "autoLocks"
        default: reason.hasPrefix("idle") ? "autoLocks" : "locks"
        }
    }

    /// Settings snapshot for the daily usage report: booleans, enums and buckets only. Never vault names, paths,
    /// mount folders or the Raycast scripts folder.
    func usageSettings() -> [String: String] {
        let c = config
        return [
            "vaults": UsageData.bucket(c.vaults.count),
            "autoLockSleep": String(c.autoLock.onSleep),
            "autoLockScreen": String(c.autoLock.onScreenLock),
            "autoLockIdle": c.autoLock.idleMinutes == 0 ? "off" : c.autoLock.idleMinutes == 15 ? "default" : "custom",
            "panicHotkey": c.panicHotkey == "off" ? "off" : "on",
            "panicForces": String(c.panicForces),
            "launchAtLogin": String(c.launchAtLogin),
            "openAfterUnlock": String(c.openAfterUnlock),
            "iconClick": c.iconClick.rawValue,
            "raycastScripts": String(c.raycastScriptsDir != nil),
            "readOnlyVaults": UsageData.bucket(c.vaults.filter(\.isReadOnly).count),
            "hiddenVaults": UsageData.bucket(c.vaults.filter(\.isHidden).count),
            "privateMountFolders": UsageData.bucket(c.vaults.filter { $0.mountPoint != nil }.count),
            // Which preset by position, never the keys.
            "panicPreset": PanicHotkey.presets.firstIndex { $0.id == c.panicHotkey }.map { "preset\($0 + 1)" } ?? "off",
            "defaultVault": String(c.defaultVault != nil),
        ]
    }

    /// The ⌥ menu preview: shows the real card but never touches the ask bookkeeping.
    @objc private func previewSupportPrompt() { presentSupportPrompt(record: false) }

    private func presentSupportPrompt(record: Bool = true) {
        guard !supportPromptShowing else { return }
        supportPromptShowing = true
        let defaults = UserDefaults.standard
        SupportPanel.show(vaultLocks: defaults.integer(forKey: Self.supportAllLocksKey),
                          unlocks: defaults.integer(forKey: Self.supportUnlocksKey),
                          since: defaults.object(forKey: Self.supportInstallDateKey) as? Date,
                          statusItemWindow: statusItem?.button?.window,
                          onAnswer: { [weak self] answer in self?.answerSupportPrompt(answer, record: record) },
                          onClosed: { [weak self] in self?.supportPromptShowing = false })
    }

    private func answerSupportPrompt(_ answer: SupportPromptState.Answer, record: Bool) {
        if answer == .support { openKoFi() }
        guard record else { return }
        let name = switch answer { case .support: "supportCard_tip"; case .snooze: "supportCard_snooze"; case .never: "supportCard_never" }
        UsageData.count(name)
        supportPrompt.record(answer, now: Date(), appVersion: Self.appVersion)
    }

    @objc private func answerSupportMenu(_ sender: NSMenuItem) {
        SupportPanel.respond(Self.supportAnswers[sender.tag])
        SupportPanel.close()
    }

    /// VaultBar's own UI (unlock prompt, a window, a dialog) comes first: the panel closes, a pending try is dropped, and a card still
    /// unanswered counts as "Ask me in 2 weeks".
    func supportPromptMakeWay() {
        vaultPanel.close()
        supportPromptTask?.cancel()
        if supportPromptShowing {
            SupportPanel.respond(.snooze)
            SupportPanel.close()
        }
        if feedbackCardShowing { FeedbackCardPanel.answer(.notNow) }
    }

    @objc func showHistory() {
        showWindow("history", "History", HistoryView(controller: self))
    }

    func showChangePassword(_ vault: Vault) {
        refresh()
        guard mountPoint(vault) == nil else { return alert("Lock \(vault.name) first", "The password can only be changed while the vault is locked.") }
        showWindow("password", "Change Password — \(vault.name)",
                   ChangePasswordView(controller: self, vault: vault) { [weak self] in self?.windows["password"]?.close() })
    }

    /// `diskutil image chpass`, then proves the new password opens the image (read-only, hidden, at a temporary
    /// private folder, locked again at once). Returns an error message, or nil on success.
    func changePassword(_ vault: Vault, old: Secret, new: Secret) async -> String? {
        defer { old.wipe(); new.wipe() }
        refresh()
        guard mountPoint(vault) == nil else { return "Lock \(vault.name) first." }
        let path = vault.expandedPath
        let result = await background { HDIUtil.changePassword(path, old: old, new: new) }
        guard result.ok else {
            return "The password wasn't changed. Check the current password.\n\n\(result.output)"
        }
        let folder = NSTemporaryDirectory() + "vaultbar-check-\(UUID().uuidString)"
        if let problem = MountFolder.prepare(folder) { return "The password was changed, but couldn't be checked: \(problem)" }
        let check = await background { HDIUtil.attach(path, mountPoint: folder, hidden: true, readOnly: true, secret: new) }
        if check.ok { _ = await background { HDIUtil.detach(folder, force: true) } }
        MountFolder.remove(folder)
        refresh()
        guard check.ok else {
            return "diskutil reported success, but the new password doesn't open \(vault.name). Try the old one.\n\n\(check.output)"
        }
        log.notice("password changed: \(vault.name, privacy: .public)")
        record("Changed the password of \(vault.name)")
        return nil
    }

    /// Settings: a binding to one vault's field, saved through `update`.
    func binding<T>(_ vault: Vault, _ keyPath: WritableKeyPath<Vault, T>) -> Binding<T> {
        Binding(get: { self.config.vaults.first { $0.name == vault.name }?[keyPath: keyPath] ?? vault[keyPath: keyPath] },
                set: { value in self.update { config in
                    if let index = config.vaults.firstIndex(where: { $0.name == vault.name }) { config.vaults[index][keyPath: keyPath] = value }
                } })
    }

    func chooseMountFolder(_ vault: Vault) {
        NSApp.activate()
        let panel = NSOpenPanel()
        panel.canChooseDirectories = true
        panel.canChooseFiles = false
        panel.canCreateDirectories = true
        panel.message = "Choose where \(vault.name)'s private mount folder goes. VaultBar mounts it at <this folder>/\(vault.name), creating it on unlock and removing it on lock."
        guard panel.runModal() == .OK, let url = panel.url else { return }
        let folder = NSString(string: url.appendingPathComponent(vault.name).path).abbreviatingWithTildeInPath
        update { config in
            if let index = config.vaults.firstIndex(where: { $0.name == vault.name }) { config.vaults[index].mountPoint = folder }
        }
    }

    @objc func showSettings() {
        showWindow("settings") { SettingsRoot.window(controller: self) }
    }

    @objc func newVault() {
        showWindow("new", "New Vault", NewVaultView(controller: self) { [weak self] in self?.windows["new"]?.close() })
    }

    private func showWindow(_ id: String, _ title: String, _ view: some View) {
        showWindow(id) {
            let window = NSWindow(contentViewController: NSHostingController(rootView: view))
            window.title = title
            window.styleMask = [.titled, .closable] // fit to content
            window.isReleasedWhenClosed = false
            window.center()
            return window
        }
    }

    private func showWindow(_ id: String, make: () -> NSWindow) {
        supportPromptMakeWay()
        if let window = windows[id] { // membership, not isVisible: ⌘H hides open windows
            AccessoryWindows.shared.show(window)
            return
        }
        let window = make()
        windows[id] = window
        if id == "welcome" { UsageData.holdUntilClosed(window) }
        if id == "settings" { UsageData.count("settingsOpened") }  // a new window, not a re-focus
        // Release the window on close, so a closed one doesn't keep its view alive.
        Task { [weak self] in
            for await _ in NotificationCenter.default.notifications(named: NSWindow.willCloseNotification, object: window) { break }
            if self?.windows[id] === window { self?.windows[id] = nil }
        }
        AccessoryWindows.shared.show(window)
    }

    /// The main menu shows while a window is open (see `AccessoryWindows`); it also routes ⌘V etc. to text fields.
    private func installMainMenu() {
        let app = NSMenu(title: "VaultBar")
        app.addItem(menuItem("About VaultBar", #selector(showAbout)))
        app.addItem(.separator())
        app.addItem(menuItem("Settings…", #selector(showSettings), key: ","))
        app.addItem(.separator())
        app.addItem(menuItem("Hide VaultBar", #selector(NSApplication.hide(_:)), key: "h", target: NSApp))
        app.addItem(menuItem("Quit VaultBar", #selector(NSApplication.terminate(_:)), key: "q", target: NSApp))
        let edit = NSMenu(title: "Edit")
        edit.addItem(withTitle: "Cut", action: #selector(NSText.cut(_:)), keyEquivalent: "x")
        edit.addItem(withTitle: "Copy", action: #selector(NSText.copy(_:)), keyEquivalent: "c")
        edit.addItem(withTitle: "Paste", action: #selector(NSText.paste(_:)), keyEquivalent: "v")
        edit.addItem(withTitle: "Select All", action: #selector(NSText.selectAll(_:)), keyEquivalent: "a")
        let window = NSMenu(title: "Window")
        window.addItem(withTitle: "Minimize", action: #selector(NSWindow.performMiniaturize(_:)), keyEquivalent: "m")
        window.addItem(withTitle: "Close", action: #selector(NSWindow.performClose(_:)), keyEquivalent: "w")
        let main = NSMenu()
        for submenu in [app, edit, window] {
            let item = NSMenuItem()
            item.submenu = submenu
            main.addItem(item)
        }
        NSApp.mainMenu = main
        NSApp.windowsMenu = window
    }

    // MARK: Alerts

    /// Shown on the next run-loop turn, so a caller inside a task holds nothing up.
    func alert(_ title: String, _ text: String) {
        fromRunLoop { self.alertNow(title, text) }
    }

    private func alertNow(_ title: String, _ text: String) {
        supportPromptMakeWay()
        NSApp.activate()
        let alert = NSAlert()
        alert.messageText = title
        alert.informativeText = text
        alert.runModal()
    }

    func confirm(_ title: String, _ text: String, _ ok: String, cancel: String = "Cancel") -> Bool {
        supportPromptMakeWay()
        NSApp.activate()
        let alert = NSAlert()
        alert.messageText = title
        alert.informativeText = text
        alert.addButton(withTitle: ok)
        alert.addButton(withTitle: cancel)
        return alert.runModal() == .alertFirstButtonReturn
    }
}

extension AppController {
    /// Runs blocking hdiutil/diskutil work off the main thread, counted in `inFlight` so a hand-off waits for it.
    func background<T: Sendable>(_ work: @escaping @Sendable () -> T) async -> T {
        inFlight += 1
        defer { inFlight -= 1 }
        return await Task.detached(operation: work).value
    }
}
