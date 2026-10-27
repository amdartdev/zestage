#!/usr/bin/env bash
# ==============================================================================
# Zestage Linux AppImage Build Script
# Creates portable, zero-install AppImage (<30MB)
# ==============================================================================

set -euo pipefail

VERSION="${1:-0.1.0-alpha}"
PROJECT_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
BUILD_DIR="${PROJECT_ROOT}/build/linux/x64/release/bundle"
APPDIR="${PROJECT_ROOT}/build/packaging/linux/AppDir"
OUTPUT_DIR="${PROJECT_ROOT}/build/packaging/linux"

echo "=========================================================="
echo "  Building Zestage Linux AppImage (v${VERSION})"
echo "=========================================================="

# 1. Compile Flutter Linux Release
echo "[1/3] Ensuring Linux release bundle exists..."
if [[ ! -f "${BUILD_DIR}/vidpsalm" ]]; then
  cd "${PROJECT_ROOT}"
  flutter build linux --release --split-debug-info="${PROJECT_ROOT}/build/linux/symbols" --tree-shake-icons
fi

# 2. Setup AppDir structure
echo "[2/3] Constructing AppDir layout..."
rm -rf "${APPDIR}"
mkdir -p "${APPDIR}/usr/bin"
mkdir -p "${APPDIR}/usr/lib"
mkdir -p "${APPDIR}/usr/share/applications"
mkdir -p "${APPDIR}/usr/share/icons/hicolor/512x512/apps"

# Copy Flutter bundle
cp -r "${BUILD_DIR}/"* "${APPDIR}/usr/bin/"

# Copy Desktop Entry and Icons
cp "${PROJECT_ROOT}/packaging/linux/zestage.desktop" "${APPDIR}/zestage.desktop"
cp "${PROJECT_ROOT}/packaging/linux/zestage.desktop" "${APPDIR}/usr/share/applications/zestage.desktop"

if [[ -f "${PROJECT_ROOT}/assets/icons/app_icon.png" ]]; then
  cp "${PROJECT_ROOT}/assets/icons/app_icon.png" "${APPDIR}/zestage.png"
  cp "${PROJECT_ROOT}/assets/icons/app_icon.png" "${APPDIR}/usr/share/icons/hicolor/512x512/apps/zestage.png"
fi

# Standard AppRun entrypoint
cat << 'EOF' > "${APPDIR}/AppRun"
#!/bin/sh
SELF=$(readlink -f "$0")
HERE=${SELF%/*}
export PATH="${HERE}/usr/bin:${PATH}"
export LD_LIBRARY_PATH="${HERE}/usr/lib:${HERE}/usr/bin/lib:${LD_LIBRARY_PATH:-}"
exec "${HERE}/usr/bin/vidpsalm" "$@"
EOF
chmod +x "${APPDIR}/AppRun"

# 3. Generate AppImage using appimagetool if available
echo "[3/3] Generating AppImage binary..."
if command -v appimagetool >/dev/null 2>&1; then
  export ARCH=x86_64
  appimagetool "${APPDIR}" "${OUTPUT_DIR}/Zestage-${VERSION}-x86_64.AppImage"
  echo "  Created AppImage: ${OUTPUT_DIR}/Zestage-${VERSION}-x86_64.AppImage"
else
  echo "  Note: appimagetool not found in PATH."
  echo "  AppDir prepared at: ${APPDIR}"
  echo "  Run: appimagetool \"${APPDIR}\" \"${OUTPUT_DIR}/Zestage-${VERSION}-x86_64.AppImage\""
fi
