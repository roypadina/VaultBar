import AppKit
import PadinaDesignSystem
import SwiftUI
import VaultBarCore

/// The app's side of the guide kit (GuideState.swift + GuideWindow.swift are vendored and identical everywhere): the
/// adapter, the pages and their pictures. A change users can see updates this file in the same change: a `news` page
/// stamped NEXT (or, for a feature that has one, an updated stamp of NEXT plus a changed line), every `tour` page
/// that describes it, and the CHANGELOG.
@MainActor
enum GuideApp {
    static let name = "VaultBar"
    /// The shared look with the app's accent: the guide window's colours.
    static let theme = Theme.look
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
    static let reviewedFor = "0.8.1"

    static let tour: [GuidePage] = [
        GuidePage(tour: "menu-bar", introduced: "0.6.0", updated: "0.8.0", changed: "A click opens a panel with a card for each vault; right-click for the menu.",
                  title: "VaultBar lives in the menu bar",
                  text: "Click the notebook icon for a card per vault; Return unlocks or locks the default one. Settings › Clicking the icon makes one click do that. Right-click or Control-click for the menu, with VaultBar Guide to open this guide again.",
                  picture: "The menu bar notebook icon with its panel open: the Work vault is locked, with Unlock and Unlock & Open buttons.", art: .menuBar),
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
        GuidePage(news: "panel", introduced: "0.8.0",
                  title: "A click now opens a panel",
                  text: "The menu bar icon opens a card per vault with its Unlock or Lock button; Return presses the default vault's. To unlock or lock it with one click as before, change Clicking the icon in Settings. Right-click opens the full menu.",
                  picture: "The menu bar notebook icon with its panel open: the Work vault is locked, with Unlock and Unlock & Open buttons.", art: .menuBar, guide: "menu-bar"),
        GuidePage(news: "update-choice", introduced: "0.9.0",
                  title: "Choose when updates appear",
                  text: "In Settings › Updates, choose when a pop-up tells you about a new version: when it is out, once a week or never. Settings and the menu always show it. Drag the pop-up to move it or click Later for a reminder.",
                  picture: "The update choices in Settings.", art: .updates),
        GuidePage(news: "fixes", introduced: "0.7.1", updated: "0.8.1", changed: "Lists the fixes in this update",
                  title: "Fixes in this update",
                  text: "A report or a request you typed but did not send is back when you open its window again, also after a quit, an update or a crash.",
                  picture: "The menu bar notebook icon with its panel open: the Work vault is locked, with Unlock and Unlock & Open buttons.", art: .menuBar)
    ]
}

/// One picture per page; a What's New page adds its case here and its view in `GuidePicture`.
enum GuideArt: CaseIterable { case menuBar, newVault, unlock, autoLock, panic, vaultOptions, scripts, updates }

/// One page's picture: a drawn copy of VaultBar's menu, prompt or Settings rows with the app's real labels and made-up
/// vaults (Work, Photos). Never the user's config or mounted volumes, inert, fits 512 × 250.
struct GuidePicture: View {
    let art: GuideArt

    var body: some View { picture.tint(Theme.look.accent) }

    @ViewBuilder private var picture: some View {
        switch art {
        case .updates:
            UpdateSettingsRows(checks: .constant(true), choice: .constant(.weekly),
                               automaticInstall: false, version: "2.4.0", canCheck: true,
                               showWhatsNew: {}, openReleaseNotes: {}, check: {})
                .frame(width: 470)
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
        VStack(alignment: .trailing, spacing: 6) {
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
            // The panel's own parts, not `VaultPanelView`: that one takes the keyboard.
            VStack(spacing: 0) {
                HStack(spacing: 12) {
                    PDRing([PDCount(.quiet, 1)], size: 58)
                    VStack(alignment: .leading, spacing: 2) {
                        Text("VaultBar").font(PDType.pill).foregroundStyle(look.accent)
                        Text("Your vault is locked").font(PDType.headline)
                        Text("Locks on sleep, screen lock, 15 min idle").font(PDType.small).foregroundStyle(look.secondaryInk)
                    }
                    Spacer(minLength: 0)
                }
                .padding(.horizontal, 12).frame(height: 78)
                .background(look.hero)
                VStack(alignment: .leading, spacing: 0) {
                    PDListRow(VaultPanelText.row(Vault(name: "Work", imagePath: ""), mount: nil, isDefault: true))
                    HStack(spacing: PDSpace.gap) {
                        pill("Unlock…", .filled)
                        pill("Unlock & Open…")
                    }
                    .padding(.leading, 50).padding(.bottom, 9)
                }
                .pdCard()
                .padding(10)
            }
            .foregroundStyle(look.ink)
            .background(look.window)
            .clipShape(RoundedRectangle(cornerRadius: 12))
            .overlay(RoundedRectangle(cornerRadius: 12).strokeBorder(look.stroke))
            .frame(width: 330)
            .padding(.trailing, 20)
            .modifier(AppLook())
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

    private var newVault: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 8) {
                PDCircle(.news, icon: "lock.fill", size: 24)
                Text("New Vault").font(PDType.title)
            }
            ProblemBanner("Save this password in your password manager first. There is no recovery key.")
            Grid(alignment: .leading, horizontalSpacing: 8, verticalSpacing: 3) {
                gridRow("Name") { field("Photos") }
                gridRow("Folder") {
                    HStack(spacing: 6) {
                        Text("~/Vaults")
                        pill("Choose…", small: true)
                    }
                }
                gridRow("Max size") { Text("50 GB (sparse, grows as needed)") }
                gridRow("Password") { field(dots(14)) }
                gridRow("Confirm password") { field(dots(14)) }
            }
            .font(PDType.font(12))
            HStack(spacing: PDSpace.gap) {
                Spacer()
                pill("Cancel", small: true)
                pill("Create", .filled, small: true)
            }
        }
        .modifier(AppWindow(width: 440, padding: 10))
    }

    private var unlock: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .top, spacing: 12) {
                PDCircle(.turn, icon: "lock.open.fill", size: 36)
                VStack(alignment: .leading, spacing: 3) {
                    Text("Work — Read & Write").font(PDType.headline)
                    Text("Enter the vault password.").font(PDType.font(13))
                }
            }
            Picker("", selection: .constant(0)) {
                Text("Read & Write").tag(0)
                Text("Read-Only").tag(1)
            }
            .pickerStyle(.segmented).labelsHidden().fixedSize()
            field(dots(12))
            Text("Keyboard: ABC").font(PDType.small).foregroundStyle(look.secondaryInk)
            HStack(spacing: PDSpace.gap) {
                Spacer()
                pill("Cancel")
                pill("Unlock", .filled)
            }
        }
        .modifier(AppWindow(width: 340))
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

    private var look: PDTheme { Theme.look }

    private func pill(_ title: String, _ kind: PDButtonStyle.Kind = .quiet, small: Bool = false) -> some View {
        Button(title) {}.buttonStyle(PDButtonStyle(kind, small: small)).focusable(false)
    }

    private func gridRow<Value: View>(_ label: String, @ViewBuilder _ value: () -> Value) -> some View {
        GridRow {
            Text(label).gridColumnAlignment(.trailing)
            value()
        }
    }

    /// A text field with something typed.
    private func field(_ text: String) -> some View {
        Text(text)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, 6).padding(.vertical, 2)
            .background(.background, in: RoundedRectangle(cornerRadius: 5))
            .overlay(RoundedRectangle(cornerRadius: 5).strokeBorder(.separator))
    }

    private func dots(_ count: Int) -> String { String(repeating: "•", count: count) }

    private func form<Content: View>(@ViewBuilder _ content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 8, content: content).padding(12)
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

    private func button(_ title: String) -> some View {
        Text(title)
            .padding(.horizontal, 8).padding(.vertical, 2)
            .background(.quaternary, in: RoundedRectangle(cornerRadius: 5))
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

/// The shared look, for a picture of the panel or an app window.
private struct AppLook: ViewModifier {
    func body(content: Content) -> some View {
        content.fontDesign(.rounded).tint(Theme.look.accent).environment(\.pdTheme, Theme.look)
    }
}

/// An app window on the picture's stage.
private struct AppWindow: ViewModifier {
    let width: CGFloat
    var padding: CGFloat = 14

    func body(content: Content) -> some View {
        content
            .foregroundStyle(Theme.look.ink)
            .padding(padding).frame(width: width)
            .background(Theme.look.window, in: RoundedRectangle(cornerRadius: 10))
            .overlay(RoundedRectangle(cornerRadius: 10).strokeBorder(.separator))
            .modifier(AppLook())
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
