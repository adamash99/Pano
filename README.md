<img src="Resources/AppIcon.png" width="128" alt="Pano icon">

# Pano

A small macOS menu bar app for arranging windows with the keyboard. It treats the screen as a grid that is **6 columns wide and 2 rows tall**.

## Shortcuts

Every shortcut is **Control + Option + key**. Each one acts on the window you're currently using.

| Key | What it does |
| --- | --- |
| `Y` | Top half of the screen (width and left/right position stay the same) |
| `N` | Bottom half of the screen (width and left/right position stay the same) |
| `H` | Full height |
| `U` | 1/6 width |
| `I` | 1/4 width |
| `J` | 1/3 width |
| `K` | 1/2 width |
| `M` | 2/3 width |
| `,` | 3/4 width |
| `.` | 5/6 width |
| `/` | Fill the whole screen (Option + Command + `/` works too) |
| `Return` | Center the window left to right; in scrollable tiling, scroll the strip to center it. Number-pad `Enter` and Option + Command + `Return` work too |
| `Backspace` | Put the window back where it was before Pano moved it |
| `←` `→` | Move 1/6 of the screen left or right |
| `↑` `↓` | Move to the top or bottom of the screen |
| `F` | Turn scrollable tiling on or off (see below) |

Width shortcuts line the window's left edge up with a 12-column grid, so halves, thirds, quarters and sixths all fit together. Click the menu bar icon to see every shortcut, or to click one instead of pressing it.

## Scrollable tiling

Scrollable tiling is on when Pano starts. Press **Control + Option + F** to turn it off or back on. Every window on your screen goes onto a strip that can be wider than the screen. Windows keep their size and pack edge to edge: each one takes the left-most spot it fits in, as high up as possible, so they flow to the right with no gaps. Resize a window by hand and the others move to fit around it. **Swipe four fingers left or right** on the trackpad to scroll through them. If the windows together are narrower than the screen, they stay packed together and the swipe slides the whole group anywhere between the screen's left and right edges. You can change how fast it scrolls under **Swipe Speed** in the menu.

| Key (all with Control + Option) | What it does |
| --- | --- |
| `←` `→` `↑` `↓` | Swap the window with its neighbor in that direction |
| `Command` `←` `→` `↑` `↓` | Switch to the neighboring window in that direction |
| Size keys (`Y` `N` `H` `U` `I` `J` `K` `M` `,` `.` `/`) | Resize the window as usual; the strip repacks around it |
| `Return` | Scroll the strip so the window is in the middle of the screen, leaving empty space beside the strip if needed. Its place in the line doesn't change |

New windows join the strip right after the current one. Minimized and hidden windows keep their place in line for when they come back. Clicking a window or using Command-Tab scrolls the strip to show it. Press **Control + Option + F** again to turn tiling off and put every window back where it was. Quitting Pano does the same.

**To use the four-finger swipe**, turn off the macOS gesture that uses it: **System Settings → Trackpad → More Gestures → Swipe between full-screen applications**, and set it to three fingers or off.

## Install

1. Download `Pano.zip` from the [latest release](../../releases/latest), unzip it, and move `Pano.app` to your Applications folder.
2. Open it. The app isn't notarized by Apple, so macOS blocks it the first time. Go to **System Settings → Privacy & Security**, scroll down, and click **Open Anyway**.
3. When asked, turn on Pano under **System Settings → Privacy & Security → Accessibility**. Pano needs this to move other apps' windows. Then quit and reopen Pano from the menu bar icon.
4. Optional: turn on **Launch at Login** from the menu bar icon.

If you also run another window manager, like Magnet or Rectangle, it may already use some of these shortcuts. Pano's menu lists any shortcuts it couldn't claim.

Requires macOS 14 or later. Works on Apple Silicon and Intel Macs.

## Build from source

You need Xcode or the Command Line Tools (`xcode-select --install`).

```sh
./build.sh            # builds build/Pano.app and build/Pano.zip
./build.sh --install  # also copies it to /Applications and launches it
```

The app isn't signed with an Apple certificate, so by default macOS forgets the Accessibility permission each time you rebuild. To avoid that, create a self-signed code signing certificate named `Pano Local Signing` in your login keychain (Keychain Access → Certificate Assistant → Create a Certificate, type Code Signing). `build.sh` uses it automatically when it exists.

To make a release: `gh release create v1.x build/Pano.zip`

To redraw the icon: `swift scripts/make-icon.swift`
