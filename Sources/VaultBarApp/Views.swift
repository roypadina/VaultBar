import AppKit
import PadinaDesignSystem
import SwiftUI
import VaultBarCore

/// The Settings window: one page, so no sidebar; its name is the window's title.
struct SettingsRoot: View {
    static let title = "VaultBar Settings"
    let controller: AppController

    var body: some View {
        PDSettings([PDSettingsPage(Self.title, symbol: "gearshape") { SettingsView(controller: controller) }],
                   selection: .constant(Self.title))
            .fontDesign(.rounded).environment(\.pdTheme, Theme.look)
    }

    /// Resizable in height only; its place and height are kept.
    @MainActor static func window(controller: AppController) -> NSWindow {
        let window = PDSettingsWindow.make(SettingsRoot(controller: controller), width: 520,
                                           height: UsageData.endpoint().isEmpty ? 708 : 828,  // +Usage Data section
                                           autosave: "SettingsWindow")
        window.title = title
        return window
    }
}

struct SettingsView: View {
    @ObservedObject var controller: AppController
    @State private var usageData = UsageData.enabled
    private let version = Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? ""

    var body: some View {
        // Captions fold after two lines: anything longer about security or privacy is plain text in a PDBlock.
        PDPane {
            PDGroup("Vaults") {
                if controller.config.vaults.isEmpty {
                    PDNothing("No vaults yet. Add an existing encrypted disk image, or create a new one.")
                }
                ForEach(controller.config.vaults, id: \.name) { vault in
                    PDBlock { VaultRow(controller: controller, vault: vault) }
                }
                PDBlock {
                    HStack {
                        Button("Add Existing…") { controller.addExisting() }
                            .pdButton(small: true, tip: "Add an encrypted disk image you already have")
                        Button("New Vault…") { controller.newVault() }
                            .pdButton(small: true, tip: "Make a new encrypted disk image")
                    }
                }
            }
            PDGroup("Auto-lock (all vaults)", caption: "0 turns idle locking off.") {
                PDToggle("Lock on sleep (forced)", isOn: controller.binding(\.autoLock.onSleep))
                PDToggle("Lock when the screen locks", isOn: controller.binding(\.autoLock.onScreenLock))
                PDLine("Lock after idle") {
                    HStack {
                        TextField("", value: controller.binding(\.autoLock.idleMinutes), format: .number)
                            .labelsHidden().multilineTextAlignment(.trailing).pdField(width: 50)
                            .accessibilityLabel("Idle minutes before locking, 0 for off")
                        Stepper("", value: controller.binding(\.autoLock.idleMinutes), in: 0...600).labelsHidden()
                            .accessibilityLabel("Idle minutes")
                        Text("minutes")
                    }
                }
            }
            PDGroup("Panic lock", caption: "Forcing a busy vault can lose unsaved changes in open apps. ⌥-click the menu bar icon to lock all without forcing.") {
                PDPicker("Hotkey that locks every vault", selection: controller.binding(\.panicHotkey)) {
                    ForEach(PanicHotkey.presets, id: \.id) { Text($0.title).tag($0.id) }
                    Text("Off").tag("off")
                }
                PDToggle("Force busy vaults", isOn: controller.binding(\.panicForces))
            }
            PDGroup {
                PDPicker("Clicking the icon", selection: controller.binding(\.iconClick)) {
                    Text("Opens the panel").tag(IconClick.panel)
                    Text("Unlocks or locks the default vault").tag(IconClick.defaultVault)
                }
                .help("A right-click or Control-click always opens the menu")
                PDToggle("Launch at login", caption: "Auto-lock only works while VaultBar is running.",
                         problem: controller.loginAgentProblem.map { "Launch at login isn't set up, so auto-lock stops after a restart. \($0)" } ?? "",
                         isOn: controller.binding(\.launchAtLogin))
                PDToggle("Open in Finder after unlocking", isOn: controller.binding(\.openAfterUnlock))
            }
            PDGroup("Raycast Script Commands", caption: "One Unlock, one Lock and one Open script for each vault.") {
                PDLine("Folder") {
                    HStack {
                        Text(controller.config.raycastScriptsDir ?? "Off").foregroundStyle(Theme.look.secondaryInk)
                            .lineLimit(1).truncationMode(.middle)
                        Button("Choose…") { controller.chooseRaycastFolder() }
                            .pdButton(small: true, tip: "Where VaultBar writes the scripts")
                            .accessibilityLabel("Choose the Raycast scripts folder")
                        if controller.config.raycastScriptsDir != nil {
                            Button("Turn Off") { controller.update { $0.raycastScriptsDir = nil } }
                                .pdButton(small: true, tip: "Stop writing Raycast scripts")
                                .accessibilityLabel("Stop writing Raycast scripts")
                        }
                    }
                }
                PDBlock {
                    Button("Regenerate Raycast scripts") { controller.syncScripts(announce: true) }
                        .pdButton(small: true, tip: "Write the scripts again")
                        .disabled(controller.config.raycastScriptsDir == nil)
                }
            }
            if !UsageData.endpoint().isEmpty {  // builds without a relay send nothing, so no switch either
                PDGroup("Usage Data") {
                    PDToggle("Share anonymous usage data", isOn: $usageData)
                        .onChange(of: usageData) { _, on in UsageData.enabled = on }
                    PDBlock {
                        Text("Once a day: app version, macOS version, Apple Silicon or Intel, language, how long VaultBar has been installed and how, its update settings, which of my other apps are on this Mac, which settings are on and counts such as unlocks, locks and launches, with a random ID that isn't tied to you or your Mac. Never vault names, paths or passwords. Turning this off deletes the ID.")
                            .font(PDType.font(11.5)).foregroundStyle(Theme.look.secondaryInk)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
            }
            PDGroup("Guide") {
                PDBlock {
                    Button("VaultBar Guide") { GuideWindow.showTour() }
                        .pdButton(small: true, tip: "A short tour of unlocking, auto-lock, the panic hotkey, vault options and scripting")
                }
            }
            PDGroup {
                PDLine("VaultBar \(version)") {
                    HStack {
                        Button("Welcome Guide…") { controller.showWelcome() }
                            .pdButton(small: true, tip: "The window from the first launch")
                        Button("Check for Updates…") { controller.checkForUpdates() }
                            .pdButton(small: true, tip: "Look for a newer version")
                        Button("About…") { controller.showAbout() }
                            .pdButton(small: true, tip: "Who made it, and where to report an issue")
                    }
                }
            }
        }
        .onAppear { usageData = UsageData.enabled }
    }
}

/// A warning or an error in an app window: the package's strip.
struct ProblemBanner: View {
    let text: String
    var isError = false

    init(_ text: String, isError: Bool = false) {
        self.text = text
        self.isError = isError
    }

    var body: some View { PDBanner(text, role: isError ? .fix : .turn, lines: nil) { EmptyView() } }
}

private struct VaultRow: View {
    @ObservedObject var controller: AppController
    let vault: Vault
    @State private var name: String

    init(controller: AppController, vault: Vault) {
        self.controller = controller
        self.vault = vault
        _name = State(initialValue: vault.name)
    }

    var body: some View {
        let isDefault = controller.config.defaultVault == vault.name
        HStack {
            Button {
                controller.update { $0.defaultVault = vault.name }
            } label: {
                Image(systemName: isDefault ? "star.fill" : "star")
            }
            .buttonStyle(.borderless).foregroundStyle(Theme.look.accent)
            .accessibilitySortPriority(1) // VoiceOver reads the star before the name, as it stands
            .help(isDefault ? "Default vault: ↩ in the panel and links without a name use it, and a click on the icon if you choose that below" : "Make default")
            .accessibilityLabel(isDefault ? "\(vault.name) is the default vault" : "Make \(vault.name) the default vault")
            VStack(alignment: .leading, spacing: 6) {
                HStack {
                    Text("Name").accessibilityHidden(true)
                    TextField("Name", text: $name).labelsHidden().accessibilityLabel("Name").pdField().onSubmit(rename)
                    if name != vault.name { Button("Rename", action: rename).pdButton(small: true, tip: "Save the new name (↩)") }
                    Button("Remove") {
                        if controller.confirm("Remove \(vault.name) from VaultBar?",
                                              "The image file stays. Its VaultBar settings are removed.", "Remove") {
                            controller.remove(vault)
                        }
                    }
                        .pdButton(small: true, tip: "Removes it from VaultBar only. The image file stays.")
                        .accessibilityLabel("Remove \(vault.name) from VaultBar (the image file stays)")
                }
                Text(vault.imagePath).font(PDType.font(11.5)).foregroundStyle(Theme.look.secondaryInk).lineLimit(1).truncationMode(.middle)
                HStack {
                    Toggle("Read-only", isOn: controller.binding(vault, \.isReadOnly))
                        .help("Unlock read-only by default; ⌥ in the menu for the other mode")
                    Toggle("Hidden from Finder", isOn: controller.binding(vault, \.isHidden))
                        .help("Mount with -nobrowse: not in Finder's sidebar, Desktop or file pickers")
                    Spacer()
                    Button("Change Password…") { controller.showChangePassword(vault) }
                        .pdButton(small: true, tip: "Change the password that opens this vault")
                        .accessibilityLabel("Change the password of \(vault.name)")
                }
                .toggleStyle(.checkbox)
                .controlSize(.small)
                HStack {
                    Text("Mounts at \(vault.mountPoint ?? "/Volumes (default)")")
                        .font(PDType.font(11.5)).foregroundStyle(Theme.look.secondaryInk).lineLimit(1).truncationMode(.middle)
                    Spacer()
                    Button("Private Folder…") { controller.chooseMountFolder(vault) }
                        .pdButton(small: true, tip: "Mount at a folder of your choice; it exists only while the vault is unlocked")
                        .accessibilityLabel("Choose a private mount folder for \(vault.name)")
                    if vault.mountPoint != nil {
                        Button("Use /Volumes") { controller.update { config in
                            if let index = config.vaults.firstIndex(where: { $0.name == vault.name }) { config.vaults[index].mountPoint = nil }
                        } }
                        .pdButton(small: true, tip: "Mount it under /Volumes again")
                        .accessibilityLabel("Mount \(vault.name) under /Volumes again")
                    }
                }
                .controlSize(.small)
            }
        }
        .accessibilityElement(children: .contain)
    }

    private func rename() {
        if !controller.rename(vault, to: name) { name = vault.name }
    }
}

struct NewVaultView: View {
    let controller: AppController
    let close: () -> Void
    @State private var name = ""
    @State private var volumeName = ""
    @State private var folder: URL?
    @State private var sizeGB = 100
    @State private var password = ""
    @State private var confirm = ""
    @State private var error: String?
    @State private var creating = false

    private var volume: String {
        let trimmed = volumeName.trimmingCharacters(in: .whitespaces)
        return trimmed.isEmpty ? name.trimmingCharacters(in: .whitespaces) : trimmed
    }

    private var problem: String? {
        if let problem = Config.problem(withName: name) { return problem }
        if controller.config.vaults.contains(where: { Raycast.slug($0.name) == Raycast.slug(name) }) {
            return "A vault with that name already exists."
        }
        if volume.contains("/") || volume.contains(":") { return "The volume name can't contain / or :." }
        let mountedVolumes = (try? FileManager.default.contentsOfDirectory(atPath: "/Volumes")) ?? []
        if (controller.config.vaults.map(\.name) + mountedVolumes).contains(where: { $0.lowercased() == volume.lowercased() }) {
            return "The volume name \(volume) is already in use."
        }
        if folder == nil { return "Choose a folder." }
        if sizeGB < 1 { return "Max size must be at least 1 GB." }
        if password.isEmpty { return "Enter a password." }
        if password != confirm { return "The passwords don't match." }
        return nil
    }

    var body: some View {
        PDSheet("New Vault", icon: "lock.fill") {
            ProblemBanner("Save this password in your password manager first. There is no recovery key.")
            Form {
                TextField("Name", text: $name)
                TextField("Volume name", text: $volumeName, prompt: Theme.look.example(name.isEmpty ? "Same as name" : name))
                LabeledContent("Folder") {
                    HStack {
                        Text(folder?.path ?? "None").lineLimit(1).truncationMode(.middle)
                        Button("Choose…", action: chooseFolder).pdButton(small: true, tip: "Where the vault's image file goes")
                            .accessibilityLabel("Choose a folder for the new vault")
                    }
                }
                LabeledContent("Max size") {
                    HStack {
                        TextField("", value: $sizeGB, format: .number).labelsHidden().frame(width: 70)
                            .accessibilityLabel("Max size in GB (sparse, grows as needed)")
                        Text("GB (sparse, grows as needed)").foregroundStyle(Theme.look.secondaryInk).accessibilityHidden(true)
                    }
                }
                SecureField("Password", text: $password)
                SecureField("Confirm password", text: $confirm)
            }
            .formStyle(.columns).textFieldStyle(.roundedBorder)
            if let folder, let warning = SyncFolder.warning(for: folder) {
                ProblemBanner("\(warning) You'll be asked to confirm.")
            }
            if !password.isEmpty {
                ForEach(PasswordAdvice.warnings(for: password, names: [name, volume]), id: \.self) {
                    ProblemBanner($0)
                }
            }
            if let error {
                ProblemBanner(error, isError: true)
            } else if let problem {
                Text(problem).foregroundStyle(Theme.look.secondaryInk).fixedSize(horizontal: false, vertical: true)
            }
        } buttons: {
            Button("Cancel", action: cancel).keyboardShortcut(.cancelAction).pdButton(tip: "Close without making a vault (esc)")
            Button(creating ? "Creating…" : "Create", action: create)
                .keyboardShortcut(.defaultAction).pdButton(.filled, tip: "Make the encrypted disk image (↩)")
                .disabled(problem != nil || creating)
        }
        .frame(width: 480)
        .fixedSize(horizontal: false, vertical: true)
        .windowLook()
        .onDisappear(perform: clearPasswords)
    }

    private func chooseFolder() {
        let panel = NSOpenPanel()
        panel.canChooseDirectories = true
        panel.canChooseFiles = false
        panel.canCreateDirectories = true
        panel.message = "Folder for the new vault image"
        if panel.runModal() == .OK { folder = panel.url }
    }

    private func clearPasswords() {
        password = ""
        confirm = ""
    }

    private func cancel() {
        clearPasswords()
        close()
    }

    private func create() {
        guard let folder, problem == nil else { return }
        if let warning = SyncFolder.warning(for: folder),
           !controller.confirm("Create the vault in a synced folder?",
                               "\(warning) Syncing an encrypted image uploads it and can corrupt it.",
                               "Create Anyway") {
            return
        }
        let secret = Secret(password)
        clearPasswords()
        creating = true
        error = nil
        let name = self.name.trimmingCharacters(in: .whitespaces)
        Task {
            error = await controller.createVault(name: name, volumeName: volume, folder: folder, sizeGB: sizeGB, secret: secret)
            creating = false
            if error == nil { close() }
        }
    }
}

struct AboutView: View {
    static let koFi = URL(string: "https://ko-fi.com/roypadina")!
    private let info = Bundle.main.infoDictionary ?? [:]

    var body: some View {
        VStack(spacing: 12) {
            Image(nsImage: NSApp.applicationIconImage)
                .resizable()
                .frame(width: 96, height: 96)
                .accessibilityHidden(true)

            VStack(spacing: 2) {
                Text("VaultBar").font(PDType.sentence)
                Text("Version \(info["CFBundleShortVersionString"] as? String ?? "") (\(info["CFBundleVersion"] as? String ?? ""))")
                    .font(.callout)
                    .foregroundStyle(Theme.look.secondaryInk)
                Button("Check for Updates…") { Updates.check() }.pdButton(tip: "Look for a newer version").padding(.top, 4)
            }

            VStack(spacing: 8) {
                Text("Made by Roy Padina").font(PDType.title)
                Text("I'm a software engineer from Israel who builds small, focused Mac tools to fix the little annoyances in my own day — then shares them free and open source.")
                Text("If this app saves you time, a coffee on Ko-fi keeps the next one coming. ☕")
            }
            .multilineTextAlignment(.center)
            .fixedSize(horizontal: false, vertical: true)

            HStack {
                Link(destination: Self.koFi) {
                    Text("Support on Ko-fi ☕").frame(minWidth: 140)
                }
                .pdButton(.filled, tip: "Open Ko-fi in the browser")

                Link(destination: URL(string: "https://github.com/roypadina/VaultBar")!) {
                    Text("GitHub").frame(minWidth: 70)
                }
                .pdButton(tip: "Open the source code in the browser")
            }

            Link("Report an issue", destination: URL(string: "https://github.com/roypadina/VaultBar/issues")!)
                .font(.callout).foregroundStyle(Theme.look.accent)
            Button("VaultBar Guide") { GuideWindow.showTour() }
                .buttonStyle(.link)
                .font(.callout).foregroundStyle(Theme.look.accent)
                .help("A short tour of unlocking, auto-lock, the panic hotkey, vault options and scripting")

            Divider()

            VStack(spacing: 8) {
                Text("Have an idea, or want to help build it?").font(PDType.title)
                Text("Feature requests and pull requests are welcome. Ko-fi supporters go to the front of the queue.")
                    .font(.callout)
                    .foregroundStyle(Theme.look.secondaryInk)
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)

                HStack {
                    Link(destination: URL(string: "https://github.com/roypadina/VaultBar/issues/new?template=feature_request.yml")!) {
                        Text("Request a feature").frame(minWidth: 120)
                    }
                    .pdButton(tip: "Open the form on GitHub")

                    Link(destination: URL(string: "https://github.com/roypadina/VaultBar/blob/main/CONTRIBUTING.md")!) {
                        Text("Contribute").frame(minWidth: 90)
                    }
                    .pdButton(tip: "How to help, on GitHub")
                }
            }

            Text("© Roy Padina · MIT")
                .font(.caption)
                .foregroundStyle(Theme.look.secondaryInk)
        }
        .foregroundStyle(Theme.look.ink)
        .padding(24)
        .frame(width: 380)
        .windowLook()
    }
}

struct HistoryView: View {
    @ObservedObject var controller: AppController

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            if controller.history.events.isEmpty {
                PDEmpty("Nothing yet", text: "Locks and unlocks will show up here.", icon: "clock", role: .news)
            } else {
                List(Array(controller.history.events.reversed().enumerated()), id: \.offset) { _, event in
                    HStack(alignment: .firstTextBaseline) {
                        Text(event.date.formatted(date: .omitted, time: .standard)).monospacedDigit().foregroundStyle(Theme.look.secondaryInk)
                        Text(event.text)
                    }
                    .font(PDType.font(13))
                    .accessibilityElement(children: .combine)
                    .listRowSeparatorTint(Theme.look.stroke)
                }
                .frame(minHeight: 240)
            }
            Text("The last 50 events, kept in memory only: cleared when VaultBar quits.")
                .font(PDType.meta).foregroundStyle(Theme.look.secondaryInk)
        }
        .foregroundStyle(Theme.look.ink)
        .padding(16)
        .frame(width: 460)
        .windowLook()
    }
}

struct ChangePasswordView: View {
    let controller: AppController
    let vault: Vault
    let close: () -> Void
    @State private var current = ""
    @State private var new = ""
    @State private var confirm = ""
    @State private var error: String?
    @State private var working = false

    private var warnings: [String] {
        new.isEmpty ? [] : PasswordAdvice.warnings(
            for: new, names: [vault.name, URL(fileURLWithPath: vault.imagePath).deletingPathExtension().lastPathComponent])
    }

    private var problem: String? {
        if current.isEmpty { return "Enter the current password." }
        if new.isEmpty { return "Enter a new password." }
        if new != confirm { return "The new passwords don't match." }
        if new == current { return "The new password is the same as the current one." }
        return nil
    }

    var body: some View {
        PDSheet("Change Password", text: "This changes the password that opens \(vault.name). It doesn't re-encrypt the data: copies of the image made earlier (backups, snapshots) still open with the old password. For a full re-key, create a new vault and copy the files over.",
                icon: "key.fill") {
            ProblemBanner("Save the new password in your password manager first. There is no recovery key.")
            Form {
                SecureField("Current password", text: $current)
                SecureField("New password", text: $new)
                SecureField("Confirm new password", text: $confirm)
            }
            .formStyle(.columns).textFieldStyle(.roundedBorder)
            ForEach(warnings, id: \.self) { ProblemBanner($0) }
            if let error {
                ProblemBanner(error, isError: true)
            } else if let problem {
                Text(problem).foregroundStyle(Theme.look.secondaryInk).fixedSize(horizontal: false, vertical: true)
            }
        } buttons: {
            Button("Cancel", action: cancel).keyboardShortcut(.cancelAction).pdButton(tip: "Close without changing it (esc)")
            Button(working ? "Changing…" : "Change Password", action: submit)
                .keyboardShortcut(.defaultAction).pdButton(.filled, tip: "Change it, then check that the new one opens the vault (↩)")
                .disabled(problem != nil || working)
        }
        .frame(width: 460)
        .fixedSize(horizontal: false, vertical: true)
        .windowLook()
        .onDisappear(perform: clear)
    }

    private func clear() {
        current = ""
        new = ""
        confirm = ""
    }

    private func cancel() {
        clear()
        close()
    }

    private func submit() {
        guard problem == nil else { return }
        if !warnings.isEmpty, !controller.confirm("Use this password anyway?", warnings.joined(separator: " "), "Use It") { return }
        let old = Secret(current), replacement = Secret(new)
        clear()
        working = true
        error = nil
        Task {
            error = await controller.changePassword(vault, old: old, new: replacement)
            working = false
            if error == nil {
                close()
                controller.alert("Password changed", "\(vault.name) now opens with the new password only.")
            }
        }
    }
}
