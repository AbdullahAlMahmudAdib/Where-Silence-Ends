extends SceneTree
## 正式主界面专项验证（headless）：
## A 启动：启动场景是主界面；无制作名单节点/无字幕系统/无游戏世界；
##   标题《乡间小巷》、版本号；菜单环境声（雨/风）各只一份且正在播放
## B 开始游戏：淡出 → 加载 main.tscn 恰好一次；新一局直接开始（input 可用）；
##   无制作名单残留、字幕清空且开关跟随 Settings；过渡中禁止重复点击
## C 设置：三档音量滑块立即生效（Settings + AudioServer 总线）；字幕开关；
##   显示模式切换；Esc/"返回"关闭并恢复焦点；user://settings.cfg 持久化
##   往返一致；配置损坏时安全回退默认值
## D 返回标题：暂停菜单"返回标题"→ 切回主界面；暂停解除；主菜单环境声重新播放
## F 退出：确认框出现、默认焦点在"取消"、Esc/取消关闭、防重复退出
## G 布局：简中/English × 1920×1080 / 2560×1440 / 3840×2160 / 1280×720——
##   标题与主按钮左缘对齐、三主按钮等宽等高（296）、三行等宽等左缘（352）、
##   地球钮 48×48 方形且垂直居中不挤压设置、Start/Quit 行含等宽不可见占位、
##   无悬空"简中"标签、MenuColumn 水平中心 = 屏幕中心（±2px）、垂直中心居中略偏上、
##   按钮不重叠、面板/确认框不出屏
## 运行：godot --headless --path <project> --script res://tools/main_menu_test.gd

var menu: Node
var _fail := false

func _now() -> float:
	return Time.get_ticks_msec() / 1000.0


func _failmsg(msg: String) -> void:
	print("MENU FAIL: " + msg)
	_fail = true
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


func _press(b: Button) -> void:
	b.pressed.emit()


func _initialize() -> void:
	var S: Node = root.get_node("Settings")   # -s 模式测试脚本先于 autoload 注册编译：动态获取单例
	S.call("set_locale", "zh_CN")             # 测试确定性：强制简体中文（不依赖上次保存的语言）

	# ============ 测试 A：启动 ============
	var menu_scene := "res://ui/main_menu.tscn"
	var loaded_scene: String = ProjectSettings.get_setting("application/run/main_scene", "?")
	print("MENU A: 项目启动场景=%s（应 %s）" % [loaded_scene, menu_scene])
	if loaded_scene != menu_scene:
		_failmsg("项目启动场景不是主界面")
		return
	menu = await _goto(menu_scene)
	if menu == null:
		_failmsg("主界面未加载")
		return
	await create_timer(1.2, true).timeout   # 等淡入/焦点

	# 无制作名单 / 无字幕系统 / 无游戏世界
	var credits_count := menu.find_children("*Credits*", "", true, false).size()
	var subtitle_count := menu.find_children("*ubtitle*", "", true, false).size()
	print("MENU A: 主界面含 Credits 节点=%d 含字幕系统=%d（应 0/0）" % [credits_count, subtitle_count])
	if credits_count > 0 or subtitle_count > 0:
		_failmsg("主界面含制作名单或字幕系统")
		return

	# 标题与版本（Phase 3 更名：标题显示 Where Silence Ends）
	var title: Label = menu.get_node_or_null("FullScreenCenter/MenuColumn/TitleLabel") as Label
	if title == null or title.text != "Where Silence Ends":
		_failmsg("标题缺失或文字不符：%s" % (title.text if title else "无"))
		return
	var ver: Label = menu.get_node_or_null("VersionLabel") as Label
	if ver == null or not ver.text.begins_with("v0.1.0"):
		_failmsg("版本号缺失：%s" % (ver.text if ver else "无"))
		return

	# 四个主按钮（开始/设置/语言图标/退出）
	var buttons: Array = menu._menu_buttons
	if buttons.size() != 4 or (buttons[0] as Button).text != "Start Game" \
			or (buttons[1] as Button).text != "Settings" or (buttons[3] as Button).text != "Quit":
		_failmsg("主按钮缺失或文字不符（size=%d）" % buttons.size())
		return

	# 菜单环境声：雨/风各恰好一份且播放中（无叠加）
	var rain_players: Array = []
	var wind_players: Array = []
	for p in menu.find_children("*", "AudioStreamPlayer", true, false):
		if p.name == "MenuRain" and bool(p.playing):
			rain_players.append(p)
		elif p.name == "MenuWind" and bool(p.playing):
			wind_players.append(p)
	print("MENU A: 雨声播放器=%d 风声播放器=%d（应 1/1）" % [rain_players.size(), wind_players.size()])
	if rain_players.size() != 1 or wind_players.size() != 1:
		_failmsg("菜单环境声不是各一份")
		return

	# 默认焦点在"开始游戏"
	if not (buttons[0] as Button).has_focus():
		print("MENU FAIL A: 默认焦点不在'开始游戏'（focused=%s）" % str(_focused_name()))
		quit(1)
		return
	print("MENU A: 启动正常（标题/版本/按钮/环境声单份/默认焦点） PASS")

	# ============ 测试 B：开始游戏 ============
	var btn0: Button = menu._menu_buttons[0] as Button
	_press(btn0)
	if not bool(menu._transition_in_progress):
		_failmsg("开始游戏未置位 transition_in_progress")
		return
	# 过渡中禁止重复点击（第二击无效）
	_press(btn0)
	print("MENU B: 过渡中按钮禁用=%s transition_in_progress=%s（应 true/true）" % [str(btn0.disabled), str(menu._transition_in_progress)])
	# 加载界面立即出现（挂 root 下）
	var ls: Node = null
	var tls := 0.0
	while tls < 3.0:
		ls = get_root().get_node_or_null("LoadingScreen")
		if ls != null:
			break
		await create_timer(0.05, true).timeout
		tls += 0.05
	if ls == null:
		_failmsg("开始游戏后加载界面未出现")
		return
	# 后台加载 → main.tscn 实例化（仅一份）。
	# 121MB 佛影 GLB 后台加载实测约 18s，Main 实例化前资源图需加载完成 → 窗口 60s
	var main_game: Node = await _wait_for_node("Main", 60.0)
	if main_game == null:
		_failmsg("开始游戏后 main.tscn 未加载")
		return
	if get_root().get_children().filter(func(c): return c.name == "Main").size() != 1:
		_failmsg("main.tscn 重复加载（多个 Main 实例）")
		return
	# world_ready → 加载界面淡出卸载 + 主界面卸载。
	# 分阶段初始化含音频程序化合成（实测 40-50s）→ 清理等待窗口 90s
	var tclean := 0.0
	while tclean < 90.0:
		if get_root().get_node_or_null("LoadingScreen") == null and get_root().get_node_or_null("MainMenu") == null:
			break
		await create_timer(0.05, true).timeout
		tclean += 0.05
	if get_root().get_node_or_null("MainMenu") != null:
		_failmsg("主界面未在加载完成后卸载")
		return
	if get_root().get_node_or_null("LoadingScreen") != null:
		_failmsg("加载界面未在完成后卸载")
		return
	await create_timer(0.5, true).timeout
	# 新一局：玩家可直接输入；无名单；字幕清空且开关跟随 Settings
	var ui: Node = main_game.get("ui")
	var ss: Node = main_game.get("subtitle_system")
	if not bool(main_game.player.get("input_enabled")):
		_failmsg("新一局玩家 input_enabled=false")
		return
	if bool(ui.credits_started) or (ui._credits_box as Control).visible:
		_failmsg("开始游戏后残留制作名单")
		return
	if ss == null or bool(ss.visible) or (ss.find_child("SubtitleLabel", true, false) as Label).text != "":
		_failmsg("开始游戏后字幕未清空")
		return
	if bool(ss.subtitles_enabled) != bool(S.get("subtitles_enabled")):
		_failmsg("字幕开关未跟随 Settings")
		return
	print("MENU B: 加载界面 → 游戏加载一次、新局直接开始、无名单残留、字幕清空 PASS")

	# ============ 测试 C：设置 ============
	menu = await _goto(menu_scene)
	if menu == null:
		_failmsg("返回主界面失败（设置测试前置）")
		return
	await create_timer(0.8, true).timeout
	(menu._menu_buttons[1] as Button).grab_focus()      # 真实交互：先聚焦"设置"再按下
	(menu._menu_buttons[1] as Button).pressed.emit()
	await create_timer(0.3, true).timeout
	var panel: Control = menu._settings_panel
	if not panel.visible:
		_failmsg("设置面板未打开")
		return
	# 焦点进入面板（第一个滑块）
	if not (panel.find_child("Slider_master_volume", true, false) as Control).has_focus():
		print("MENU FAIL C: 打开设置后焦点未进入面板（focused=%s）" % str(_focused_name()))
		quit(1)
		return
	# 三档音量：修改滑块 → Settings 字段 + 总线 dB 立即生效
	var checks := [
		["Slider_master_volume", "master_volume", "Master"],
		["Slider_ambience_volume", "ambience_volume", "Ambient"],
		["Slider_dialogue_volume", "dialogue_volume", "Dialogue"],
	]
	for c in checks:
		var sl: HSlider = panel.find_child(c[0], true, false) as HSlider
		sl.value = 0.3
		await create_timer(0.05, true).timeout
		var linear: float = S.get(c[1])
		var bus_db: float = AudioServer.get_bus_volume_db(AudioServer.get_bus_index(c[2]))
		var expect_db: float = linear_to_db(0.3)
		print("MENU C: %s → 字段=%.2f 总线=%.2fdB（应 %.2f/%.2fdB）" % [c[0], linear, bus_db, 0.3, expect_db])
		if absf(linear - 0.3) > 0.01 or absf(bus_db - expect_db) > 0.5:
			_failmsg("%s 音量修改未生效" % c[0])
			return
	# 字幕开关
	var sub_btn: Button = menu._subtitle_btn
	var sub_before: bool = S.get("subtitles_enabled")
	_press(sub_btn)
	await create_timer(0.05, true).timeout
	if bool(S.get("subtitles_enabled")) == sub_before or sub_btn.text != ("Off" if sub_before else "On"):
		_failmsg("字幕开关切换未生效")
		return
	_press(sub_btn)   # 恢复开
	await create_timer(0.05, true).timeout
	if not bool(S.get("subtitles_enabled")) or sub_btn.text != "On":
		_failmsg("字幕开关恢复失败")
		return
	# 显示模式
	var disp_btn: Button = menu._display_btn
	var disp_before: bool = S.get("fullscreen")
	_press(disp_btn)
	await create_timer(0.05, true).timeout
	if bool(S.get("fullscreen")) == disp_before or disp_btn.text != ("Windowed" if disp_before else "Fullscreen"):
		_failmsg("显示模式切换未生效")
		return
	_press(disp_btn)   # 恢复窗口
	await create_timer(0.05, true).timeout
	if bool(S.get("fullscreen")) or disp_btn.text != "Windowed":
		_failmsg("显示模式恢复失败")
		return
	# 持久化：文件存在且字段往返一致
	var cfg_path: String = "user://settings.cfg"
	if not FileAccess.file_exists(cfg_path):
		_failmsg("settings.cfg 未写入")
		return
	var old_master: float = S.get("master_volume")
	S.set("master_volume", 0.42)
	S.call("save_settings")
	S.set("master_volume", 1.0)
	S.call("load_settings")
	print("MENU C: 持久化往返 master=%.2f（应 0.42）" % S.get("master_volume"))
	if absf(S.get("master_volume") - 0.42) > 0.01:
		_failmsg("settings.cfg 往返不一致")
		return
	S.set("master_volume", old_master)
	S.call("save_settings")
	# 配置损坏 → 安全回退默认
	var f := FileAccess.open(cfg_path, FileAccess.WRITE)
	f.store_string("这是损坏的配置!!!\n[未闭合")
	f.close()
	S.call("load_settings")
	print("MENU C: 损坏配置回退 master=%.2f（应 1.0） subtitles=%s（应 true）" % [S.get("master_volume"), str(S.get("subtitles_enabled"))])
	if S.get("master_volume") != 1.0 or not S.get("subtitles_enabled") or S.get("fullscreen"):
		_failmsg("配置损坏未回退默认值")
		return
	S.call("reset_to_defaults")
	S.call("save_settings")   # 恢复合法文件
	S.call("apply_audio")
	# 关闭设置：Esc → 关闭，焦点回到"设置"
	var ev := InputEventKey.new()
	ev.keycode = KEY_ESCAPE
	ev.pressed = true
	menu._unhandled_input(ev)
	await create_timer(0.1, true).timeout
	if panel.visible:
		_failmsg("Esc 未关闭设置面板")
		return
	if not (menu._menu_buttons[1] as Button).has_focus():
		print("MENU FAIL C: 关闭设置后焦点未回'设置'（focused=%s）" % str(_focused_name()))
		quit(1)
		return
	# 再开 → "返回"关闭
	(menu._menu_buttons[1] as Button).grab_focus()
	(menu._menu_buttons[1] as Button).pressed.emit()
	await create_timer(0.3, true).timeout
	if not panel.visible:
		_failmsg("设置面板第二次未打开")
		return
	(menu.get_node_or_null("SettingsPanel/SettingsPanelContent/SettingsVBox/BackButton") as Button).pressed.emit()
	await create_timer(0.1, true).timeout
	if panel.visible:
		_failmsg("'返回'未关闭设置面板")
		return
	print("MENU C: 设置（音量/字幕/显示/持久化/损坏回退/焦点） PASS")

	# ============ 测试 D：暂停菜单返回标题 ============
	var main2: Node = await _goto("res://main.tscn")
	if main2 == null:
		_failmsg("进入游戏失败（测试 D 前置）")
		return
	await create_timer(1.0, true).timeout
	var ui2: Node = main2.get("ui")
	ui2.toggle_pause()
	await create_timer(0.3, true).timeout
	var back_btn: Button = null
	for b in (ui2._pause_panel as Control).find_children("*", "Button", true, false):
		if b.text == "Return to Title":
			back_btn = b as Button
			break
	if back_btn == null:
		_failmsg("暂停菜单缺少'返回标题'按钮")
		return
	current_scene = main2
	_press(back_btn)
	await create_timer(1.5, true).timeout
	if paused or get_root().get_node_or_null("MainMenu") == null or get_root().get_node_or_null("Main") != null:
		_failmsg("返回标题后暂停未解除或未切回主界面")
		return
	# 主菜单环境声重新播放（新实例）
	var menu2: Node = get_root().get_node_or_null("MainMenu")
	var rain_count := 0
	for p in menu2.find_children("*", "AudioStreamPlayer", true, false):
		if p.name == "MenuRain" and bool(p.playing):
			rain_count += 1
	print("MENU D: 返回标题后雨声播放器=%d（应 1，重新开始）" % rain_count)
	if rain_count != 1:
		_failmsg("返回标题后菜单环境声未重新播放")
		return
	print("MENU D: 暂停返回标题 → 主界面恢复、环境声重播 PASS")

	# ============ 测试 F：退出确认 ============
	(menu2._menu_buttons[3] as Button).grab_focus()     # 真实交互：聚焦"退出游戏"再按下
	(menu2._menu_buttons[3] as Button).pressed.emit()
	await create_timer(0.3, true).timeout
	var qc: Control = menu2._quit_confirm
	if not qc.visible:
		_failmsg("退出确认框未出现")
		return
	if not (menu2._quit_no_btn as Button).has_focus():
		print("MENU FAIL F: 确认框默认焦点不在'取消'（focused=%s）" % str(_focused_name()))
		quit(1)
		return
	var ev2 := InputEventKey.new()
	ev2.keycode = KEY_ESCAPE
	ev2.pressed = true
	menu2._unhandled_input(ev2)
	await create_timer(0.1, true).timeout
	if qc.visible:
		_failmsg("Esc 未关闭退出确认框")
		return
	(menu2._menu_buttons[3] as Button).grab_focus()
	(menu2._menu_buttons[3] as Button).pressed.emit()
	await create_timer(0.2, true).timeout
	_press(menu2._quit_no_btn)
	await create_timer(0.1, true).timeout
	if qc.visible:
		_failmsg("'取消'未关闭确认框")
		return
	if not (menu2._menu_buttons[3] as Button).has_focus():
		print("MENU FAIL F: 取消后焦点未回'退出游戏'（focused=%s）" % str(_focused_name()))
		quit(1)
		return
	# 防重复退出：_quitting 置位后二次触发被忽略（不调用 quit）
	(menu2._menu_buttons[3] as Button).grab_focus()
	(menu2._menu_buttons[3] as Button).pressed.emit()
	await create_timer(0.2, true).timeout
	menu2._quitting = true
	menu2._on_quit_confirm()
	if not bool(menu2._quitting):
		_failmsg("退出确认防重复标志丢失")
		return
	print("MENU F: 退出确认（焦点/取消/Esc/防重复） PASS")

	# ============ 测试 G：布局（简中/English × 四种分辨率） ============
	# canvas_items 拉伸：布局始终定义在设计坐标系（1920×1080），窗口缩放只改缩放比
	menu2._quit_confirm.visible = false
	var vp := Vector2(1920, 1080)
	for size in [Vector2i(1920, 1080), Vector2i(2560, 1440), Vector2i(3840, 2160), Vector2i(1280, 720)]:
		root.size = size
		for locale in ["zh_CN", "en"]:
			S.call("set_locale", locale)   # 触发 _refresh_texts + 容器重排（标题/按钮文字变化）
			await create_timer(0.15, true).timeout
			if not await _layout_check(menu2, vp, locale):
				_failmsg("布局不合格：%s / %s" % [locale, str(size)])
				return
		# 设置面板与确认框不出屏（居中面板，与语言无关）
		menu2._settings_panel.visible = true
		await create_timer(0.1, true).timeout
		var panel_rect: Rect2 = (menu2.get_node("SettingsPanel/SettingsPanelContent") as Control).get_global_rect()
		menu2._settings_panel.visible = false
		menu2._quit_confirm.visible = true
		await create_timer(0.1, true).timeout
		var qc_rect: Rect2 = (menu2.get_node("QuitConfirm/QuitPanelContent") as Control).get_global_rect()
		menu2._quit_confirm.visible = false
		print("MENU G: %s 窗口=%s 面板=%s 确认框=%s" % [str(size), str(root.size), str(panel_rect), str(qc_rect)])
		if not _rect_in(panel_rect, vp) or not _rect_in(qc_rect, vp):
			_failmsg("设置面板或确认框出屏：%s" % str(size))
			return
	S.call("set_locale", "zh_CN")
	print("MENU G: 双语×四种分辨率布局（对齐/等宽/方钮/占位/无悬空标签/水平居中） PASS")

	print("MAIN MENU TEST: ALL PASS")
	quit(0)


## 布局检查（设计坐标系）：左对齐系统 + 等宽主按钮 + 三行等宽 + 地球方钮 + 水平居中
func _layout_check(m: Node, vp: Vector2, locale: String) -> bool:
	var title_r: Rect2 = (m.get_node("FullScreenCenter/MenuColumn/TitleLabel") as Control).get_global_rect()
	var start_r: Rect2 = (m._menu_buttons[0] as Control).get_global_rect()
	var set_r: Rect2 = (m._menu_buttons[1] as Control).get_global_rect()
	var lang_r: Rect2 = (m._menu_buttons[2] as Control).get_global_rect()
	var quit_r: Rect2 = (m._menu_buttons[3] as Control).get_global_rect()
	var row_start_r: Rect2 = (m.get_node("FullScreenCenter/MenuColumn/MenuButtons/RowStart") as Control).get_global_rect()
	var row_r: Rect2 = (m.get_node("FullScreenCenter/MenuColumn/MenuButtons/RowSettings") as Control).get_global_rect()
	var row_quit_r: Rect2 = (m.get_node("FullScreenCenter/MenuColumn/MenuButtons/RowQuit") as Control).get_global_rect()
	var content_r: Rect2 = (m.get_node("FullScreenCenter/MenuColumn") as Control).get_global_rect()

	var ok := true
	var reason := ""
	# 1) 全部不出屏
	for r in [title_r, start_r, set_r, lang_r, quit_r]:
		if not _rect_in(r, vp):
			ok = false
			reason = "出屏"
	# 2) 标题文字与按钮组均水平居中于屏幕（中心 = vcx ±2px，标题宽窄/语言变长都不漂移）
	var title_cx: float = title_r.get_center().x
	var buttons_box: Control = m.get_node("FullScreenCenter/MenuColumn/MenuButtons")
	var buttons_cx: float = buttons_box.get_global_rect().get_center().x
	if absf(title_cx - vp.x * 0.5) > 2.0 or absf(buttons_cx - vp.x * 0.5) > 2.0:
		ok = false
		reason = "标题/按钮组未水平居中（标题cx=%.1f 按钮组cx=%.1f）" % [title_cx, buttons_cx]
	# 3) 三个主按钮：左缘一致、高度一致、等宽 296（设置钮按设计让出右侧 48 槽位）
	for r in [set_r, quit_r]:
		if absf(r.position.x - start_r.position.x) > 0.5 \
				or absf(r.size.y - start_r.size.y) > 0.5:
			ok = false
			reason = "主按钮左缘/高度不一致"
	if absf(start_r.size.x - 296.0) > 0.5 or absf(set_r.size.x - 296.0) > 0.5 \
			or absf(quit_r.size.x - 296.0) > 0.5:
		ok = false
		reason = "主按钮宽度不一致（应三钮等宽 296）"
	# 4) 三行总宽一致（352）且左缘与主按钮一致（含占位行，不因语言按钮撑宽）
	for r in [row_start_r, row_r, row_quit_r]:
		if absf(r.size.x - 352.0) > 0.5 or absf(r.position.x - start_r.position.x) > 0.5:
			ok = false
			reason = "行宽度/左缘与主按钮不一致"
	# 5) 地球钮：48×48 方形、垂直居中于设置行、不挤压设置按钮
	if absf(lang_r.size.x - lang_r.size.y) > 0.5 or absf(lang_r.size.x - 48.0) > 0.5:
		ok = false
		reason = "地球钮非 48×48 方形"
	if lang_r.position.x < set_r.end.x + 4.0:
		ok = false
		reason = "地球钮挤压设置按钮"
	if absf(lang_r.get_center().y - row_r.get_center().y) > 2.0:
		ok = false
		reason = "地球钮未垂直居中于设置行"
	# 6) RowStart/RowQuit 含等宽不可见占位（GlobePlaceholder ×2）；无悬空语言标签
	if m.find_children("GlobePlaceholder", "", true, false).size() != 2:
		ok = false
		reason = "Start/Quit 行缺地球等宽占位"
	if m.find_child("LocaleMarker", true, false) != null:
		ok = false
		reason = "存在 LocaleMarker 悬空标签"
	# 7) 主按钮间不重叠
	for i in 4:
		for j in range(i + 1, 4):
			var ri: Rect2 = [start_r, set_r, lang_r, quit_r][i]
			var rj: Rect2 = [start_r, set_r, lang_r, quit_r][j]
			if ri.intersects(rj):
				ok = false
				reason = "主按钮重叠（%d/%d）" % [i, j]
	# 8) 水平居中：MenuColumn 中心 = viewport 水平中心（±2px，客观标准）；
	#    垂直中心仍居中略偏上（40%~50%，本轮不改垂直）
	var vcx: float = vp.x * 0.5
	var mcx: float = content_r.get_center().x
	var center_error: float = mcx - vcx
	print("MENU G: 居中 %s/%s viewport_center_x=%.1f menu_center_x=%.1f center_error=%.2f" \
			% [locale, str(root.size), vcx, mcx, center_error])
	if absf(center_error) > 2.0:
		ok = false
		reason = "菜单未水平居中（error=%.2f）" % center_error
	var cy: float = content_r.get_center().y
	if cy < vp.y * 0.40 or cy > vp.y * 0.50:
		ok = false
		reason = "菜单垂直中心不在居中略偏上区间（%.0f）" % cy
	if not ok:
		print("MENU G FAIL: %s 原因=%s 标题=%s 开始=%s 设置=%s 语言=%s 退出=%s 行Start=%s 行设置=%s 行Quit=%s 版心=%s" \
				% [locale, reason, str(title_r), str(start_r), str(set_r), str(lang_r), str(quit_r), str(row_start_r), str(row_r), str(row_quit_r), str(content_r)])
	return ok


func _rect_in(r: Rect2, vp: Vector2) -> bool:
	return r.position.x >= -1 and r.position.y >= -1 and r.end.x <= vp.x + 1 and r.end.y <= vp.y + 1


func _focused_name() -> String:
	var f := get_root().gui_get_focus_owner()
	return f.name if f != null else "无"
