# 《乡间小巷 / Country Lane》发布前敌对审查报告

- 审查日期：2026-08-04 ~ 2026-08-05
- 审查基线 Commit：`4291272d5f3c97ba15b464678985a6845fa8e8dc`（合并远端初始提交，MIT LICENSE）
- 审查方式：敌对立场静态审查 + Godot 4.7.1 无头冒烟 + 全链路端到端测试 + Release 导出验证 + 仓库安全扫描 + 性能/卡顿定位

---

## 1. 审查范围

按任务书 20 项范围逐项执行（启动 / 主菜单 / 加载 / 暂停返回 / 中英切换 / 本地化 / 剧情谜题 / 停电熄窗 / 特殊房屋状态 / 音乐重复与残留 / 节点信号重复连接 / 返回标题残留 / 制作名单触发条件 / 导出资源覆盖 / 路径问题 / 敏感信息 / README 一致性 / .gitignore / 大文件 / Git 状态）。

冻结区域（树木、雨雾闪电视觉、花瓶动画、音乐与声音设计、剧情台词、UI 风格、谜题结构、菜单与名单布局、已通过试玩的功能）未做任何修改。

## 2. 执行过的命令与测试

| 项目 | 结果 |
| --- | --- |
| project.godot / export_presets.cfg / .gitignore / .gitattributes 解析 | 通过 |
| 全部 31 个 GDScript + 2 个 gdshader 静态审查（人工逐文件） | 通过 |
| res:// 全部引用路径存在性核对（60+ 路径） | 通过 |
| tr() 翻译键与 CSV 键一致性（36 个直接 tr 键 + 常量驱动键） | 通过 |
| 主菜单无头启动 20 帧 | 无错误 |
| 游戏场景无头 1800 帧（世界生成 + 系统初始化） | 无脚本错误 |
| loading_flow_test.gd（主菜单→开始→分阶段加载→返回标题→失败路径→重复点击） | ALL PASS（加载窗口最长主线程停顿 175ms） |
| storm_v3_test.gd（停电→雷暴→佛影→童声→花瓶→血泊→纸条 全链） | 链路由游戏 print 完整推进 ✓（测试本体需显示器截图，headless 无法完成，非游戏缺陷） |
| vase / letter / stick / tree_key / courtyard_gate / knock_e2e_test | 全部 ALL PASS |
| final_door_ending_test / localization_test | FAIL（测试期望旧版《乡间小巷》标题，游戏已按"去书名号"改动，见 §6） |
| main_menu / main_menu_music / subtitle / house_light_blackout / pause_audio | ALL PASS |
| 卡顿定位探针（同步/分阶段/音频合成/帧间隔量化） | 见 §6 卡顿专项 |
| Release 导出 + EXE 独立启动冒烟 | 成功（修复前后各一次） |
| Git 大文件 / LFS / 历史 blob 扫描 | 见 §8 |
| 敏感信息扫描（密钥/令牌/密码/本机路径） | 见 §8 |

## 3. 问题汇总（含卡顿修复）

| 级别 | 数量 | 处理 |
| --- | --- | --- |
| P0 | 0 | — |
| P1 | 1（音频协程未等待） | **已修复**（用户报障"开始游戏后卡顿"的根因） |
| P2 | 3 | 已修复 2 项，报告 1 项 |
| P3 | 14 | 只记录 |

## 4. P0 问题

**无。** 未发现无法启动、无法导出、必然无法通关或严重数据/密钥泄露问题。

## 5. P1 问题（已修复）

### P1-1 分阶段（发布版）流程：音频合成协程未等待完成 → 开局持续卡顿 + 雨/雷/风声缺失

- **文件**：`scripts/ambience.gd`、`scripts/wind.gd`、`scripts/storm.gd`（`_build_staged`），`scripts/main.gd`（等待上限）
- **证据链**：
  1. 三个音频节点的 `_build_staged` 以"启动协程 + 逐帧让出"方式调用合成函数，但**不 await 完成**就置位 `staged_build_done` → `world_ready` 提前发出；
  2. 实测（无头探针）：`world_ready` 时 `crickets/cicadas/rain_bed/rain_road` 的 **stream 均为 null**，`wind_players=0`、`canopy=0`、`thunder=0`；+20s 后部分补齐，thunder 更晚——**发布版开局的风声/雨声/雷声全部缺失**，雷暴关键时段无雷声；
  3. 未完成的合成协程在 `world_ready` 后继续在**主线程**逐块合成（每帧多协程各推进一块）→ 游戏开局持续数秒至数十秒的卡顿（用户报障"开始游戏后几秒钟的游戏卡顿"的根因）；实测合成总耗时约 40-50s（本机降频状态下；正常机器约 10-20s）；
  4. 顺带修复：`wind.gd` `_rustle/_whistle` 在合成期间已赋值但未入树，`_process` 对未入树节点设 `global_position` 报错（修复前每次加载 110 次 `!is_inside_tree()` 错误）——增加 `is_inside_tree()` 守卫；
  5. 顺带修复：`loading_screen.gd` 看门狗 60s → 180s（音频合成合法占用加载时间后，60s 会误报"加载失败"）；`main.gd` 等待上限 300 帧 → 3600 帧。
- **修复方式（最小）**：`_build_staged` 改为对每个合成函数 `await`（串行等待；Godot 4 禁止捕获 void 协程返回值，`await func()` 是编译器要求的正确形式）。串行每帧只让一块，主线程停顿保持在块级（实测加载窗口最大停顿 175ms < 300ms 断言）。
- **代价**：加载时间从 ~11s 增至音频合成所需时间（本机实测 ~49s，含降频；正常机器预计 ~15-25s）。进度条满后停留在 100% 并显示"正在准备场景……"直至就绪。
- **验证**：修复后 `world_ready` 时全部音频流就绪（wind_players=3、canopy=3、eave=2、thunder=2、所有 stream 非空）；`loading_flow_test` ALL PASS（最长停顿 175ms）；`knock_e2e_test` ALL PASS；发布 EXE 重建 + 冒烟通过。

## 6. 测试结果（Debug 冒烟 + 全链路）

| 测试 | 结果 |
| --- | --- |
| loading_flow_test.gd | ALL PASS（LOAD B：最长主线程停顿 175ms，加载 46-50s 完成） |
| storm_v3_test.gd（全链） | 链路由游戏 print 完整推进（blackout→storm_active→buddha ARMED/REVEALED→whisper→vase→blood→letter）✓；测试本体在 headless 下挂起于截图 await（需显示器），非游戏缺陷 |
| vase_throw / letter / stick / tree_key / courtyard_gate / knock_e2e | ALL PASS |
| final_door_ending_test | FAIL D：期望名单首行《乡间小巷》（含书名号）——游戏已按"去书名号"改动使用"乡间小巷"，与 CSV 一致；**测试过期，非游戏缺陷** |
| localization_test | FAIL A：期望标题《乡间小巷》——同上，**测试过期** |
| main_menu / localization 其余 / main_menu_music / subtitle | ALL PASS |
| house_light_blackout_test（停电全窗熄灭） | ALL PASS |
| pause_audio_check（暂停事件冻结） | PASS |
| buddha_test / father_whisper_test | FAIL（测试 12s 轮询窗口 < 佛影 GLB 实测 18.2s 加载时间；30s 窗口 patched 副本下 spawn 通过；ARMED 轮询又因瞬态状态错过——均为测试工具时限/采样问题，游戏行为经 patched 副本与 storm_v3 全链证实正确） |
| Release 导出 + 独立 EXE 冒烟 | 成功，无错误 |

## 7. 导出与资源审查

- 导出命令：`--export-release "Windows Desktop" build/windows/乡间小巷.exe` → 成功；`乡间小巷.exe`（849MB，embed_pck 单文件）+ `乡间小巷.console.exe`。
- 独立启动冒烟：EXE 在 `build/windows/` 独立运行 12-15s 无崩溃无错误。
- 主场景 `ui/main_menu.tscn` ✓；全部动态加载路径存在且大小写一致 ✓；字体（系统字体）/翻译（.translation 入 PCK）/音乐音效/GLB/贴图全覆盖 ✓；运行不依赖任何 AI API/Blender ✓；无 Debug 专用依赖（tools/ 测试脚本因 all_resources 一并入 PCK，冗余但无害，见 P3-9）。

## 8. Git 与敏感信息扫描

- 工作区修复前干净；修复后改动见 §10。
- `.gitignore` 正确排除 `.godot/`、`downloads/`、`build/`、blend 草稿 ✓。
- Git LFS 4 个对象（佛影 GLB 121MB / 花瓶 blend+glb / 树 blend）✓；全历史 >50MB 非 LFS blob 仅一个**不可达**的 121MB 原始 GLB（提交 59f27ae 仅存于 reflog，不会被推送；`git gc --prune=now` 可清理，P3-4）。
- 敏感信息：未发现密钥/令牌/密码/私钥/Authorization/会话/签名口令。仅 2 个工具日志含本机绝对路径 `E:\乡间小巷_baseline`（P2-2，已删除）。`export_presets.cfg` 的 ssh host 为模板占位符。

## 9. 无法自动验证 / 需人工确认项

1. **视觉结果**（UI 居中、佛影观感、雨/雾/闪电、剪影、血泊、花瓶动画）：不做视觉断言，以实际试玩为准。
2. **音频听感**：headless 无法听音；本次修复保证的是"音频流在 world_ready 前就绪"，电平/混响/循环点听感请试玩确认（重点：开局风声/蟋蟀、断电后雷声）。
3. **加载时长体验**：修复后加载 = 世界生成 + 音频合成时间（本机降频实测 ~49s，正常机器预计更短）。若认为过慢，后续可做"合成音频落盘缓存"优化（超出本轮最小修复范围）。
4. **GitHub 远端 LFS 推送**：发布前须 `git lfs push --all origin`。
5. **那伽即位佛模型许可**：CREDITS.md 记载来源标注"仅供参考学习，请勿商用，后果自负"，与 README 的 MIT 声明存在潜在张力——发布（尤其商用）前自行确认授权风险。
6. **不同 GPU/分辨率**：仅验证了本机窗口启动。

## 10. 已实施的最小修复

1. **P1-1 卡顿 + 音频缺失**：`ambience.gd` / `wind.gd` / `storm.gd` 的 `_build_staged` 改为 `await` 串行等待各音频合成完成后再置位 `staged_build_done`；`main.gd` 等待上限 300→3600 帧；`loading_screen.gd` 看门狗 60→180s；`wind.gd` 两处 `is_inside_tree()` 守卫。
2. **P2-1 文档不一致**：README/README_CN 的 `CountryLane.exe` → `乡间小巷.exe`（与导出预设一致）。
3. **P2-2 本机路径泄漏**：删除 `tools/_letter_log.txt`、`tools/_buddha_baseline_log.txt`。

## 11. 未修复问题及原因

- **P2-3 花瓶 GLB 未就绪时事件链永久跳过**（`vase_throw_controller.gd` `_start_throw` 无重试）：资源存在且已确认进入导出包，仅在缺失/损坏时触发；修复需加重试逻辑，超出"极小改动"，只报告。
- P3 各项只记录不修改。

## 12. P3 记录（只记录，不修改）

1. `main_menu.gd:141-147` "CENTER DEBUG / RECT DEBUG" 调试输出（每次进主菜单打印，注释已标"验收后删除"）。
2. `ui.gd:543` "PAUSE CENTER DEBUG"（每次暂停打印）。
3. `loading_screen.gd` 未使用变量 `_max_frame_gap_ms`。
4. 本地对象库 121MB 不可达 blob（reflog 59f27ae），建议 `git reflog expire --expire=now --all && git gc --prune=now`。
5. 退出时 ObjectDB 泄漏告警（5-26 个实例）——退出时仍在进行的佛影 GLB 后台加载被中止所致，良性。
6. `vase_throw_controller.gd:316` 注释"lamp_index==3，z=59"与实际 `STICK_LAMP_INDEX=5`（z=25）不符（代码正确）。
7. `main_menu.gd:425` 注释"110×165"与实际 `110×225` 不符。
8. `vase_throw_controller.gd:425-426` 自赋值空操作。
9. 导出 filter=all_resources 会把 tools/ 测试脚本与开发截图打进 PCK（建议发布预设排除 tools/ 与 blend/）。
10. CSV 未使用键：`ITEM_STICK_ACQUIRED`、`ITEM_KEY_ACQUIRED`、`MESSAGE_DOOR_LOCKED`。
11. `buddha_test.gd` / `father_whisper_test.gd` 12s 轮询窗口 < GLB 加载时间（18.2s）；buddha_test 的 ARMED 轮询（0.1s 间隔）会错过瞬态 ARMED 状态——测试工具需放宽窗口/改轮询信号。
12. `final_door_ending_test` / `localization_test` 期望旧标题《乡间小巷》（含书名号）——测试过期。
13. `project.godot` 含 `[dotnet]` 段但无 C# 代码——死配置，无害。
14. 暂停菜单音量滑块不写 `user://settings.cfg`（不跨会话持久化；主菜单设置面板持久化）——快速调节设计。

## 13. 最终结论

**READY WITH NOTES**

- P0 无；P1 一项（发布版开局卡顿 + 音频缺失）**已修复并验证**；P2 两项已修复、一项报告；P3 全部记录。
- 启动、加载、主菜单、返回标题、语言切换与持久化、本地化覆盖、停电熄窗、特殊房屋状态、谜题全链、结局触发、音乐不重复/不残留均验证通过；
- Release 导出成功，独立 EXE 冒烟通过；
- 发布前必须人工执行：`git lfs push --all origin`（新克隆缺 LFS 对象）；确认佛影素材授权（§9-5）；试玩确认修复后加载时长与开局音频（§9-2/3）。
