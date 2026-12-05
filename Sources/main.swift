import AppKit
import Carbon
import ServiceManagement

struct Shortcut {
    let keyCode: Int
    let key: String  // key as a menu item displays it
    var modifiers: NSEvent.ModifierFlags = [.control, .option]
    let title: String
    let action: Action
}

func arrow(_ key: Int) -> String { String(UnicodeScalar(key)!) }
let left = arrow(NSLeftArrowFunctionKey), right = arrow(NSRightArrowFunctionKey)
let up = arrow(NSUpArrowFunctionKey), down = arrow(NSDownArrowFunctionKey)

let sections: [(title: String, shortcuts: [Shortcut])] = [
    ("Height", [
        Shortcut(keyCode: kVK_ANSI_Y, key: "y", title: "Top Half", action: .topHalf),
        Shortcut(keyCode: kVK_ANSI_N, key: "n", title: "Bottom Half", action: .bottomHalf),
        Shortcut(keyCode: kVK_ANSI_H, key: "h", title: "Full Height", action: .fullHeight),
    ]),
    ("Width", [
        Shortcut(keyCode: kVK_ANSI_U, key: "u", title: "1/6 Width", action: .width(1 / 6)),
        Shortcut(keyCode: kVK_ANSI_I, key: "i", title: "1/4 Width", action: .width(1 / 4)),
        Shortcut(keyCode: kVK_ANSI_J, key: "j", title: "1/3 Width", action: .width(1 / 3)),
        Shortcut(keyCode: kVK_ANSI_K, key: "k", title: "1/2 Width", action: .width(1 / 2)),
        Shortcut(keyCode: kVK_ANSI_M, key: "m", title: "2/3 Width", action: .width(2 / 3)),
        Shortcut(keyCode: kVK_ANSI_Comma, key: ",", title: "3/4 Width", action: .width(3 / 4)),
        Shortcut(keyCode: kVK_ANSI_Period, key: ".", title: "5/6 Width", action: .width(5 / 6)),
    ]),
    ("Move", [
        Shortcut(keyCode: kVK_LeftArrow, key: left, title: "Left", action: .moveLeft),
        Shortcut(keyCode: kVK_RightArrow, key: right, title: "Right", action: .moveRight),
        Shortcut(keyCode: kVK_UpArrow, key: up, title: "Up", action: .moveUp),
        Shortcut(keyCode: kVK_DownArrow, key: down, title: "Down", action: .moveDown),
    ]),
    ("Window", [
        Shortcut(keyCode: kVK_Return, key: "\r", title: "Fill Screen", action: .fill),
        Shortcut(keyCode: kVK_Delete, key: "\u{8}", title: "Restore", action: .restore),
    ]),
    ("Scrollable Tiling", [
        Shortcut(keyCode: kVK_ANSI_F, key: "f", title: "Tiling Mode", action: .toggleTiling),
        Shortcut(keyCode: kVK_LeftArrow, key: left, modifiers: [.control, .option, .command],
                 title: "Focus Left", action: .focusLeft),
        Shortcut(keyCode: kVK_RightArrow, key: right, modifiers: [.control, .option, .command],
                 title: "Focus Right", action: .focusRight),
        Shortcut(keyCode: kVK_UpArrow, key: up, modifiers: [.control, .option, .command],
                 title: "Focus Up", action: .focusUp),
        Shortcut(keyCode: kVK_DownArrow, key: down, modifiers: [.control, .option, .command],
                 title: "Focus Down", action: .focusDown),
    ]),
]
let shortcuts = sections.flatMap(\.shortcuts)

/// User settings, saved between launches.
enum Settings {
    /// How many screen widths the strip scrolls for one full-width swipe across the trackpad.
    static let swipeSpeeds: [(title: String, value: Double)] = [
        ("Slow", 0.75), ("Normal (Default)", 1.5), ("Fast", 2.5), ("Very Fast", 4),
    ]
    static var swipeSpeed: Double {
        get { UserDefaults.standard.object(forKey: "swipeSpeed") as? Double ?? 1.5 }
        set { UserDefaults.standard.set(newValue, forKey: "swipeSpeed") }
    }
}

final class AppDelegate: NSObject, NSApplicationDelegate, NSMenuDelegate {
    private let windowManager = WindowManager()
    private var tiler: ScrollingTiler?  // set while tiling mode is on
    private var hotKeys: HotKeys!
    private var statusItem: NSStatusItem!
    private var tilingModeItem: NSMenuItem!
    private var swipeSpeedItems: [NSMenuItem] = []

    func applicationDidFinishLaunching(_ notification: Notification) {
        // Shows the "allow Accessibility access" prompt if we don't have it yet.
        AXIsProcessTrustedWithOptions([kAXTrustedCheckOptionPrompt.takeUnretainedValue(): true] as CFDictionary)

        hotKeys = HotKeys(shortcuts.map { ($0.keyCode, $0.modifiers, $0.action) }) { [weak self] action in
            self?.perform(action)
        }
        FourFingerSwipe.start(onMove: { [weak self] fraction in self?.tiler?.swipe(by: fraction) },
                              onEnd: { [weak self] in self?.tiler?.swipeEnded() })
        statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        statusItem.button?.image = menuBarIcon(tiling: false)
        statusItem.menu = makeMenu()
    }

    private func perform(_ action: Action) {
        if action == .toggleTiling {
            if let tiler {
                tiler.stop()
                self.tiler = nil
            } else {
                tiler = ScrollingTiler()
                if tiler == nil { NSSound.beep() }
            }
            statusItem.button?.image = menuBarIcon(tiling: tiler != nil)
        } else if let tiler, tiler.perform(action) {
            return
        } else {
            windowManager.perform(action)
            tiler?.refresh()
        }
    }

    private func makeMenu() -> NSMenu {
        let menu = NSMenu()
        menu.delegate = self
        let failed = shortcuts.indices.filter { hotKeys.failed.contains($0) }.map { shortcuts[$0].title }
        if !failed.isEmpty {
            menu.addItem(withTitle: "Shortcuts taken by another app:", action: nil, keyEquivalent: "")
            menu.addItem(withTitle: failed.joined(separator: ", "), action: nil, keyEquivalent: "")
            menu.addItem(.separator())
        }

        for section in sections {
            menu.addItem(.sectionHeader(title: section.title))
            for shortcut in section.shortcuts {
                let item = NSMenuItem(title: shortcut.title, action: #selector(runShortcut), keyEquivalent: shortcut.key)
                item.keyEquivalentModifierMask = shortcut.modifiers
                item.representedObject = shortcut.action
                item.target = self
                menu.addItem(item)
                if shortcut.action == .toggleTiling { tilingModeItem = item }
            }
            menu.addItem(.separator())
        }

        let swipeSpeedMenu = NSMenu()
        for speed in Settings.swipeSpeeds {
            let item = NSMenuItem(title: speed.title, action: #selector(setSwipeSpeed), keyEquivalent: "")
            item.representedObject = speed.value
            item.target = self
            swipeSpeedMenu.addItem(item)
            swipeSpeedItems.append(item)
        }
        let swipeSpeed = NSMenuItem(title: "Swipe Speed", action: nil, keyEquivalent: "")
        swipeSpeed.submenu = swipeSpeedMenu
        menu.addItem(swipeSpeed)

        let launchAtLogin = NSMenuItem(title: "Launch at Login", action: #selector(toggleLaunchAtLogin), keyEquivalent: "")
        launchAtLogin.target = self
        launchAtLogin.state = SMAppService.mainApp.status == .enabled ? .on : .off
        menu.addItem(launchAtLogin)
        menu.addItem(NSMenuItem(title: "Quit Pano", action: #selector(NSApplication.terminate), keyEquivalent: "q"))
        return menu
    }

    func menuNeedsUpdate(_ menu: NSMenu) {
        tilingModeItem.state = tiler == nil ? .off : .on
        for item in swipeSpeedItems {
            item.state = item.representedObject as! Double == Settings.swipeSpeed ? .on : .off
        }
    }

    @objc private func setSwipeSpeed(_ item: NSMenuItem) {
        Settings.swipeSpeed = item.representedObject as! Double
    }

    @objc private func runShortcut(_ item: NSMenuItem) {
        perform(item.representedObject as! Action)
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
