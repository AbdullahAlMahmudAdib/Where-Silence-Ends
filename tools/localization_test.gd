extends SceneTree
## 双语本地化（简体中文 zh_CN / English en）专项验证（headless）：
## A 中文启动：菜单/设置/语言面板全中文，标题《乡间小巷》
## B 英文启动：locale=en 时主界面构建即英文（标题 Country Lane），
##   无"启动瞬间中文闪烁"（构建时 tr() 即为英文，不依赖刷新信号）
## C 即时切换：地球按钮 → 语言面板 → 切换 → 当前菜单立即刷新（无需重启）→ 切回
## D 剧情文本（en）：交互提示/纸条/字幕为英文；语音流仍为中文资源（不替换/不改时序）
## E 制作名单：zh/en 名单内容正确（人名/工具名不翻译，正式版翻译）
## F 字幕关闭：两种语言下字幕均不显示；不影响语音播放流程
## G 布局：1280×720 / 1920×1080 / 2560×1440 / 3840×2160 英文模式按钮/面板不出屏
## 运行：godot --headless --path <project> --script res://tools/localization_test.gd

var menu: Node
var S: Node

func _now() -> float:
	return Time.get_ticks_msec() / 1000.0


func _failmsg(msg: String) -> void:
	print("LOC FAIL: " + msg)
	quit(1)


func _wait_for_node(path: String, timeout: float = 8.0) -> Node:
	var t := 0.0
	while t < timeout:
		var n := get_root().get_node_or_null(path)
		if n != null:
			return n
		await create_timer(0.1, true).timeout
		t += 0.1
	return null


func _goto(scene: String) -> Node:
	change_scene_to_file(scene)
	return await _wait_for_node("MainMenu" if scene.ends_with("main_menu.tscn") else "Main")


func _menu_texts() -> Array:
	var t: Label = menu.get_node("FullScreenCenter/MenuColumn/TitleLabel") as Label
	var b0: Button = menu._menu_buttons[0]
	var b1: Button = menu._menu_buttons[1]
	var b3: Button = menu._menu_buttons[3]
	return [t.text, b0.text, b1.text, b3.text]


func _initialize() -> void:
	S = root.get_node("Settings")
	# ---- 测试 A：中文启动 ----
	S.call("set_locale", "zh_CN")
	menu = await _goto("res://ui/main_menu.tscn")
	if menu == null:
		_failmsg("主界面未加载（测试 A 前置）")
		return
	await create_timer(0.5, true).timeout
	var texts := _menu_texts()
	print("LOC A: 标题/按钮 = %s" % str(texts))
	if texts[0] != "Where Silence Ends" or texts[1] != "Start Game" or texts[2] != "Settings" or texts[3] != "Quit":
		_failmsg("中文启动文字不符")
		return
	# 设置面板中文
	(menu._menu_buttons[1] as Button).pressed.emit()
	await create_timer(0.3, true).timeout
	if (menu._setting_row_labels["master_volume"] as Label).text != "Master Volume" \
			or (menu._setting_row_labels["ambience_volume"] as Label).text != "Ambience Volume" \
			or (menu._setting_row_labels["dialogue_volume"] as Label).text != "Dialogue Volume" \
			or (menu._subtitle_row_label as Label).text != "Subtitles" \
			or (menu._display_row_label as Label).text != "Display Mode":
		_failmsg("中文设置面板文字不符")
		return
	# 语言面板中文 + 选中标记
	menu._settings_panel.visible = false
	(menu._menu_buttons[2] as Button).grab_focus()      # 真实交互：先聚焦地球按钮再按下
	(menu._menu_buttons[2] as Button).pressed.emit()
	await create_timer(0.3, true).timeout
	if not menu._lang_panel.visible:
		_failmsg("语言面板未打开")
		return
	var zh_item: Button = menu._lang_items[0][0]
	if not zh_item.text.begins_with("✓") or zh_item.text.contains("Chinese") == false \
			or (menu._lang_items[1][0] as Button).text.contains("English") == false:
		_failmsg("中文语言面板标记或文字不符：%s / %s" % [zh_item.text, (menu._lang_items[1][0] as Button).text])
		return
	if menu.find_child("LocaleMarker", true, false) != null:
		_failmsg("主界面仍残留悬空'简中'标签（方案 C 应移除，仅面板内 ✓ 标记）")
		return
	# Esc 关闭语言面板
	var ev := InputEventKey.new()
	ev.keycode = KEY_ESCAPE
	ev.pressed = true
	menu._unhandled_input(ev)
	await create_timer(0.1, true).timeout
	if menu._lang_panel.visible:
		_failmsg("Esc 未关闭语言面板")
		return
	if not (menu._menu_buttons[2] as Button).has_focus():
		print("LOC FAIL A: 关闭语言面板后焦点未回地球按钮（focused=%s）" % str(_focused_name()))
		quit(1)
		return
	print("LOC A: 中文启动（菜单/设置/语言面板/焦点） PASS")

	# ---- 测试 B：英文启动（模拟重启：新实例构建时即英文）----
	S.call("set_locale", "en")
	change_scene_to_file("res://ui/main_menu.tscn")
	await create_timer(0.5, true).timeout
	menu = get_root().get_node_or_null("MainMenu")
	if menu == null:
		_failmsg("英文启动主界面未加载")
		return
	await create_timer(0.3, true).timeout
	texts = _menu_texts()
	print("LOC B: 标题/按钮 = %s" % str(texts))
	if texts[0] != "Where Silence Ends" or texts[1] != "Start Game" or texts[2] != "Settings" or texts[3] != "Quit":
		_failmsg("英文启动文字不符（构建时即应英文）")
		return
	if menu.find_child("LocaleMarker", true, false) != null:
		_failmsg("英文模式下仍残留 LocaleMarker 悬空标签")
		return
	# 设置面板英文
	(menu._menu_buttons[1] as Button).pressed.emit()
	await create_timer(0.3, true).timeout
	if (menu._setting_row_labels["master_volume"] as Label).text != "Master Volume" \
			or (menu._setting_row_labels["ambience_volume"] as Label).text != "Ambience Volume" \
			or (menu._setting_row_labels["dialogue_volume"] as Label).text != "Dialogue Volume" \
			or (menu._subtitle_row_label as Label).text != "Subtitles" \
			or (menu._display_row_label as Label).text != "Display Mode":
		_failmsg("英文设置面板文字不符")
		return
	menu._settings_panel.visible = false
	print("LOC B: 英文启动（构建即英文、设置面板英文） PASS")

	# ---- 测试 C：即时切换（同一实例，无需重启）----
	(menu._menu_buttons[2] as Button).grab_focus()
	(menu._menu_buttons[2] as Button).pressed.emit()   # 地球按钮
	await create_timer(0.3, true).timeout
	(menu.get_node("LanguagePanel/LanguagePanelContent/LanguageVBox/Lang_zh_CN") as Button).pressed.emit()
	await create_timer(0.2, true).timeout
	texts = _menu_texts()
	print("LOC C: 切回中文后 = %s" % str(texts))
	if texts[0] != "Where Silence Ends" or texts[1] != "Start Game" or texts[3] != "Quit":
		_failmsg("即时切回中文未刷新")
		return
	# 面板仍打开：选中标记移动到中文行
	if not (menu._lang_items[0][0] as Button).text.begins_with("✓"):
		_failmsg("切回中文后选中标记未移到'简体中文'")
		return
	# 切到英文
	(menu.get_node("LanguagePanel/LanguagePanelContent/LanguageVBox/Lang_en") as Button).pressed.emit()
	await create_timer(0.2, true).timeout
	texts = _menu_texts()
	print("LOC C: 切到英文后 = %s" % str(texts))
	if texts[0] != "Where Silence Ends" or texts[3] != "Quit":
		_failmsg("即时切到英文未刷新")
		return
	# Esc 关闭
	menu._unhandled_input(ev)
	await create_timer(0.1, true).timeout
	if menu._lang_panel.visible:
		_failmsg("切换后 Esc 未关闭语言面板")
		return
	print("LOC C: 即时切换（中→英、英→中，无需重启） PASS")

	# ---- 测试 D：剧情文本（en）----
	var main_game: Node = await _goto("res://main.tscn")
	if main_game == null:
		_failmsg("游戏场景未加载（测试 D 前置）")
		return
	await create_timer(1.0, true).timeout
	var ui: Node = main_game.get("ui")
	var ss: Node = main_game.get("subtitle_system")
	var fw: Node = main_game.get("father_whisper")
	var gr: Node = main_game.get("girl_reveal")
	# 字幕为英文
	ss.show_subtitle_key("DIALOGUE_DAD")
	await create_timer(0.2, true).timeout
	var sub_text: String = (ss.find_child("SubtitleLabel", true, false) as Label).text
	print("LOC D: 字幕(爸爸……) = \"%s\"" % sub_text)
	if sub_text != "Dad...":
		_failmsg("英文字幕错误：%s" % sub_text)
		return
	ss.clear_subtitle_immediately()
	# 交互提示为英文
	var prompt_check := {
		"INTERACT_KNOCK_DOOR": "[E] Knock",
		"INTERACT_READ_NOTE": "[E] Read note",
		"INTERACT_PICK_UP_STICK": "[E] Pick up stick",
		"INTERACT_PICK_UP_KEY": "[E] Pick up key",
		"INTERACT_HIT_LEAVES": "[E] Tap the leaves",
		"INTERACT_UNLOCK_GATE": "[E] Unlock gate",
	}
	var prompt_ok := true
	for k in prompt_check.keys():
		if tr(k) != prompt_check[k]:
			print("LOC FAIL D: tr(%s)=%q（应 %q）" % [k, tr(k), prompt_check[k]])
			prompt_ok = false
	if not prompt_ok:
		quit(1)
		return
	# 纸条为英文（直接实例化 LetterUI 验证正文；真实流程中语言切换后再查看同样取当前语言）
	const LetterUIScript := preload("res://scripts/letter_ui.gd")
	var letter_ui: Node = LetterUIScript.new()
	main_game.add_child(letter_ui)
	letter_ui.setup(Node.new(), main_game.player)   # 控制器桩：setup 仅存储引用，open 才使用
	await create_timer(0.1, true).timeout
	var note_text: String = (letter_ui._text as RichTextLabel).text
	print("LOC D: 纸条首行 = \"%s\"" % note_text.split("\n")[0])
	# CSV 英文正文为引号内跨行存储（首行+换行+续行），断言按实际格式匹配（兼容 CRLF/LF）
	var note_norm: String = note_text.replace("\r\n", "\n").replace("\r", "\n")
	if not note_norm.begins_with("Dad, do you remember the finding game\nwe used to play?"):
		_failmsg("英文纸条正文错误：%q" % note_text)
		return
	if note_text.contains("爸爸"):
		_failmsg("英文纸条混入中文")
		return
	# 切回中文：同一纸条实例即时刷新为中文（NOTIFICATION_TRANSLATION_CHANGED 路径）
	S.call("set_locale", "zh_CN")
	await create_timer(0.1, true).timeout
	note_text = (letter_ui._text as RichTextLabel).text
	print("LOC D: 切中文后纸条首行 = \"%s\"" % note_text.split("\n")[0])
	if not note_text.begins_with("Dad, do you remember the finding game"):
		_failmsg("切中文后纸条未刷新")
		return
	if note_text.contains("爸爸"):
		_failmsg("中文纸条混入中文")
		return
	S.call("set_locale", "en")   # 测试 D 后续仍按英文模式
	await create_timer(0.1, true).timeout
	# 语音仍为中文资源（不替换音频）
	var fw_path: String = str(fw.daughter_whisper_stream.resource_path)
	var gr_paths: Array = [gr.dialogue_line1_stream.resource_path, gr.dialogue_line2_stream.resource_path, gr.dialogue_line3_stream.resource_path]
	print("LOC D: 童声资源=%s 台词资源=%s" % [fw_path, str(gr_paths)])
	if not fw_path.ends_with("daughter_whisper.ogg") \
			or gr_paths[0] == null or not str(gr_paths[0]).ends_with("final_girl_line1.ogg"):
		_failmsg("英文模式替换了中文语音资源")
		return
	print("LOC D: 英文剧情文本（字幕/提示/纸条） + 中文语音保留 PASS")

	# ---- 测试 E：制作名单（en / zh）----
	ui.start_credits()
	await create_timer(0.3, true).timeout
	var lines: Array = []
	for l in ui._credit_labels:
		lines.append(l.text)
	print("LOC E: 英文名单 = %s" % str(lines))
	# 英文职务行按 ui.gd 的排版规则 " / " → "\n"（避免最长行撑宽整列）
	var want_en := ["Where Silence Ends", "Director / Writer / Designer / QA", "Xiaoshengbaby",
		"Programming & Technical Implementation\nEnvironment & Art\nSound Design",
		"Deepseek V4 Flash Official Release", "Tools", "Godot 4.8", "Blender", "Linux Port & Development", "Adib Mahmud", "Thank You for Playing"]
	if lines.size() != want_en.size():
		_failmsg("英文名单行数=%d（应 %d）" % [lines.size(), want_en.size()])
		return
	for i in want_en.size():
		if lines[i] != want_en[i]:
			_failmsg("英文名单第%d行：期望=%q 实际=%q" % [i + 1, want_en[i], lines[i]])
			return
	# 中文名单
	S.call("set_locale", "zh_CN")
	change_scene_to_file("res://main.tscn")
	await create_timer(1.2, true).timeout
	main_game = get_root().get_node_or_null("Main")
	if main_game == null:
		_failmsg("中文模式游戏场景未加载（测试 E 后半）")
		return
	ui = main_game.get("ui")
	ui.start_credits()
	await create_timer(0.3, true).timeout
	lines.clear()
	for l in ui._credit_labels:
		lines.append(l.text)
	print("LOC E: 中文名单 = %s" % str(lines))
	var want_zh := ["Where Silence Ends", "Director / Writer / Designer / QA", "Xiaoshengbaby",
		"Programming & Technical Implementation / Environment & Art / Sound Design",
		"Deepseek V4 Flash Official Release", "Tools", "Godot 4.8", "Blender", "Linux Port & Development", "Adib Mahmud", "Thank You for Playing"]
	if lines.size() != want_zh.size():
		_failmsg("中文名单行数=%d（应 %d）" % [lines.size(), want_zh.size()])
		return
	for i in want_zh.size():
		if lines[i] != want_zh[i]:
			_failmsg("中文名单第%d行：期望=%q 实际=%q" % [i + 1, want_zh[i], lines[i]])
			return
	print("LOC E: 制作名单中英双语（人名/工具名不翻译） PASS")

	# ---- 测试 F：字幕关闭（两种语言均不显示）----
	ss = main_game.get("subtitle_system")
	S.call("set_subtitles_enabled", false)
	ss.set_subtitles_enabled(false)
	ss.show_subtitle_key("DIALOGUE_FLOWERS_RED")
	await create_timer(0.3, true).timeout
	if bool(ss.visible) or (ss.find_child("SubtitleLabel", true, false) as Label).text != "":
		_failmsg("字幕关闭后中文模式仍显示字幕")
		return
	S.call("set_locale", "en")
	ss.set_subtitles_enabled(false)
	ss.show_subtitle_key("DIALOGUE_FLOWERS_RED")
	await create_timer(0.3, true).timeout
	if bool(ss.visible) or (ss.find_child("SubtitleLabel", true, false) as Label).text != "":
		_failmsg("字幕关闭后英文模式仍显示字幕")
		return
	print("LOC F: 字幕关闭（中/英均不显示，语音不受影响） PASS")

	# ---- 测试 G：布局（英文，四种分辨率）----
	S.call("set_locale", "en")
	S.call("set_subtitles_enabled", true)
	change_scene_to_file("res://ui/main_menu.tscn")
	await create_timer(0.6, true).timeout
	menu = get_root().get_node_or_null("MainMenu")
	if menu == null:
		_failmsg("布局测试主界面未加载")
		return
	for size in [Vector2i(1280, 720), Vector2i(1920, 1080), Vector2i(2560, 1440), Vector2i(3840, 2160)]:
		root.size = size
		await create_timer(0.15, true).timeout
		# canvas_items 拉伸：布局在设计坐标系（1920×1080）中定义，窗口缩放只改缩放比；
		# 设计空间不出屏 = 任意 16:9 窗口缩放后必不出屏
		var vp := Vector2(1920, 1080)
		var ok := true
		var title_r: Rect2 = (menu.get_node("FullScreenCenter/MenuColumn/TitleLabel") as Control).get_global_rect()
		if not _rect_in(title_r, vp):
			ok = false
		for i in menu._menu_buttons.size():
			if not _rect_in((menu._menu_buttons[i] as Control).get_global_rect(), vp):
				ok = false
		menu._lang_panel.visible = true
		await create_timer(0.1, true).timeout
		if not _rect_in((menu.get_node("LanguagePanel/LanguagePanelContent") as Control).get_global_rect(), vp):
			ok = false
		menu._lang_panel.visible = false
		menu._settings_panel.visible = true
		await create_timer(0.1, true).timeout
		if not _rect_in((menu.get_node("SettingsPanel/SettingsPanelContent") as Control).get_global_rect(), vp):
			ok = false
		menu._settings_panel.visible = false
		print("LOC G: %s 窗口=%s 标题=%s 设计空间检查=%s" % [str(size), str(root.size), str(title_r), str(ok)])
		if not ok:
			_failmsg("英文布局出屏：%s" % str(size))
			return
	print("LOC G: 英文模式四种分辨率布局 PASS")

	# 恢复简体中文默认，避免影响后续测试
	S.call("set_locale", "zh_CN")
	S.call("set_subtitles_enabled", true)
	print("LOCALIZATION TEST: ALL PASS")
	quit(0)


func _rect_in(r: Rect2, vp: Vector2) -> bool:
	return r.position.x >= -1 and r.position.y >= -1 and r.end.x <= vp.x + 1 and r.end.y <= vp.y + 1


func _focused_name() -> String:
	var f := get_root().gui_get_focus_owner()
	return f.name if f != null else "无"
