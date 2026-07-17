# WindowFocus

A tiny resident macOS tool (~100 lines of Swift) that focuses windows of a
target app by title, instantly. Pressing **Cmd+Shift+1** through
**Cmd+Shift+9** raises and focuses the window whose title starts with that
digit.

Works with any macOS app, but it's designed around Chromium's window-naming
feature: right-click the tab strip → **Name window...** → call your windows
`1`, `2`, `3`... and jump between them by hotkey. Tested with Brave;
Chrome, Edge, Vivaldi, Opera, and Chromium expose named windows identically.
Any app whose window titles you can control (terminals, for example) works
the same way.

Built as a self-written, auditable alternative to tools like Hammerspoon:
same technique (global hotkey + Accessibility API `AXRaise`), none of the
third-party surface area. Response time is a few milliseconds because the
process stays resident — unlike Shortcuts/AppleScript, which pay ~1s of
startup cost per invocation.

The tool is compiled from a single source file and wrapped in a minimal
`.app` bundle. The bundle matters: macOS attributes Accessibility
permission checks to the "responsible process," and for bare binaries
launched from a terminal that is the *terminal*, not the tool. Wrapping in
an `.app` and launching via `open` (or Login Items) makes the tool itself
the granted identity, so no terminal ever needs Accessibility permission.

This is a generic branch, feel free to check out an out-of-the-box branch that works with Brave Browser at:[BraveFocus](https://github.com/Neilos-Thumm/BraveFocus)


## How it works

- Registers global hotkeys Cmd+Shift+1..9 via the Carbon hotkey API
  (old but stable; needs no extra permission, unlike event taps which
  require Input Monitoring).
- On a keypress, uses the Accessibility (AX) API to list the target app's
  windows, finds the first title starting with the pressed digit, performs
  `AXRaise` on it, and activates the app.
- Title matching is digit-aware: `1 Research` matches digit 1, but
  `12 tabs` does not. If no window matches, the keypress silently does
  nothing.
- Runs as a background app: no Dock icon, no menu bar icon. Idle CPU is
  effectively zero. No network access, no config files, no logging.

## Requirements

- macOS (tested on macOS 14+)
- Xcode **Command Line Tools** only (`xcode-select --install`) — the full
  Xcode IDE is NOT needed.

## Setup

### 1. Choose a permanent folder

Any folder in your home directory works, e.g. `~/Scripts`. **Pick the
final location now** — the Accessibility grant and the Login Items entry
store the app's path; moving it later silently breaks both until you
re-add it in both places. Avoid iCloud-synced folders (Desktop/Documents
if iCloud sync is on) and Dropbox-style folders.

Copy `windowfocus.swift` into it.

### 2. Configure the target app

Edit the top of `windowfocus.swift`:

```swift
let targetBundleID = "com.brave.Browser"
```

Find any app's bundle ID with:

```bash
osascript -e 'id of app "Google Chrome"'
```

The hotkey combo (`hotKeyMods`) is configurable in the same place.

### 3. Compile and wrap in an .app bundle

The bundle construction below is **first-time only**. If
`WindowFocus.app` already exists (i.e. any rebuild), skip it and just
refresh the binary:
`cp windowfocus WindowFocus.app/Contents/MacOS/WindowFocus`
(see "Editing the code / recompiling").

```bash
cd ~/Scripts
swiftc windowfocus.swift -o windowfocus -framework Cocoa -framework Carbon
mkdir -p WindowFocus.app/Contents/MacOS
cp windowfocus WindowFocus.app/Contents/MacOS/WindowFocus
cat > WindowFocus.app/Contents/Info.plist << 'PLIST'
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
	<key>CFBundleExecutable</key><string>WindowFocus</string>
	<key>CFBundleIdentifier</key><string>local.windowfocus</string>
	<key>CFBundleName</key><string>WindowFocus</string>
	<key>LSUIElement</key><true/>
</dict>
</plist>
PLIST
```

Run each command on its own line (or joined with `&&`) — never collapsed
into a single line, which garbles the heredoc.

(`LSUIElement` makes it a background app — no Dock icon. This block is
idempotent: running it again on an existing setup is harmless.)

### 4. Grant Accessibility to the app (the app, not a terminal)

1. Launch it once: `open ~/Scripts/WindowFocus.app`
2. Open **System Settings → Privacy & Security → Accessibility**
3. Click **+**, navigate to `~/Scripts/WindowFocus.app`
   (press **Cmd+Shift+.** in the file picker to reveal hidden folders),
   enable it
4. Restart the tool so the new permission applies:

```bash
pkill WindowFocus
open ~/Scripts/WindowFocus.app
```

5. Name a browser window `1` (right-click tab strip → Name window...) and
   press **Cmd+Shift+1** to test.

Do NOT grant Accessibility to iTerm2/Terminal — the whole point of the
bundle is that they never need it. If a prompt names your terminal,
decline it and launch via `open` instead.

### 5. Start at login (one time)

**System Settings → General → Login Items & Extensions** → under
"Open at Login" click **+** and select **WindowFocus.app** (the bundle,
not the bare binary, not the .swift file). It now launches silently at
every login.

### 6. Clear conflicting shortcuts

- Remove any Cmd+Shift+number bindings from the Shortcuts app.
- **Cmd+Shift+3 / 4 / 5 are macOS's default screenshot shortcuts** and
  will conflict. Either remap them (System Settings → Keyboard → Keyboard
  Shortcuts → Screenshots) or change `hotKeyMods` in the source
  (e.g. `UInt32(cmdKey | optionKey)` for Cmd+Option).

## Day-to-day usage

Press Cmd+Shift+<digit>. That's the whole interface.

- Stop:    `pkill WindowFocus`
- Start:   `open ~/Scripts/WindowFocus.app`
- Status:  `pgrep -l WindowFocus`

`pkill`/`pgrep` need no permissions, so they're fine from any terminal.

## Editing the code / recompiling

```bash
cd ~/Scripts
pkill WindowFocus
swiftc windowfocus.swift -o windowfocus -framework Cocoa -framework Carbon
cp windowfocus WindowFocus.app/Contents/MacOS/WindowFocus
open ~/Scripts/WindowFocus.app
```

If hotkeys are silent after a recompile, see caveat 1 below.

## Caveats (read these)

1. **Recompiling can invalidate the Accessibility grant.** macOS ties the
   grant to the code signature; an ad-hoc-signed binary changes identity
   on every build. If hotkeys stop responding after a recompile:
   Accessibility list → **remove** WindowFocus.app (−) → **re-add** it
   (+) → relaunch. (Toggling off/on sometimes isn't enough.) If you
   iterate a lot, sign with a self-made certificate for a stable
   identity: Keychain Access → Certificate Assistant → Create a
   Certificate → type "Code Signing", then
   `codesign -s YourCertName windowfocus` before copying into the bundle.
2. **Terminal launch attribution.** Running the bare binary as
   `./windowfocus &` from a terminal makes macOS demand Accessibility for
   the *terminal* (the "responsible process"), regardless of the binary's
   own grant. Likewise, double-clicking a bare binary in Finder opens it
   via the Terminal app — same trap. Always launch through the bundle
   with `open` or Login Items. This is the reason the bundle exists.
3. **Accessibility is the broad permission.** macOS has no
   "only control one app" scope — the grant technically allows
   controlling everything on screen. What this project minimizes is
   *whose code* holds that power: ~100 readable lines, compiled locally.
   (Granting a terminal or Hammerspoon this permission is a normal,
   defensible choice too — this project just keeps the grant maximally
   narrow.)
4. **The Carbon hotkey API is deprecated** but has worked for two decades
   and still works. It's used deliberately: the modern alternative
   (CGEventTap) requires the additional Input Monitoring permission.
5. **Moving the .app breaks the grant and the Login Item** — both store
   its path, and the failure is silent. If you must move it, re-add it in
   both places afterwards.
6. **Permission changes don't affect running processes.** After any
   change in the Accessibility list, `pkill WindowFocus` and relaunch.
7. **The .swift source is independent of the running tool.** The compiled
   app works without it; keep the source only so you can edit and
   rebuild. The loose `windowfocus` binary is a build intermediate — the
   app contains its own copy.
8. **One target app per instance.** To control two apps (say Brave and
   Chrome) simultaneously, run two renamed copies with different
   `targetBundleID` and different `hotKeyMods`.

## Uninstall

```bash
pkill WindowFocus
rm -rf ~/Scripts/WindowFocus.app ~/Scripts/windowfocus ~/Scripts/windowfocus.swift
```

Then remove its entries from:

- System Settings → Privacy & Security → Accessibility
- System Settings → General → Login Items & Extensions
