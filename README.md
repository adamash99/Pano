<img src="Resources/AppIcon.png" width="128" alt="Tiler icon">

# Tiler

A small macOS menu bar app for arranging windows with the keyboard. It treats the screen as a grid that is **6 columns wide and 2 rows tall**.

## Shortcuts

Every shortcut is **Control + Option + key**. Each one acts on the window you're currently using.

| Key | What it does |
| --- | --- |
| `Y` | Top half of the screen (width and left/right position stay the same) |
| `N` | Bottom half of the screen (width and left/right position stay the same) |
| `H` | Full height |
| `U` | 1/6 width |
| `I` | 2/6 width |
| `J` | 3/6 width |
| `K` | 4/6 width |
| `M` | 5/6 width |
| `,` | Full width |
| `Return` | Fill the whole screen |
| `Backspace` | Put the window back where it was before Tiler moved it |
| `←` `→` | Move one column left or right |
| `↑` `↓` | Move to the top or bottom of the screen |

Width shortcuts line the window's left edge up with the nearest column. Click the menu bar icon to see every shortcut, or to click one instead of pressing it.

## Install

1. Download `Tiler.zip` from the [latest release](../../releases/latest), unzip it, and move `Tiler.app` to your Applications folder.
2. Open it. The app isn't notarized by Apple, so macOS blocks it the first time. Go to **System Settings → Privacy & Security**, scroll down, and click **Open Anyway**.
3. When asked, turn on Tiler under **System Settings → Privacy & Security → Accessibility**. Tiler needs this to move other apps' windows. Then quit and reopen Tiler from the menu bar icon.
4. Optional: turn on **Launch at Login** from the menu bar icon.

If you also run another window manager, like Magnet or Rectangle, it may already use some of these shortcuts. Tiler's menu lists any shortcuts it couldn't claim.

Requires macOS 14 or later. Works on Apple Silicon and Intel Macs.

## Build from source

You need Xcode or the Command Line Tools (`xcode-select --install`).

```sh
./build.sh            # builds build/Tiler.app and build/Tiler.zip
./build.sh --install  # also copies it to /Applications and launches it
```

The app is signed locally, not with an Apple certificate, so macOS forgets the Accessibility permission each time you rebuild. Turn it off and on again in System Settings after each rebuild.

To make a release: `gh release create v1.x build/Tiler.zip`

To redraw the icon: `swift scripts/make-icon.swift`
