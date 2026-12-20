#!/usr/bin/env bash
set -euo pipefail

# Build a clean, distributable release tarball + SHA-256 checksum under dist/
export PYTHONDONTWRITEBYTECODE=1

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
VERSION="${1:-1.0.0}"
PKG_NAME="midnight-glass-dark-plasma6-v${VERSION}"
DIST_DIR="$ROOT_DIR/dist"
STAGE_DIR="$(mktemp -d)"
trap 'rm -rf "$STAGE_DIR"' EXIT

DEST="$STAGE_DIR/$PKG_NAME"
mkdir -p "$DEST" "$DIST_DIR"

for item in \
    LICENSE \
    README.md \
    color-schemes \
    dolphin \
    gtk \
    icons \
    kvantum \
    kwin \
    plasma \
    po \
    scripts \
    wallpapers; do
    cp -a "$ROOT_DIR/$item" "$DEST/"
done

find "$DEST" -name "__pycache__" -o -name "*.pyc" -o -name ".DS_Store" | while IFS= read -r junk; do
    rm -rf "$junk"
done
chmod +x "$DEST/scripts/"*.sh "$DEST/scripts/sync-colors.py"

ARCHIVE="$DIST_DIR/${PKG_NAME}.tar.gz"
tar -C "$STAGE_DIR" -czf "$ARCHIVE" "$PKG_NAME"
(cd "$DIST_DIR" && sha256sum "${PKG_NAME}.tar.gz" > "${PKG_NAME}.tar.gz.sha256")

echo "==> Built release archive: $ARCHIVE"
echo "==> SHA-256: $(cat "${ARCHIVE}.sha256")"
