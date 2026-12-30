#!/usr/bin/env bash
set -euo pipefail

cd "$(dirname "$0")/.."

APP_NAME="ImgFlow Studio.app"
BUNDLE_ID="com.kplumlee.imgflowstudio"
EXECUTABLE="ImgFlowStudio"
ENTITLEMENTS="ImgFlowStudio.entitlements"
INSTALL_DIR="/Applications"
VERSION="4.0.0"

DO_INSTALL=false
DO_DMG=false
REQUIRE_SIGNED=false
NOTARIZE_PROFILE=""

ICON_TMP=""
DMG_STAGE=""
cleanup() {
    [[ -n "${ICON_TMP}" ]] && rm -rf "${ICON_TMP}" || true
    [[ -n "${DMG_STAGE}" ]] && rm -rf "${DMG_STAGE}" || true
}
trap cleanup EXIT

while [[ $# -gt 0 ]]; do
    case "$1" in
        --install) DO_INSTALL=true; shift ;;
        --dmg) DO_DMG=true; shift ;;
        --require-signed) REQUIRE_SIGNED=true; shift ;;
        --notarize) NOTARIZE_PROFILE="${2:?--notarize requires a notarytool profile}"; DO_DMG=true; shift 2 ;;
        -h|--help)
            cat <<'USAGE'
Usage: ./scripts/build-app.sh [--install] [--dmg] [--require-signed] [--notarize <profile>]

Options:
  --install             Install to /Applications/ImgFlow Studio.app
  --dmg                 Build shareable ImgFlowStudio.dmg in repo root
  --require-signed      Fail if no Apple Developer certificate is present in Keychain
  --notarize <profile>  Build, notarize, and staple ImgFlowStudio.dmg (requires Developer ID Application)
USAGE
            exit 0
            ;;
        *) echo "Unknown option: $1" >&2; exit 2 ;;
    esac
done

detect_signing_identity() {
    if [[ -n "${CODESIGN_IDENTITY:-}" ]]; then
        echo "${CODESIGN_IDENTITY}"
        return
    fi
    local identities
    identities="$(security find-identity -v -p codesigning 2>/dev/null || true)"
    local dev_id
    dev_id="$(printf '%s\n' "${identities}" | sed -n 's/.*"\(Developer ID Application: [^"]*\)".*/\1/p' | head -n 1)"
    if [[ -n "${dev_id}" ]]; then echo "${dev_id}"; return; fi
    local apple_dev
    apple_dev="$(printf '%s\n' "${identities}" | sed -n 's/.*"\(Apple Development: [^"]*\)".*/\1/p' | head -n 1)"
    if [[ -n "${apple_dev}" ]]; then echo "${apple_dev}"; return; fi
    echo "-"
}

SIGN_ID="$(detect_signing_identity)"
echo "==> Signing identity: ${SIGN_ID}"

if [[ "${REQUIRE_SIGNED}" == true && "${SIGN_ID}" == "-" ]]; then
    echo "ERROR: No Apple Developer signing certificate found." >&2
    exit 1
fi
if [[ -n "${NOTARIZE_PROFILE}" && "${SIGN_ID}" != Developer\ ID\ Application:* ]]; then
    echo "ERROR: --notarize requires a 'Developer ID Application' certificate (found: ${SIGN_ID})." >&2
    exit 1
fi

UV_BIN="$(command -v uv || true)"
if [[ -z "${UV_BIN}" || ! -f "${UV_BIN}" ]]; then
    if [[ "${DO_DMG}" == true || "${REQUIRE_SIGNED}" == true ]]; then
        echo "ERROR: Standalone 'uv' binary not found on PATH; refusing to package an incomplete shareable bundle." >&2
        exit 1
    fi
fi

DEV_DIR="/Applications/Xcode.app/Contents/Developer"
if [[ ! -d "${DEV_DIR}" ]]; then
    DEV_DIR="$(xcode-select -p)"
fi

echo "==> Running unit tests..."
DEVELOPER_DIR="${DEV_DIR}" swift test

echo "==> Building ${EXECUTABLE} (release)..."
DEVELOPER_DIR="${DEV_DIR}" swift build -c release
BIN_DIR="$(DEVELOPER_DIR="${DEV_DIR}" swift build -c release --show-bin-path)"
BINARY="${BIN_DIR}/${EXECUTABLE}"

echo "==> Generating AppIcon.icns..."
ICON_TMP="$(mktemp -d)"
ICONSET_DIR="${ICON_TMP}/AppIcon.iconset"
DEVELOPER_DIR="${DEV_DIR}" swift scripts/generate-icon.swift "${ICONSET_DIR}"

echo "==> Assembling ${APP_NAME}..."
rm -rf "${APP_NAME}"
mkdir -p "${APP_NAME}/Contents/MacOS" "${APP_NAME}/Contents/Resources/bin"

cp "${BINARY}" "${APP_NAME}/Contents/MacOS/${EXECUTABLE}"
iconutil -c icns "${ICONSET_DIR}" -o "${APP_NAME}/Contents/Resources/AppIcon.icns"

if [[ -n "${UV_BIN}" && -f "${UV_BIN}" ]]; then
    echo "==> Bundling standalone uv binary for zero-Terminal sharing..."
    cp -L "${UV_BIN}" "${APP_NAME}/Contents/Resources/bin/uv"
    chmod +x "${APP_NAME}/Contents/Resources/bin/uv"
fi

cat > "${APP_NAME}/Contents/Info.plist" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
    <key>CFBundleInfoDictionaryVersion</key>
    <string>6.0</string>
    <key>CFBundleName</key>
    <string>ImgFlow Studio</string>
    <key>CFBundleDisplayName</key>
    <string>ImgFlow Studio</string>
    <key>CFBundleIdentifier</key>
    <string>${BUNDLE_ID}</string>
    <key>CFBundleVersion</key>
    <string>${VERSION}</string>
    <key>CFBundleShortVersionString</key>
    <string>${VERSION}</string>
    <key>CFBundleExecutable</key>
    <string>${EXECUTABLE}</string>
    <key>CFBundlePackageType</key>
    <string>APPL</string>
    <key>CFBundleIconFile</key>
    <string>AppIcon</string>
    <key>LSMinimumSystemVersion</key>
    <string>15.0</string>
    <key>NSHighResolutionCapable</key>
    <true/>
    <key>NSAppleEventsUsageDescription</key>
    <string>ImgFlow Studio uses System Events to apply your generated wallpapers to macOS desktops.</string>
</dict>
</plist>
PLIST

echo "==> Code-signing ${APP_NAME}..."
SIGN_OPTS=(--force --sign "${SIGN_ID}")
if [[ "${SIGN_ID}" != "-" ]]; then
    SIGN_OPTS+=(--options runtime --timestamp)
fi

if [[ -f "${APP_NAME}/Contents/Resources/bin/uv" ]]; then
    codesign "${SIGN_OPTS[@]}" "${APP_NAME}/Contents/Resources/bin/uv"
fi
codesign "${SIGN_OPTS[@]}" --entitlements "${ENTITLEMENTS}" "${APP_NAME}"
codesign --verify --deep --strict --verbose=2 "${APP_NAME}"

if [[ "${DO_DMG}" == true ]]; then
    echo "==> Packaging ImgFlowStudio.dmg..."
    DMG_STAGE="$(mktemp -d)"
    ditto "${APP_NAME}" "${DMG_STAGE}/${APP_NAME}"
    ln -s /Applications "${DMG_STAGE}/Applications"
    rm -f "ImgFlowStudio.dmg"
    hdiutil create -volname "ImgFlow Studio" -srcfolder "${DMG_STAGE}" -ov -format UDZO "ImgFlowStudio.dmg"
    if [[ "${SIGN_ID}" != "-" ]]; then
        codesign --force --sign "${SIGN_ID}" --timestamp "ImgFlowStudio.dmg"
    fi
    if [[ -n "${NOTARIZE_PROFILE}" ]]; then
        echo "==> Submitting ImgFlowStudio.dmg for Apple notarization..."
        xcrun notarytool submit "ImgFlowStudio.dmg" --keychain-profile "${NOTARIZE_PROFILE}" --wait
        xcrun stapler staple "ImgFlowStudio.dmg"
    fi
    ls -lh "ImgFlowStudio.dmg"
fi

if [[ "${DO_INSTALL}" == true ]]; then
    echo "==> Installing to ${INSTALL_DIR}/${APP_NAME}..."
    osascript -e 'tell application "ImgFlow Studio" to quit' 2>/dev/null || true
    sleep 1
    rm -rf "${INSTALL_DIR}/${APP_NAME}"
    ditto "${APP_NAME}" "${INSTALL_DIR}/${APP_NAME}"
    echo "==> Installed ${INSTALL_DIR}/${APP_NAME}"
fi
