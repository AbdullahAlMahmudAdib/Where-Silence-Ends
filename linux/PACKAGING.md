# Linux packaging — Where Silence Ends

Reproducible release builder for the native Linux port (Phase 5).
Artifacts are written to `build/` (gitignored) and are **not** committed.

## Prerequisites

- Godot **4.8** binary (`GODOT_BIN`) and matching export templates
  (`GODOT_TEMPLATES_DIR` pointing at the extracted
  `Godot_v4.8-stable_export_templates.tpz` contents, or templates already
  installed in the Godot user directory)
- `appimagetool` AppImage (`APPIMAGETOOL`)
- `dpkg-deb`, `desktop-file-validate`, `appstreamcli` (validation)

## Build

```sh
GODOT_BIN=/path/to/Godot_v4.8-stable_linux.x86_64 \
GODOT_TEMPLATES_DIR=/path/to/templates \
APPIMAGETOOL=/path/to/appimagetool-x86_64.AppImage \
  linux/build-release.sh
```

Outputs:

| Artifact | Path |
|---|---|
| Native executable (embedded PCK) | `build/linux/WhereSilenceEnds.x86_64` |
| AppImage | `build/WhereSilenceEnds-x86_64.AppImage` |
| Debian package | `build/where-silence-ends_0.1.0_amd64.deb` |
| Checksums | `build/SHA256SUMS` |

## Runtime dependencies (Debian `Depends`)

The Godot binary itself only links `libc/libm` (`DT_NEEDED`); at runtime it
loads the display/audio/font stacks dynamically, so the `.deb` declares:

- **Depends:** `libc6`, `libvulkan1`, `libwayland-client0`,
  `libwayland-cursor0`, `libwayland-egl1`, `libdecor-0-0`,
  `libdecor-0-plugin-1-gtk`, `libpulse0`, `libasound2t64`,
  `libfontconfig1`, `libfreetype6`, `libglib2.0-0t64`, `libgtk-3-0t64`
- **Recommends:** `mesa-vulkan-drivers` (Vulkan ICDs, incl. Intel),
  `fonts-noto-cjk` (Chinese subtitle/menu glyphs when no CJK font is present)

## Install / remove

```sh
sudo dpkg -i build/where-silence-ends_0.1.0_amd64.deb   # or: sudo apt install ./build/where-silence-ends_0.1.0_amd64.deb
sudo dpkg -r where-silence-ends
```

The AppImage and the native binary need no installation:
run them directly (`./WhereSilenceEnds.x86_64`).

## Known limitations carried from QA (Phase 4)

Packaging does not resolve these; they remain documented caveats:

- Human keyboard/mouse playthrough was NOT TESTED (scripted playthrough PASS).
- Original `storm_v2_test`/`storm_v3_test` visual scripts NOT TESTED to completion.
- ObjectDB/resource leak warnings at exit persist (non-crashing).
- Intermittent X11/OpenGL mouse `NO GRAB` observed once in Phase 1.
- Wayland in-window icon depends on compositor protocol support.
