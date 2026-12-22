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

# Build a Universal (Apple Silicon + Intel) app + ZIP/DMG release artifacts
UNIVERSAL=1 ./Scripts/build-app.sh
./Scripts/package-release.sh

# Install to /Applications and launch
cp -R build/DockHop.app /Applications/
open /Applications/DockHop.app
```

> **Tip:** To sign with your own Apple Developer ID certificate instead of ad-hoc signing, run:
> `SIGN_IDENTITY="Developer ID Application: Eloquent Software (TEAMID)" ./Scripts/build-app.sh`

## GitHub Actions & Releases

The [Build & Release](.github/workflows/build.yml) workflow automatically runs `swift test`, builds a Universal (`arm64` + `x86_64`) `DockHop.app`, and packages `.zip`, `.dmg`, and `SHA256SUMS.txt`:

- **Every push / PR / manual run:** uploads a downloadable artifact on the GitHub Actions run page.
- **Version tags (`v*`):** automatically publishes a GitHub Release with the `.zip`, `.dmg`, and checksums attached:
  ```bash
  git tag v1.0.0
  git push origin v1.0.0
  ```

### Enabling Developer ID Signing & Notarization in CI (Optional)

Without secrets, CI ad-hoc signs the bundle (users downloading from a browser can clear Gatekeeper once via `xattr -cr /Applications/DockHop.app` or **System Settings → Privacy & Security → Open Anyway**).

To enable automatic Developer ID signing and Apple notarization, add these GitHub Repository Secrets (**Settings → Secrets and variables → Actions**):

| Secret | Value |
| --- | --- |
| `DEVELOPER_ID_CERT_P12` | Base64-encoded `.p12` export of your **Developer ID Application** cert (`base64 -i cert.p12 \| pbcopy`) |
| `DEVELOPER_ID_CERT_PASSWORD` | Password used when exporting the `.p12` |
| `APPLE_ID` | Your Apple Developer account email |
| `APPLE_TEAM_ID` | Your 10-character Apple Team ID |
| `APPLE_APP_SPECIFIC_PASSWORD` | App-specific password generated at [appleid.apple.com](https://appleid.apple.com) |
| `DEVELOPER_ID_SIGN_IDENTITY` *(optional)* | Exact signing identity string if the `.p12` contains multiple certificates |

## Permissions & Caveats

- **Accessibility Permission:** On first launch, macOS will prompt you to allow **DockHop** under **System Settings → Privacy & Security → Accessibility**. DockHop automatically activates as soon as permission is granted.
- **Native Full Screen Windows:** Windows in macOS native Full Screen mode live on dedicated Spaces and cannot be moved across monitors via Accessibility without exiting Full Screen first.
- **Distribution:** Because DockHop uses global `CGEventTap` interception and Accessibility APIs across apps, it cannot be App Sandboxed for the Mac App Store; distribute directly (e.g., GitHub Releases / DMG / Homebrew with Developer ID notarization).
