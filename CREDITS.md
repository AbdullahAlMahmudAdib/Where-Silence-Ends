# Credits / 致谢

## Third-Party Assets / 第三方资源

| Asset | Source | Author | License | Used for |
| --- | --- | --- | --- | --- |
| Nature Kit 2.1 | <https://kenney.nl/assets/nature-kit> | Kenney | CC0 | Trees, bushes and other nature props |
| City Kit Suburban 2.0 | <https://kenney.nl/assets/city-kit-suburban> | Kenney | CC0 | Houses, fences and other suburban props |
| asphalt_02 | <https://polyhaven.com/> | Poly Haven | CC0 | Road surface textures (`assets/textures/asphalt_*.jpg`) |
| bark_brown_01 | <https://polyhaven.com/> | Poly Haven | CC0 | Tree bark textures (`assets/textures/bark_brown_01_*`, `assets/trees/tree_10_bark_brown_01_*`) |
| Naga Enthroned Buddha (1963.263) | <https://sketchfab.com/3d-models/1963263-naga-enthroned-buddha-de8310ead8b54d889b30225ad7fa0cdb> / <https://clevelandart.org/art/1963.263> | Cleveland Museum of Art | CC0-1.0 | Buddha apparition model (`assets/buddha/naga_enthroned_buddha.glb`) |

许可文件见 `assets/kenney_nature/License.txt` 与 `assets/kenney_suburban/License.txt`（CC0，https://creativecommons.org/publicdomain/zero/1.0/）。

## External Services / 外部服务

- **Girl's voice lines**（女童台词语音）：generated with Microsoft Edge TTS（zh-CN-XiaoyiNeural）via edge-tts，production script `tools/make_girl_voices.sh`。仅用于本项目台词，不构成资源再分发。

## Model Source Notes / 模型来源说明

- **Naga Enthroned Buddha**（那伽即位佛，游戏内佛影，`assets/buddha/naga_enthroned_buddha.glb`）：上游原始模型为 Cleveland Museum of Art 发布的 accession 1963.263 模型，GLB 内嵌元数据、Sketchfab 模型页（uid `de8310ead8b54d889b30225ad7fa0cdb`，上传者 @clevelandart）与 Cleveland Museum Open Access API 均标注 **CC0-1.0**（`share_license_status: CC0`）。本项目副本经爱给网 aigei.com（编号 1963.263）转下载，随包 `Read Me !.txt` 声明：「素材来源于互联网公开渠道……仅供参考学习，请勿商用，后果自负。」——该提示针对的是二手转载包，仅作历史来源记录保留，并不改变上游博物馆模型的 CC0 授权状态。原始下载包保存在本地 `downloads/`，不随仓库分发。
- **装饰花瓶**（vase_shatter 源工程的参考素材）：下载自爱给网 aigei.com。原始下载包保存在本地 `downloads/`，不随仓库分发；游戏内花瓶为本项目在 Blender 中重新制作的碎裂版本。

## Project-Created Content / 项目自产内容

- Icons, most textures, sound effects, music and the procedural environment — created in-project.
- Fonts: system fonts（SystemFont）are used; no external fonts are bundled.

## Linux Port / Linux 移植

- **Linux Port & Development — Adib Mahmud**: native Linux port of the original game (Godot 4.8, Ubuntu x86_64), including repository/LFS repair, English localization, Linux QA, and packaging (native executable, AppImage, Debian package). The Linux port does not claim authorship of the original game's assets, story, music, sound design, or voice acting, which remain credited above.
- **Language configuration**: character voices are the original Chinese recordings (see External Services above); all on-screen text is English, including subtitles.
