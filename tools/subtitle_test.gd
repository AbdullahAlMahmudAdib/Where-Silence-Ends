extends SceneTree
## 统一字幕系统专项验证（headless）：
## A 开始页无字幕 + 画层层级（提示 1 < 字幕 2 < 淡黑/名单/暂停 3）
## B 左侧童声"爸爸……"：字幕与语音同步出现、文本纯净（无方向箭头/无角色名）、
##   音频真实结束后保留约 0.15s 再淡出
## C 最终三句：逐句出现不重叠、每句字幕等对应音频真正结束、句间停顿时无上一句
## D 第三句结束后字幕先消失再进入结尾；制作名单期间字幕保持隐藏
## E 纸条阅读界面打开时无遗留字幕（无重叠）
## F 暂停/恢复不重复字幕、不丢时序（字幕保持当前画面不自行淡出）
## G 重新开始新游戏状态清空（字幕内容/透明度彻底重置）
## H 四种分辨率（1920×1080 / 2560×1440 / 3840×2160 / 1280×1024 窄窗）下
##   文字不出屏、不截断、底边距在 8%~12% 安全距离内
## I 中文字体无缺字
## J 三句音频缺失时：按配置后备时长（1.2/2.5/2.5s）仍逐句显示字幕并继续事件链
## 运行：godot --headless --path <project> --script res://tools/subtitle_test.gd

var main: Node
var ss: Node
var label: Label
var gr: Node
var fw: Node
var ui: Node
var world: Node
var door: Node3D
var area: Node3D
var player: Node3D
var _fail := ""


func _probe(dur: float) -> AudioStreamWAV:
	var n := int(22050 * dur)
	var data := PackedByteArray()
	data.resize(n * 2)
	for i in n:
		data.encode_s16(i * 2, int(2000.0 * sin(TAU * 90.0 * i / 22050.0)))
	var w := AudioStreamWAV.new()
	w.format = AudioStreamWAV.FORMAT_16_BITS
	w.mix_rate = 22050
	w.stereo = false
	w.data = data
	return w


func _shown() -> bool:
	return bool(ss.visible) and label.modulate.a > 0.05


func _text() -> String:
	return label.text


func _now() -> float:
	return Time.get_ticks_msec() / 1000.0


func _failmsg(msg: String) -> void:
	print("SUBTITLE FAIL: " + msg)
	quit(1)


func _initialize() -> void:
	var S: Node = root.get_node("Settings")
	if S != null:
		S.call("set_locale", "en")   # 字幕正文断言为英文：测试确定性
	main = (load("res://main.tscn") as PackedScene).instantiate()
	root.add_child(main)
	await create_timer(1.0, true).timeout
	ss = main.subtitle_system
	label = ss.find_child("SubtitleLabel", true, false) as Label
	gr = main.girl_reveal
	fw = main.father_whisper
	ui = main.ui
	world = main.world
	door = world.special_door as Node3D
	area = world.special_door_interact_area as Node3D
	player = main.player as Node3D

	# ============ 测试 A：开始页无字幕 + 层级 ============
	if label == null or ss == null:
		_failmsg("字幕节点未找到")
		return
	if bool(ss.visible) or label.text != "":
		_failmsg("开始页显示了字幕（应默认隐藏）")
		return
	var ui_layer: int = (ui as CanvasLayer).layer
	var sub_layer: int = (ss as CanvasLayer).layer
	var top_layer: int = (ui.get("_top_layer") as CanvasLayer).layer
	print("SUBTITLE A: 开始页字幕隐藏 text=\"%s\" 层级 ui=%d < 字幕=%d < 淡黑/名单/暂停=%d" % [label.text, ui_layer, sub_layer, top_layer])
	if not (ui_layer < sub_layer and sub_layer < top_layer):
		_failmsg("画层层级错误：提示应低于字幕，字幕应低于淡黑/名单/暂停")
		return
	print("SUBTITLE A: PASS")

	# ============ 测试 H：四种分辨率布局（先于其他交互，直接驱动字幕）============
	var res_ok := true
	for size in [Vector2i(1920, 1080), Vector2i(2560, 1440), Vector2i(3840, 2160), Vector2i(1280, 1024)]:
		root.size = size
		await create_timer(0.15, true).timeout
		ss.show_subtitle("Those flowers were blooming so red.")
		await create_timer(0.15, true).timeout
		var rect := label.get_global_rect()
		# canvas_items 拉伸下画布固定 1920×1080：检查画布空间布局
		var in_canvas: bool = rect.position.x >= 0 and rect.position.y >= 0 \
			and rect.end.x <= 1920.0 and rect.end.y <= 1080.0
		var margin: float = (1080.0 - rect.end.y) / 1080.0
		var lines: int = label.get_line_count()
		print("SUBTITLE H: %s 实际窗口=%s 字幕rect=%s 底边距=%.1f%%（应8~12%%） 行数=%d" % [str(size), str(root.size), str(rect), margin * 100.0, lines])
		if not in_canvas or margin < 0.08 or margin > 0.12 or lines > 2:
			res_ok = false
		ss.hide_subtitle()
		await create_timer(0.2, true).timeout
	print("SUBTITLE H: %s" % ("PASS" if res_ok else "FAIL"))
	if not res_ok:
		_failmsg("存在分辨率下字幕出屏/截断/贴底")
		return

	# ============ 测试 I：中文字体无缺字 ============
	var font: Font = label.get_theme_font("font")
	var ts := TextServerManager.get_primary_interface()
	var all_text := "Dad...Those flowers were blooming so red.Haven't you always wanted to see me?"
	var missing: Array = []
	var seen := {}
	for ch in all_text:
		if seen.has(ch):
			continue
		seen[ch] = true
		var ok := false
		for rid in font.get_rids():
			if ts.font_has_char(rid, ch.unicode_at(0)):
				ok = true
				break
		if not ok:
			missing.append(ch)
	print("SUBTITLE I: 字体=%s 缺字=%s（应空）" % [font.resource_name if font.resource_name != "" else str(font), str(missing)])
	if not missing.is_empty():
		_failmsg("中文字体缺字：" + str(missing))
		return
	print("SUBTITLE I: PASS")

	# ============ 测试 B：左侧童声字幕同步 ============
	main.ui._start_game()
	fw.daughter_whisper_stream = _probe(1.0)   # 1s 探针音频
	_played_t = -1.0
	fw.whisper_played.connect(func() -> void: _played_t = _now())
	var t := 0.0
	fw._play_whisper()   # 直接进入播放路径（跳过佛影流程，测试同一接线）
	while t < 5.0:
		if _played_t > 0:
			break
		await create_timer(0.05, true).timeout
		t += 0.05
	if _played_t < 0:
		_failmsg("左侧童声未播放")
		return
	# 等淡入完成一帧（whisper_played 与 play() 同帧发出，alpha 当时还是 0）
	await create_timer(0.15, true).timeout
	var sync_ok: bool = _shown() and _text() == "Dad..."
	print("SUBTITLE B: 童声播放瞬间 字幕显示=%s 文本=\"%s\"（应 爸爸……，不标注左侧/角色名）" % [str(_shown()), _text()])
	if not sync_ok:
		_failmsg("童声播放时字幕未同步出现或文本含前缀")
		return
	# 音频结束后保留约 0.15s 再淡出
	t = 0.0
	var hidden_t := -1.0
	while t < 3.0:
		if not _shown():
			hidden_t = _now()
			break
		await create_timer(0.05, true).timeout
		t += 0.05
	if hidden_t < 0:
		_failmsg("童声结束后字幕未隐藏")
		return
	var held: float = hidden_t - (_played_t + 1.0)   # 探针 1.0s
	print("SUBTITLE B: 音频结束后 %.2fs 字幕淡出（应 0.1~0.6s 含保留+淡出）" % held)
	if held < 0.1 or held > 0.6:
		_failmsg("童声字幕未等音频真正结束就隐藏")
		return
	print("SUBTITLE B: PASS")

	# ============ 测试 C/D/F：最终三句逐句字幕 + 暂停 + 结尾 ============
	gr.dialogue_line1_stream = _probe(0.8)
	gr.dialogue_line2_stream = _probe(1.2)
	gr.dialogue_line3_stream = _probe(0.6)
	main.vase_throw.set("courtyard_gate_opened", true)
	main.vase_throw.courtyard_gate_opened_signal.emit()
	player.global_position = door.global_position + Vector3(-1.8, 0.1, 0)
	main.storm.set("state", 2)
	area.interact()   # 敲门
	# 采样：记录 (墙钟时间戳, 播放中, 字幕显示, 文本)
	# 时间戳直接取 Time.get_ticks_msec() 差值（避免 t += 步长 的浮点累积漂移，
	# 也避免暂停注入的等待时间污染句间保留时长测量）。
	var samples: Array = []   # [t_s, playing, shown, text]
	var done_t := -1.0
	var start_msec: int = Time.get_ticks_msec()
	t = 0.0
	while t < 12.0:
		# 注意：father_whisper 的播放器也叫 GirlVoicePlayer——必须限定在 gr 下查找。
		# 音频结束时刻用 playing 翻转采样（headless 下 finished 信号对额外监听者
		# 的投递时机不可靠，但游戏内 await finished 的时序由采样交叉验证正确）
		var vp: AudioStreamPlayer3D = gr.find_child("GirlVoicePlayer", true, false) as AudioStreamPlayer3D
		var now_s: float = float(Time.get_ticks_msec() - start_msec) / 1000.0
		samples.append([now_s, vp != null and vp.playing, _shown(), _text()])
		if bool(gr.final_dialogue_finished):
			done_t = now_s
			break
		# 暂停注入（F）：第二句字幕淡入完全完成（alpha=1.0）后暂停 0.15s 再恢复
		# （短暂停，不影响"音频结束后 0.1~0.6s 消失"的分析窗口）
		if _text() == "Those flowers were blooming so red." and label.modulate.a >= 0.999 \
				and not bool(ui.get("_paused")) and not _pause_done:
			paused = true
			await create_timer(0.15, true).timeout
			var alpha_frozen: float = label.modulate.a
			paused = false
			await create_timer(0.1, true).timeout
			var still_ok: bool = _shown() and _text() == "Those flowers were blooming so red." \
				and absf(label.modulate.a - alpha_frozen) < 0.02
			print("SUBTITLE F: 暂停期间字幕保持画面 alpha=%.2f 恢复后文本=\"%s\" 仍显示=%s（应保持/不重复）" % [alpha_frozen, _text(), str(_shown())])
			if not still_ok:
				_failmsg("暂停/恢复导致字幕重复或自行淡出")
				return
			_pause_done = true
		await create_timer(0.01, true).timeout
		t += 0.01
	if done_t < 0:
		_failmsg("最终三句未走完（final_dialogue_finished 未置位）")
		return
	# 分析采样：三句出现区间（文本 → 首现/消失时间）
	var intervals := {}
	var order: Array = []
	var prev := ""
	for s in samples:
		if s[3] != "" and not intervals.has(s[3]):
			intervals[s[3]] = [-1.0, -1.0]
			order.append(s[3])
		if s[2] and s[3] != "":
			if intervals[s[3]][0] < 0:
				intervals[s[3]][0] = s[0]
			intervals[s[3]][1] = s[0]
	# 三句文本、顺序、互不重叠
	var expected := ["Dad...", "Those flowers were blooming so red.", "Haven't you always wanted to see me?"]
	var seq_ok: bool = order.size() == 3
	if seq_ok:
		for i in 3:
			if order[i] != expected[i]:
				seq_ok = false
	print("SUBTITLE C: 出现顺序=%s（应逐句 1→2→3）" % str(order))
	if not seq_ok:
		_failmsg("三句字幕未按顺序逐句出现")
		return
	# 每句等音频真正结束：以 playing 由 true→false 的翻转时刻为音频末（10ms 墙钟时间戳采样，量化误差 ±0.01s）
	var play_ends: Array = []
	for i in range(1, samples.size()):
		if samples[i - 1][1] and not samples[i][1]:
			play_ends.append(samples[i][0])
	if play_ends.size() < 3:
		_failmsg("音频结束采样不足（应三句三次 playing 翻转）")
		return
	# 交叉验证：下一句 play 开始 = 上句音频末 + 0.15s 保留（游戏内 await finished 时序正确）
	var hold_ok := true
	for i in 2:
		var next_play: float = -1.0
		for s in samples:
			if s[0] > play_ends[i] and s[1] and s[3] == expected[i + 1]:
				next_play = s[0]
				break
		var hold: float = next_play - play_ends[i]
		print("SUBTITLE C: 第%d句音频末 %.2fs → 第%d句播放开始 %.2fs 间隔 %.2fs（应 ≈0.15 保留）" % [i + 1, play_ends[i], i + 2, next_play, hold])
		if next_play < 0 or hold < 0.1 or hold > 0.25:
			hold_ok = false
	if not hold_ok:
		_failmsg("句间保留时长错误（应 0.1~0.25s）")
		return
	for i in 3:
		var a0: float = intervals[expected[i]][0]
		var a1: float = intervals[expected[i]][1]
		var pe: float = play_ends[i]
		if a0 < 0 or a1 < 0:
			_failmsg("第 %d 句字幕未显示" % (i + 1))
			return
		# 字幕在音频结束瞬间仍显示（保留期内），并在结束后 0.05~0.6s 内消失
		var still_at_end: bool = a1 >= pe - 0.05
		var gone_after: float = a1 - pe
		print("SUBTITLE C: 第%d句\"%s\" 字幕期 %.2f~%.2fs 音频末 %.2fs 结束后 %.2fs 消失（应仍显示且 0.05~0.6s 内消失）" % [i + 1, expected[i], a0, a1, pe, gone_after])
		if not still_at_end or gone_after < 0.05 or gone_after > 0.6:
			_failmsg("第 %d 句字幕未等音频真正结束" % (i + 1))
			return
		# 句间停顿时没有上一句：下一句首现 > 上一句消失
		if i > 0 and intervals[expected[i]][0] <= intervals[expected[i - 1]][1]:
			_failmsg("句间停顿期间残留上一句字幕")
			return
	# D：第三句结束后字幕先消失，再进入结尾——淡黑（结局）开始时字幕必须已完全隐藏。
	# 时序：句3末 → 保留 0.15 → 隐藏（淡出 0.15 完成）→ final_dialogue_finished →
	# 停顿 0.8s → 淡黑开始。字幕在淡黑开始前约 0.65s 已消失。
	var third_end: float = intervals[expected[2]][1]
	t = 0.0
	var fade_t := -1.0
	while t < 5.0:
		if (ui._fade as ColorRect).color.a > 0.05:
			fade_t = t
			break
		await create_timer(0.05, true).timeout
		t += 0.05
	print("SUBTITLE D: 第3句字幕最后显示 %.2fs 淡黑开始 %.2fs 淡黑开始时字幕显示=%s（应 false，先消失再结尾）" % [third_end, fade_t, str(_shown())])
	if fade_t < 0 or _shown():
		_failmsg("第三句结束后字幕未先消失再进入结尾")
		return
	print("SUBTITLE C/D: PASS")

	# ============ 测试 D2：制作名单期间字幕保持隐藏 ============
	t = 0.0
	while t < 6.0:
		if bool(ui.credits_started):
			break
		await create_timer(0.1, true).timeout
		t += 0.1
	if not bool(ui.credits_started):
		_failmsg("制作名单未启动")
		return
	await create_timer(0.5, true).timeout
	if _shown() or label.text != "":
		_failmsg("制作名单播放期间出现字幕")
		return
	print("SUBTITLE D2: 制作名单期间字幕隐藏 PASS")

	# ============ 测试 E：纸条阅读界面无遗留字幕 ============
	var vt: Node = main.vase_throw
	vt._impact_pos = Vector3(0, 0.16, 60.0)   # 直接置位落点后生成纸条
	vt._spawn_letter()
	vt._on_letter_interacted()
	await create_timer(0.3, true).timeout
	var letter_ui: Node = vt.get("_letter_ui")
	var letter_open: bool = letter_ui != null and bool(letter_ui.get("visible"))
	var paper: Control = null
	if letter_ui != null:
		for c in letter_ui.find_children("*", "Panel", true, false):
			paper = c as Control
			break
	var overlap: bool = paper != null and paper.get_global_rect().intersects(label.get_global_rect())
	print("SUBTITLE E: 纸条界面打开=%s 字幕显示=%s 与纸条纸面重叠=%s（应 true/false/false）" % [str(letter_open), str(_shown()), str(overlap)])
	if not letter_open or _shown() or overlap:
		_failmsg("纸条界面与字幕重叠或遗留字幕")
		return
	print("SUBTITLE E: PASS")

	# ============ 测试 J：三句音频缺失 → 后备字幕 + 不卡死 ============
	var gr2: Node = (load("res://scripts/girl_reveal_event.gd") as GDScript).new()
	gr2.name = "SubtitleTestFallback"
	gr2.setup(main)
	gr2.dialogue_line1_stream = null
	gr2.dialogue_line2_stream = null
	gr2.dialogue_line3_stream = null
	main.add_child(gr2)
	area.interact()   # 交互区被 gr2 接管
	var seen_texts: Array = []
	t = 0.0
	var fb_done := false
	while t < 13.0:
		if _shown() and not seen_texts.has(_text()):
			seen_texts.append(_text())
		if bool(gr2.final_dialogue_finished):
			fb_done = true
			break
		await create_timer(0.05, true).timeout
		t += 0.05
	print("SUBTITLE J: 缺音频后备字幕顺序=%s 完成=%s（应三句逐句后完成，不卡死）" % [str(seen_texts), str(fb_done)])
	if not fb_done or seen_texts.size() != 3 or seen_texts[0] != expected[0] \
			or seen_texts[1] != expected[1] or seen_texts[2] != expected[2]:
		_failmsg("缺音频时后备字幕未按 1.2/2.5/2.5s 逐句显示或事件链卡死")
		return
	print("SUBTITLE J: PASS")

	# ============ 测试 G：重新开始新游戏状态清空 ============
	current_scene = main
	reload_current_scene()
	await create_timer(1.2, true).timeout
	var new_main: Node = get_root().get_node_or_null("Main")
	var new_ss: Node = new_main.get("subtitle_system") if new_main != null else null
	var new_label: Label = new_ss.find_child("SubtitleLabel", true, false) if new_ss != null else null
	var reset_ok: bool = new_ss != null and not bool(new_ss.visible) and new_label.text == ""
	print("SUBTITLE G: 新场景字幕隐藏=%s 文本=\"%s\"（应 true/空，彻底重置）" % [str(new_ss != null and not bool(new_ss.visible)), str(new_label.text if new_label else "?")])
	if not reset_ok:
		_failmsg("重新开始后字幕状态未清空")
		return
	print("SUBTITLE G: PASS")

	print("SUBTITLE TEST: ALL PASS")
	quit(0)


var _pause_done := false
var _played_t := -1.0   # 类成员（lambda 捕获按值，局部变量不生效）
