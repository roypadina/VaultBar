import PadinaDesignSystem
import SwiftUI

/// First-launch welcome (MBX-18): why the app exists, how to use it, how to get back in without the icon (MBX-8)
/// and the login item (MBX-17). Shown once from `AppController.showWelcomeOnce`, again from Settings.
struct WelcomeView: View {
    @ObservedObject var controller: AppController
    let onOpenSettings: () -> Void
    let onDone: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack(alignment: .top, spacing: 12) {
                Image(nsImage: NSApp.applicationIconImage).resizable().frame(width: 56, height: 56).accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 4) {
                    Text("Welcome to VaultBar").font(PDType.sentence)
                    Text("Your private files sit in an encrypted disk image, and it is easy to leave it unlocked. VaultBar unlocks it from the menu bar and locks it again when you step away.")
                        .foregroundStyle(Theme.look.secondaryInk).fixedSize(horizontal: false, vertical: true)
                }
            }
            row("menubar.rectangle", "VaultBar lives in the menu bar.",
                "Click the notebook icon for your vaults: Return unlocks or locks your default one. Right-click or Control-click for the menu.")
            row("moon.zzz", "It locks itself.",
                "On sleep, on screen lock and after 15 idle minutes. ⌃⌥⌘L locks every vault at once.")
            row("key", "Your password is never stored.",
                "You type it every time. Save it in your password manager first: there is no recovery key.")
            row("questionmark.circle", "Icon missing?",
                "Open VaultBar again from Applications or Raycast to get Settings. A full menu bar can hide the icon.")
            VStack(alignment: .leading, spacing: 4) {
                Toggle("Launch at login", isOn: controller.binding(\.launchAtLogin))
                Text("Auto-lock only works while VaultBar is running.").font(PDType.meta).foregroundStyle(Theme.look.secondaryInk)
            }
            UsageDataWelcomeToggle()
            SupportBox()
            HStack {
                Button("Open Settings", action: onOpenSettings).pdButton(tip: "Add your first vault")
                Spacer()
                Button("Done", action: onDone).keyboardShortcut(.defaultAction).pdButton(.filled, tip: "Close this window (↩)")
            }
        }
        .foregroundStyle(Theme.look.ink)
        .padding(24)
        .frame(width: 480)
        .windowLook()
    }

    private func row(_ symbol: String, _ title: String, _ detail: String) -> some View {
        HStack(alignment: .top, spacing: 12) {
            PDCircle(.news, icon: PDIcon(symbol), size: 32)
            VStack(alignment: .leading, spacing: 2) {
                Text(title).font(PDType.title)
                Text(detail).foregroundStyle(Theme.look.secondaryInk).fixedSize(horizontal: false, vertical: true)
            }
        }
    }
}

/// Quiet Ko-fi box (house style H1): the app's own next step stays the primary button, so this one is quiet.
struct SupportBox: View {
    var body: some View {
        HStack(spacing: 12) {
            VStack(alignment: .leading, spacing: 2) {
                Text("Free and open source").font(PDType.title)
                Text("If VaultBar saves you time, a coffee on Ko-fi keeps the next one coming.")
                    .font(PDType.meta).foregroundStyle(Theme.look.secondaryInk).fixedSize(horizontal: false, vertical: true)
            }
            Spacer()
            Link("Support on Ko-fi ☕", destination: AboutView.koFi).pdButton(tip: "Open Ko-fi in the browser").fixedSize()
        }
        .padding(12)
        .pdCard()
    }
}

/// The switch with one short line, for the Welcome window.
@MainActor
struct UsageDataWelcomeToggle: View {
    @State private var on = UsageData.enabled

    var body: some View {
        if !UsageData.endpoint().isEmpty {
            PDGroup {
                PDToggle("Share anonymous usage data",
                         caption: "Once a day, with a random ID: app and macOS versions, settings, use counts and which of my other apps are installed. Change it later in Settings › Usage Data.",
                         isOn: Binding(get: { on }, set: {
                             on = $0
                             UsageData.enabled = $0
                         }))
            }
            .fixedSize(horizontal: false, vertical: true)
        }
    }
}
