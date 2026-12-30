<div align="center">

<img src="docs/AppIcon-1024.png" alt="VaultBar app icon" width="160">

# VaultBar

### Your encrypted vaults, one click from the menu bar.

A small native **macOS** menu bar app that locks and unlocks encrypted disk-image vaults
(AES-256 APFS sparse bundles), and locks them again on sleep, screen lock or idle.
The password is never stored anywhere.

[![macOS](https://img.shields.io/badge/macOS-14%2B-000000?logo=apple&logoColor=white)](https://www.apple.com/macos/)
[![Swift](https://img.shields.io/badge/Swift-6-F05138?logo=swift&logoColor=white)](https://swift.org)
[![Universal](https://img.shields.io/badge/Apple%20Silicon%20%2B%20Intel-universal-555555?logo=apple&logoColor=white)](#requirements)
[![Release](https://img.shields.io/github/v/release/roypadina/VaultBar?logo=github&label=release)](https://github.com/roypadina/VaultBar/releases/latest)
[![Homebrew](https://img.shields.io/badge/brew-roypadina%2Ftap-FBB040?logo=homebrew&logoColor=white)](https://github.com/roypadina/homebrew-tap)
[![CI](https://github.com/roypadina/VaultBar/actions/workflows/ci.yml/badge.svg)](https://github.com/roypadina/VaultBar/actions/workflows/ci.yml)
[![Website](https://img.shields.io/badge/website-apps.roypadina-2F62E6)](https://apps.roypadina.synology.me/apps/vaultbar/)
[![License: MIT](https://img.shields.io/badge/License-MIT-green.svg?logo=opensourceinitiative&logoColor=white)](LICENSE)
[![PRs welcome](https://img.shields.io/badge/PRs-welcome-brightgreen.svg)](CONTRIBUTING.md)
[![Stars](https://img.shields.io/github/stars/roypadina/VaultBar?style=social)](https://github.com/roypadina/VaultBar/stargazers)
[![Ko-fi](https://img.shields.io/badge/Ko--fi-support-F16061?logo=ko-fi&logoColor=white)](https://ko-fi.com/roypadina)

```bash
brew install --cask roypadina/tap/vaultbar
```

<br>

<img src="docs/demo.gif" alt="VaultBar in action: a click on the menu bar icon opens the panel with the vault's Unlock button, the password is typed and never stored, the panel then shows the vault as unlocked with Lock and Open in Finder, and after idle time it locks itself again" width="720">

<br>

<picture><source media="(prefers-color-scheme: dark)" srcset="docs/screenshots/panel-dark.png"><img src="docs/screenshots/panel.png" alt="The panel under the menu bar icon: 1 vault is unlocked, a card for Personal with Unlock and Unlock &amp; Open, a card for Work with Lock and Open in Finder" width="400"></picture>

<br>

<img src="docs/screenshots/settings.png" alt="VaultBar Settings: two vaults, auto-lock options, panic hotkey, launch at login and the Raycast scripts folder" width="420">
&nbsp;
<img src="docs/screenshots/newvault.png" alt="VaultBar New Vault window: name, folder, size, password and confirmation, with a reminder to save the password first" width="420">

</div>

---

## Why VaultBar

- **Your password is never stored.** Not in the Keychain, not on disk, not in the clipboard. It goes to macOS's own disk-image tools through a pipe, and a person types it every time.
- **It locks itself.** Sleep, screen lock or idle: the vault unmounts without you remembering to. A panic hotkey locks everything at once.
- **One click, native, scriptable.** A menu bar icon, plus a `vaultbar` command line, `vaultbar://` links and Raycast scripts. Built on macOS's own AES-256 APFS images: no kernel extension, no FUSE. Its only network use is an update check (only if you allow it when asked), one anonymous usage report a day that you can turn off, and a bug report or feature request when you send one; see [Privacy](#privacy). It never sends vault names, paths or passwords.

### VaultBar vs Cryptomator and VeraCrypt

A short, honest comparison. VaultBar is a small front end for macOS's built-in encrypted disk images, not a new encryption product.

| | **VaultBar** | Cryptomator | VeraCrypt |
|---|---|---|---|
| Platforms | macOS only | macOS, Windows, Linux, iOS, Android | macOS, Windows, Linux |
| How it encrypts | macOS's own AES-256 APFS images (`hdiutil` / `diskutil`) | Its own per-file encryption in a folder | Its own volumes (needs macFUSE on a Mac) |
| Cloud sync | Warns about it; one big image is a poor fit for sync | Built for it (file by file) | Poor fit (one big container) |
| Kernel extension or FUSE | None | FUSE-style mount (macFUSE or FUSE-T) | macFUSE |
| Auto-lock | On sleep, screen lock and idle | Idle (and manual lock) | Auto-dismount options (logoff, screen saver, power saving, inactivity) |
| Panic hotkey, URL scheme, built-in CLI | Yes | No (a separate CLI project exists) | CLI |
| Cross-platform vault you can open anywhere | No, macOS only | Yes | Yes |
| Hidden volumes, plausible deniability | No | No | Yes |
| Independent security audits | No (it is a thin wrapper, but the code is small and open) | Yes | Yes |
| Price | Free, MIT | Free for desktop, paid mobile apps | Free |

**Choose Cryptomator** to sync encrypted files through a cloud service or to open the same vault on other systems.
**Choose VeraCrypt** for hidden volumes or a container that works on every desktop OS.
**Choose VaultBar** if you only use a Mac, want the vault one click away, and prefer macOS's own encryption with no extra drivers.
Comparison from each project's public docs at the time of writing; check their sites for current details.

## Features

- **One panel** — click the menu bar icon: a card per vault with its state and its buttons (Unlock… and **Unlock & Open…**,
  or Lock and **Open in Finder**), Lock All, Pause Auto-Lock, History and Settings. Return presses the default vault's button,
  the arrow keys pick another vault, ⌘O opens it.
- **Missing vaults** — a vault whose file isn't where VaultBar expects it (moved, deleted, or its disk or cloud folder is away)
  says **Missing** and where the file should be, instead of asking for the password. It comes back by itself once the file is there.
- **Or one click** — **Settings → Clicking the icon → Unlocks or locks the default vault**: no panel in between. The menu then has
  **Show Panel**.
- **The menu** — right-click (or Control-click) the icon, or press ⋯ in the panel, for every command, with New Vault…, Add
  Existing Vault…, the Guide and Quit.
- **Welcome window** on first launch (once, also after an update): where the icon lives, that the password is never
  stored, a **Launch at login** switch and a first step. Reopen it from **Settings → Welcome Guide…**.
- **VaultBar Guide** in the menu bar menu (also in About and Settings) opens a short tour. After an update with new
  features, a short What's New window shows them once.
- **Icon hidden by a full menu bar?** Open VaultBar again from Applications or Raycast: it opens Settings. While a
  window is open, VaultBar shows a Dock icon and a real menu bar (About, Settings…, Hide, Quit, Edit, Window).
- **Open in Finder after unlocking** (optional setting), or per vault with Open / `vaultbar://open`.
- **Read-only unlock**: per vault by default, or once with ⌥ in the menu ("Unlock Read-Only…"), `?readonly=1` or
  `vaultbar unlock --readonly`. The password prompt shows the mode ("Work — Read-Only" with a blue icon, "Work — Read & Write"
  with an amber one) with a **Read & Write | Read-Only** switch you can flip before pressing Enter (⌘R). Nothing can be written
  to a read-only mount, and a forced lock can't lose anything.
- **Private mount**: per vault, mount at a folder you choose (e.g. `~/Vaults/mnt/Work`) instead of `/Volumes`, and
  optionally **hidden from Finder** (`-nobrowse`: not in the sidebar, Desktop or file pickers). The folder exists
  only while the vault is unlocked: VaultBar creates it (mode 700) right before unlocking and removes it after
  locking, also when the vault is ejected some other way (Finder, `hdiutil detach`, another app), so a locked vault
  leaves no empty folder anything could write into. It refuses a non-empty folder and any
  folder that syncs to a cloud.
- **Command line**: `vaultbar status --json`, `vaultbar path Work`, `vaultbar unlock Work --wait 60`, … (see below).
- **Panic lock**: a global hotkey (default ⌃⌥⌘L, no Accessibility permission) locks every vault at once, forcing busy
  ones unless you turn that off. ⌥-click the icon to lock all without forcing; `vaultbar://lockall`.
- **Notifications** when idle or screen-lock auto-lock locks a vault (sleep locks are silent), before idle auto-lock
  force-locks a busy one (with **Keep unlocked 15 min**), and when a lock fails (sleep included). The wording never names a vault: notifications can show on the lock screen.
  macOS asks for the notification permission after your first unlock, not at launch.
- **History**: the panel and the menu show the last event ("Last: Locked Work (idle 15 min), 10:42"); **History** lists the last
  50. Kept in memory only.
- **Change password…** (Settings, per vault, while it's locked), with a check that the new password opens the image.
- **Unlock prompt hints**: Caps Lock and the current keyboard layout, the usual causes of a "wrong" password.
  VoiceOver announces the prompt; Settings controls are labelled.
- **Password popup** that never saves anything: no Keychain, no "remember password", no clipboard.
- **Auto-lock**, for every vault:
  - on **sleep**: forced, immediately;
  - on **screen lock**: clean unmount; if a file is still open, forced after 30 s, but only if the screen is still locked;
  - after **N idle minutes**: clean unmount; if busy, forced after 60 s, but only if you're still away.
- **Pause Auto-Lock for 1 Hour** — for long unattended jobs that work inside a vault (idle only counts keyboard and
  mouse). Sleep still locks. The icon gets a warning badge; the pause ends after an hour, on Resume, or on quit.
- **New Vault…** creates an encrypted AES-256 APFS sparse bundle, warns about weak passwords and about folders that
  sync to a cloud (iCloud Drive, Desktop & Documents, `~/Library/CloudStorage`, Syncthing, Synology Drive).
- **Add Existing Vault…** for any encrypted `.sparsebundle` or `.dmg` (unencrypted images are rejected).
- **URL scheme** and optional **Raycast Script Commands**.
- **Always running**: the login item is a LaunchAgent (`~/Library/LaunchAgents/com.padina.vaultbar.login.plist`),
  so macOS starts VaultBar at login and restarts it if it ever crashes (not after you choose Quit). Exactly one copy
  runs, and (from 0.2.1 on) never zero: when one copy hands over to another (a copy you started yourself handing
  over to the supervised one once it's idle, or an upgrade), the old copy quits only after the new one has confirmed
  it is running. No Dock icon, except while one of its windows is open.
- **Quit asks first** while a vault is unlocked, since auto-lock stops while VaultBar is closed:
  **Lock All & Quit**, **Quit** or **Cancel**.

Menu bar icon: a monochrome notebook with a closed padlock when everything is locked; an **amber open padlock** as
soon as any vault is unlocked (however it was mounted: VaultBar, Finder, Terminal); an **orange warning badge** while
auto-lock is paused; an **orange question mark** when a vault's file is missing and nothing is unlocked or paused.

## Install

## Requirements

macOS 14 Sonoma or later · Apple Silicon and Intel (universal binary)

```bash
brew install --cask roypadina/tap/vaultbar
```

**Not notarized.** VaultBar is signed with a self-made certificate (no paid Apple Developer ID), so macOS may block the first launch. Open
**System Settings → Privacy & Security**, scroll down and click **Open Anyway** (right-click → Open no longer works on macOS 15+),
or clear quarantine once:

```bash
xattr -dr com.apple.quarantine /Applications/VaultBar.app
```

Or download `VaultBar.zip` from the [latest release](https://github.com/roypadina/VaultBar/releases/latest),
unzip it and move `VaultBar.app` to `/Applications`.

**Updates** from inside the app (0.4.0 and later): on its second launch VaultBar asks once whether to check for updates automatically. With your yes it checks once a day (it downloads the release feed from GitHub and sends nothing about you) and asks before installing a new version. Check by hand with **Check for Updates…** in the menu bar menu, About or Settings. Updates are signed and need no `xattr` step. Installing one quits VaultBar without the "Quit VaultBar?" prompt and starts the new version; any unlocked vault stays unlocked, and auto-lock is off for the few seconds in between.

**Upgrades** (`brew upgrade --cask vaultbar`) are picked up automatically: within about 30 s, once nothing is in
progress, the running VaultBar starts the new version and quits as soon as it has taken over, so from 0.2.1 on
auto-lock never stops. The upgrade from 0.2.0 or older still runs the old version's restart, which can leave
VaultBar stopped for 1–2 s (coming from 0.1.2 or older, quit VaultBar and open it once after upgrading).

## Usage

1. Click the menu bar icon → **New Vault…** (or **Add Existing Vault…**). Once you have a vault, both are in the ⋯ menu.
2. **Save the password in your password manager first.** There is no recovery key.
3. Click the icon and then **Unlock…** or **Lock** (or press Return for your default vault). The password prompt is ready to type right away (also when opened from
   Raycast or a `vaultbar://` link); Enter unlocks, Esc cancels. The vault mounts in Finder like any disk.
4. Once per new vault, stop Spotlight from indexing it (VaultBar shows the command with a Copy button):
   `sudo mdutil -i off "/Volumes/<volume name>"`.

If a vault is busy when you lock it, VaultBar asks before forcing it. Forcing can lose unsaved changes in open apps.

Hold ⌥ in the menu to swap **Unlock…** for **Unlock Read-Only…** (or **Unlock Read-Write…** for a vault that unlocks
read-only by default). ⌥-click the menu bar icon to lock everything. The menu shows "(read-only)" for read-only mounts.

## Config

`~/.config/vaultbar/vaults.json` (mode 600, never holds a password). Settings edits it for you:

```json
{
  "defaultVault": "Personal",
  "autoLock": { "onSleep": true, "onScreenLock": true, "idleMinutes": 15 },
  "launchAtLogin": true,
  "raycastScriptsDir": "~/Raycast",
  "openAfterUnlock": false,
  "iconClick": "panel",
  "panicHotkey": "ctrl-opt-cmd-L",
  "panicForces": true,
  "vaults": [
    { "name": "Personal", "imagePath": "~/Vaults/Personal.sparsebundle" },
    { "name": "Work", "imagePath": "~/Vaults/Work.sparsebundle",
      "mountPoint": "~/Vaults/mnt/Work", "hidden": true, "readOnly": true }
  ]
}
```

- `idleMinutes: 0` turns idle locking off. `raycastScriptsDir` is optional (no scripts without it).
- `openAfterUnlock: true` opens the vault in Finder after every unlock: Unlock… in the panel and the menu,
  `vaultbar://unlock` and the Raycast Unlock script. Default `false`.
- `iconClick`: what a click on the menu bar icon does, `panel` (default) or `defaultVault` (unlocks or locks it).
- Per vault, all optional: `mountPoint` (a private mount folder; without it macOS uses `/Volumes/<volume>`), `hidden`
  (`-nobrowse`), `readOnly` (the default unlock mode).
- `panicHotkey`: `ctrl-opt-cmd-L` (default), `ctrl-opt-cmd-K`, `ctrl-shift-cmd-L`, `opt-shift-cmd-L` or `off`.
  `panicForces: false` makes it ask for busy vaults instead of forcing them.
- Vaults are matched by their image file, so a volume that macOS renamed to `Personal 1` still shows the right state.
- Removing a vault in Settings only removes it from the list. VaultBar never deletes an image file.

## URL scheme

```
vaultbar://unlock/<name>
vaultbar://lock/<name>
vaultbar://toggle/<name>
vaultbar://open/<name>
vaultbar://unlock/<name>?readonly=1
vaultbar://lockall
```

The name is URL-encoded (`My%20Vault`); an empty name means the default vault.

- **unlock** shows the password popup; it does nothing if the vault is already unlocked. With `openAfterUnlock`,
  Finder opens the vault afterwards.
- **lock** locks (asks before forcing a busy vault). **toggle** locks or unlocks.
- **open** opens the vault in Finder; if it is locked, it asks for the password first, then opens it.
  Cancel does nothing.
- `?readonly=1` (or `0`) overrides the vault's read-only setting for that unlock. **lockall** locks every vault
  (asks before forcing a busy one).

## Command line

The cask links `vaultbar` into your PATH (built from source: `/Applications/VaultBar.app/Contents/MacOS/VaultBar`
with the same arguments).

```
vaultbar status [--json]
vaultbar path [<vault>]
vaultbar lock [<vault>] [--wait <seconds>]
vaultbar lock --all [--wait <seconds>]
vaultbar unlock [<vault>] [--readonly] [--wait <seconds>]
vaultbar open [<vault>]
```

No `<vault>` means the default vault. `status` and `path` only read (`status` says `missing` when a vault's file
is gone, `--json` adds `"missing": true`); `lock`, `unlock` and `open` send the matching
`vaultbar://` link, which also starts VaultBar if it isn't running (`lock <vault>` doesn't, if that vault is already locked). **`unlock` never takes a password** (not from
arguments, the environment or stdin): it opens the same popup, and a person types it. `--wait` waits until the vault
is unlocked (then prints its path) or locked.

| Exit code | Meaning |
|---|---|
| 0 | done |
| 1 | locked / not mounted (`path`), or VaultBar couldn't be reached |
| 2 | no such vault (or no default vault) |
| 3 | `--wait` timed out |
| 64 | usage error (unknown command or option) |

```bash
vaultbar unlock Work --wait 60 && my-agent --root "$(vaultbar path Work)"; vaultbar lock Work
```

## Raycast

Pick your Raycast script directory in **Settings → Raycast Script Commands**. VaultBar then keeps three scripts per
vault there, **Unlock**, **Lock** and **Open** (`vaultbar-unlock-<slug>.sh`, `vaultbar-lock-<slug>.sh`,
`vaultbar-open-<slug>.sh`). The slug is the vault name in lowercase, with spaces and symbols turned into dashes
(e.g. `My Vault` → `my-vault`). VaultBar updates the scripts on every launch and when you add, rename or remove a
vault. Each script only runs `open "vaultbar://unlock|lock|open/<name>"`; the password goes into VaultBar's popup,
never through Raycast. VaultBar only ever deletes scripts it wrote itself (marked
`# @raycast.packageName VaultBar`).

## Security model

- **The password is never stored**: not on disk, in the Keychain, in the config, in logs, in process arguments,
  environment variables or the clipboard.
- It reaches `hdiutil attach -stdinpass` / `diskutil image --stdinpassphrase create` only through a pipe on the child
  process's stdin, closed right after writing. An empty password is refused before any tool runs, so the system's
  own disk-image password dialog (with its "Remember password in my keychain" box) never appears.
- Password bytes are zeroed after use. Best effort: the Swift `String` the text field hands over can't be wiped.
- **Change password…** uses `diskutil image --stdinpassphrase chpass` (old and new password on stdin), then checks
  that the new one opens the image. It re-wraps the key; it does not re-encrypt the data, so copies of the image made
  before the change (backups, snapshots) still open with the old password. For a full re-key, create a new vault and
  copy the files over.
- The command line and the URL scheme have no password parameter; unlocking always means a person typing.
- Notifications never name a vault (they can show on the lock screen). History is kept in memory only.
- Lock events are logged (vault name and reason only) under the `com.padina.vaultbar` subsystem:
  `log show --predicate 'subsystem == "com.padina.vaultbar"' --info --last 1h`.
- Encryption is macOS's own (DiskImages, AES-256). VaultBar is a front end. Network use: the update check (only if you allow it when asked; it downloads the release feed from GitHub and sends nothing about you), one anonymous usage report a day, and a bug report or feature request when you send one. See [Privacy](#privacy); none of it ever holds a vault name, path or password.

## Where plaintext can leak

VaultBar keeps the vault itself locked, but macOS and your apps can keep copies or traces of what you opened:

- **QuickLook thumbnails**: previews of vault files stay in the QuickLook cache after locking. Clear it with
  `qlmanage -r cache`.
- **Recent items**: apps' Open Recent lists and Finder's Recents remember file names and paths (in
  `~/Library/Application Support/com.apple.sharedfilelist`). The files stay locked; the names don't.
- **Screenshots** of vault content land on your Desktop (or wherever screenshots go), outside the vault.
- **Clipboard managers** keep whatever you copied from vault documents.
- **Local AI / LLM apps** store conversations, tool results and logs (often in a folder in your home directory).
  Anything a model read from the vault can stay there.
- **Spotlight**: turn indexing off for each vault once (`sudo mdutil -i off "<mount point>"`).

Safe by construction: the volume's own Trash (`.Trashes`) and document versions (`.DocumentRevisions-V100`) live
inside the encrypted image; swap is encrypted on Apple silicon and with FileVault; Time Machine backs up the image's
encrypted bands, not the decrypted files.

## Build from source

Requires Xcode or the Xcode command line tools (Swift 6).

```bash
git clone https://github.com/roypadina/VaultBar.git
cd VaultBar
swift test
Scripts/package_app.sh               # writes dist/VaultBar.app
ditto dist/VaultBar.app /Applications/VaultBar.app
open /Applications/VaultBar.app
```

`RELEASE=1 Scripts/package_app.sh` also writes `dist/VaultBar.zip`. The package script builds a universal (arm64 + x86_64) app. `Scripts/make_icons.sh` regenerates the icons
from `Assets/icons/*.svg` (needs `brew install librsvg`). An end-to-end test with a throwaway vault in `.scratch/`:
`VAULTBAR_E2E=1 swift test --filter endToEnd`. `Scripts/e2e_launchd.sh` tests "always one copy running" against
launchd (hand-off, an upgrade, a crash) with a separate headless test build. See [CONTRIBUTING.md](CONTRIBUTING.md).

## Uninstall

```bash
brew uninstall --zap --cask vaultbar
```

Or run `vaultbar --unregister-login-item` (or turn off **Launch at login** in Settings), quit it, drag
`/Applications/VaultBar.app` to the Trash, and delete `~/.config/vaultbar`. Your vault images stay where they are.
`--unregister-login-item` locks every unlocked vault first. It locks what it can; if one can't be locked (e.g. it's
busy), the login item stays and it exits 1. `--force` force-locks busy ones (unsaved changes in open apps may be lost).
If the config exists but can't be read, or the list of mounted images can't be read, it changes nothing and exits 1.

## Feature requests and contributions

The quickest way is from the app: **Report a Bug…** or **Request a Feature…** in the VaultBar menu. No GitHub account needed; your report becomes a public GitHub issue, so leave out anything private.

Or on GitHub: have an idea for VaultBar? [Request a feature](https://github.com/roypadina/VaultBar/issues/new?template=feature_request.yml) and say what you're trying to do; that matters more than the exact feature. Found a bug? [Report it](https://github.com/roypadina/VaultBar/issues/new?template=bug_report.yml).

Code is welcome too: small, focused pull requests, and an issue first for anything bigger. See [CONTRIBUTING.md](CONTRIBUTING.md).

Tipped on [Ko-fi](https://ko-fi.com/roypadina)? Add your Ko-fi name to the request and it goes to the front of my queue. It's a thank-you, not a purchase: no promise on what ships or when.

## Privacy

**Usage data (on by default).** Once a day VaultBar sends one anonymous report, so I can see which versions and settings are used and what to fix next. The report never holds a vault name, path, mount folder, password or anything that identifies you. It holds:

- a random ID made on your Mac (not tied to you, your Mac or your Apple ID), the day, the app version and build, the macOS major version (for example 27), Apple Silicon or Intel, and your language;
- how long ago VaultBar was installed, in ranges (0, 1, 2–7, 8–30, 31–90, 91+ days);
- which of my other apps are installed on this Mac: only their names, checked against a fixed list of my apps (for example MeetAlert or PullPing);
- which settings are on: booleans, choices and count ranges (0, 1–2, 3–5, 6–10, 11+), such as how many vaults you have, which auto-lock triggers are on, whether the idle time is the default, whether the panic hotkey is on (and which of the 4 presets, by number), whether a default vault is set, what a click on the icon does and whether Raycast scripts are written ([the full list](Sources/VaultBarApp/AppController.swift), `usageSettings()`);
- how VaultBar was installed (Homebrew, downloaded into Applications, or elsewhere; found from Homebrew's folder names and links, no file is read) and its update settings (automatic checks on, off or not asked yet, automatic install on/off, whether you skipped a version);
- counts since the last report: launches, launches after a run that did not quit normally (a crash, force quit or power loss), Settings, the Guide and What's New opened by you, vaults unlocked, locks by you, auto-locks (sleep, screen lock, idle), panic-hotkey locks, and which button you chose on the feedback and Ko-fi cards.

The complete list of fields is one function: `UsageData.report` in [UsageData.swift](Sources/VaultBarApp/UsageData.swift). The report goes through a small relay I run on Cloudflare, which stores it and forwards it to [TelemetryDeck](https://telemetrydeck.com) (EU-hosted, built for privacy). Neither stores your IP address. The first report waits at least 24 hours after you install or update to a version that has the switch.

**Turn it off:** Welcome, Settings → Usage Data, or `defaults write com.padina.vaultbar usageDataEnabled -bool false`. Off deletes the random ID and any counts not yet sent, and nothing more is sent.

**Bug reports and feature requests** you send from the app go through the same relay and become public GitHub issues. They hold what you type, the app and Mac details shown under the checkbox (app and macOS version, Apple Silicon or Intel, launch at login on/off, whether the login agent is loaded, how many vaults you have; ticked by default, untick to leave them out) and how long the form was open (a bot check, not kept). They never hold vault names, paths or the History window. Source builds (without the release relay) open GitHub in your browser instead and send nothing.

## More Mac apps by Roy

Free, open-source Mac menu-bar apps and terminal tools, all on one site: **[apps.roypadina.synology.me](https://apps.roypadina.synology.me/)**.

- [LanGuard](https://apps.roypadina.synology.me/apps/languard/) — Wi-Fi off when you're wired. Back on when you're not.
- [SmartHiddenBar](https://apps.roypadina.synology.me/apps/smarthiddenbar/) — Hide the menu bar clutter. Reach it in one click.
- [Window Organizer](https://apps.roypadina.synology.me/apps/window-organizer/) — Clear the desk in one keystroke.
- [Obsidian Vault Git Watcher](https://apps.roypadina.synology.me/apps/obsidian-vault-git-watcher/) — Never leave a vault uncommitted again.

## Support

If VaultBar keeps your private files one click away (and locked when you walk off), you can support its
development — it's optional and always appreciated.

Once in a while, VaultBar asks too. A small receipt card shows up about 10 seconds after you lock a vault. It only appears after you have locked vaults more than 20 times with VaultBar, and at most 3 times a year. "Ask me in 2 weeks" snoozes it, and "Nope, don't ask again" keeps it away until the next major version. If you unlock a vault or open a VaultBar window while the card is still open, it closes and counts as a snooze; one left unanswered for 5 minutes, or when you step away (2 minutes without input, sleep or screen lock), fades and counts as a snooze too. It never shows after an auto-lock or while auto-lock is paused, never takes keyboard focus, and its counts stay on your Mac.

[![Support me on Ko-fi](https://ko-fi.com/img/githubbutton_sm.svg)](https://ko-fi.com/roypadina)

A ⭐ on the repo helps just as much.

## License

[MIT](LICENSE) © Roy Padina
