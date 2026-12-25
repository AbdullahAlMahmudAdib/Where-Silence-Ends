**English** | [简体中文](README_CN.md)

# Where Silence Ends

> A short first-person psychological horror game set on a stormy rural Chinese lane.

Native Linux port of the original *Country Lane* （乡间小巷）.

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

## Features

- A short first-person psychological horror experience
- A rural Chinese lane on a stormy night
- Dynamic rain, lightning, fog, and a lane-wide blackout event
- Procedurally constructed road, houses, street lamps, and woods
- Layered 3D spatial audio
- Flashlight exploration
- Light environmental puzzles
- No combat, no chases, no complex inventory
- Simplified Chinese and English support
- The girl's voice lines remain in Chinese; English mode provides English subtitles
- Volume settings (Master / Ambient / Effects) persist across sessions, from both the main-menu settings and the in-game pause menu

## Download and Play

Download the latest Windows build from [GitHub Releases](../../releases/latest).

1. Download the Windows ZIP archive.
2. Extract the entire archive.
3. Run `乡间小巷.exe`.
4. Do not launch the executable directly from inside the ZIP archive.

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

- Simplified Chinese
- English
- The girl's voice lines are always in Chinese, even in English mode.
- English mode provides English subtitles for the voice lines.
- The menu, settings, interaction prompts, notes, subtitles, pause menu, and credits are fully localized.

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
