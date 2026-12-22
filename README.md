# DockHop

**DockHop** is a lightweight native macOS menu bar utility for multi-monitor setups. Modifier-click any app icon in the Dock (default: `⌘ Cmd + Click`) to activate that app and pull its window(s) onto whichever monitor the Dock was clicked on, preserving relative position and size.

## Features

- **Configurable Dock Trigger:**
  - `⌘ Cmd + Click` *(default)*
  - `⌥ Option + Click`
  - `⌃⌥ Control + Option + Click`
  - `Middle Click`
- **Configurable Window Scope:**
  - **Front Window Only** *(default)*
  - **All Windows**
- **Relative Position & Size Preservation:** Scales and positions windows proportionally onto the target monitor's visible area (respecting menu bar and Dock bounds) and clamps cleanly for fixed/minimum-size windows.
- **Smart Handling:** Swallows the modified Dock click so `Cmd + Click` doesn't reveal in Finder and `Option + Click` doesn't hide your active app; handles hidden, minimized, zero-window, and not-yet-running apps.
- **Menu Bar Only (`LSUIElement`):** Zero Dock clutter, with optional **Launch at Login**.

## Building & Installing

Requires macOS 13+ and Swift 6+ (Xcode or Xcode Command Line Tools).

```bash
# Run unit tests
swift test

# Build a runnable DockHop.app bundle in build/DockHop.app
./Scripts/build-app.sh

# Install to /Applications and launch
cp -R build/DockHop.app /Applications/
open /Applications/DockHop.app
```

> **Tip:** To sign with your own Apple Development / Developer ID certificate instead of ad-hoc signing, run:
> `SIGN_IDENTITY="Developer ID Application: Your Name (TEAMID)" ./Scripts/build-app.sh`

## Permissions & Caveats

- **Accessibility Permission:** On first launch, macOS will prompt you to allow **DockHop** under **System Settings → Privacy & Security → Accessibility**. DockHop automatically activates as soon as permission is granted.
- **Native Full Screen Windows:** Windows in macOS native Full Screen mode live on dedicated Spaces and cannot be moved across monitors via Accessibility without exiting Full Screen first.
- **Distribution:** Because DockHop uses global `CGEventTap` interception and Accessibility APIs across apps, it cannot be App Sandboxed for the Mac App Store; distribute directly (e.g., GitHub Releases / DMG / Homebrew with Developer ID notarization).
