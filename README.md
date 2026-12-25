# Where Silence Ends

> A short first-person psychological horror game set on a stormy rural Chinese lane.

Native Linux port of the original *Country Lane*.

- Version: v0.1.0 Demo
- Engine: Godot 4.8

## About

The player walks along a rural Chinese lane through a heavy storm at night. Street lamps going out one by one, houses, woods, spatial sounds, and inexplicable events lead the protagonist toward a repressed memory.

## Screenshots

![Title menu](docs/screenshots/01-title-menu.jpg)

*Title menu*

![The lane at night](docs/screenshots/02-night-lane.jpg)

*The lane at night*

![The note, in English](docs/screenshots/03-english-note.jpg)

*The note beside the flower vase*

![The girl in the window](docs/screenshots/04-girl-window.jpg)

*The girl in the window — “Dad...”*

![Blackout and storm rain](docs/screenshots/05-storm-rain.jpg)

*Blackout and storm rain*

## Linux Port — Rebuilt for Godot 4.8

This release is rebuilt from scratch for **native Linux (Ubuntu, x86_64)** with **Godot 4.8** — no Wine, Proton, Godot Editor, or MCP needed at runtime. It supports Wayland and X11, Vulkan (Forward+) with an OpenGL Compatibility fallback.

Build everything yourself:

```bash
git clone https://github.com/AbdullahAlMahmudAdib/Where-Silence-Ends.git
cd Where-Silence-Ends
# set GODOT_BIN / GODOT_TEMPLATES_DIR / APPIMAGETOOL, then:
linux/build-release.sh   # native executable + AppImage + .deb
```

See [linux/PACKAGING.md](linux/PACKAGING.md) for dependencies and install/remove instructions. The builder produces:

- Native executable — `WhereSilenceEnds.x86_64`
- AppImage — `WhereSilenceEnds-x86_64.AppImage`
- Debian package — `where-silence-ends_0.1.0_amd64.deb`

## Improvements in this port

- **Godot 4.8:** full reimport and rebuild for Linux (the original release was Godot 4.7 / Windows-only).
- **Fresh-clone fixes:** repaired the vase GLB's Git LFS tracking and restored the original Naga Enthroned Buddha model from historical LFS (exact original bytes), so a clean clone contains every asset.
- **English-only text:** all on-screen text is English by default (menus, prompts, note, subtitles, credits). The original Chinese voice acting is retained, with English subtitles.
- **Startup splash:** the game opens on a black screen showing "Adib Mahmud", then fades into the menu. Any key or click skips it.
- **Credits:** Director/Writer/Designer/QA, Programming & Sound Design, and Linux Port & Development are credited to **Adib Mahmud** (see Credits below and [CREDITS.md](CREDITS.md)).
- **Linux packaging:** desktop launcher, hicolor icons, AppStream metadata, and a `.deb` with correct runtime dependency declarations.
- **Hardened tests:** subtitle timing race fixed and diagnostic tests strengthened to fail loudly; the full 41-test suite passes on Linux / Godot 4.8.

## Features

- A short first-person psychological horror experience
- A rural Chinese lane on a stormy night
- Dynamic rain, lightning, fog, and a lane-wide blackout event
- Procedurally constructed road, houses, street lamps, and woods
- Layered 3D spatial audio
- Flashlight exploration
- Light environmental puzzles
- No combat, no chases, no complex inventory
- English on-screen text throughout (menu, prompts, note, subtitles, credits)
- The girl's voice lines remain in Chinese; English subtitles are shown
- Volume settings (Master / Ambient / Effects) persist across sessions, from both the main-menu settings and the in-game pause menu

## Download and Play

This is a native Linux release — build it from source (see the Linux Port section above), or run the artifacts produced by `linux/build-release.sh`:

1. Native executable: `./build/linux/WhereSilenceEnds.x86_64`
2. AppImage: `./build/WhereSilenceEnds-x86_64.AppImage`
3. Debian package: `sudo apt install ./build/where-silence-ends_0.1.0_amd64.deb` (remove with `sudo dpkg -r where-silence-ends`)

See [linux/PACKAGING.md](linux/PACKAGING.md) for prerequisites and dependency details.

## Controls

| Action | Key |
| --- | --- |
| Move | W / A / S / D or Arrow Keys |
| Sprint | Shift |
| Look | Mouse |
| Interact | E |
| Flashlight | F |
| Pause | Esc |

## Languages

- All on-screen text is English.
- The girl's voice lines remain in Chinese (original recordings).
- English subtitles are shown for all voice lines.
- The menu, settings, interaction prompts, notes, subtitles, pause menu, and credits are fully in English.

## Running from Source

1. Clone or download this repository.
2. Install Godot 4.7.
3. Import `project.godot` through the Godot Project Manager.
4. Wait for the initial resource import to finish.
5. Run the project.

> **First launch note** — the ambient sounds (wind, rain, thunder, crickets) are procedurally synthesized in-engine. The first launch generates them and can take 1–2 minutes on slower machines; the loading bar staying at 100% while the audio finishes is normal. Results are cached under `user://audio_cache/`, so later launches load in seconds.

Running the game does not require the DeepSeek API, the Anthropic API, Blender, or any online AI service.

## Technical Information

- Engine: Godot 4.7
- Language: GDScript
- Renderer: Forward Plus
- Platform: Windows (x86_64)
- 3D Asset Workflow: Blender
- Localization: Simplified Chinese / English
- 3D spatial audio
- Procedurally synthesized ambient audio, cached to disk (`user://audio_cache/`) after the first launch
- Procedural environment construction
- Dynamic rain, fog, lightning, and lighting events

## Credits

**Director / Writer / Designer / QA**  
Adib Mahmud

**Programming & Technical Implementation / Environment & Art / Sound Design**  
Adib Mahmud

**Linux Port & Development**  
Adib Mahmud

## AI-Assisted Development

Country Lane also served as an experiment evaluating Deepseek V4 Flash Official Release in an end-to-end game-development workflow. Story direction, gameplay design, visual judgment, testing, scope control, and final decisions were handled by Adib Mahmud. Adib Mahmud contributed to programming, technical integration, environment and art implementation, and sound design.

## Third-Party Assets and Licenses

- **Kenney — Nature Kit 2.1** — trees, bushes, and other nature props — CC0 — <https://kenney.nl/assets/nature-kit>
- **Kenney — City Kit Suburban 2.0** — houses, fences, and other suburban props — CC0 — <https://kenney.nl/assets/city-kit-suburban>
- **Poly Haven textures** — e.g. asphalt_02 (road surface) and bark_brown_01 (tree bark) — CC0 — <https://polyhaven.com/>
- **Girl's voice lines** — generated with Microsoft Edge TTS (zh-CN-XiaoyiNeural) via edge-tts, produced for this project

Everything else — icons, most textures, sound effects, music, and the project icon — is created in-project, and no external fonts are bundled (the game uses system fonts).

## License

Released under the [GNU General Public License v3](LICENSE) (GPL-3.0-or-later). Copyright (c) 2026 Mingqi Zhang (original Country Lane) and Adib Mahmud (Linux port). Third-party CC0 assets remain under CC0; see [CREDITS.md](CREDITS.md).
