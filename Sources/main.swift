import AppKit
import Carbon
import ServiceManagement

/// A Control + Option + key shortcut.
struct Shortcut {
    let keyCode: Int
    let key: String  // key as a menu item displays it
    let title: String
    let action: Action
}

func arrow(_ key: Int) -> String { String(UnicodeScalar(key)!) }

let sections: [(title: String, shortcuts: [Shortcut])] = [
    ("Height", [
        Shortcut(keyCode: kVK_ANSI_Y, key: "y", title: "Top Half", action: .topHalf),
        Shortcut(keyCode: kVK_ANSI_N, key: "n", title: "Bottom Half", action: .bottomHalf),
        Shortcut(keyCode: kVK_ANSI_H, key: "h", title: "Full Height", action: .fullHeight),
    ]),
    ("Width", [
        Shortcut(keyCode: kVK_ANSI_U, key: "u", title: "1/6 Width", action: .width(sixths: 1)),
        Shortcut(keyCode: kVK_ANSI_I, key: "i", title: "2/6 Width", action: .width(sixths: 2)),
        Shortcut(keyCode: kVK_ANSI_J, key: "j", title: "3/6 Width", action: .width(sixths: 3)),
        Shortcut(keyCode: kVK_ANSI_K, key: "k", title: "4/6 Width", action: .width(sixths: 4)),
        Shortcut(keyCode: kVK_ANSI_M, key: "m", title: "5/6 Width", action: .width(sixths: 5)),
        Shortcut(keyCode: kVK_ANSI_Comma, key: ",", title: "Full Width", action: .width(sixths: 6)),
    ]),
    ("Move", [
        Shortcut(keyCode: kVK_LeftArrow, key: arrow(NSLeftArrowFunctionKey), title: "Left", action: .moveLeft),
        Shortcut(keyCode: kVK_RightArrow, key: arrow(NSRightArrowFunctionKey), title: "Right", action: .moveRight),
        Shortcut(keyCode: kVK_UpArrow, key: arrow(NSUpArrowFunctionKey), title: "Up", action: .moveUp),
        Shortcut(keyCode: kVK_DownArrow, key: arrow(NSDownArrowFunctionKey), title: "Down", action: .moveDown),
    ]),
    ("Window", [
        Shortcut(keyCode: kVK_Return, key: "\r", title: "Fill Screen", action: .fill),
        Shortcut(keyCode: kVK_Delete, key: "\u{8}", title: "Restore", action: .restore),
    ]),
]
let shortcuts = sections.flatMap(\.shortcuts)

final class AppDelegate: NSObject, NSApplicationDelegate {
    private let windowManager = WindowManager()
    private var hotKeys: HotKeys!
    private var statusItem: NSStatusItem!

    func applicationDidFinishLaunching(_ notification: Notification) {
        // Shows the "allow Accessibility access" prompt if we don't have it yet.
        AXIsProcessTrustedWithOptions([kAXTrustedCheckOptionPrompt.takeUnretainedValue(): true] as CFDictionary)

        hotKeys = HotKeys(shortcuts.map { ($0.keyCode, $0.action) }) { [windowManager] action in
            windowManager.perform(action)
        }
        statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        statusItem.button?.image = NSImage(systemSymbolName: "rectangle.split.3x1", accessibilityDescription: "Tiler")
        statusItem.menu = makeMenu()
    }

    private func makeMenu() -> NSMenu {
        let menu = NSMenu()
        let failed = shortcuts.filter { hotKeys.failedKeyCodes.contains($0.keyCode) }
        if !failed.isEmpty {
            menu.addItem(withTitle: "Shortcuts taken by another app:", action: nil, keyEquivalent: "")
            menu.addItem(withTitle: failed.map(\.title).joined(separator: ", "), action: nil, keyEquivalent: "")
            menu.addItem(.separator())
        }

        for section in sections {
            menu.addItem(.sectionHeader(title: section.title))
            for shortcut in section.shortcuts {
                let item = NSMenuItem(title: shortcut.title, action: #selector(runShortcut), keyEquivalent: shortcut.key)
                item.keyEquivalentModifierMask = [.control, .option]
                item.representedObject = shortcut.action
                item.target = self
                menu.addItem(item)
            }
            menu.addItem(.separator())
        }

        let launchAtLogin = NSMenuItem(title: "Launch at Login", action: #selector(toggleLaunchAtLogin), keyEquivalent: "")
        launchAtLogin.target = self
        launchAtLogin.state = SMAppService.mainApp.status == .enabled ? .on : .off
        menu.addItem(launchAtLogin)
        menu.addItem(NSMenuItem(title: "Quit Tiler", action: #selector(NSApplication.terminate), keyEquivalent: "q"))
        return menu
    }

    @objc private func runShortcut(_ item: NSMenuItem) {
        windowManager.perform(item.representedObject as! Action)
    }

    @objc private func toggleLaunchAtLogin(_ item: NSMenuItem) {
        do {
            if SMAppService.mainApp.status == .enabled {
                try SMAppService.mainApp.unregister()
            } else {
                try SMAppService.mainApp.register()
            }
        } catch {
            NSAlert(error: error).runModal()
        }
        item.state = SMAppService.mainApp.status == .enabled ? .on : .off
    }
}

let app = NSApplication.shared
let delegate = AppDelegate()
app.delegate = delegate
app.setActivationPolicy(.accessory)
app.run()
