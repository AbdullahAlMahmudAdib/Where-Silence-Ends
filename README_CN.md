[English](README.md) | **简体中文**

# 《Where Silence Ends》

> 一款发生在中国乡村暴雨深夜中的第一人称心理恐怖短篇游戏。

Linux 原生移植版（原名《乡间小巷》/ Country Lane）。

- 版本：v0.1.0 Demo
- 引擎：Godot 4.8

## 游戏简介

玩家在暴雨深夜沿着一条中国乡村小巷前行。逐渐熄灭的路灯、房屋、树林、空间声音与难以解释的事件，将主角引向一段被压抑的记忆。

## 游戏截图

![标题菜单](docs/screenshots/01-title-menu.jpg)

*标题菜单*

![夜晚的巷道](docs/screenshots/02-night-lane.jpg)

*夜晚的巷道*

![英文纸条](docs/screenshots/03-english-note.jpg)

*花瓶旁的纸条*

![窗前的女孩](docs/screenshots/04-girl-window.jpg)

*窗前的女孩——“Dad...”*

![停电与暴雨](docs/screenshots/05-storm-rain.jpg)

*停电与暴雨*

## 主要特点

- 第一人称心理恐怖短篇；
- 中国乡村暴雨深夜场景；
- 动态雨、闪电、雾与全村停电事件；
- 程序化构建的道路、房屋、路灯和树林；
- 分层 3D 空间音频；
- 手电筒探索；
- 轻量环境谜题；
- 无战斗、无追逐、无复杂背包；
- 支持简体中文和 English；
- 女孩语音保留中文，英文模式提供英文字幕；
- 音量设置（主音量 / 环境 / 音效）跨会话保存，主菜单设置与游戏内暂停菜单均持久化。

## 下载与游玩

请前往 [GitHub Releases](../../releases/latest) 下载最新 Windows 版本。

1. 下载 Windows ZIP 压缩包；
2. 完整解压全部文件；
3. 运行 `乡间小巷.exe`；
4. 请勿直接在压缩包内部启动游戏。

## 操作方式

| 动作 | 按键 |
| --- | --- |
| 移动 | W / A / S / D 或方向键 |
| 奔跑 | Shift |
| 观察 | 鼠标 |
| 交互 | E |
| 手电筒 | F |
| 暂停 | Esc |

## 语言支持

- 简体中文；
- English；
- 女孩语音始终为中文，英文模式下亦然；
- 英文模式提供英文字幕；
- 菜单、设置、交互提示、纸条、字幕、暂停菜单和制作名单均已本地化。

## 从源码运行

1. 克隆或下载本仓库；
2. 安装 Godot 4.7；
3. 在 Godot 项目管理器中导入 `project.godot`；
4. 等待首次资源导入完成；
5. 运行项目。

> **首次启动说明**：风声、雨声、雷声、蝉鸣等环境音由引擎程序化合成。首次启动会生成这些音频，较慢的机器上可能需要 1–2 分钟——期间进度条停在 100% 属正常（音频仍在生成）。生成结果缓存在 `user://audio_cache/`，之后启动只需数秒。

游戏运行本身不需要 DeepSeek API、Anthropic API、Blender 或任何在线 AI 服务。

## 技术信息

- 引擎：Godot 4.7
- 语言：GDScript
- 渲染器：Forward Plus
- 平台：Windows (x86_64)
- 3D 资源工作流：Blender
- 本地化：简体中文 / English
- 3D 空间音频
- 程序化合成的环境音频，首次启动后落盘缓存（`user://audio_cache/`）
- 程序化环境构建
- 动态雨、雾、闪电与灯光事件

## 制作人员

**导演 / 编剧 / 策划 / 测试**  
Adib Mahmud

**程序与技术实现 / 场景与美术 / 声音设计**  
Adib Mahmud

**Linux 移植与开发**  
Adib Mahmud

## AI 辅助开发说明

《乡间小巷》同时是一项对 DeepSeek V4 Flash 正式版进行端到端游戏开发能力测试的实验项目。项目的故事方向、玩法设计、视觉判断、测试、范围控制与最终决策由 Adib Mahmud 负责；Adib Mahmud 参与程序实现、技术集成、场景与美术搭建及声音设计。

## 第三方资源与许可

- **Kenney — Nature Kit 2.1**（树木、灌木等自然景物模型）—— CC0 —— <https://kenney.nl/assets/nature-kit>
- **Kenney — City Kit Suburban 2.0**（房屋、篱笆等郊区景物模型）—— CC0 —— <https://kenney.nl/assets/city-kit-suburban>
- **Poly Haven 贴图**（如路面 asphalt_02、树皮 bark_brown_01）—— CC0 —— <https://polyhaven.com/>
- **女孩台词语音**——使用 edge-tts 调用 Microsoft Edge TTS（zh-CN-XiaoyiNeural）生成，专为本项目制作

其余内容——图标、大部分贴图、音效、音乐与项目图标——均为项目内制作，未捆绑任何外部字体（游戏使用系统字体）。

## 许可

本项目采用 [GNU 通用公共许可证 v3](LICENSE)（GPL-3.0-or-later）发布。Copyright (c) 2026 Mingqi Zhang（原版 Country Lane）与 Adib Mahmud（Linux 移植）。第三方 CC0 素材仍为 CC0，见 [CREDITS.md](CREDITS.md)。
