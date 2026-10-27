#!/usr/bin/env bash
# ==============================================================================
# Zestage Linux Debian Package (.deb) Build Script
# Creates lightweight .deb leveraging system libmpv and libsqlite3 (<25MB)
# ==============================================================================

set -euo pipefail

VERSION="${1:-0.1.0-alpha}"
ARCH="amd64"
PROJECT_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
BUILD_DIR="${PROJECT_ROOT}/build/linux/x64/release/bundle"
SYMBOLS_DIR="${PROJECT_ROOT}/build/linux/symbols"
OUTPUT_DIR="${PROJECT_ROOT}/build/packaging/linux"
PKG_DIR="${OUTPUT_DIR}/deb/zestage_${VERSION}_${ARCH}"

echo "=========================================================="
echo "  Building Zestage Debian (.deb) Package (v${VERSION})"
echo "=========================================================="

# 1. Compile Release Binary with optimization flags
echo "[1/4] Compiling Flutter Linux Release with split debug info..."
mkdir -p "${SYMBOLS_DIR}"
cd "${PROJECT_ROOT}"
flutter build linux --release \
  --split-debug-info="${SYMBOLS_DIR}" \
  --tree-shake-icons

if [[ ! -f "${BUILD_DIR}/vidpsalm" ]]; then
  echo "Error: Release bundle not found at ${BUILD_DIR}/vidpsalm"
  exit 1
fi

# 2. Prepare Debian filesystem tree
echo "[2/4] Setting up Debian directory structure..."
rm -rf "${PKG_DIR}"
mkdir -p "${PKG_DIR}/DEBIAN"
mkdir -p "${PKG_DIR}/usr/lib/zestage"
mkdir -p "${PKG_DIR}/usr/bin"
mkdir -p "${PKG_DIR}/usr/share/applications"
mkdir -p "${PKG_DIR}/usr/share/icons/hicolor/512x512/apps"

# 3. Copy application bundle and support files
echo "[3/4] Copying binaries and runtime assets..."
cp -r "${BUILD_DIR}/"* "${PKG_DIR}/usr/lib/zestage/"

# Strip unneeded symbols from binaries
if command -v strip >/dev/null 2>&1; then
  strip --strip-unneeded "${PKG_DIR}/usr/lib/zestage/vidpsalm" || true
fi

# Launcher wrapper script in /usr/bin
cat << 'EOF' > "${PKG_DIR}/usr/bin/zestage"
#!/bin/sh
exec /usr/lib/zestage/vidpsalm "$@"
EOF
chmod +x "${PKG_DIR}/usr/bin/zestage"

# Install desktop entry
cp "${PROJECT_ROOT}/packaging/linux/zestage.desktop" "${PKG_DIR}/usr/share/applications/zestage.desktop"

# Install icon if exists
if [[ -f "${PROJECT_ROOT}/assets/icons/app_icon.png" ]]; then
  cp "${PROJECT_ROOT}/assets/icons/app_icon.png" "${PKG_DIR}/usr/share/icons/hicolor/512x512/apps/zestage.png"
fi

# Generate DEBIAN/control file with system dependencies
cat << EOF > "${PKG_DIR}/DEBIAN/control"
Package: zestage
Version: ${VERSION}
Section: video
Priority: optional
Architecture: ${ARCH}
Depends: libc6 (>= 2.31), libgtk-3-0 (>= 3.24), libmpv2 (>= 0.34.0) | libmpv1, libsqlite3-0 (>= 3.31.0)
Recommends: ndi-runtime
Maintainer: Zestage Contributors <info@zestage.org>
Description: Next-Gen Worship and Presentation Software
 Modern, lightweight presentation studio engineered purely in Flutter & Dart.
 Features native NDI broadcast streaming, OBS browser overlays, GLSL procedural
 shaders, and real-time interactive scripture highlighting.
EOF

# 4. Build .deb archive
echo "[4/4] Building .deb package with dpkg-deb..."
mkdir -p "${OUTPUT_DIR}"
dpkg-deb --build --root-owner-group "${PKG_DIR}" "${OUTPUT_DIR}/zestage_${VERSION}_${ARCH}.deb"

DEB_FILE="${OUTPUT_DIR}/zestage_${VERSION}_${ARCH}.deb"
SIZE_MB=$(du -m "${DEB_FILE}" | cut -f1)
echo "----------------------------------------------------------"
echo "  Debian package created: ${DEB_FILE} (~${SIZE_MB} MB)"
echo "----------------------------------------------------------"
