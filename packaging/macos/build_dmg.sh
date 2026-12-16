#!/usr/bin/env bash
# ==============================================================================
# Zestage macOS Universal DMG Packaging Automation Script
# Builds universal arm64+x86_64 bundle, strips symbols, and creates .dmg (<30MB)
# ==============================================================================

set -euo pipefail

VERSION="${1:-0.1.0-alpha}"
PROJECT_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
BUILD_DIR="${PROJECT_ROOT}/build/macos/Build/Products/Release"
APP_BUNDLE="${BUILD_DIR}/Zestage Studio.app"
SYMBOLS_DIR="${PROJECT_ROOT}/build/macos/symbols"
OUTPUT_DIR="${PROJECT_ROOT}/build/packaging/macos"
DMG_PATH="${OUTPUT_DIR}/Zestage-${VERSION}-macOS-Universal.dmg"

echo "=========================================================="
echo "  Building Zestage macOS Universal DMG (v${VERSION})"
echo "=========================================================="

mkdir -p "${SYMBOLS_DIR}"
mkdir -p "${OUTPUT_DIR}"

# 1. Compile Release with Symbol Separation
echo "[1/4] Compiling Flutter macOS release..."
cd "${PROJECT_ROOT}"
flutter build macos --release \
  --split-debug-info="${SYMBOLS_DIR}" \
  --tree-shake-icons

# Check for app bundle
if [[ ! -d "${APP_BUNDLE}" ]]; then
  # Check if named vidpsalm.app
  if [[ -d "${BUILD_DIR}/vidpsalm.app" ]]; then
    APP_BUNDLE="${BUILD_DIR}/vidpsalm.app"
  else
    echo "Error: App bundle not found in ${BUILD_DIR}"
    exit 1
  fi
fi

# 2. Strip native symbols from binary to minimize size
echo "[2/4] Stripping debug symbols from Mach-O executable..."
EXECUTABLE="${APP_BUNDLE}/Contents/MacOS/vidpsalm"
if [[ -f "${EXECUTABLE}" ]]; then
  strip -x "${EXECUTABLE}" || true
fi

# 3. Prepare staging folder for DMG creation
echo "[3/4] Staging DMG contents and Applications symlink..."
STAGING_DIR="${OUTPUT_DIR}/dmg_staging"
rm -rf "${STAGING_DIR}"
mkdir -p "${STAGING_DIR}"

cp -R "${APP_BUNDLE}" "${STAGING_DIR}/Zestage Studio.app"
ln -s /Applications "${STAGING_DIR}/Applications"

# 4. Generate compressed UDZO DMG using hdiutil
echo "[4/4] Creating compressed DMG with hdiutil..."
rm -f "${DMG_PATH}"
hdiutil create -volname "Zestage Studio" \
  -srcfolder "${STAGING_DIR}" \
  -ov \
  -format UDZO \
  "${DMG_PATH}"

rm -rf "${STAGING_DIR}"

DMG_SIZE_MB=$(du -m "${DMG_PATH}" | cut -f1)
echo "----------------------------------------------------------"
echo "  macOS DMG created: ${DMG_PATH} (${DMG_SIZE_MB} MB)"
echo "----------------------------------------------------------"
