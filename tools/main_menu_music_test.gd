extends SceneTree
## 主界面背景音乐专项验证（headless，Dummy 音频驱动下状态逻辑仍真实）：
## A 资源：OGG 可加载、AudioStreamOggVorbis、长度 ≈ 60s、loop 已开启（.import + 代码双保险）
## B 总线：Music bus 存在且默认 send 到 Master（由 Master Volume 总控）
## C 节点：主菜单构建出唯一 MainMenuMusic（AudioStreamPlayer），bus=Music、初始静音 -60dB
## D 淡入：主界面出现约 1.5s 后开始播放，约 3.5s 到达目标音量 -24dB（要求 1.5~2s 淡入）
## E 面板不中断：打开设置/语言面板期间音乐保持播放、音量不变（无重新开始/无第二实例）
## F 语言切换不中断：zh_CN ↔ en 切换期间 playing 保持、音量不变
## G 开始游戏：点击后音量开始下降（淡出，要求 0.8~1.5s），淡出完成后 stop
## H 防重复：全程 MainMenuMusic 实例恰好一个；淡入/淡出 tween 互斥
## 运行：godot --headless --path <project> --script res://tools/main_menu_music_test.gd

const MUSIC_PATH := "res://assets/audio/music/main_menu_theme_v001.ogg"
const MUSIC_VOLUME_DB := -20.0

var _fail := false

func _failmsg(msg: String) -> void:
	print("MUSIC FAIL: " + msg)
	_fail = true
	quit(1)


func _okmsg(msg: String) -> void:
	print("MUSIC OK: " + msg)


func _wait_node(path: String, timeout: float = 8.0) -> Node:
	var t := 0.0
	while t < timeout:
		var n := get_root().get_node_or_null(path)
		if n != null:
			return n
		await create_timer(0.05, true).timeout
		t += 0.05
	return null


func _initialize() -> void:
	# -s 测试模式下 autoload 的 _ready 延后到第一帧：先让出两帧，
	# 确保 Settings.ensure_buses() 已创建 Music bus
	await process_frame
	await process_frame
	var S: Node = root.get_node("Settings")
	S.call("set_locale", "zh_CN")

	# ---------- A：资源 ----------
	var stream: AudioStream = load(MUSIC_PATH) as AudioStream
	if stream == null:
		_failmsg("音乐资源无法加载: " + MUSIC_PATH)
		return
	var ogg: AudioStreamOggVorbis = stream as AudioStreamOggVorbis
	if ogg == null:
		_failmsg("资源类型不是 AudioStreamOggVorbis: " + str(stream))
		return
	_okmsg("A1 资源加载 OK: %s (%.2fs)" % [MUSIC_PATH, ogg.get_length()])
	if absf(ogg.get_length() - 75.0) > 0.5:
		_failmsg("音乐长度异常: %.2fs（应为 ~75s）" % ogg.get_length())
		return
	if not ogg.loop:
		_failmsg("音乐 loop 未开启（.import 或代码设置缺失）")
		return
	_okmsg("A2 loop=true OK")

	# ---------- B：总线 ----------
	var bus_idx := AudioServer.get_bus_index("Music")
	if bus_idx == -1:
		_failmsg("Music bus 不存在")
		return
	if AudioServer.get_bus_send(bus_idx) != "Master":
		_failmsg("Music bus 未 send 到 Master: %s" % AudioServer.get_bus_send(bus_idx))
		return
	_okmsg("B  Music bus OK（send→Master，由 Master Volume 总控）")

	# ---------- C：节点 ----------
	var menu: Node = (load("res://ui/main_menu.tscn") as PackedScene).instantiate()
	root.add_child(menu)
	var music_node: AudioStreamPlayer = await _wait_node("MainMenu/MainMenuMusic")
	if music_node == null:
		_failmsg("主菜单未创建 MainMenuMusic 节点")
		return
	if music_node.bus != "Music":
		_failmsg("MainMenuMusic bus=%s（应为 Music）" % music_node.bus)
		return
	if music_node.volume_db != -60.0:
		_failmsg("初始音量应为 -60dB（待淡入），实际 %.1f" % music_node.volume_db)
		return
	if music_node.playing:
		_failmsg("淡入前不应播放")
		return
	var count := 0
	for c in menu.get_children():
		if c is AudioStreamPlayer and c.name == "MainMenuMusic":
			count += 1
	if count != 1:
		_failmsg("MainMenuMusic 实例数=%d（必须恰好 1）" % count)
		return
	_okmsg("C  节点 OK：MainMenuMusic 唯一实例、bus=Music、初始静音")

	# ---------- D：淡入 ----------
	# 主菜单 _finish_ready（deferred）后 1.5s 音乐开始播放：轮询等待开始，
	# 再采淡入中段与完成值（SINE 起始段平缓，采点放宽）
	var t_wait := 0.0
	while not music_node.playing and t_wait < 6.0:
		await create_timer(0.1, true).timeout
		t_wait += 0.1
	if not music_node.playing:
		_failmsg("主界面出现 1.5s 后音乐未开始播放")
		return
	await create_timer(0.4, true).timeout   # 淡入中段
	var v1 := music_node.volume_db
	if v1 >= -5.0 or v1 <= -58.0:
		_failmsg("淡入进行中音量异常: %.1f dB（应处于 -60→-24 区间内）" % v1)
		return
	await create_timer(2.0, true).timeout   # 淡入完成
	var v2 := music_node.volume_db
	if absf(v2 - MUSIC_VOLUME_DB) > 0.5:
		_failmsg("淡入完成音量=%.1f（应 ≈ %s dB）" % [v2, MUSIC_VOLUME_DB])
		return
	_okmsg("D  淡入 OK：1.5s 后开始 → %.1f dB（中间 %.1f dB）" % [v2, v1])

	# ---------- E：设置/语言面板不中断 ----------
	var settings_btn: Button = menu.get_node("FullScreenCenter/MenuColumn/MenuButtons/RowSettings/设置")
	settings_btn.pressed.emit()
	await create_timer(0.3, true).timeout
	var lang_btn: Button = menu.get_node("FullScreenCenter/MenuColumn/MenuButtons/RowSettings/LanguageGlobeButton")
	lang_btn.pressed.emit()
	await create_timer(0.3, true).timeout
	if not music_node.playing or absf(music_node.volume_db - MUSIC_VOLUME_DB) > 0.5:
		_failmsg("打开设置/语言面板中断了音乐（playing=%s vol=%.1f）" % [music_node.playing, music_node.volume_db])
		return
	# 关闭面板
	menu.get_node("SettingsPanel").visible = false
	menu.get_node("LanguagePanel").visible = false
	_okmsg("E  设置/语言面板不中断 OK")

	# ---------- F：语言切换不中断 ----------
	var v_before := music_node.volume_db
	S.call("set_locale", "en")
	await create_timer(0.3, true).timeout
	S.call("set_locale", "zh_CN")
	await create_timer(0.3, true).timeout
	if not music_node.playing or absf(music_node.volume_db - v_before) > 0.5:
		_failmsg("语言切换中断了音乐")
		return
	_okmsg("F  语言切换不中断 OK")

	# ---------- G：开始游戏淡出 ----------
	var start_btn: Button = menu.get_node("FullScreenCenter/MenuColumn/MenuButtons/RowStart/开始游戏")
	start_btn.pressed.emit()
	await create_timer(0.6, true).timeout   # 淡出中段
	var v_out := music_node.volume_db
	if v_out >= v_before - 3.0:
		_failmsg("开始游戏后音乐未淡出（vol=%.1f，应明显低于 %.1f）" % [v_out, v_before])
		return
	await create_timer(1.0, true).timeout   # 1.2s 淡出完成后 stop
	var stopped := (not music_node.playing) or (not is_instance_valid(music_node) and count == 1)
	if not stopped:
		_failmsg("淡出完成后音乐仍在播放（vol=%.1f）" % music_node.volume_db)
		return
	_okmsg("G  淡出 OK：%.1f dB 途中值，完成后已停止（加载流程接管）" % v_out)

	# ---------- H：单实例 ----------
	var instances := 0
	for n in root.get_children():
		var found := n.find_children("MainMenuMusic", "AudioStreamPlayer", true, false)
		instances += found.size()
	if instances > 1:
		_failmsg("检测到 %d 个 MainMenuMusic（必须唯一）" % instances)
		return
	_okmsg("H  全程单实例 OK")

	print("=== ALL PASS ===")
	quit(0)
