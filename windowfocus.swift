// windowfocus.swift
// WindowFocus: a resident macOS hotkey daemon that focuses windows of a
// target app by title. Cmd+Shift+1 ... Cmd+Shift+9 raise and focus the
// window whose title starts with that digit.
//
// Works with any macOS app, but designed around Chromium's "Name window..."
// feature (right-click the tab strip): name your browser windows "1", "2",
// ... and jump between them instantly. Tested with Brave; Chrome, Edge,
// Vivaldi, Opera, and Chromium behave identically.
//
// Build:  swiftc windowfocus.swift -o windowfocus -framework Cocoa -framework Carbon
// Run:    open WindowFocus.app   (after wrapping in a bundle, see README)

import Cocoa
import Carbon.HIToolbox

// ---- Configuration -------------------------------------------------------
// The app whose windows to control. Find any app's bundle ID with:
//   osascript -e 'id of app "Google Chrome"'
// Examples:
//   Brave:    com.brave.Browser        Chrome:  com.google.Chrome
//   Edge:     com.microsoft.edgemac    Vivaldi: com.vivaldi.Vivaldi
//   Opera:    com.operasoftware.Opera  Chromium: org.chromium.Chromium
let targetBundleID = "com.brave.Browser"

let hotKeyMods = UInt32(cmdKey | shiftKey)   // Cmd+Shift

// Trigger keys: number row 1-9 (index 0 = "1", index 8 = "9")
let numberKeyCodes: [UInt32] = [
    UInt32(kVK_ANSI_1), UInt32(kVK_ANSI_2), UInt32(kVK_ANSI_3),
    UInt32(kVK_ANSI_4), UInt32(kVK_ANSI_5), UInt32(kVK_ANSI_6),
    UInt32(kVK_ANSI_7), UInt32(kVK_ANSI_8), UInt32(kVK_ANSI_9)
]
// --------------------------------------------------------------------------

func titleMatches(_ title: String, digit: String) -> Bool {
    // Starts with the digit, and the next character (if any) is not another
    // digit — so "1 Research" matches digit 1, but "12 tabs" does not.
    guard title.hasPrefix(digit) else { return false }
    if title.count == digit.count { return true }
    let next = title[title.index(title.startIndex, offsetBy: digit.count)]
    return !next.isNumber
}

func focusTargetWindow(digit: String) {
    // Find the running target app
    guard let app = NSRunningApplication
        .runningApplications(withBundleIdentifier: targetBundleID)
        .first else { return }

    // Ask the Accessibility API for its windows
    let axApp = AXUIElementCreateApplication(app.processIdentifier)
    var windowsRef: CFTypeRef?
    guard AXUIElementCopyAttributeValue(axApp, kAXWindowsAttribute as CFString, &windowsRef) == .success,
          let windows = windowsRef as? [AXUIElement] else { return }

    for window in windows {
        var titleRef: CFTypeRef?
        guard AXUIElementCopyAttributeValue(window, kAXTitleAttribute as CFString, &titleRef) == .success,
              let title = titleRef as? String else { continue }

        if titleMatches(title, digit: digit) {
            AXUIElementPerformAction(window, kAXRaiseAction as CFString)
            app.activate()
            return
        }
    }
}

// ---- Startup -------------------------------------------------------------

// Check/request Accessibility permission (shows the system prompt if missing)
let promptKey = kAXTrustedCheckOptionPrompt.takeUnretainedValue() as String
let trusted = AXIsProcessTrustedWithOptions([promptKey: true] as CFDictionary)
if !trusted {
    print("Grant Accessibility permission in System Settings, then relaunch.")
}

// One shared handler for all hotkeys; the pressed hotkey's id is the digit
var eventSpec = EventTypeSpec(eventClass: OSType(kEventClassKeyboard),
                              eventKind: UInt32(kEventHotKeyPressed))

InstallEventHandler(GetApplicationEventTarget(), { _, event, _ -> OSStatus in
    var hkID = EventHotKeyID()
    GetEventParameter(event,
                      EventParamName(kEventParamDirectObject),
                      EventParamType(typeEventHotKeyID),
                      nil,
                      MemoryLayout<EventHotKeyID>.size,
                      nil,
                      &hkID)
    focusTargetWindow(digit: String(hkID.id))
    return noErr
}, 1, &eventSpec, nil, nil)

// Register Cmd+Shift+1 ... Cmd+Shift+9, using id = the digit itself
var hotKeyRefs = [EventHotKeyRef?](repeating: nil, count: numberKeyCodes.count)
for (index, keyCode) in numberKeyCodes.enumerated() {
    let digit = UInt32(index + 1)
    RegisterEventHotKey(keyCode, hotKeyMods,
                        EventHotKeyID(signature: OSType(0x57464b53), id: digit),
                        GetApplicationEventTarget(), 0, &hotKeyRefs[index])
}

// Run as a background app (no Dock icon, no menu bar)
NSApplication.shared.setActivationPolicy(.prohibited)
NSApplication.shared.run()
