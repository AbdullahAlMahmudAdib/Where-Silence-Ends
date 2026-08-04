class_name UILayer
extends CanvasLayer
## UI 层：标题画面、HUD 提示、暂停菜单、电影颗粒覆盖层。

const FONT_BODY := ["Microsoft YaHei UI", "Microsoft YaHei", "PingFang SC", "Noto Sans CJK SC", "SimHei"]
const FONT_TITLE := ["SimSun", "Songti SC", "NSimSun", "Microsoft YaHei"]

var main  # 主节点（动态类型，避免编译期依赖）
var _started := false
var _paused := false
var _prompt_fade: Tween

var _top_layer: CanvasLayer   # 顶层（layer=3）：结局淡黑/制作名单/暂停菜单——
							  # 高于字幕层(2)；字幕层高于交互提示层(1)
var _title: Control
var _title_label: RichTextLabel
var _toast: Label
var _prompt: Label
var _hint: Label
var _pause_panel: Control
var _hint_timer: float = 0.0
var _hint_visible := true

# 结局（最终房门打开后）：淡黑 → 制作名单 → 返回标题/退出游戏
var _ending := false          # 结局已开始（锁暂停菜单等）
var credits_started := false  # 制作名单已启动（仅最终结局触发一次；新局实例默认 false）
var _fade: ColorRect          # 结局淡黑层
var _credits_box: Control     # 制作名单层（含名单与结束按钮）
var _credits_vbox: VBoxContainer  # 名单行容器
var _credit_labels: Array = []  # 制作名单逐行 Label（结局构建时填充）
var _end_buttons: VBoxContainer


func setup(m) -> void:
	main = m
	_build()


# ---------- 构建 ----------
func _build() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	# 顶层 CanvasLayer（layer=3）：结局淡黑/制作名单/暂停菜单都挂到这里——
	# 画在字幕层(2)之上，保证最终淡黑与制作名单盖住字幕、暂停菜单显示在字幕上方
	_top_layer = CanvasLayer.new()
	_top_layer.name = "TopLayer"
	_top_layer.layer = 3
	add_child(_top_layer)
	_build_grain()
	_build_letterbox()
	_build_title()
	_build_ending()
	_build_hud()
	_build_pause()


func _font(variants: Array, size: int, spacing: int = 0) -> FontVariation:
	var sf := SystemFont.new()
	sf.font_names = PackedStringArray(variants)
	var fv := FontVariation.new()
	fv.base_font = sf
	fv.spacing_glyph = spacing
	fv.variation_embolden = 0.0
	return fv


func _make_label(text: String, font: FontVariation, color: Color, size := Vector2(0, 0), align := HORIZONTAL_ALIGNMENT_CENTER) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_override("font", font)
	l.add_theme_color_override("font_color", color)
	l.horizontal_alignment = align
	l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	l.size = size
	l.pivot_offset = size * 0.5
	return l


# ---------- 电影颗粒 + 暗角 ----------
func _build_grain() -> void:
	# 暗角（乘法混合，黑边压暗画面）
	var vig := ColorRect.new()
	vig.name = "Vignette"
	vig.set_anchors_preset(Control.PRESET_FULL_RECT)
	vig.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var vig_shader := Shader.new()
	vig_shader.code = """
shader_type canvas_item;
render_mode blend_mul;
void fragment() {
	vec2 uv = UV;
	float d = distance(uv, vec2(0.5));
	// 中心轻微压暗营造氛围，四周渐暗
	float v = 0.94 - smoothstep(0.30, 0.88, d) * 0.62;
	// 上下再压一点（胶片感）
	v *= 1.0 - smoothstep(0.42, 0.55, abs(uv.y - 0.5) * 2.0) * 0.10;
	COLOR = vec4(vec3(v), 1.0);
}
"""
	vig.material = ShaderMaterial.new()
	vig.material.shader = vig_shader
	add_child(vig)

	# 胶片颗粒 + 极低频微闪
	var grain := ColorRect.new()
	grain.name = "Grain"
	grain.set_anchors_preset(Control.PRESET_FULL_RECT)
	grain.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var shader := Shader.new()
	shader.code = """
shader_type canvas_item;
render_mode blend_add;
uniform float intensity : hint_range(0.0, 1.0) = 0.15;
float hash(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453123);
}
void fragment() {
	vec2 cell = floor(UV * vec2(2200.0, 1250.0));
	float n = hash(cell + fract(TIME * 23.7) * 61.7);
	float g = (n - 0.5) * intensity;
	// 极低频的全屏呼吸微闪（老电影感）
	float f = hash(vec2(floor(TIME * 0.4), 0.0));
	g += (f - 0.5) * 0.045;
	COLOR = vec4(vec3(g), 1.0);
}
"""
	grain.material = ShaderMaterial.new()
	grain.material.shader = shader
	add_child(grain)


# ---------- 电影黑边 ----------
func _build_letterbox() -> void:
	for top in [true, false]:
		var bar := ColorRect.new()
		bar.color = Color(0.0, 0.0, 0.0, 0.9)
		bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
		if top:
			bar.set_anchors_preset(Control.PRESET_TOP_WIDE)
			bar.offset_bottom = 46.0
		else:
			bar.set_anchors_preset(Control.PRESET_BOTTOM_WIDE)
			bar.offset_top = -46.0
		add_child(bar)


# ---------- 标题画面 ----------
func _build_title() -> void:
	_title = Control.new()
	_title.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(_title)

	var bg := ColorRect.new()
	bg.color = Color(0.0, 0.0, 0.0, 0.97)
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	_title.add_child(bg)

	# 大标题《乡间小巷》
	_title_label = RichTextLabel.new()
	_title_label.text = "乡间小巷"
	_title_label.set_anchors_preset(Control.PRESET_CENTER)
	_title_label.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_title_label.grow_vertical = Control.GROW_DIRECTION_BOTH
	_title_label.custom_minimum_size = Vector2(900, 170)
	_title_label.position = Vector2(-450, -330)
	_title_label.add_theme_font_override("normal_font", _font(FONT_TITLE, 96, 18))
	_title_label.add_theme_color_override("default_color", Color(0.84, 0.8, 0.72, 1.0))
	_title_label.add_theme_color_override("shadow_color", Color(0.0, 0.0, 0.0, 0.85))
	_title_label.add_theme_constant_override("shadow_offset_x", 0)
	_title_label.add_theme_constant_override("shadow_offset_y", 5)
	_title_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_title_label.visible_characters = 0
	_title.add_child(_title_label)

	# 副标题
	var sub := _make_label("— —  夜  ·  行  — —", _font(FONT_TITLE, 26, 14), Color(0.62, 0.57, 0.5, 0.0), Vector2(600, 50))
	sub.set_anchors_preset(Control.PRESET_CENTER)
	sub.position = Vector2(-300, -258)
	sub.modulate.a = 0.0
	_title.add_child(sub)

	# 进入提示
	var hint := _make_label("按下任意键 开始", _font(FONT_BODY, 19, 3), Color(0.74, 0.7, 0.62, 0.0), Vector2(460, 44))
	hint.set_anchors_preset(Control.PRESET_CENTER)
	hint.position = Vector2(-230, 300)
	_title.add_child(hint)

	# 入场动画：标题打字 → 稍停 → 标题微暗 → 副标题 → 进入提示
	# （制作名单不属于标题画面——只出现在最终结局，见 start_credits）
	var tw := create_tween()
	tw.tween_interval(0.35)
	tw.tween_property(_title_label, "visible_characters", _title_label.get_total_character_count(), 1.25).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	tw.parallel().tween_property(_title_label, "modulate:a", 1.0, 1.25).from(0.0)
	tw.tween_interval(0.6)
	tw.tween_property(_title_label, "modulate:a", 0.5, 0.8)
	tw.parallel().tween_property(sub, "modulate:a", 1.0, 0.6)
	tw.tween_interval(0.6)
	tw.tween_property(hint, "modulate:a", 1.0, 0.8)
	# 提示呼吸闪烁
	var pulse1 := create_tween().set_loops()
	pulse1.tween_interval(1.6)
	pulse1.tween_property(hint, "modulate:a", 0.35, 1.0).set_trans(Tween.TRANS_SINE)


# ---------- 结局：淡黑 → 制作名单 → 结束按钮 ----------
func _build_ending() -> void:
	# 结局淡黑层（隐藏；start_ending 时淡入）
	_fade = ColorRect.new()
	_fade.name = "EndingFade"
	_fade.set_anchors_preset(Control.PRESET_FULL_RECT)
	_fade.color = Color(0.0, 0.0, 0.0, 0.0)
	_fade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_fade.visible = false
	_top_layer.add_child(_fade)

	# 制作名单层（隐藏；仅 start_credits 显示；新局实例重建，不会残留）
	_credits_box = Control.new()
	_credits_box.name = "Credits"
	_credits_box.set_anchors_preset(Control.PRESET_FULL_RECT)
	_credits_box.visible = false
	_credits_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_top_layer.add_child(_credits_box)

	var bg := ColorRect.new()
	bg.color = Color(0.0, 0.0, 0.0, 1.0)
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	_credits_box.add_child(bg)

	var credits := VBoxContainer.new()
	credits.set_anchors_preset(Control.PRESET_CENTER)
	credits.grow_horizontal = Control.GROW_DIRECTION_BOTH
	credits.grow_vertical = Control.GROW_DIRECTION_BOTH
	credits.custom_minimum_size = Vector2(860, 0)
	credits.position = Vector2(-430, -240)
	credits.add_theme_constant_override("separation", 12)
	_credits_box.add_child(credits)
	_credits_vbox = credits

	# 结束按钮（制作名单播放结束后才显示）
	_end_buttons = VBoxContainer.new()
	_end_buttons.name = "EndButtons"
	_end_buttons.set_anchors_preset(Control.PRESET_CENTER)
	_end_buttons.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_end_buttons.custom_minimum_size = Vector2(380, 0)
	_end_buttons.position = Vector2(-190, 240)
	_end_buttons.add_theme_constant_override("separation", 10)
	_end_buttons.modulate.a = 0.0
	_credits_box.add_child(_end_buttons)

	var back := _pause_button("返 回 标 题")
	back.pressed.connect(func():
		get_tree().paused = false
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
		get_tree().reload_current_scene())
	_end_buttons.add_child(back)
	var quit := _pause_button("退 出 游 戏")
	quit.pressed.connect(func():
		get_tree().quit())
	_end_buttons.add_child(quit)


## 结局：淡黑（2s）+ 环境音淡出（2s）→ 完成后启动制作名单。
## 仅由最终结局（GirlRevealEvent 在房门自动打开后）调用；开始页不调用。
func start_ending() -> void:
	if _ending:
		return
	_ending = true
	_fade.visible = true
	var tw := create_tween()
	tw.tween_property(_fade, "color:a", 1.0, 2.0)
	var amb := AudioServer.get_bus_index("Ambient")
	if amb >= 0:
		var vol := AudioServer.get_bus_volume_db(amb)
		tw.parallel().tween_method(func(v: float) -> void:
			AudioServer.set_bus_volume_db(amb, v)
		, vol, -60.0, 2.0)
	await tw.finished
	start_credits()


## 制作名单：从起始位置显示一次（逐行淡入 → 名单结束后显示返回标题/退出游戏）。
## 内容严格保持（《乡间小巷》+ 原有 8 行署名），不擅自增减。
func start_credits() -> void:
	if credits_started:
		return
	credits_started = true
	# 制作名单期间字幕必须保持隐藏：防御性清空（正常流程里字幕早已隐藏）
	if main != null and main.get("subtitle_system") != null:
		main.get("subtitle_system").clear_subtitle_immediately()
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	_credit_labels.clear()
	var credits: VBoxContainer = _credits_vbox
	var credit_lines: Array = [
		["《乡间小巷》", FONT_TITLE, 44, Color(0.9, 0.84, 0.72)],
		["导演 / 编剧 / 策划 / 测试", FONT_BODY, 18, Color(0.72, 0.68, 0.6)],
		["晓圣baby", FONT_TITLE, 30, Color(0.9, 0.84, 0.72)],
		["程序与技术实现 / 场景与美术 / 声音设计", FONT_BODY, 18, Color(0.72, 0.68, 0.6)],
		["Deepseek V4 Flash正式版", FONT_TITLE, 30, Color(0.9, 0.84, 0.72)],
		["使用工具", FONT_BODY, 15, Color(0.55, 0.53, 0.5)],
		["Godot 4.7", FONT_BODY, 19, Color(0.74, 0.7, 0.62)],
		["Blender", FONT_BODY, 19, Color(0.74, 0.7, 0.62)],
		["感谢游玩", FONT_TITLE, 34, Color(0.92, 0.86, 0.72)],
	]
	for ln in credit_lines:
		var cl := _make_label(ln[0], _font(ln[1], ln[2], 2), ln[3])
		cl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		cl.modulate.a = 0.0
		credits.add_child(cl)
		_credit_labels.append(cl)
	_credits_box.visible = true
	_credits_box.modulate.a = 0.0
	create_tween().tween_property(_credits_box, "modulate:a", 1.0, 1.2).set_trans(Tween.TRANS_SINE)
	var tw := create_tween()
	for i in _credit_labels.size():
		tw.tween_interval(0.28)
		tw.tween_property(_credit_labels[i], "modulate:a", 1.0, 0.6).set_trans(Tween.TRANS_SINE)
	tw.tween_interval(0.8)
	tw.tween_callback(func():
		_end_buttons.modulate.a = 0.0
		_end_buttons.visible = true
		create_tween().tween_property(_end_buttons, "modulate:a", 1.0, 0.6).set_trans(Tween.TRANS_SINE))
	print("[Credits] 制作名单启动（仅最终结局，一次）")


# ---------- HUD ----------
func _build_hud() -> void:
	# 交互提示
	_prompt = Label.new()
	_prompt.set_anchors_preset(Control.PRESET_CENTER)
	_prompt.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_prompt.grow_vertical = Control.GROW_DIRECTION_BOTH
	_prompt.custom_minimum_size = Vector2(700, 50)
	_prompt.position = Vector2(-350, 300)
	_prompt.add_theme_font_override("font", _font(FONT_BODY, 21, 2))
	_prompt.add_theme_color_override("font_color", Color(0.93, 0.86, 0.72, 1.0))
	_prompt.add_theme_color_override("shadow_color", Color(0.0, 0.0, 0.0, 0.9))
	_prompt.add_theme_constant_override("shadow_offset_y", 2)
	_prompt.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_prompt.modulate.a = 0.0
	add_child(_prompt)

	# 操作提示（开始后淡出）
	_hint = Label.new()
	_hint.set_anchors_preset(Control.PRESET_BOTTOM_LEFT)
	_hint.offset_left = 28
	_hint.offset_top = -70
	_hint.offset_right = 620
	_hint.offset_bottom = -44
	_hint.text = "WASD 移动 · Shift 奔跑 · F 手电 · E 交互 · Esc 菜单"
	_hint.add_theme_font_override("font", _font(FONT_BODY, 15, 1))
	_hint.add_theme_color_override("font_color", Color(0.66, 0.64, 0.6, 0.75))
	_hint.modulate.a = 0.0
	add_child(_hint)

	# 开场提示词（"夜深了……"）
	_toast = Label.new()
	_toast.set_anchors_preset(Control.PRESET_CENTER)
	_toast.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_toast.grow_vertical = Control.GROW_DIRECTION_BOTH
	_toast.custom_minimum_size = Vector2(900, 80)
	_toast.position = Vector2(-450, -40)
	_toast.text = "夜深了……"
	_toast.add_theme_font_override("font", _font(FONT_TITLE, 40, 8))
	_toast.add_theme_color_override("font_color", Color(0.8, 0.76, 0.68, 1.0))
	_toast.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_toast.modulate.a = 0.0
	add_child(_toast)


# ---------- 暂停菜单 ----------
func _build_pause() -> void:
	_pause_panel = Control.new()
	_pause_panel.set_anchors_preset(Control.PRESET_FULL_RECT)
	_pause_panel.visible = false
	_top_layer.add_child(_pause_panel)   # 顶层：暂停菜单显示在字幕上方

	var dim := ColorRect.new()
	dim.color = Color(0.0, 0.0, 0.0, 0.62)
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	_pause_panel.add_child(dim)

	var box := VBoxContainer.new()
	box.set_anchors_preset(Control.PRESET_CENTER)
	box.grow_horizontal = Control.GROW_DIRECTION_BOTH
	box.grow_vertical = Control.GROW_DIRECTION_BOTH
	box.custom_minimum_size = Vector2(460, 0)
	box.position = Vector2(-230, -250)
	box.add_theme_constant_override("separation", 14)
	_pause_panel.add_child(box)

	var title := Label.new()
	title.text = "暂  停"
	title.add_theme_font_override("font", _font(FONT_TITLE, 46, 10))
	title.add_theme_color_override("font_color", Color(0.85, 0.8, 0.72))
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	box.add_child(title)

	box.add_child(_spacer(10))

	var resume := _pause_button("继 续 游 戏")
	resume.pressed.connect(func():
		toggle_pause())
	box.add_child(resume)

	var back_title := _pause_button("返 回 标 题")
	back_title.pressed.connect(func():
		# 先解除暂停再重载场景：新场景从标题画面开始，全部事件状态（女孩剪影/台词等）重置
		get_tree().paused = false
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
		get_tree().reload_current_scene())
	box.add_child(back_title)

	var quit := _pause_button("退 出 游 戏")
	quit.pressed.connect(func():
		get_tree().quit())
	box.add_child(quit)

	box.add_child(_spacer(18))

	# 音量
	for cfg in [["主音量", "Master"], ["环境声", "Ambient"], ["音效", "Effects"]]:
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 18)
		var lab := Label.new()
		lab.text = cfg[0]
		lab.custom_minimum_size = Vector2(110, 30)
		lab.add_theme_font_override("font", _font(FONT_BODY, 17, 2))
		lab.add_theme_color_override("font_color", Color(0.78, 0.76, 0.72))
		row.add_child(lab)
		var slider := HSlider.new()
		slider.custom_minimum_size = Vector2(250, 30)
		slider.min_value = 0.0
		slider.max_value = 1.0
		slider.step = 0.01
		var idx := AudioServer.get_bus_index(cfg[1])
		slider.value = db_to_linear(AudioServer.get_bus_volume_db(idx))
		slider.value_changed.connect(func(v: float):
			AudioServer.set_bus_volume_db(idx, linear_to_db(maxf(v, 0.0001))))
		row.add_child(slider)
		box.add_child(row)

	box.add_child(_spacer(8))

	var tip := Label.new()
	tip.text = "风声会随着暂停继续响……"
	tip.add_theme_font_override("font", _font(FONT_BODY, 13, 1))
	tip.add_theme_color_override("font_color", Color(0.5, 0.5, 0.5))
	tip.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	box.add_child(tip)


func _spacer(h: int) -> Control:
	var s := Control.new()
	s.custom_minimum_size = Vector2(0, h)
	return s


func _pause_button(text: String) -> Button:
	var b := Button.new()
	b.text = text
	b.custom_minimum_size = Vector2(0, 52)
	b.add_theme_font_override("font", _font(FONT_BODY, 20, 4))
	b.add_theme_color_override("font_color", Color(0.8, 0.78, 0.72))
	b.add_theme_color_override("font_hover_color", Color(1.0, 0.9, 0.75))
	b.add_theme_color_override("font_pressed_color", Color(1.0, 0.95, 0.85))
	b.add_theme_color_override("font_focus_color", Color(1.0, 0.9, 0.75))
	var normal := StyleBoxFlat.new()
	normal.bg_color = Color(0.13, 0.12, 0.1, 0.0)
	normal.border_width_bottom = 1
	normal.border_color = Color(0.5, 0.46, 0.4, 0.45)
	normal.content_margin_top = 10
	normal.content_margin_bottom = 10
	var hover := normal.duplicate()
	hover.bg_color = Color(0.32, 0.28, 0.2, 0.28)
	hover.border_color = Color(0.85, 0.75, 0.55, 0.8)
	var pressed := hover.duplicate()
	pressed.bg_color = Color(0.4, 0.34, 0.22, 0.4)
	var focus := StyleBoxEmpty.new()
	b.add_theme_stylebox_override("normal", normal)
	b.add_theme_stylebox_override("hover", hover)
	b.add_theme_stylebox_override("pressed", pressed)
	b.add_theme_stylebox_override("focus", focus)
	b.focus_mode = Control.FOCUS_NONE
	return b


# ---------- 对外接口 ----------
func set_prompt(text: String) -> void:
	if _prompt_fade != null:
		_prompt_fade.kill()
	if text.is_empty():
		_prompt_fade = create_tween()
		_prompt_fade.tween_property(_prompt, "modulate:a", 0.0, 0.25)
	else:
		_prompt.text = text
		_prompt_fade = create_tween()
		_prompt_fade.tween_property(_prompt, "modulate:a", 1.0, 0.2)


func toggle_pause() -> void:
	if not _started:
		return
	_paused = not _paused
	get_tree().paused = _paused
	_pause_panel.visible = _paused
	_pause_panel.modulate.a = 0.0
	if _paused:
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
		create_tween().tween_property(_pause_panel, "modulate:a", 1.0, 0.25)
	else:
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED


# 用 _input 而不是 _unhandled_input：标题界面的控件会拦截鼠标事件，
# _input 在 GUI 之前触发，保证任意键/点击都能开始
func _input(event: InputEvent) -> void:
	if not _started and (event is InputEventKey or event is InputEventMouseButton) and event.pressed:
		_start_game()


func _unhandled_input(event: InputEvent) -> void:
	if not _started:
		return
	if _ending:
		return   # 结局中（淡黑/制作名单）：不接受 Esc 暂停
	if event is InputEventKey and event.pressed and not event.echo:
		if event.keycode == KEY_ESCAPE:
			toggle_pause()


func _start_game() -> void:
	if _started:
		return
	_started = true
	# 新游戏启动：防御性清空字幕（正常流程里字幕系统此刻本来就隐藏）
	if main != null and main.get("subtitle_system") != null:
		main.get("subtitle_system").clear_subtitle_immediately()
	var tw := create_tween()
	tw.tween_property(_title, "modulate:a", 0.0, 0.7).set_trans(Tween.TRANS_SINE)
	tw.tween_callback(func():
		_title.visible = false
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
		main._on_start_game()
		_show_toast()
		_show_hint())


func _show_toast() -> void:
	_toast.modulate.a = 0.0
	create_tween().tween_property(_toast, "modulate:a", 1.0, 1.1).set_trans(Tween.TRANS_SINE)
	var tw := create_tween()
	tw.tween_interval(3.6)
	tw.tween_property(_toast, "modulate:a", 0.0, 1.4)


func _show_hint() -> void:
	_hint.modulate.a = 0.0
	var tw := create_tween()
	tw.tween_property(_hint, "modulate:a", 0.6, 0.8)
	tw.tween_interval(10.0)
	tw.tween_property(_hint, "modulate:a", 0.0, 1.5)
