extends CanvasLayer
## 加载界面（加载流程专用）：
## - 点击"开始游戏"后由主菜单创建并挂到 root（不随主菜单/游戏场景被删除）；
## - 先至少绘制一帧，再后台加载游戏场景（ResourceLoader.load_threaded_request）；
## - 资源加载阶段：真实进度 0-80%；实例化+分阶段初始化（main.init_progress）：80-100%；
## - 收到 world_ready → 100% → 短暂停留 → 淡出 → 卸载主菜单并切换当前场景；
## - 加载失败：显示明确错误 + "返回主菜单"（主菜单仍存活，直接恢复）；
## - 中英文经 tr() 切换；无闪烁/跳脸/复杂动画（仅缓慢旋转的小弧线指示器）。

const FONT_BODY := ["Microsoft YaHei UI", "Microsoft YaHei", "PingFang SC", "Noto Sans CJK SC", "SimHei"]

const GAME_SCENE_DEFAULT := "res://main.tscn"

var _scene_path := ""
var _menu: Node = null            # 主菜单场景（完成后卸载 / 失败时恢复输入）
var _game: Node = null            # 游戏场景实例
var _loading := false             # 流程进行中（防重复 start_load）
var _load_started := false        # 已发起后台加载（防重复请求）
var _done := false                # world_ready 已收到
var _failed := false
var _fading := false

var _root_ui: Control
var _title: Label
var _bar: ProgressBar
var _pct_label: Label
var _status: Label
var _spinner: Node
var _error_panel: Control
var _error_msg: Label
var _back_btn: Button

var _watchdog := 0.0              # 实例化后 world_ready 超时保护（180s，含音频程序化合成耗时）
var _last_frame_ms := 0           # 临时：加载界面自测帧间隔（LOAD_PROFILE）
var _max_frame_gap_ms := 0.0


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	layer = 50                     # 高于游戏/菜单所有 UI 层
	_build()
	_refresh_texts()
	Settings.language_changed.connect(_refresh_texts)


# ---------- 对外接口 ----------
## 开始加载：先让出两帧确保界面已绘制，再发起后台资源加载。
## 防重复：_loading/_load_started 双保险。
func start_load(scene_path: String = GAME_SCENE_DEFAULT, menu: Node = null) -> void:
	if _loading or _load_started:
		return
	_loading = true
	_scene_path = scene_path
	_menu = menu
	visible = true
	# 等待至少一帧完成绘制后再开始重型加载
	await get_tree().process_frame
	await get_tree().process_frame
	if _failed or not is_instance_valid(self):
		return
	_load_started = true
	var err := ResourceLoader.load_threaded_request(scene_path)
	if err != OK:
		_on_failed(tr("LOADING_FAILED"))
		return
	_set_bar(0.0)
	_status.text = ""


## 回到主菜单（失败时）：主菜单未卸载，直接恢复其输入并退出加载界面
func _on_back_to_menu() -> void:
	if _menu != null and is_instance_valid(_menu):
		_menu.set("_transition_in_progress", false)
		if _menu.has_method("_set_menu_input_enabled"):
			_menu.call("_set_menu_input_enabled", true)
		if _menu.has_method("_resume_menu_music"):
			_menu.call("_resume_menu_music")   # 恢复主菜单背景音乐（淡入）
	queue_free()


func _process(delta: float) -> void:
	_spinner.rotate_spinner(delta)
	# 帧间隔自测（测试断言用；跨帧间隔即主线程阻塞时长）
	var now := Time.get_ticks_msec()
	if _last_frame_ms != 0:
		_max_frame_gap_ms = maxf(_max_frame_gap_ms, float(now - _last_frame_ms))
	_last_frame_ms = now
	if _done or _failed or not _loading or not _load_started:
		return
	if _game == null:
		# —— 资源加载阶段（0-80%）——
		var prog := [0.0]
		var st := ResourceLoader.load_threaded_get_status(_scene_path, prog)
		if st == ResourceLoader.THREAD_LOAD_IN_PROGRESS:
			_set_bar(0.8 * clampf(prog[0], 0.0, 1.0))
		elif st == ResourceLoader.THREAD_LOAD_LOADED:
			_instantiate_game()
		else:
			_on_failed(tr("LOADING_FAILED"))
	else:
		# —— 分阶段初始化阶段（80-100%）——
		# 上限 180s：音频程序化合成（分块让帧）在慢机上可能耗时较长，60s 会误报失败
		_watchdog += delta
		if _watchdog > 180.0:
			_on_failed(tr("LOADING_FAILED"))
			return
		var ip: float = float(_game.get("init_progress"))
		_set_bar(0.8 + 0.2 * clampf(ip, 0.0, 1.0))


## 资源加载完成：实例化游戏场景（staged_init → 分阶段初始化），等待 world_ready
func _instantiate_game() -> void:
	var packed: PackedScene = ResourceLoader.load_threaded_get(_scene_path)
	if packed == null:
		_on_failed(tr("LOADING_FAILED"))
		return
	var game := packed.instantiate()
	if game == null:
		_on_failed(tr("LOADING_FAILED"))
		return
	game.set_meta("staged_init", true)
	if game.has_signal("world_ready"):
		game.connect("world_ready", _on_world_ready)
	_game = game
	_status.text = tr("LOADING_PREPARING")
	get_tree().root.add_child(game)   # _ready 启动分阶段初始化（帧间让出）


## 初始化完成：进度 100% → 短暂停留 → 淡出 → 切换当前场景并卸载主菜单
func _on_world_ready() -> void:
	if _done:
		return
	_done = true
	_set_bar(1.0)
	_status.text = ""
	await get_tree().create_timer(0.25, true).timeout   # 100% 短暂停留
	if not is_instance_valid(self) or _game == null:
		return
	_fading = true
	var tw := create_tween()
	tw.tween_property(_root_ui, "modulate:a", 0.0, 0.35).set_trans(Tween.TRANS_SINE)
	await tw.finished
	if not is_instance_valid(self):
		return
	if _menu != null and is_instance_valid(_menu):
		get_tree().current_scene = _game   # 先切换当前场景，再卸载主菜单
		_menu.queue_free()
	queue_free()


## 失败：显示明确错误，允许返回主菜单
func _on_failed(msg: String) -> void:
	if _failed:
		return
	_failed = true
	_error_msg.text = msg
	_error_panel.visible = true
	_error_panel.modulate.a = 0.0
	create_tween().tween_property(_error_panel, "modulate:a", 1.0, 0.2)
	_back_btn.grab_focus()


func _set_bar(v: float) -> void:
	v = clampf(v, 0.0, 1.0)
	_bar.value = v * 100.0
	_pct_label.text = "%d%%" % int(round(v * 100.0))


func _refresh_texts(_locale: String = "") -> void:
	if _title != null:
		_title.text = tr("LOADING_TITLE")
	if _status != null:
		if _status.text == tr("LOADING_PREPARING") or _status.text == "":
			_status.text = ""   # 状态文字在阶段切换时由流程重设
	if _error_msg != null:
		_error_msg.text = tr("LOADING_FAILED")
	if _back_btn != null:
		_back_btn.text = tr("LOADING_BACK_MENU")


# ---------- 界面构建 ----------
func _font(size: int, spacing: int = 0) -> FontVariation:
	var sf := SystemFont.new()
	sf.font_names = PackedStringArray(FONT_BODY)
	var fv := FontVariation.new()
	fv.base_font = sf
	fv.spacing_glyph = spacing
	return fv


func _build() -> void:
	_root_ui = Control.new()
	_root_ui.name = "LoadingUI"
	_root_ui.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(_root_ui)

	var bg := ColorRect.new()
	bg.name = "Background"
	bg.color = Color(0.02, 0.024, 0.034, 1.0)
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	bg.mouse_filter = Control.MOUSE_FILTER_STOP
	_root_ui.add_child(bg)

	var box := VBoxContainer.new()
	box.name = "LoadingBox"
	box.set_anchors_preset(Control.PRESET_CENTER)
	box.grow_horizontal = Control.GROW_DIRECTION_BOTH
	box.grow_vertical = Control.GROW_DIRECTION_BOTH
	box.custom_minimum_size = Vector2(520, 0)
	box.alignment = BoxContainer.ALIGNMENT_CENTER
	box.add_theme_constant_override("separation", 18)
	box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root_ui.add_child(box)

	var spinner_script := load("res://scripts/ui/loading_spinner.gd")
	_spinner = Control.new()
	_spinner.name = "Spinner"
	_spinner.custom_minimum_size = Vector2(44, 44)
	_spinner.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	_spinner.set_script(spinner_script)
	box.add_child(_spinner)

	_title = Label.new()
	_title.name = "LoadingLabel"
	_title.text = tr("LOADING_TITLE")
	_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_title.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_title.custom_minimum_size = Vector2(0, 46)
	_title.add_theme_font_override("font", _font(30, 4))
	_title.add_theme_color_override("font_color", Color(0.86, 0.82, 0.74))
	_title.add_theme_color_override("shadow_color", Color(0.0, 0.0, 0.0, 0.75))
	_title.add_theme_constant_override("shadow_offset_y", 3)
	box.add_child(_title)

	_bar = ProgressBar.new()
	_bar.name = "ProgressBar"
	_bar.custom_minimum_size = Vector2(460, 6)
	_bar.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	_bar.show_percentage = false
	var track := StyleBoxFlat.new()
	track.bg_color = Color(0.16, 0.17, 0.19, 0.9)
	track.corner_radius_top_left = 3
	track.corner_radius_top_right = 3
	track.corner_radius_bottom_left = 3
	track.corner_radius_bottom_right = 3
	_bar.add_theme_stylebox_override("background", track)
	var fill := StyleBoxFlat.new()
	fill.bg_color = Color(0.72, 0.55, 0.34, 1.0)
	fill.corner_radius_top_left = 3
	fill.corner_radius_top_right = 3
	fill.corner_radius_bottom_left = 3
	fill.corner_radius_bottom_right = 3
	_bar.add_theme_stylebox_override("fill", fill)
	box.add_child(_bar)

	var info := HBoxContainer.new()
	info.name = "InfoRow"
	info.alignment = BoxContainer.ALIGNMENT_CENTER
	info.add_theme_constant_override("separation", 14)
	info.mouse_filter = Control.MOUSE_FILTER_IGNORE
	box.add_child(info)

	_status = Label.new()
	_status.name = "StatusLabel"
	_status.add_theme_font_override("font", _font(15, 1))
	_status.add_theme_color_override("font_color", Color(0.6, 0.6, 0.62))
	info.add_child(_status)

	_pct_label = Label.new()
	_pct_label.name = "PercentLabel"
	_pct_label.custom_minimum_size = Vector2(48, 0)
	_pct_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_pct_label.add_theme_font_override("font", _font(15, 1))
	_pct_label.add_theme_color_override("font_color", Color(0.55, 0.55, 0.58))
	info.add_child(_pct_label)

	_build_error_panel()


func _build_error_panel() -> void:
	_error_panel = Control.new()
	_error_panel.name = "ErrorPanel"
	_error_panel.set_anchors_preset(Control.PRESET_FULL_RECT)
	_error_panel.visible = false
	_root_ui.add_child(_error_panel)

	var dim := ColorRect.new()
	dim.color = Color(0.0, 0.0, 0.0, 0.6)
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	_error_panel.add_child(dim)

	var panel := PanelContainer.new()
	panel.name = "ErrorPanelContent"
	panel.set_anchors_preset(Control.PRESET_CENTER)
	panel.grow_horizontal = Control.GROW_DIRECTION_BOTH
	panel.grow_vertical = Control.GROW_DIRECTION_BOTH
	panel.custom_minimum_size = Vector2(420, 0)
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.05, 0.055, 0.07, 0.97)
	sb.border_width_top = 1
	sb.border_width_bottom = 1
	sb.border_color = Color(0.5, 0.46, 0.42, 0.30)
	sb.content_margin_top = 26
	sb.content_margin_bottom = 26
	sb.content_margin_left = 32
	sb.content_margin_right = 32
	panel.add_theme_stylebox_override("panel", sb)
	_error_panel.add_child(panel)

	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 18)
	panel.add_child(box)

	_error_msg = Label.new()
	_error_msg.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_error_msg.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_error_msg.add_theme_font_override("font", _font(18, 2))
	_error_msg.add_theme_color_override("font_color", Color(0.88, 0.8, 0.72))
	box.add_child(_error_msg)

	_back_btn = Button.new()
	_back_btn.text = tr("LOADING_BACK_MENU")
	_back_btn.custom_minimum_size = Vector2(180, 46)
	_back_btn.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	_back_btn.add_theme_font_override("font", _font(17, 2))
	_back_btn.add_theme_color_override("font_color", Color(0.8, 0.78, 0.72))
	_back_btn.add_theme_color_override("font_hover_color", Color(1.0, 0.9, 0.75))
	var normal := StyleBoxFlat.new()
	normal.bg_color = Color(0.0, 0.0, 0.0, 0.0)
	normal.border_width_bottom = 1
	normal.border_color = Color(0.5, 0.46, 0.4, 0.45)
	var hover := normal.duplicate()
	hover.bg_color = Color(0.32, 0.28, 0.2, 0.28)
	hover.border_color = Color(0.85, 0.75, 0.55, 0.8)
	_back_btn.add_theme_stylebox_override("normal", normal)
	_back_btn.add_theme_stylebox_override("hover", hover)
	_back_btn.add_theme_stylebox_override("pressed", hover.duplicate())
	_back_btn.add_theme_stylebox_override("focus", hover)
	_back_btn.pressed.connect(_on_back_to_menu)
	box.add_child(_back_btn)
