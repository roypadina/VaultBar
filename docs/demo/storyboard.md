# VaultBar demo — storyboard (13.2 s, loops)

What it shows: how VaultBar works (a click opens the panel, the password is never stored, Lock and Open in Finder, auto-lock) and why it is
worth installing (an open vault locks itself).

Real code: the app's own sources (`Sources/VaultBarApp` without `main.swift` and `Updates.swift`, which `stubs.swift` stands in for),
compiled unchanged together with the real `Sources/VaultBarCore` and PadinaDesignSystem as static modules. The panel is `VaultPanelView`
over a preview controller; `PasswordPanel` is filled with its own `configure(vault:readOnly:message:)` and its real content view is handed to the
kit's window chrome. Status glyphs are the app's real
`Assets/icons/menubar-{locked,notebook,unlocked}@2x.png`, composed the way `AppController.statusImage` does. The password field's focus ring and caret are drawn by the scene (cacheDisplay skips both; accent 0.5 alpha, 3 pt, like the Obsidian Vault Git Watcher demo). Fake data: one vault "Work" (default), password typed as dots, clock 9:41–9:57.

| # | Scene | Start | Dur | What happens | Caption |
|---|-------|-------|-----|--------------|---------|
| 1 | locked | 0.0 | 1.8 | Menu bar only, clock 9:41. Status item: the locked notebook glyph (template, white). | Your locked vault sits in the menu bar |
| 2 | unlock | 1.8 | 5.2 | Cursor glides to the icon, click: the panel opens ("Your vault is locked", one card for Work). Click on Unlock…: the panel closes and the real unlock window appears. Ten dots are typed, Return: it closes at once, the glyph turns to the unlocked notebook with the amber badge 0.3 s later. | Unlock, type the password. It is never stored. |
| 3 | panel | 7.0 | 3.4 | Clock 9:42. Cursor glides to the icon, click: the panel says "1 vault is unlocked", the card has Lock and Open in Finder. The cursor rests on Lock, then clicks the desktop: the panel closes at once. | Lock it, open it in Finder, or Lock All |
| 4 | auto-lock | 10.4 | 2.8 | No cursor. Unlocked glyph at clock 9:56; at 0.9 s the clock reads 9:57 (15 idle minutes) and the glyph flips back to locked. Holds locked (≈ scene 1: clean loop). | Sleep, screen lock or idle: it locks itself |

Transitions: 0.2 s crossfade between scenes; captions fade old 0–0.12 s / new 0.12–0.35 s (never two pills at once); the last 0.2 s
dissolves into scene 1's first frame (clean loop).
Cursor: system arrow (`NSCursor.arrow`), eased glides, click = dip + white ripple; visible only while it points at something.
Render: `./render.sh` (swiftc: real VaultBarCore static lib, PadinaDesignSystem, kit + scene + the app's real sources; 30 fps frames; encode).
Never mounts or unlocks anything, never launches VaultBar: both are only ever drawn into a bitmap.
