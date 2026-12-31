import AppKit
import Sparkle

@MainActor enum Updates {
    static let notice = UpdateNotice(
        name: "VaultBar", theme: Theme.look,
        releaseNotes: URL(string: "https://github.com/roypadina/VaultBar/blob/main/CHANGELOG.md")!,
        isBusy: { GuideWindow.isShowing || GuideApp.isBusy },
        makeWay: { (NSApp.delegate as? AppController)?.supportPromptMakeWay() },
        userCheck: { updater in (NSApp.delegate as? AppController)?.closePanelForUpdate(); updater.checkForUpdates() })
    static let controller: SPUStandardUpdaterController = {
        let controller = SPUStandardUpdaterController(startingUpdater: true, updaterDelegate: presenter, userDriverDelegate: presenter)
        notice.bind(controller.updater)
        return controller
    }()

    static func check() {
        if notice.offeredVersion != nil { notice.showWhatsNew() } else { notice.checkForUpdates() }
    }

    static var menuTitle: String {
        notice.offeredVersion.map { String(localized: "Install Update \($0)…") } ?? String(localized: "Check for Updates…")
    }

    static var canCheck: Bool { notice.canCheck }

    private(set) static var relaunching = false

    private static let presenter = Presenter()
    private static var presentingUpdate = false

    private final class Presenter: NSObject, SPUUpdaterDelegate, @preconcurrency SPUStandardUserDriverDelegate {
        func updater(_ updater: SPUUpdater, shouldProceedWithUpdate item: SUAppcastItem, updateCheck: SPUUpdateCheck) throws {
            try MainActor.assumeIsolated {
                try notice.updater(updater, shouldProceedWithUpdate: item, updateCheck: updateCheck)
            }
        }

        func updaterDidNotFindUpdate(_ updater: SPUUpdater, error: Error) {
            MainActor.assumeIsolated { notice.updaterDidNotFindUpdate(updater, error: error) }
        }

        func updater(_ updater: SPUUpdater, didFinishUpdateCycleFor updateCheck: SPUUpdateCheck, error: Error?) {
            MainActor.assumeIsolated { notice.updater(updater, didFinishUpdateCycleFor: updateCheck, error: error) }
        }

        func updater(_ updater: SPUUpdater, userDidMake choice: SPUUserUpdateChoice, forUpdate item: SUAppcastItem, state: SPUUserUpdateState) {
            MainActor.assumeIsolated { notice.updater(updater, userDidMake: choice, forUpdate: item, state: state) }
        }

        func updaterWillRelaunchApplication(_ updater: SPUUpdater) {
            MainActor.assumeIsolated { Updates.relaunching = true }
        }

        var supportsGentleScheduledUpdateReminders: Bool { true }

        func standardUserDriverWillHandleShowingUpdate(_ handle: Bool, forUpdate item: SUAppcastItem, state: SPUUserUpdateState) {
            MainActor.assumeIsolated {
                notice.standardUserDriverWillHandleShowingUpdate(handle, forUpdate: item, state: state)
                guard handle else { return }
                presentingUpdate = true
                (NSApp.delegate as? AppController)?.supportPromptMakeWay()
                NSApp.setActivationPolicy(.regular)
                if state.userInitiated {
                    NSApp.activate(ignoringOtherApps: true)
                    AccessoryWindows.shared.keepFront(nil)
                } else {
                    NSApp.activate()
                }
            }
        }

        func standardUserDriverWillShowReleaseNotesText(_ original: NSAttributedString, forUpdate item: SUAppcastItem,
                                                        withBundleDisplayVersion installed: String, bundleVersion: String) -> NSAttributedString? {
            guard let notes = item.itemDescription else { return nil }
            return UpdateNotice.releaseNotes(notes, newerThan: installed, upTo: item.displayVersionString)
        }

        func standardUserDriverWillFinishUpdateSession() {
            MainActor.assumeIsolated {
                guard presentingUpdate else { return }
                presentingUpdate = false
                DispatchQueue.main.async {
                    if !NSApp.windows.contains(where: { $0.isVisible && $0.canBecomeMain }) {
                        NSApp.setActivationPolicy(.accessory)
                    }
                }
            }
        }
    }
}
