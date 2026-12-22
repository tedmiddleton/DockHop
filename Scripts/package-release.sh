#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
APP_NAME="DockHop"
VERSION="${VERSION:-1.0.0}"
APP_BUNDLE="${ROOT_DIR}/build/${APP_NAME}.app"
DIST_DIR="${ROOT_DIR}/build/dist"

if [[ ! -d "${APP_BUNDLE}" ]]; then
  echo "Error: ${APP_BUNDLE} not found. Run Scripts/build-app.sh first." >&2
  exit 1
fi

rm -rf "${DIST_DIR}"
mkdir -p "${DIST_DIR}"

ZIP_NAME="${APP_NAME}-${VERSION}.zip"
DMG_NAME="${APP_NAME}-${VERSION}.dmg"
ZIP_PATH="${DIST_DIR}/${ZIP_NAME}"
DMG_PATH="${DIST_DIR}/${DMG_NAME}"

echo "Creating ${ZIP_NAME}..."
ditto -c -k --sequesterRsrc --keepParent "${APP_BUNDLE}" "${ZIP_PATH}"

echo "Creating ${DMG_NAME}..."
STAGING_DIR="$(mktemp -d "${ROOT_DIR}/build/dmg-staging.XXXXXX")"
trap 'rm -rf "${STAGING_DIR}"' EXIT

cp -R "${APP_BUNDLE}" "${STAGING_DIR}/${APP_NAME}.app"
ln -s /Applications "${STAGING_DIR}/Applications"

hdiutil create \
  -volname "${APP_NAME}" \
  -srcfolder "${STAGING_DIR}" \
  -ov \
  -format UDZO \
  "${DMG_PATH}" >/dev/null

echo "Generating SHA256SUMS.txt..."
(
  cd "${DIST_DIR}"
  shasum -a 256 "${ZIP_NAME}" "${DMG_NAME}" > SHA256SUMS.txt
)

echo "Release artifacts ready in ${DIST_DIR}:"
ls -lh "${DIST_DIR}"
