# Changelog

All notable changes to VaultBar are documented here.

The format is based on [Keep a Changelog](https://keepachangelog.com/en/1.1.0/),
and this project adheres to [Semantic Versioning](https://semver.org/spec/v2.0.0.html).

## [Unreleased]

### Added
- A vault whose file is not where VaultBar expects it (moved, deleted, or its disk or cloud folder is away) shows as Missing in the panel, the menu, the icon and `vaultbar status`, with where the file should be, instead of asking for the password.
- Clicking the menu bar icon opens a panel: a card for each vault with its state and its buttons (Unlock… and Unlock & Open…, or Lock and Open in Finder), when your vaults lock by themselves, the last event, Lock All, Pause Auto-Lock, History and Settings. Return presses the default vault's button, the arrow keys pick another vault, ⌘O opens it.
- Settings › Clicking the icon: opens the panel (default), or unlocks or locks the default vault with one click, as before. With the second choice the menu has Show Panel. In `vaults.json` it is `iconClick` (`panel` or `defaultVault`). The usage report says which one is chosen.

### Changed
- A click on the icon opens the panel instead of unlocking or locking the default vault at once; Return does that, or choose the old click in Settings. Right-click, Control-click or the panel's ⋯ opens the menu, with every command as before. ⌥-click still locks all.
- A new look, shared with the author's other menu-bar apps: soft colours in light and dark, rounded type, clear buttons. The unlock window, New Vault, Change Password, History, Welcome and About match. How passwords are asked for and handled did not change.
- Settings has the same new look, with the same settings, words and defaults, and the window can be made taller. All windows now use the current macOS controls.

### Fixed
- A lock that comes while a vault is being unlocked now wins: Lock All, the panic hotkey, screen lock, sleep, idle, Lock on that vault or quitting VaultBar close the password prompt, or lock the vault again as soon as it opens, without showing it in Finder. `vaultbar lock` asks a running app even when the vault still reads as locked.
- An open "Couldn't unlock" or bad-link message no longer holds up the panic hotkey and auto-lock, and sleep during a running lock no longer says "Couldn't lock" about a vault it locked.
- Locking again while a lock is running (a double click, Lock All or the panic hotkey twice) no longer says "Couldn't lock" about a vault that did lock or asks the busy question twice, and the panic hotkey now works while that question is open.
- The Guide and What's New windows use the app's own colours again, and the example text in the feedback form's title field is light again.

## [0.7.1] - 2026-12-22

### Changed
- The anonymous usage data (when on) also says how the app was installed (Homebrew or download), Sparkle's update settings, launches and whether the last run quit normally, how often you open Settings, the Guide and What's New, which panic-hotkey preset is set (by number) and whether a default vault is set. README › Privacy lists every field.
- The daily usage report also says which of my other apps are installed on the same Mac (app names from a fixed list, nothing else), so I can see which apps are used together.

### Fixed
- If VaultBar quits or your Mac shuts down while the Ko-fi card is open, the card waits two weeks before it can come back. It could return after the next vault lock.

## [0.7.0] - 2026-12-12

### Added
- **Report a Bug…** and **Request a Feature…** in the menu bar menu: write it in the app and it becomes a GitHub issue, no GitHub account needed. You choose whether to include the app and Mac details (versions, launch at login, how many vaults). Vault names and paths are never attached.
- Now and then, after you lock a vault, a small card asks whether anything is broken or missing. "Don't Ask Again" stops it for good.
- Anonymous usage data, sent once a day (app and macOS version, which settings are on, counts such as vault unlocks and locks). Turn it off in Settings › Usage Data. Details in the README.

### Changed
- After you send a bug report, the Ko-fi card waits until the next version or 30 days.
- Tipped on Ko-fi? Add your Ko-fi name to a feature request and it goes to the front of the queue.

## [0.6.1] - 2026-12-10

### Changed
- What's New after updates is always on; the Settings switch is gone.

## [0.6.0] - 2026-12-08

### Added
- The VaultBar Guide: a short paged tour of the menu bar icon, new and existing vaults, the unlock window, auto-lock, the panic hotkey, each vault's options, and links, scripts and the command line. It opens once on a fresh install, after the Welcome window; open it any time from VaultBar Guide in the menu bar menu, About or Settings. Skip closes it on any page.
- What's New after updates: when an update brings new features, a short What's New window shows them, once. A launch by the login item (at login, or a restart after a crash) and the copy that takes over after an upgrade open nothing; the menu marks "What's New in VaultBar" as New until you open it. Turn it off in Settings › Guide › Show What's New after updates.

### Changed
- The Ko-fi card's receipt says since when it counts ("42 vault locks since 14 Nov.").
- The Ko-fi card waits until you are settled: never while you type, hold a mouse button or have a menu open.
- The Ko-fi card stays away for a day after the Guide or What's New opened by itself, also after VaultBar hands over to its login copy.

## [0.5.3] - 2026-12-05

### Fixed
- The menu bar icon no longer has a hover tooltip. On macOS 27 a menu-bar tooltip could get stuck and show up later in the middle of the screen, away from the icon. VoiceOver still reads the icon's state.

## [0.5.2] - 2026-11-15

### Fixed
- No longer takes focus back from another app you clicked into right after opening a window.

## [0.5.1] - 2026-11-15

### Fixed
- On macOS 14 and later, Settings, About, Welcome, New Vault, History and Change Password windows opened from the menu bar come to the front and stay there, instead of opening behind the app you were using.
- The Add Existing Vault… file panel opened from the menu comes to the front.
- Check for Updates… brings the update window to the front.

## [0.5.0] - 2026-11-14

### Added
- Ko-fi support card: about 10 seconds after you lock a vault, a small receipt card may ask for a tip. It waits until 7 days after you install or update to this version, and until you have locked vaults more than 20 times with VaultBar. It asks at most 3 times a year, and never after an unlock, a wrong password, an auto-lock (sleep, screen lock, idle), a forced lock or the panic hotkey, nor while a vault is still unlocked, a VaultBar window, prompt or dialog is open, the microphone is in use, you are away or auto-lock is paused. "Ask me in 2 weeks" snoozes it. "Nope, don't ask again" keeps it quiet until the next major version, and for at least 90 days. A card still open when you unlock a vault or VaultBar opens a window, dialog or update prompt closes and counts as a snooze; one left unanswered for 5 minutes, or when you step away (2 minutes without input, sleep or screen lock), fades and counts as a snooze too. The card never takes keyboard focus, and the same three choices are in the right-click menu for keyboard and VoiceOver users. Hold ⌥ in the menu for "Show Support Prompt Now" to preview it. The counts (locks and unlocks since this version) stay on your Mac; nothing is sent.

## [0.4.0] - 2026-11-04

### Added
- Updates from inside the app, with your permission. VaultBar asks once, on its second launch, whether to check for updates automatically; with your yes it checks once a day (downloading the release feed from GitHub, which sends nothing about you) and asks before installing a new version. Check by hand with **Check for Updates…** in the menu bar menu, the About window or Settings. Updates are signed and need no `xattr` step. Installing one quits VaultBar without the "Quit VaultBar?" prompt (unlocked vaults stay unlocked) and starts the new version.

### Changed
- VaultBar now makes one kind of network connection, the update check above, and only if you allow it. Everything else is as before: no analytics, no other requests.

## [0.3.0] - 2026-10-30

### Added
- Welcome window on first launch (once, also after updating): where the icon lives, that your password is never stored, a launch-at-login switch and the first step. Reopen it from Settings > Welcome Guide….
- Opening VaultBar again from Applications or Raycast now opens Settings, so a hidden menu bar icon is no dead end.
- Dock icon, Cmd-Tab entry and a real menu bar (About, Settings…, Hide, Quit, Edit, Window) while one of its windows is open.
- Settings: "VaultBar <version>" row with Welcome Guide… and About… buttons, an empty-state sentence when there are no vaults, and a warning when launch at login couldn't be set up.

### Changed
- The menu bar icon's tooltip shows the state and what a click does.
- The menu: Lock All is disabled while nothing is unlocked, and Lock All and Pause Auto-Lock are hidden until you have a vault. Commands are in title case ("Pause Auto-Lock for 1 Hour", "Resume Auto-Lock (Paused Until …)", "History").
- Settings keeps a fixed height and scrolls, instead of growing with every vault. Help text moved from labels into footers.
- Warnings and errors (including "there is no recovery key") are now primary-colour text with a coloured icon, easier to read.
- The notification permission prompt appears after your first unlock, not at launch.
- Remove asks for confirmation before dropping a vault's settings.

### Fixed
- VoiceOver: the About icon is hidden, the bio and the Ko-fi line are separate, and the New Vault folder button has a label.

## [0.2.5] - 2026-10-25

### Changed
- Releases are now signed with a stable identity, so permissions survive future updates. After this one update you may need to re-allow any macOS permission prompts once.

## [0.2.4] - 2026-10-23

### Added
- About: request a feature / contribute. Two buttons open the feature-request form and CONTRIBUTING.md; Ko-fi supporters' requests go to the front of the queue.

## [0.2.3] - 2026-10-23

### Changed
- Universal build: now runs on Intel Macs as well as Apple Silicon.
- README: Requirements block, Open Anyway steps for macOS 15+, selling points, honest comparison with Cryptomator and VeraCrypt, Settings and New Vault screenshots, release and universal badges.

## [0.2.2] - 2026-10-06

### Fixed
- `--unregister-login-item` no longer mistakes "unknown" for "nothing to lock": an unreadable config or a failing `hdiutil info` now exits 1 and changes nothing, instead of removing the login item (which would stop a running copy that may hold unlocked vaults).

### Changed
- README: unregister locks what it can; any vault that can't be locked keeps the login item; `--force` force-locks busy ones.

## [0.2.1] - 2026-10-06

### Changed
- **Always exactly one copy running, never zero.** The login item is now a classic LaunchAgent; the old SMAppService agent pinned the binary and broke after Homebrew upgrades. Hand-offs and upgrades use an ack protocol: the old copy quits only after the new one confirms.
- Unlock prompt shows and switches the mode ("Read & Write" / "Read-Only"); ⌘R toggles.
- Control-click on the menu bar icon opens the menu (was: unlock prompt).
- `vaultbar --unregister-login-item [--force]` locks every vault before removing the login item.

### Notes
- Upgrading from 0.2.0 or older may leave VaultBar stopped for 1-2 s once; later upgrades are gap-free.

## [0.2.0] - 2026-10-06

### Added
- **Private mount**: per-vault mount folder (created on unlock, removed on lock or eject), optionally hidden from Finder.
- **Read-only unlock**: per-vault default, ⌥ "Unlock Read-Only…", `?readonly=1`, CLI `--readonly`.
- **`vaultbar` CLI**: `status [--json]`, `path`, `lock`, `unlock [--readonly] [--wait s]`, `open`. No password path; exit codes 0/1/2/3/64.
- **Notifications and history**: generic notifications for auto-locks, a pre-force warning with "Keep unlocked 15 min", failed locks; last 50 events kept in memory.
- **Panic lock**: global hotkey (default ⌃⌥⌘L, forces), ⌥-click = Lock All, `vaultbar://lockall`.
- **Change password** via `diskutil image chpass`.
- Password prompt: Caps Lock and keyboard-layout hints, VoiceOver announcement and labels.

### Fixed
- Hand-off race with the login agent; relaunch fallback when the app is moved.

## [0.1.3] - 2026-10-06

### Fixed
- Login agent breaking after a Homebrew upgrade (launchd exit 78): VaultBar re-registers its login agent from its own bundle on every launch outside launchd.
- Hand-off to the agent now verifies a VaultBar process is running, else keeps an unsupervised copy (never ends up not running).

### Added
- Upgrades are detected automatically: within ~30 s of `brew upgrade` (once idle) the running copy restarts on the new version.

### Notes
- Upgrading from 0.1.2 or older: after `brew upgrade`, quit VaultBar from its menu and open it once.

## [0.1.2] - 2026-10-06

### Added
- Open vaults in Finder: menu "Open in Finder" / "Unlock & Open…", `vaultbar://open/<name>`, and a Raycast "Open <Vault>" script (unlocks first if needed).
- Setting "Open in Finder after unlocking" (off by default).

### Changed
- Raycast scripts are synced on every launch.
- A copy started from Finder or `open` hands over to the supervised login agent once idle, so crash restart works right away.
- Docs: URL action table, slug naming.

## [0.1.1] - 2026-10-05

### Added
- Quit while a vault is unlocked asks: Lock All & Quit / Quit / Cancel.
- Single-instance guard.

### Changed
- Always running: the login item is now a LaunchAgent that restarts VaultBar if it crashes (not after a deliberate Quit).
- Password prompt is focused and ready to type from a click, the menu, a `vaultbar://` link or Raycast.
- Unlocked state is an amber open padlock in the menu bar; paused shows an orange warning badge.
- Icon metadata stripped.

## [0.1.0] - 2026-10-05

First release.

### Added
- Lock/unlock encrypted APFS sparse-bundle vaults from the menu bar (left-click = default vault, right-click = menu).
- Password popup; the password goes to `hdiutil` on stdin only and is never stored.
- Auto-lock on sleep, screen lock and idle, with a 1-hour pause.
- Multiple vaults, New Vault…, Add Existing Vault…, URL scheme, optional Raycast script commands.

### Notes
- Ad-hoc signed, not notarized: if macOS blocks the first launch, clear quarantine on the app.

[Unreleased]: https://github.com/roypadina/VaultBar/compare/v0.2.2...HEAD
[0.2.2]: https://github.com/roypadina/VaultBar/compare/v0.2.1...v0.2.2
[0.2.1]: https://github.com/roypadina/VaultBar/compare/v0.2.0...v0.2.1
[0.2.0]: https://github.com/roypadina/VaultBar/compare/v0.1.3...v0.2.0
[0.1.3]: https://github.com/roypadina/VaultBar/compare/v0.1.2...v0.1.3
[0.1.2]: https://github.com/roypadina/VaultBar/compare/v0.1.1...v0.1.2
[0.1.1]: https://github.com/roypadina/VaultBar/compare/v0.1.0...v0.1.1
[0.1.0]: https://github.com/roypadina/VaultBar/releases/tag/v0.1.0
