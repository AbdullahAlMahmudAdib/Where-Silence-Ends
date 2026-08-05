# blend/ —— Blender 源工程目录

本目录存放《乡间小巷》最终实际使用的 Blender 源工程，使用 Git LFS 管理（`.blend` / `.glb` 通过 LFS 存储）。

## 源工程清单

| 文件 | 说明 |
| --- | --- |
| `Tree_v004_sapling_leaves_v10.blend` | 行道树最终版源工程（对应游戏运行时 `assets/trees/tree_10.glb`） |
| `vase_shatter_v001.blend` | 花瓶碎裂动画源工程（破碎模拟 + 材质） |
| `vase_shatter_v001.glb` | 花瓶碎裂导出文件（游戏运行时直接加载：`res://blend/vase_shatter_v001.glb`，见 `scripts/vase_throw_controller.gd`） |

## 不包含的内容

- 迭代草稿与检查点文件（`Tree_v004_*` 中间版本等）——仅保留最终版；
- 自动备份（`*.blend1` / `*.blend2` / `autosave/`）；
- 工作预览截图与 GLB 导出侧车贴图；
- 佛影代理模型工作文件（已被正式佛影模型取代）。

以上内容留在本地工作副本，未提交到仓库。

## 使用

用 Blender 4.x 打开对应 `.blend` 文件即可。源工程相互独立，不引用本目录外文件。
