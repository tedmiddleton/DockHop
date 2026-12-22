#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
APP_NAME="DockHop"
BUNDLE_ID="${BUNDLE_ID:-com.dockhop.app}"
VERSION="${VERSION:-1.0.0}"
BUILD_NUMBER="${BUILD_NUMBER:-1}"
SIGN_IDENTITY="${SIGN_IDENTITY:--}"
UNIVERSAL="${UNIVERSAL:-0}"
OUT_DIR="${ROOT_DIR}/build"
APP_BUNDLE="${OUT_DIR}/${APP_NAME}.app"

cd "${ROOT_DIR}"

SWIFT_FLAGS=()
if [[ "${UNIVERSAL}" == "1" ]]; then
  SWIFT_FLAGS+=(--arch arm64 --arch x86_64)
fi
if [[ -n "${SWIFT_BUILD_FLAGS:-}" ]]; then
  # shellcheck disable=SC2206
  SWIFT_FLAGS+=(${SWIFT_BUILD_FLAGS})
fi

if [[ "${UNIVERSAL}" == "1" ]]; then
  echo "Building ${APP_NAME} (release, universal arm64 + x86_64)..."
else
  echo "Building ${APP_NAME} (release)..."
fi
swift build -c release "${SWIFT_FLAGS[@]}"

BIN_DIR="$(swift build -c release "${SWIFT_FLAGS[@]}" --show-bin-path)"
EXECUTABLE="${BIN_DIR}/${APP_NAME}"

if [[ ! -f "${EXECUTABLE}" ]]; then
  echo "Error: built executable not found at ${EXECUTABLE}" >&2
  exit 1
fi

echo "Assembling ${APP_BUNDLE}..."
rm -rf "${APP_BUNDLE}"
mkdir -p "${APP_BUNDLE}/Contents/MacOS" "${APP_BUNDLE}/Contents/Resources"

cp "${EXECUTABLE}" "${APP_BUNDLE}/Contents/MacOS/${APP_NAME}"
chmod +x "${APP_BUNDLE}/Contents/MacOS/${APP_NAME}"

# Render AppIcon.png and compile AppIcon.icns directly from the vector icon source
ICON_PNG="${ROOT_DIR}/Assets/AppIcon.png"
ICON_ICNS="${APP_BUNDLE}/Contents/Resources/AppIcon.icns"
ICON_GEN="${ROOT_DIR}/Scripts/generate-vector-icon.swift"

echo "Rendering AppIcon.png and AppIcon.icns..."
swift "${ICON_GEN}" "${ICON_PNG}" "${ICON_ICNS}"

cat > "${APP_BUNDLE}/Contents/Info.plist" <<EOF
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
    <key>CFBundleDevelopmentRegion</key>
    <string>en</string>
    <key>CFBundleExecutable</key>
    <string>${APP_NAME}</string>
    <key>CFBundleIconFile</key>
    <string>AppIcon</string>
    <key>CFBundleIdentifier</key>
    <string>${BUNDLE_ID}</string>
    <key>CFBundleInfoDictionaryVersion</key>
    <string>6.0</string>
    <key>CFBundleName</key>
    <string>${APP_NAME}</string>
    <key>CFBundleDisplayName</key>
    <string>${APP_NAME}</string>
    <key>CFBundlePackageType</key>
    <string>APPL</string>
    <key>CFBundleShortVersionString</key>
    <string>${VERSION}</string>
    <key>CFBundleVersion</key>
    <string>${BUILD_NUMBER}</string>
    <key>LSMinimumSystemVersion</key>
    <string>13.0</string>
    <key>LSUIElement</key>
    <true/>
    <key>NSHighResolutionCapable</key>
    <true/>
</dict>
</plist>
EOF

echo "Signing ${APP_BUNDLE} with identity '${SIGN_IDENTITY}'..."
CODESIGN_ARGS=(--force --deep --sign "${SIGN_IDENTITY}")
if [[ "${SIGN_IDENTITY}" != "-" ]]; then
  # Hardened runtime + secure timestamp are required for Apple notarization.
  CODESIGN_ARGS+=(--options runtime --timestamp)
fi
codesign "${CODESIGN_ARGS[@]}" "${APP_BUNDLE}"
codesign --verify --verbose=2 "${APP_BUNDLE}"

echo "Done! App bundle ready at:"
echo "  ${APP_BUNDLE}"
echo ""
echo "To install:"
echo "  cp -R \"${APP_BUNDLE}\" /Applications/"
echo "  open /Applications/${APP_NAME}.app"
