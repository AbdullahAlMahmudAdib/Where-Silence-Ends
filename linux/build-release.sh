#!/bin/bash
# Where Silence Ends - reproducible Linux release builder (Phase 5).
# Builds: native binary (Godot export), AppImage, Debian .deb + SHA256SUMS.
# Artifacts are written to build/ (gitignored, never committed/pushed here).
#
# Prerequisites (environment variables):
#   GODOT_BIN          Godot 4.8 binary (default: godot on PATH, else the
#                      standard local path used during development)
#   GODOT_TEMPLATES_DIR  Directory containing linux_release.x86_64 export
#                      template (e.g. extracted Godot_v4.8-stable_export_templates.tpz).
#                      If unset, templates already installed for Godot are used.
#   APPIMAGETOOL       Path to appimagetool-x86_64.AppImage (required)
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
cd "$ROOT"
BIN_NAME="WhereSilenceEnds.x86_64"
DESKTOP="io.github.MingqiZhang0.WhereSilenceEnds.desktop"
METAINFO="io.github.MingqiZhang0.WhereSilenceEnds.metainfo.xml"
APPID="io.github.MingqiZhang0.WhereSilenceEnds"

GODOT_BIN="${GODOT_BIN:-}"
if [ -z "$GODOT_BIN" ]; then
  if command -v godot >/dev/null 2>&1; then GODOT_BIN="$(command -v godot)";
  elif [ -x "$HOME/Projects/gamedev/Godot_v4.8-stable_linux.x86_64" ]; then GODOT_BIN="$HOME/Projects/gamedev/Godot_v4.8-stable_linux.x86_64";
  else echo "ERROR: set GODOT_BIN to the Godot 4.8 binary" >&2; exit 1; fi
fi
APPIMAGETOOL="${APPIMAGETOOL:-}"
if [ -z "$APPIMAGETOOL" ] || [ ! -x "$APPIMAGETOOL" ]; then
  echo "ERROR: set APPIMAGETOOL to an executable appimagetool AppImage" >&2; exit 1
fi
command -v dpkg-deb >/dev/null || { echo "ERROR: dpkg-deb not found" >&2; exit 1; }
command -v desktop-file-validate >/dev/null || { echo "ERROR: desktop-file-validate not found" >&2; exit 1; }

mkdir -p build/linux build/appimage build/deb-root build/xdg/data build/xdg/config build/xdg/cache build/xdg/state
export XDG_DATA_HOME="$ROOT/build/xdg/data" XDG_CONFIG_HOME="$ROOT/build/xdg/config"
export XDG_CACHE_HOME="$ROOT/build/xdg/cache" XDG_STATE_HOME="$ROOT/build/xdg/state"

if [ -n "${GODOT_TEMPLATES_DIR:-}" ]; then
  TDIR="$XDG_DATA_HOME/godot/export_templates/4.8.stable"
  mkdir -p "$TDIR"
  cp "$GODOT_TEMPLATES_DIR"/linux_release.x86_64 "$TDIR/" 2>/dev/null || true
  cp "$GODOT_TEMPLATES_DIR"/linux_debug.x86_64 "$TDIR/" 2>/dev/null || true
  [ -f "$GODOT_TEMPLATES_DIR/version.txt" ] && cp "$GODOT_TEMPLATES_DIR/version.txt" "$TDIR/" || true
fi

echo "== Godot version: $($GODOT_BIN --version)"
echo "== Import (incremental; ensures .godot cache is current)"
timeout 300 "$GODOT_BIN" --headless --path "$ROOT" --import

echo "== Export Linux preset -> build/linux/$BIN_NAME"
timeout 600 "$GODOT_BIN" --headless --path "$ROOT" --export-release "Linux" "$ROOT/build/linux/$BIN_NAME"
[ -x "build/linux/$BIN_NAME" ] || { echo "ERROR: export produced no binary" >&2; exit 1; }

echo "== Build AppDir + AppImage"
AD="build/appimage/AppDir"
rm -rf "$AD"
mkdir -p "$AD/usr/share/applications" "$AD/usr/share/metainfo" "$AD/usr/share/icons/hicolor"
cp "build/linux/$BIN_NAME" "$AD/$BIN_NAME"
cp "linux/icons/hicolor/512x512/apps/where-silence-ends.png" "$AD/where-silence-ends.png"
ln -s where-silence-ends.png "$AD/.DirIcon"
printf '#!/bin/sh\nHERE="$(dirname "$(readlink -f "$0")")"\nexec "$HERE/%s" "$@"\n' "$BIN_NAME" > "$AD/AppRun"
chmod 755 "$AD/AppRun" "$AD/$BIN_NAME"
cp "linux/$DESKTOP" "$AD/$DESKTOP"
cp "linux/$DESKTOP" "$AD/usr/share/applications/$DESKTOP"
cp "linux/$METAINFO" "$AD/usr/share/metainfo/$METAINFO"
find linux/icons/hicolor -name 'where-silence-ends.png' | while read -r f; do rel="${f#linux/icons/hicolor/}"; mkdir -p "$AD/usr/share/icons/hicolor/$(dirname "$rel")"; cp "$f" "$AD/usr/share/icons/hicolor/$rel"; done
desktop-file-validate "$AD/$DESKTOP"
ARCH=x86_64 APPIMAGE_EXTRACT_AND_RUN=1 "$APPIMAGETOOL" "$AD" "$ROOT/build/WhereSilenceEnds-x86_64.AppImage"
chmod 755 build/WhereSilenceEnds-x86_64.AppImage

echo "== Build .deb"
DR="build/deb-root"
rm -rf "$DR"
mkdir -p "$DR/DEBIAN" "$DR/usr/bin" "$DR/usr/share/applications" "$DR/usr/share/metainfo" \
  "$DR/usr/share/icons/hicolor" "$DR/usr/share/doc/where-silence-ends"
cp "build/linux/$BIN_NAME" "$DR/usr/bin/$BIN_NAME"
chmod 755 "$DR/usr/bin/$BIN_NAME"
cp "linux/$DESKTOP" "$DR/usr/share/applications/$DESKTOP"
cp "linux/$METAINFO" "$DR/usr/share/metainfo/$METAINFO"
find linux/icons/hicolor -name 'where-silence-ends.png' | while read -r f; do rel="${f#linux/icons/hicolor/}"; mkdir -p "$DR/usr/share/icons/hicolor/$(dirname "$rel")"; cp "$f" "$DR/usr/share/icons/hicolor/$rel"; done
cp linux/copyright "$DR/usr/share/doc/where-silence-ends/copyright"
cp LICENSE "$DR/usr/share/doc/where-silence-ends/LICENSE"
desktop-file-validate "$DR/usr/share/applications/$DESKTOP"
SIZE_KB="$(du -sk "$DR/usr" | cut -f1)"
cat > "$DR/DEBIAN/control" <<EOF
Package: where-silence-ends
Version: 0.1.0
Section: games
Priority: optional
Architecture: amd64
Maintainer: Mingqi Zhang
Installed-Size: $SIZE_KB
Depends: libc6, libvulkan1, libwayland-client0, libwayland-cursor0, libwayland-egl1, libdecor-0-0, libdecor-0-plugin-1-gtk, libpulse0, libasound2t64, libfontconfig1, libfreetype6, libglib2.0-0t64, libgtk-3-0t64
Recommends: mesa-vulkan-drivers, fonts-noto-cjk
Description: Where Silence Ends
 A short first-person psychological horror game set on a stormy rural
 Chinese lane. Native Linux port of Country Lane (Godot 4.8).
EOF
dpkg-deb --build --root-owner-group "$DR" "$ROOT/build/where-silence-ends_0.1.0_amd64.deb"

echo "== Checksums"
(cd build && sha256sum "linux/$BIN_NAME" WhereSilenceEnds-x86_64.AppImage where-silence-ends_0.1.0_amd64.deb > SHA256SUMS)
cat build/SHA256SUMS
ls -lh "build/linux/$BIN_NAME" build/WhereSilenceEnds-x86_64.AppImage build/where-silence-ends_0.1.0_amd64.deb
echo "BUILD OK"
