# Credits

## Third-Party Assets

| Asset | Source | Author | License | Used for |
| --- | --- | --- | --- | --- |
| Nature Kit 2.1 | <https://kenney.nl/assets/nature-kit> | Kenney | CC0 | Trees, bushes and other nature props |
| City Kit Suburban 2.0 | <https://kenney.nl/assets/city-kit-suburban> | Kenney | CC0 | Houses, fences and other suburban props |
| asphalt_02 | <https://polyhaven.com/> | Poly Haven | CC0 | Road surface textures (`assets/textures/asphalt_*.jpg`) |
| bark_brown_01 | <https://polyhaven.com/> | Poly Haven | CC0 | Tree bark textures (`assets/textures/bark_brown_01_*`, `assets/trees/tree_10_bark_brown_01_*`) |
| Naga Enthroned Buddha (1963.263) | <https://sketchfab.com/3d-models/1963263-naga-enthroned-buddha-de8310ead8b54d889b30225ad7fa0cdb> / <https://clevelandart.org/art/1963.263> | Cleveland Museum of Art | CC0-1.0 | Buddha apparition model (`assets/buddha/naga_enthroned_buddha.glb`) |

License files: `assets/kenney_nature/License.txt` and `assets/kenney_suburban/License.txt` (CC0, https://creativecommons.org/publicdomain/zero/1.0/).

## External Services

- **Girl's voice lines**: generated with Microsoft Edge TTS (zh-CN-XiaoyiNeural) via edge-tts, production script `tools/make_girl_voices.sh`. Produced for this project's dialogue only; not a standalone voice-asset redistribution.

## Model Source Notes

- **Naga Enthroned Buddha** (in-game Buddha apparition, `assets/buddha/naga_enthroned_buddha.glb`): the upstream original is the Cleveland Museum of Art model, accession 1963.263. The GLB's embedded metadata, the Sketchfab model page (uid `de8310ead8b54d889b30225ad7fa0cdb`, uploader @clevelandart), and the Cleveland Museum Open Access API all mark it **CC0-1.0** (`share_license_status: CC0`). This project's copy was downloaded via aigei.com (no. 1963.263); the bundled `Read Me !.txt` states (translated): "Material from public internet channels... for reference and study only, please do not use commercially, use at your own risk." That notice applied to the intermediary repackage only and is kept here as historical provenance; it does not change the upstream museum model's CC0 status. The original download package is kept locally in `downloads/` and is not distributed with the repository.
- **Decorative vase** (reference material for the vase_shatter source project): downloaded from aigei.com. The original download package is kept locally in `downloads/` and is not distributed with the repository; the in-game vase is this project's remade shattering version built in Blender.

## Project-Created Content

- Icons, most textures, sound effects, music and the procedural environment — created in-project.
- Fonts: system fonts (SystemFont) are used; no external fonts are bundled.

## Linux Port

- **Linux Port & Development — Adib Mahmud**: native Linux port of the original game (Godot 4.8, Ubuntu x86_64), including repository/LFS repair, English localization, Linux QA, and packaging (native executable, AppImage, Debian package). The Linux port does not claim authorship of the original game's assets, story, music, sound design, or voice acting, which remain credited above.
- **Language configuration**: character voices are the original Chinese recordings (see External Services above); all on-screen text is English, including subtitles.
