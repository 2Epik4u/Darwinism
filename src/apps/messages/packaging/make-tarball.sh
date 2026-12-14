#!/bin/sh
set -e
HERE="$(cd "$(dirname "$0")/.." && pwd)"
OUT="$(cd "${1:-.}" && pwd)"
cmake -S "$HERE" -B "$HERE/build" -DCMAKE_BUILD_TYPE=Release -DCMAKE_INSTALL_PREFIX=/usr >/dev/null
cmake --build "$HERE/build" -j"$(nproc)"
STAGE="$(mktemp -d)"
PKG="$STAGE/darwinism-messages"
mkdir -p "$PKG/usr/bin" "$PKG/usr/share/applications" "$PKG/source"
install -m 755 "$HERE/build/darwinism-messages" "$PKG/usr/bin/"
strip "$PKG/usr/bin/darwinism-messages" 2>/dev/null || true
install -m 644 "$HERE/data/darwinism-messages.desktop" "$PKG/usr/share/applications/"
install -m 755 "$HERE/packaging/install.sh" "$PKG/install.sh"
cp -r "$HERE/CMakeLists.txt" "$HERE/src" "$HERE/data" "$HERE/README.md" "$PKG/source/"
cp "$HERE/README.md" "$PKG/README.md"
tar -C "$STAGE" -czf "$OUT/darwinism-messages.tar.gz" darwinism-messages
rm -rf "$STAGE"
echo "$OUT/darwinism-messages.tar.gz"
