import AppKit
import PadinaDesignSystem
import SwiftUI
import VaultBarCore

/// The panel's words and order, apart from its view so they can be tested.
enum VaultPanelText {
    static func sentence(vaults: Int, unlocked: Int, missing: Int = 0) -> String {
        if vaults == 0 { return "No vaults yet" }
        if unlocked > 0 { return unlocked == 1 ? "1 vault is unlocked" : "\(unlocked) vaults are unlocked" }
        if missing > 0 {
            if vaults == 1 { return "Your vault is missing" }
            if missing == vaults { return "All vaults are missing" }
            return missing == 1 ? "1 vault is missing" : "\(missing) vaults are missing"
        }
        return vaults == 1 ? "Your vault is locked" : "All vaults are locked"
    }

    /// When the vaults lock by themselves: "Locks on sleep, screen lock, 15 min idle".
    static func autoLock(_ settings: AutoLock) -> String {
        let when = [settings.onSleep ? "sleep" : nil, settings.onScreenLock ? "screen lock" : nil,
                    settings.idleMinutes > 0 ? "\(settings.idleMinutes) min idle" : nil].compactMap { $0 }
        return when.isEmpty ? "Auto-lock is off" : "Locks on " + when.joined(separator: ", ")
    }

    static func paused(until: Date, _ settings: AutoLock) -> String {
        "Auto-lock is paused until \(until.formatted(date: .omitted, time: .shortened))." + (settings.onSleep ? " Sleep still locks." : "")
    }

    /// Why a vault is missing and what to do about it.
    static func whyMissing(_ vault: Vault) -> String {
        "The vault file is not at \(vault.imagePath): put it back, or connect the disk or cloud folder it is on."
    }

    static func row(_ vault: Vault, mount: Mount?, isDefault: Bool, missing: Bool = false) -> PDRowContent {
        if missing, mount == nil {
            var row = PDRowContent(vault.name, role: .fix, kind: PDKind("Vault", icon: "questionmark.folder.fill"))
            row.stateSentence = "Missing"
            row.pills = [PDPill("Missing", symbol: "questionmark.folder.fill", role: .fix)]
            if isDefault { row.pills.append(PDPill("Default", symbol: "star.fill", role: .quiet)) }
            row.spoken = [vault.name, isDefault ? "default vault" : nil, "missing"].compactMap { $0 }.joined(separator: ", ")
            return row
        }
        let readOnly = mount?.readOnly ?? vault.isReadOnly
        var row = PDRowContent(vault.name, role: mount != nil ? .turn : .quiet,
                               kind: PDKind("Vault", icon: mount != nil ? "lock.open.fill" : "lock.fill"))
        row.strong = mount != nil
        row.stateSentence = mount != nil ? "Unlocked" : "Locked"
        row.pills = [mount != nil ? PDPill("Unlocked", symbol: "lock.open.fill", role: .turn) : PDPill("Locked", symbol: "lock.fill", role: .quiet)]
        if readOnly { row.pills.append(PDPill("Read-only", symbol: "lock.doc", role: .quiet)) }
        if isDefault { row.pills.append(PDPill("Default", symbol: "star.fill", role: .quiet)) }
        row.spoken = [vault.name, isDefault ? "default vault" : nil, mount != nil ? "unlocked" : "locked",
                      readOnly ? (mount != nil ? "read-only" : "opens read-only") : nil].compactMap { $0 }.joined(separator: ", ")
        return row
    }
}

/// What a left click on the menu bar icon opens: how the vaults stand, a card per vault with its buttons, and the ways out.
/// The ⋯ menu is the icon's right-click menu, with every command.
struct VaultPanelView: View {
    static let width: CGFloat = 400

    @ObservedObject var controller: AppController
    /// The screen's room under the menu bar.
    var room: CGFloat = 660
    let perform: (VaultAction, Vault) -> Void
    @State private var scroll = PDScroll()
    /// The banner's height under the header, while the list scrolls.
    @State private var barHeight: CGFloat = 0
    /// The card the arrow keys are on; nil until one is pressed: the default vault. It has the filled button, which Return presses.
    @State private var cursor: String?
    @FocusState private var focused: Bool
    private let theme = Theme.look

    private var vaults: [Vault] { controller.config.vaults }
    private var anyUnlocked: Bool { vaults.contains { controller.mounted.mount(of: $0) != nil } }
    private var current: String? { cursor ?? controller.config.vault(named: nil)?.name ?? vaults.first?.name }
    /// Header, banner, last line and footer take about 260 pt, a card 108.
    private var fits: Bool { 260 + CGFloat(vaults.count) * 108 + CGFloat(controller.missing.count) * 40 <= room }

    var body: some View {
        VStack(spacing: 0) {
            if fits {
                header
                bar
                list
            } else {
                ZStack(alignment: .top) {
                    scrollingList
                    VStack(spacing: 0) {
                        header
                        bar.background(theme.window)
                            .background(GeometryReader { g in Color.clear.onAppear { barHeight = g.size.height }.onChange(of: g.size.height) { barHeight = $1 } })
                    }
                }
            }
            footer
        }
        .frame(width: Self.width, height: fits ? nil : room)
        .focusable(interactions: .edit).focusEffectDisabled().focused($focused)
        .onKeyPress(keys: [.upArrow, .downArrow], phases: [.down, .repeat]) { press in
            guard let at = vaults.firstIndex(where: { $0.name == current }) else { return .ignored }
            cursor = vaults[min(max(at + (press.key == .upArrow ? -1 : 1), 0), vaults.count - 1)].name
            return .handled
        }
        .onAppear { focused = true }
        .fontDesign(.rounded).tint(theme.accent).foregroundStyle(theme.ink)
        .background(theme.window)
        .environment(\.pdTheme, theme).environment(\.pdFloats, .system)
    }

    // MARK: header

    private var header: some View {
        let unlocked = vaults.filter { controller.mounted.mount(of: $0) != nil }.count
        let missing = controller.missing.count
        var counts = [PDCount(.turn, unlocked, words: "unlocked"), PDCount(.quiet, vaults.count - unlocked - missing, words: "locked")]
        if missing > 0 { counts.append(PDCount(.fix, missing, words: "missing")) }
        return PDHeader(VaultPanelText.sentence(vaults: vaults.count, unlocked: unlocked, missing: missing), counts: counts,
                        status: PDStatus(VaultPanelText.autoLock(controller.config.autoLock)), scroll: fits ? nil : scroll) {
            Text(verbatim: "VaultBar").font(PDType.heading).foregroundStyle(theme.accent)
        } more: {
            PDMenuButton { controller.makeMenu() } label: {
                Image(systemName: "ellipsis.circle").font(.system(size: 16, weight: .semibold)).foregroundStyle(theme.accent).accessibilityLabel("More")
            }
            .pdTip("More: New Vault, Add Existing Vault, Guide, Quit")
        }
    }

    @ViewBuilder private var bar: some View {
        if let until = controller.pause.until, controller.pause.isActive() {
            PDBanner(VaultPanelText.paused(until: until, controller.config.autoLock), symbol: "pause.circle.fill", role: .waiting) {
                Button("Resume") { controller.togglePause() }.pdButton(tip: "Lock on idle and screen lock again")
            }
            .padding(.horizontal, PDSpace.edge).padding(.top, 10)
        }
    }

    // MARK: vaults

    private var list: some View {
        VStack(alignment: .leading, spacing: PDSpace.gap) {
            if vaults.isEmpty {
                PDEmpty("Add your first vault", text: "Make a new encrypted vault, or add an encrypted disk image you already have.", icon: "lock.fill", role: .news) {
                    HStack(spacing: PDSpace.gap) {
                        Button("New Vault…") { controller.newVault() }.keyboardShortcut(.defaultAction).pdButton(.filled, tip: "Make an encrypted disk image (↩)")
                        Button("Add Existing Vault…") { controller.addExisting() }.pdButton(tip: "Choose an encrypted .sparsebundle or .dmg")
                    }
                }
            }
            ForEach(vaults, id: \.name) { card($0).id($0.name) }
            if let last = controller.history.last {
                Text(verbatim: "Last: \(last.text), \(last.date.formatted(date: .omitted, time: .shortened))")
                    .font(PDType.meta).foregroundStyle(theme.secondaryInk).lineLimit(2).fixedSize(horizontal: false, vertical: true)
                    .padding(.horizontal, 4).padding(.top, 2)
            }
        }
        .padding(.horizontal, PDSpace.card).padding(.vertical, 12)
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var scrollingList: some View {
        ScrollViewReader { proxy in
            ScrollView { list.pdScrolls(scroll, bar: barHeight) }
                .pdUnderHeader(bar: barHeight)
                .onChange(of: cursor) { if let cursor { proxy.scrollTo(cursor) } }
        }
    }

    private func card(_ vault: Vault) -> some View {
        let mount = controller.mounted.mount(of: vault), isCurrent = vault.name == current
        let gone = mount == nil && controller.missing.contains(vault.name)
        return VStack(alignment: .leading, spacing: 0) {
            PDListRow(VaultPanelText.row(vault, mount: mount, isDefault: vault.name == controller.config.defaultVault, missing: gone), titleLines: 2)
            if gone {
                Text(verbatim: VaultPanelText.whyMissing(vault)).font(PDType.meta).foregroundStyle(theme.secondaryInk)
                    .fixedSize(horizontal: false, vertical: true).padding(.leading, 50).padding([.trailing, .bottom], PDSpace.inner)
            }
            HStack(spacing: PDSpace.gap) {
                if gone { // nothing to unlock, so no button for Return either
                    if controller.folder(of: vault) != nil {
                        Button("Show in Finder") { controller.showFolder(vault) }
                            .pdButton(tip: "Show the folder its file should be in")
                            .accessibilityLabel("Show the folder of \(vault.name) in Finder")
                    }
                } else if mount != nil {
                    main("Lock", symbol: "lock.fill", .lock, vault, isCurrent: isCurrent, spoken: "Lock \(vault.name)",
                         tip: "Eject it. Opening it again needs the password")
                    open("Open in Finder", vault, isCurrent: isCurrent, spoken: "Open \(vault.name) in Finder", tip: "Show what is in it")
                } else {
                    main("Unlock…", symbol: "lock.open.fill", .unlock, vault, isCurrent: isCurrent,
                         spoken: "Unlock \(vault.name)\(vault.isReadOnly ? " read-only" : "")", tip: "Ask for the password, then unlock")
                    if !controller.config.openAfterUnlock { // else Unlock… opens it too
                        open("Unlock & Open…", vault, isCurrent: isCurrent, spoken: "Unlock \(vault.name) and open it", tip: "Unlock, then show it in Finder")
                    }
                }
            }
            .padding(.leading, 50).padding([.trailing, .bottom], PDSpace.inner)
        }
        .pdCard().pdSelected(cursor == vault.name)
        .accessibilityElement(children: .contain)
    }

    /// The vault's next step. Return presses the current card's.
    private func main(_ title: String, symbol: String, _ action: VaultAction, _ vault: Vault, isCurrent: Bool, spoken: String, tip: String) -> some View {
        Button(title, systemImage: symbol) { perform(action, vault) }
            .keyboardShortcut(isCurrent ? .defaultAction : nil)
            .pdButton(isCurrent ? .filled : .tinted, tip: tip + (isCurrent ? " (↩)" : "")).accessibilityLabel(spoken)
    }

    private func open(_ title: String, _ vault: Vault, isCurrent: Bool, spoken: String, tip: String) -> some View {
        Button(title) { perform(.open, vault) }
            .keyboardShortcut(isCurrent ? KeyboardShortcut("o") : nil)
            .pdButton(tip: tip + (isCurrent ? " (⌘O)" : "")).accessibilityLabel(spoken)
    }

    // MARK: footer

    private var footer: some View {
        HStack(spacing: PDSpace.gap) {
            Button("History") { controller.showHistory() }.pdButton(tip: "The last 50 locks and unlocks")
            Button("Settings") { controller.showSettings() }.keyboardShortcut(",").pdButton(tip: "Open Settings (⌘,)")
            Spacer(minLength: 4)
            if !vaults.isEmpty {
                if !controller.pause.isActive() {
                    Button("Pause Auto-Lock") { controller.togglePause() }.pdButton(tip: "No lock on idle or screen lock for 1 hour")
                }
                Button("Lock All") { controller.panelLockAll() }.pdButton(tip: "Lock every unlocked vault").disabled(!anyUnlocked)
            }
        }
        .padding(.horizontal, PDSpace.edge).padding(.vertical, 9)
        .overlay(alignment: .top) { Rectangle().fill(theme.stroke).frame(height: 1) }
    }
}

/// The popover under the menu bar icon. A click anywhere else, Escape, another app or any VaultBar window closes it.
@MainActor
final class VaultPopover: NSObject, NSPopoverDelegate {
    private unowned let controller: AppController
    private let popover = NSPopover()
    /// False from the moment it starts to close, so a second click on a card's button can't act twice.
    private(set) var isOpen = false
    private var closedAt = Date.distantPast
    private var monitors: [Any] = []
    private var observers: [NSObjectProtocol] = []

    init(controller: AppController) {
        self.controller = controller
        super.init()
        popover.behavior = .transient
        popover.delegate = self
    }

    func close() {
        guard isOpen else { return }
        isOpen = false
        popover.close() // not performClose: that one may refuse
    }

    /// The panel is open, or the press on the icon has just closed it (`.transient`): the release must do nothing more.
    var closesOnThisClick: Bool { isOpen || Date().timeIntervalSince(closedAt) <= 0.3 }

    func toggle(under button: NSStatusBarButton) {
        if closesOnThisClick { close() } else { open(under: button) }
    }

    func open(under button: NSStatusBarButton) {
        guard !isOpen else { return }
        controller.refresh()
        let height = (button.window?.screen ?? NSScreen.main)?.visibleFrame.height ?? 700
        let host = NSHostingController(rootView: VaultPanelView(controller: controller, room: min(660, height - 40)) { [unowned controller] in controller.panelPerform($0, on: $1) })
        host.sizingOptions = .preferredContentSize
        popover.contentViewController = host
        isOpen = true
        // A user click. Forceful: on macOS 14+ the front app can refuse activate(), and then the keys don't reach the panel.
        NSApp.activate(ignoringOtherApps: true)
        popover.show(relativeTo: button.bounds, of: button, preferredEdge: .minY)
        makeKey()
        watch()
    }

    private func makeKey() {
        guard isOpen, let window = popover.contentViewController?.view.window, !window.isKeyWindow else { return }
        window.makeKey()
    }

    /// `.transient` alone misses clicks in other apps and Escape without a focused view.
    private func watch() {
        guard monitors.isEmpty else { return }
        if let global = NSEvent.addGlobalMonitorForEvents(matching: [.leftMouseDown, .rightMouseDown, .otherMouseDown], handler: { [weak self] _ in
            MainActor.assumeIsolated { self?.close() }
        }) { monitors.append(global) }
        if let local = NSEvent.addLocalMonitorForEvents(matching: .keyDown, handler: { [weak self] event in
            guard event.keyCode == 53, let self, isOpen else { return event } // 53 = Escape
            close()
            return nil
        }) { monitors.append(local) }
        let center = NotificationCenter.default
        observers = [
            center.addObserver(forName: NSApplication.didResignActiveNotification, object: nil, queue: .main) { [weak self] _ in
                MainActor.assumeIsolated { self?.close() }
            },
            // Activation lands after show(): key the panel then, or the first click only makes it key.
            center.addObserver(forName: NSApplication.didBecomeActiveNotification, object: nil, queue: .main) { [weak self] _ in
                MainActor.assumeIsolated { self?.makeKey() }
            },
        ]
    }

    func popoverDidShow(_ notification: Notification) { makeKey() }

    func popoverWillClose(_ notification: Notification) {
        isOpen = false
        closedAt = Date()
    }

    /// A closed popover drops its view, so it stops redrawing on every refresh.
    func popoverDidClose(_ notification: Notification) {
        guard !isOpen else { return }
        popover.contentViewController = nil
        monitors.forEach(NSEvent.removeMonitor)
        monitors = []
        observers.forEach(NotificationCenter.default.removeObserver)
        observers = []
    }
}
