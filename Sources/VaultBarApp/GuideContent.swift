import AppKit
import SwiftUI

/// The app's side of the guide kit (GuideState.swift + GuideWindow.swift are vendored and identical everywhere): the
/// adapter, the pages and their pictures. A change users can see updates this file in the same change: a `news` page
/// stamped NEXT (or, for a feature that has one, an updated stamp of NEXT plus a changed line), every `tour` page
/// that describes it, and the CHANGELOG.
@MainActor
enum GuideApp {
    static let name = "VaultBar"
    /// The app's site page, else its GitHub releases.
    static let releaseNotes = URL(string: "https://apps.roypadina.synology.me/apps/vaultbar/")!
    /// Marketing version (CFBundleShortVersionString).
    static var version: String { AppController.appVersion }
    /// Other windows the guide waits for: Welcome, the Ko-fi card, the password prompt, the status menu, an alert or sheet.
    static var isBusy: Bool { (NSApp.delegate as? AppController)?.guideBusy ?? false }
    /// Like every other VaultBar window: Dock icon while open, brought to the front.
    static func present(_ window: NSWindow) {
        AccessoryWindows.shared.show(window)
    }

    /// A release with Added/Changed entries that deliberately gets no What's New page: set to that version.
    static let reviewedFor = "0.7.1"

    static let tour: [GuidePage] = [
        GuidePage(tour: "menu-bar", introduced: "0.6.0",
                  title: "VaultBar lives in the menu bar",
                  text: "Click the notebook icon to unlock or lock your default vault. Right-click or Control-click it for every vault, Settings… and VaultBar Guide, which opens this guide again.",
                  picture: "The menu bar notebook icon with its menu open: the Work vault, Lock All, Settings… and VaultBar Guide.", art: .menuBar),
        GuidePage(tour: "add-vault", introduced: "0.6.0",
                  title: "Create a vault or add one you have",
                  text: "New Vault… makes an encrypted disk image and warns about weak passwords and folders that sync to a cloud. Add Existing Vault… adds an encrypted .sparsebundle or .dmg you already have.",
                  picture: "The New Vault window for a vault named Photos, with a reminder to save the password first.", art: .newVault),
        GuidePage(tour: "unlock", introduced: "0.6.0",
                  title: "You type the password every time",
                  text: "Unlock… asks for the vault's password in a small window and never stores it: no Keychain, no clipboard. Read & Write or Read-Only picks the mode before you press Return; ⌘R switches it.",
                  picture: "The unlock window for the Work vault in Read & Write mode, with the password typed.", art: .unlock),
        GuidePage(tour: "auto-lock", introduced: "0.6.0",
                  title: "It locks itself",
                  text: "By default your vaults lock on sleep, when the screen locks and after 15 idle minutes; change it in Settings. Pause Auto-Lock for 1 Hour in the menu keeps them open for a long job; sleep still locks.",
                  picture: "Settings, Auto-lock: lock on sleep, when the screen locks and after 15 idle minutes.", art: .autoLock),
        GuidePage(tour: "panic", introduced: "0.6.0",
                  title: "Lock every vault at once",
                  text: "The panic hotkey, ⌃⌥⌘L unless you pick another in Settings, locks every vault from any app, busy ones too unless you turn off Force busy vaults. ⌥-click the menu bar icon to lock all without forcing.",
                  picture: "Settings, Panic lock: the hotkey Control-Option-Command-L and Force busy vaults on.", art: .panic),
        GuidePage(tour: "vault-options", introduced: "0.6.0",
                  title: "Each vault has its own options",
                  text: "In Settings, a vault can unlock Read-only, stay Hidden from Finder or mount at a Private Folder… that exists only while it is unlocked. The star makes it the default vault.",
                  picture: "The Work vault in Settings: default star, Hidden from Finder on and a private mount folder.", art: .vaultOptions),
        GuidePage(tour: "scripts", introduced: "0.6.0",
                  title: "Links, scripts and the command line",
                  text: "The vaultbar command, vaultbar:// links and Raycast Script Commands unlock, lock and open your vaults too. The password is still typed in VaultBar's own window.",
                  picture: "A terminal running vaultbar unlock Work and vaultbar lock --all, and an Unlock Work Raycast command.", art: .scripts)
    ]

    /// What's New pages, one per feature worth showing after an update. The adoption release starts with the
    /// standard page that points existing users at the tour.
    static let news: [GuidePage] = [
        GuidePage(news: "guide", introduced: "0.6.0",
                  title: "New: the VaultBar Guide",
                  text: "A short guide walks through unlocking, auto-lock, the panic hotkey, vault options and scripting. Open it any time from VaultBar Guide in the menu bar menu, in About or in Settings.",
                  picture: "The first page of the VaultBar Guide.", art: .menuBar, guide: "menu-bar"),
        GuidePage(news: "fixes", introduced: "0.7.1",
                  title: "Fixes in this update",
                  text: "If VaultBar quits or your Mac shuts down while the Ko-fi card is open, the card now waits two weeks before it can come back.",
                  picture: "The menu bar notebook icon with its menu open: the Work vault, Lock All, Settings… and VaultBar Guide.", art: .menuBar)
    ]
}

/// One picture per page; a What's New page adds its case here and its view in `GuidePicture`.
enum GuideArt: CaseIterable { case menuBar, newVault, unlock, autoLock, panic, vaultOptions, scripts }

/// One page's picture: a drawn copy of VaultBar's menu, prompt or Settings rows with the app's real labels and made-up
/// vaults (Work, Photos). Never the user's config or mounted volumes, inert, fits 512 × 250.
struct GuidePicture: View {
    let art: GuideArt

    var body: some View {
        switch art {
        case .menuBar: menuBar
        case .newVault: newVault
        case .unlock: unlock
        case .autoLock: autoLock
        case .panic: panic
        case .vaultOptions: vaultOptions
        case .scripts: scripts
        }
    }

    // MARK: pictures

    private var menuBar: some View {
        VStack(alignment: .trailing, spacing: 4) {
            HStack(spacing: 14) {
                Image(systemName: "wifi")
                notebook
                    .padding(.horizontal, 5).padding(.vertical, 2)
                    .background(.quaternary, in: RoundedRectangle(cornerRadius: 4))
                Text("Mon 9:41")
            }
            .font(.system(size: 13))
            .padding(.horizontal, 12).frame(height: 24)
            .frame(maxWidth: .infinity, alignment: .trailing)
            .background(.bar)
            VStack(alignment: .leading, spacing: 0) {
                menuRow("Work (default) — Locked", symbol: "lock.fill", dim: true)
                menuRow("Unlock…", indent: true)
                menuRow("Unlock & Open…", indent: true)
                menuDivider
                menuRow("Lock All", dim: true)
                menuRow("Pause Auto-Lock for 1 Hour")
                menuRow("History")
                menuDivider
                menuRow("Check for Updates…")
                menuRow("New Vault…")
                menuRow("Add Existing Vault…")
                menuRow("Settings…", key: "⌘,")
                menuDivider
                menuRow("About VaultBar")
                menuRow("VaultBar Guide", highlighted: true)
            }
            .padding(5)
            .frame(width: 250)
            .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 8))
            .overlay(RoundedRectangle(cornerRadius: 8).strokeBorder(.separator))
            .padding(.trailing, 60)
        }
        .padding(.top, 8)
        .frame(maxHeight: .infinity, alignment: .top)
    }

    /// The real menu bar icon when the bundle carries it, else a stand-in symbol.
    private var notebook: some View {
        Group {
            if let image = NSImage(named: "menubar-locked") {
                Image(nsImage: image).renderingMode(.template)
            } else {
                Image(systemName: "book.closed")
            }
        }
    }

    private var menuDivider: some View { Divider().padding(.vertical, 3) }

    private func menuRow(_ title: String, symbol: String? = nil, key: String? = nil, indent: Bool = false, dim: Bool = false,
                         highlighted: Bool = false) -> some View {
        HStack(spacing: 5) {
            if let symbol { Image(systemName: symbol).font(.system(size: 10)) }
            Text(title)
            Spacer()
            if let key { Text(key).foregroundStyle(highlighted ? AnyShapeStyle(.white) : AnyShapeStyle(.secondary)) }
        }
        .foregroundStyle(highlighted ? AnyShapeStyle(.white) : dim ? AnyShapeStyle(.secondary) : AnyShapeStyle(.primary))
        .font(.system(size: 12))
        .padding(.leading, indent ? 14 : 0)  // the vault's commands sit indented under its name
        .padding(.horizontal, 8).frame(height: 15)
        .background(highlighted ? Color.accentColor : .clear, in: RoundedRectangle(cornerRadius: 4))
    }

    private var newVault: some View {
        form(spacing: 6) {
            ProblemLabel("Save this password in your password manager first. There is no recovery key.")
                .font(.headline)
            formRow("Name") { Text("Photos") }
            formRow("Volume name") { Text("Photos").foregroundStyle(.tertiary) }
            formRow("Folder") {
                HStack(spacing: 6) {
                    Text("~/Vaults")
                    button("Choose…")
                }
            }
            formRow("Max size in GB (sparse, grows as needed)") { Text("50") }
            formRow("Password") { Text(dots(14)) }
            formRow("Confirm password") { Text(dots(14)) }
            HStack {
                Spacer()
                button("Cancel")
                button("Create", prominent: true)
            }
        }
        .font(.callout)
        .frame(width: 440)
        .modifier(Card())
    }

    private var unlock: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 6) {
                Image(systemName: "lock.open.fill").font(.system(size: 16, weight: .semibold))
                    .foregroundStyle(Color(red: 0.97, green: 0.72, blue: 0.29))
                Text("Work — Read & Write").bold()
            }
            Picker("", selection: .constant(0)) {
                Text("Read & Write").tag(0)
                Text("Read-Only").tag(1)
            }
            .pickerStyle(.segmented).labelsHidden().fixedSize()
            Text("Enter the vault password.")
            Text(dots(12))
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.horizontal, 6).padding(.vertical, 3)
                .background(.background, in: RoundedRectangle(cornerRadius: 5))
                .overlay(RoundedRectangle(cornerRadius: 5).strokeBorder(.separator))
            Text("Keyboard: ABC").font(.caption).foregroundStyle(.secondary)
            HStack {
                Spacer()
                button("Cancel")
                button("Unlock", prominent: true)
            }
        }
        .font(.callout)
        .padding(.horizontal, 18).padding(.vertical, 14)
        .frame(width: 320)
        .modifier(Card())
    }

    private var autoLock: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text("Auto-lock (all vaults)").font(.headline).padding(.leading, 4)
            form {
                formRow("Lock on sleep (forced)") { switchOn }
                formRow("Lock when the screen locks") { switchOn }
                formRow("Lock after idle") {
                    HStack(spacing: 6) {
                        Text("15").padding(.horizontal, 6).padding(.vertical, 1)
                            .background(.background, in: RoundedRectangle(cornerRadius: 4))
                            .overlay(RoundedRectangle(cornerRadius: 4).strokeBorder(.separator))
                        Image(systemName: "chevron.up.chevron.down").font(.caption2)
                        Text("minutes")
                    }
                }
            }
            .modifier(Card())
            Text("0 turns idle locking off.").font(.caption).foregroundStyle(.secondary).padding(.leading, 4)
        }
        .font(.callout)
        .frame(width: 420)
    }

    private var panic: some View {
        VStack(spacing: 18) {
            HStack(spacing: 6) {
                ForEach(["⌃", "⌥", "⌘", "L"], id: \.self) { key in
                    Text(key).font(.title2.weight(.medium)).frame(width: 40, height: 40)
                        .background(.background, in: RoundedRectangle(cornerRadius: 7))
                        .overlay(RoundedRectangle(cornerRadius: 7).strokeBorder(.separator))
                        .shadow(color: .black.opacity(0.12), radius: 1, y: 1)
                }
            }
            VStack(alignment: .leading, spacing: 6) {
                Text("Panic lock").font(.headline).padding(.leading, 4)
                form {
                    formRow("Hotkey that locks every vault") { popUp("⌃⌥⌘L") }
                    formRow("Force busy vaults") { switchOn }
                }
                .modifier(Card())
            }
            .frame(width: 420)
        }
        .font(.callout)
    }

    private var vaultOptions: some View {
        HStack(alignment: .top, spacing: 10) {
            Image(systemName: "star.fill").foregroundStyle(.tint)
            VStack(alignment: .leading, spacing: 6) {
                HStack {
                    Text("Work").frame(maxWidth: .infinity, alignment: .leading)
                        .padding(.horizontal, 6).padding(.vertical, 2)
                        .background(.background, in: RoundedRectangle(cornerRadius: 4))
                        .overlay(RoundedRectangle(cornerRadius: 4).strokeBorder(.separator))
                    button("Remove")
                }
                Text("~/Vaults/Work.sparsebundle").font(.caption).foregroundStyle(.secondary)
                HStack(spacing: 12) {
                    checkbox("Read-only", on: false)
                    checkbox("Hidden from Finder", on: true)
                    Spacer()
                    button("Change Password…")
                }
                .font(.caption)
                HStack {
                    Text("Mounts at ~/Vaults/mnt/Work").font(.caption).foregroundStyle(.secondary)
                    Spacer()
                    button("Private Folder…")
                    button("Use /Volumes")
                }
                .font(.caption)
            }
        }
        .font(.callout)
        .padding(14)
        .frame(width: 460)
        .modifier(Card())
    }

    private var scripts: some View {
        VStack(spacing: 14) {
            VStack(alignment: .leading, spacing: 3) {
                Text("$ vaultbar unlock Work --wait 60")
                Text("/Volumes/Work").foregroundStyle(.secondary)
                Text("$ vaultbar lock --all")
                Text("$ open vaultbar://open/Work")
            }
            .font(.system(.callout, design: .monospaced))
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(12)
            .frame(width: 400)
            .modifier(Card())
            HStack(spacing: 10) {
                Text("🔓").font(.title3)
                Text("Unlock Work").font(.callout.weight(.medium))
                Spacer()
                Text("Raycast").font(.caption).foregroundStyle(.secondary)
            }
            .padding(.horizontal, 12).padding(.vertical, 8)
            .frame(width: 400)
            .background(Color.accentColor.opacity(0.18), in: RoundedRectangle(cornerRadius: 8))
        }
    }

    // MARK: parts

    private func dots(_ count: Int) -> String { String(repeating: "•", count: count) }

    private func form<Content: View>(spacing: CGFloat = 8, @ViewBuilder _ content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: spacing, content: content).padding(12)
    }

    private func formRow<Value: View>(_ label: String, @ViewBuilder _ value: () -> Value) -> some View {
        HStack {
            Text(label)
            Spacer()
            value()
        }
    }

    /// The grouped form's switch, on (inert: the picture takes no clicks).
    private var switchOn: some View {
        Toggle("", isOn: .constant(true)).toggleStyle(.switch).labelsHidden().controlSize(.mini)
    }

    private func checkbox(_ title: String, on: Bool) -> some View {
        Toggle(title, isOn: .constant(on)).toggleStyle(.checkbox).controlSize(.small)
    }

    private func button(_ title: String, prominent: Bool = false) -> some View {
        Text(title)
            .foregroundStyle(prominent ? AnyShapeStyle(.white) : AnyShapeStyle(.primary))
            .padding(.horizontal, 8).padding(.vertical, 2)
            .background(prominent ? AnyShapeStyle(Color.accentColor) : AnyShapeStyle(.quaternary), in: RoundedRectangle(cornerRadius: 5))
    }

    private func popUp(_ title: String) -> some View {
        HStack(spacing: 4) {
            Text(title)
            Image(systemName: "chevron.up.chevron.down").font(.caption2)
        }
        .padding(.horizontal, 8).padding(.vertical, 1)
        .background(.quaternary, in: RoundedRectangle(cornerRadius: 5))
    }
}

/// A window-like card on the picture's stage.
private struct Card: ViewModifier {
    func body(content: Content) -> some View {
        content
            .background(.background, in: RoundedRectangle(cornerRadius: 10))
            .overlay(RoundedRectangle(cornerRadius: 10).strokeBorder(.separator))
    }
}
