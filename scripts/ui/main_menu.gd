extends Control
## 正式主界面（项目启动场景）：雨夜乡间氛围的独立菜单，简体中文 / English 双语。
##
## - 不加载游戏世界：无玩家、无剧情 Area、无雷雨事件、无佛影、无女孩语音、
##   无制作名单、无字幕系统——主菜单后方不运行任何游戏系统；
## - 深灰蓝夜空 + 缓慢雨丝/雾 + 极弱的红灯笼远光（着色器绘制，无 3D 场景、
##   无跳脸、无闪电巨响、无剧情台词）；
## - 按钮：开始游戏 / 设置 + 语言（地球图标）/ 退出游戏（鼠标 + 方向键/W/S + Enter）；
## - 布局：整列水平正居中（列中心 = 屏幕水平中心，锚点 50% + grow BOTH 驱动，
##   无手写像素）、垂直中心 44% 居中略偏上（与旧版同值，本轮只修水平）；
##   标题文字与按钮组各自在列内水平居中（中心 = 列中心，标题宽窄都不漂移）；
##   三个主按钮 296 等宽等高；三行同构 = 主按钮 296 + 间距 8 + 右侧 48
##   （设置行放地球钮，开始/退出行放等宽不可见占位）→ 行总宽 352 一致，
##   地球钮不改变列中心；
##   全部由 Anchor + Container 驱动，中英切换/任意窗口缩放不歪；
## - 主界面不显示当前语言（方案 C：语言面板内以 ✓ 标记），无悬空"简中"标签；
## - 语言按钮打开小型语言面板（简体中文 / English），点击立即切换并即时刷新
##   全部菜单文字（tr() + Settings.language_changed → _refresh_texts），
##   选择保存到 user://settings.cfg，下次启动由 Settings 自动加载应用；
## - 设置面板：主音量 / 环境音量 / 对白音量 / 字幕开关 / 显示模式（Esc 或"返回"关闭，
##   焦点回到原按钮；修改经 Settings 单例立即生效并持久化）；
## - 退出需简单确认（确定 / 取消，Esc 取消，默认焦点在"取消"防误触）；
## - 菜单环境声（远处雨 + 极轻风 + 偶发远雷）只各一份，开始游戏时平滑淡出，
##   返回标题后随新实例重新播放；
## - 制作名单只在最终结局 start_credits() 后出现（在游戏场景的 ui.gd 中），
##   与主界面完全隔离；主界面节点里不存在 Credits；
## - 语言只影响文字：语音始终为中文录音，不随语言切换。

const FONT_BODY := ["Microsoft YaHei UI", "Microsoft YaHei", "PingFang SC", "Noto Sans CJK SC", "SimHei"]
const FONT_TITLE := ["SimSun", "Songti SC", "NSimSun", "Microsoft YaHei"]

## 菜单垂直锚点（比例而非像素：任意 16:9 窗口缩放后不变）；
## 水平方向固定锚点 0.5 + grow BOTH（整列压在屏幕水平正中央，无手动 position.x）
const MENU_ANCHOR_Y := 0.44   # 垂直中心：居中略偏上（0.5 = 正中）

const AudioSynthScript := preload("res://scripts/audio_synth.gd")
const GAME_SCENE := "res://main.tscn"
## 主界面背景音乐（完全原创、程序化合成，生成脚本 tools/audio/generate_main_menu_theme.py）：
## - D 羽调式暗色氛围：持续 pad + 稀疏旧琴键单音 + 极远金属泛音 + 空气噪声，
##   60s 相位锁定无缝循环（WAV 首尾严格连续，非 Godot 端硬拼接）；
## - 专属 Music Bus（Settings.BUS_MUSIC，Master 总控，无独立滑块）；
## - 主界面出现后约 1.5s 淡入（黑幕淡出完成后），设置/语言/退出面板不中断音乐；
## - 开始游戏约 1.2s 淡出后 stop；加载失败返回时由 _resume_menu_music 重新淡入；
## - 音量 -20dB 藏在雨声后面（雨声 -34dB）：雨声仍是主界面主要空间氛围；
##   2026-08-04 用户试听反馈"音乐稍微声音大点"，-24 → -20（+4dB）。
const MUSIC_PATH := "res://assets/audio/music/main_menu_theme_v001.ogg"
const MUSIC_VOLUME_DB := -20.0
const MUSIC_FADE_IN_DELAY := 1.5   # 主界面出现后多久开始淡入（要求 1.5~2s）
const MUSIC_FADE_IN_DUR := 2.0
const MUSIC_FADE_OUT_DUR := 1.2    # 开始游戏淡出（要求 0.8~1.5s）
const LANG_ICON := "res://localization/language_icon.svg"
const LAMP_ICON := "res://localization/lamp_icon.svg"
const BULB_ICON := "res://localization/bulb_icon.svg"   # 灯芯发光层（随闪烁调 modulate）

var _title_label: Label
var _menu_column: Control          # 菜单整列（水平居中的载体）
var _menu_buttons: Array = []      # 可聚焦按钮：开始/设置/语言/退出（W/S 导航 + 焦点恢复）
var _menu_button_keys := ["MENU_START", "MENU_SETTINGS", "MENU_LANGUAGE", "MENU_QUIT"]
var _last_menu_focus: Button       # 打开面板前聚焦的按钮（关闭后恢复）
var _lang_button: Button
var _lang_panel: Control
var _lang_title: Label
var _lang_items: Array = []        # [Button, locale]
var _lang_back_btn: Button
var _settings_panel: Control
var _settings_title: Label
var _setting_row_labels: Dictionary = {}   # 滑块名 -> Label
var _subtitle_row_label: Label
var _display_row_label: Label
var _subtitle_btn: Button
var _display_btn: Button
var _settings_back_btn: Button
var _pct_labels: Dictionary = {}   # 滑块名 -> 百分比 Label
var _quit_confirm: Control
var _quit_msg: Label
var _quit_yes_btn: Button
var _quit_no_btn: Button
var _fade: ColorRect
var _splash: ColorRect
var _splash_label: Label
var _splash_tween: Tween
var _splash_active := false
static var _splash_shown := false   # splash shows once per app run (not on return-to-title)

# ---- 标题路灯（恐怖氛围）----
var _title_text_width: float = 0.0    # 当前语言标题文字宽（路灯定位用，_apply_title_font 维护）
var _title_shader: ShaderMaterial     # 标题受光 shader（uniform: light_local_pos / light_energy）
var _lamp_visual: TextureRect         # 路灯图形（标题右侧，位置随标题同步）
var _bulb_visual: TextureRect         # 灯芯发光层（与路灯重叠，modulate 随闪烁明暗）
var _lamp_world_pos := Vector2.ZERO   # 路灯灯芯世界坐标（_sync_lamp_positions 维护）
var _flick_t := 0.0                   # 距下一次闪烁事件的时间
var _flick_target := 1.0              # 当前目标亮度
var _flick_cur := 1.0                 # 实际亮度（向目标趋近，含灯丝微抖）
var _flick_rng := RandomNumberGenerator.new()

var _amb_rain: AudioStreamPlayer
var _amb_wind: AudioStreamPlayer
var _amb_thunder: AudioStreamPlayer
var _thunder_timer: Timer
var _click_player: AudioStreamPlayer

var _music: AudioStreamPlayer      # 主界面背景音乐（仅本场景一份）
var _music_tween: Tween            # 音乐音量 tween（淡入/淡出互斥，先 kill 再用）
var _music_faded_out := false      # 已淡出标志：防返回后重复淡入/重复播放

var _transition_in_progress := false   # 开始游戏过渡中：禁止重复点击
var _quitting := false                 # 退出确认已触发：防重复退出


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	_build()
	_refresh_texts()   # 首次按当前语言填词（build 时 tr() 已取当前语言，此处统一入口）
	Settings.language_changed.connect(_refresh_texts)
	call_deferred("_finish_ready")


## 每帧：路灯闪烁 + 图形/光源跟随标题（标题位置只在布局/语言变化时改变，同步成本极低）
func _process(delta: float) -> void:
	_update_lamp_flicker(delta)
	_sync_lamp_positions()


func _finish_ready() -> void:
	# 启动淡入（黑幕 → 主界面），期间屏蔽输入；闪屏期间推迟淡入，全黑后再揭开菜单
	_fade.mouse_filter = Control.MOUSE_FILTER_STOP
	if not _splash_active:
		_start_fade_in()
	# 默认焦点："开始游戏"
	(_menu_buttons[0] as Button).grab_focus()
	if _splash_active:
		_play_splash()
	# 主界面出现后约 1.5s 音乐淡入（黑幕淡出 0.8s 完成后音乐才渐强；延迟不阻塞主线程）。
	# await 后防御：场景已释放 / 已淡出（期间点了开始游戏）则直接返回。
	if _music != null:
		await get_tree().create_timer(MUSIC_FADE_IN_DELAY, true).timeout
		if not is_instance_valid(self) or _music == null or _music_faded_out:
			return
		_fade_in_music()


## 语言切换统一刷新入口（Settings.language_changed(locale) 触发；全部文字走 tr()）
func _refresh_texts(_locale: String = "") -> void:
	if _title_label != null:
		_title_label.text = tr("TITLE_GAME")
		_apply_title_font()   # 字号随语言切换（中文 156 / 英文 92）
	for i in _menu_buttons.size():
		var b := _menu_buttons[i] as Button
		if b == _lang_button:
			continue   # 地球语言钮：纯图标小方钮，不显示文字（tooltip 提供说明）
		b.text = tr(_menu_button_keys[i])
	if _lang_button != null:
		_lang_button.tooltip_text = tr("MENU_LANGUAGE")
	if _settings_title != null:
		_settings_title.text = tr("MENU_SETTINGS")
		if _setting_row_labels.has("master_volume"):
			_setting_row_labels["master_volume"].text = tr("SETTINGS_MASTER_VOLUME")
		if _setting_row_labels.has("ambience_volume"):
			_setting_row_labels["ambience_volume"].text = tr("SETTINGS_AMBIENCE_VOLUME")
		if _setting_row_labels.has("dialogue_volume"):
			_setting_row_labels["dialogue_volume"].text = tr("SETTINGS_DIALOGUE_VOLUME")
		if _subtitle_row_label != null:
			_subtitle_row_label.text = tr("SETTINGS_SUBTITLES")
		if _display_row_label != null:
			_display_row_label.text = tr("SETTINGS_DISPLAY_MODE")
		if _subtitle_btn != null:
			_subtitle_btn.text = tr("SETTINGS_ON") if Settings.subtitles_enabled else tr("SETTINGS_OFF")
		if _display_btn != null:
			_display_btn.text = tr("SETTINGS_FULLSCREEN") if Settings.fullscreen else tr("SETTINGS_WINDOWED")
		if _settings_back_btn != null:
			_settings_back_btn.text = tr("COMMON_BACK")
	if _lang_title != null:
		_lang_title.text = tr("MENU_LANGUAGE")
		for item in _lang_items:
			var b: Button = item[0]
			var key: String = item[1]
			var active: bool = (Settings.locale == item[2])
			b.text = ("✓ " if active else "") + tr(key)
		if _lang_back_btn != null:
			_lang_back_btn.text = tr("COMMON_BACK")
	if _quit_msg != null:
		_quit_msg.text = tr("QUIT_CONFIRM")
		if _quit_yes_btn != null:
			_quit_yes_btn.text = tr("COMMON_CONFIRM")
		if _quit_no_btn != null:
			_quit_no_btn.text = tr("COMMON_CANCEL")


# ---------- 字体 / 标签 ----------
func _font(variants: Array, size: int, spacing: int = 0) -> FontVariation:
	var sf := SystemFont.new()
	sf.font_names = PackedStringArray(variants)
	var fv := FontVariation.new()
	fv.base_font = sf
	fv.spacing_glyph = spacing
	fv.variation_embolden = 0.0
	return fv


## 标题字体应用：字号随语言——中文 156 号（104 的 1.5 倍；曾按用户要求放大 3 倍到 312，
## 用户目检后缩半）、英文 92 号（按 185/312 同比例）≈ 全宽 680px / 半宽 700px，均不溢出。
## 关键：FontVariation 不带字号，必须同时覆写 font_size 主题常量——原代码只设字体没设字号，
## 标题（以及菜单全部文字）实际一直以默认 16px 渲染，本次修复标题并注明根因。
func _apply_title_font() -> void:
	var size := 156 if Settings.locale == "zh_CN" else 92
	_title_label.add_theme_font_override("font", _font(FONT_TITLE, size, size * 16 / 104))
	_title_label.add_theme_font_size_override("font_size", size)
	if _title_label.text != "":   # 文字已在时记录宽度（路灯定位用）；首次由 _refresh_texts 触发
		_title_text_width = _title_label.get_theme_font("font").get_string_size(
			_title_label.text, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x


func _make_label(text: String, font: FontVariation, color: Color) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_override("font", font)
	l.add_theme_color_override("font_color", color)
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	return l


# ---------- 构建 ----------
func _build() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	_build_background()
	_build_title_and_buttons()
	_build_version()
	_build_settings_panel()
	_build_language_panel()
	_build_quit_confirm()
	_build_fade()
	_build_ambience()
	_build_music()
	_build_click_sound()
	_build_splash()


## 深灰蓝底 + 着色器（雨丝 / 雾 / 红灯笼远光 / 暗角）
func _build_background() -> void:
	var bg := ColorRect.new()
	bg.name = "Background"
	bg.color = Color(0.02, 0.024, 0.034)
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(bg)

	var overlay := ColorRect.new()
	overlay.name = "AtmosphereOverlay"
	overlay.set_anchors_preset(Control.PRESET_FULL_RECT)
	overlay.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var shader := Shader.new()
	shader.code = """
shader_type canvas_item;
uniform float u_rain_speed : hint_range(0.0, 1.0) = 0.35;
uniform float u_fog_amount : hint_range(0.0, 1.0) = 0.5;
uniform float u_lantern : hint_range(0.0, 1.0) = 0.6;

float hash21(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453123);
}

void fragment() {
	// 夜空渐变：上深下微亮（远处路面与雾的反光）
	vec3 col = mix(vec3(0.016, 0.020, 0.032), vec3(0.042, 0.050, 0.068), smoothstep(0.0, 1.0, UV.y));
	// 缓慢漂移的夜雾（两团低频正弦，非常轻微）
	float fog = sin(UV.y * 4.0 + TIME * 0.035) * 0.5 + sin(UV.x * 3.0 - TIME * 0.025 + UV.y * 2.5) * 0.5;
	col += vec3(0.05, 0.058, 0.085) * fog * 0.30 * u_fog_amount;

	// 雨丝：每列一条细垂直线缓慢下落（列随机相位/速度），极细极淡
	float xc = floor(UV.x * 220.0);
	float phase = hash21(vec2(xc, 13.7));
	float speed = 0.10 + 0.22 * hash21(vec2(xc, 5.1));
	float ypos = fract(phase + TIME * speed * u_rain_speed);
	float streak = smoothstep(0.005, 0.0012, abs(UV.y - ypos));
	float vis = step(0.60, hash21(vec2(xc, 2.9)));
	col += vec3(0.72, 0.75, 0.82) * streak * vis * 0.16;

	// 极弱的红灯笼远光（右下，缓慢呼吸；只是暖色余光，非画面主体）
	vec2 p = (UV - vec2(0.80, 0.88)) * vec2(1.0, 1.35);
	float d = length(p);
	float lantern = exp(-d * 5.5) * (0.5 + 0.08 * sin(TIME * 0.35)) * 0.14 * u_lantern;
	col += vec3(0.60, 0.13, 0.07) * lantern;

	// 暗角：四边收暗，聚焦中央
	vec2 q = UV - 0.5;
	float vig = smoothstep(0.55, 1.05, length(q * vec2(1.0, 0.9)));
	col *= 1.0 - vig * 0.55;

	COLOR = vec4(col, 1.0);
}
"""
	overlay.material = ShaderMaterial.new()
	overlay.material.shader = shader
	add_child(overlay)


## 标题《乡间小巷》/Country Lane + 三个主按钮（水平正居中，垂直居中略偏上）
## 全屏居中容器 FullScreenCenter 内放 MenuColumn：水平锚点 50% + grow BOTH →
## 列中心始终压在屏幕水平正中央（无手写像素）；垂直锚点 44%（居中略偏上，旧版同值）。
## 三行同构：主按钮 296 + 间距 8 + 右侧 48 槽位（RowSettings 放地球方钮，
## RowStart/RowQuit 放等宽不可见占位）→ 行总宽 352 一致、三个主按钮等宽、
## 地球钮不改变整列中心；标题/按钮组统一左对齐于列内。
## 布局完全由 Anchor + Container 驱动（无手写像素凑位），中英切换/任意 16:9 缩放不歪。
func _build_title_and_buttons() -> void:
	# 全屏居中容器（自身不绘制、不拦截鼠标；MenuColumn 的唯一直接父级）
	var full := Control.new()
	full.name = "FullScreenCenter"
	full.set_anchors_preset(Control.PRESET_FULL_RECT)
	full.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(full)

	# 菜单列：水平锚点 50% + grow BOTH → 列中心 = viewport 水平中心（无手动 position.x）；
	# 垂直锚点 44% + grow BOTH → 垂直位置与修复前完全一致（本轮只修水平居中）
	var content := VBoxContainer.new()
	content.name = "MenuColumn"
	content.anchor_left = 0.5
	content.anchor_right = 0.5
	content.anchor_top = MENU_ANCHOR_Y
	content.anchor_bottom = MENU_ANCHOR_Y
	content.grow_horizontal = Control.GROW_DIRECTION_BOTH
	content.grow_vertical = Control.GROW_DIRECTION_BOTH
	full.add_child(content)
	_menu_column = content

	# 标题像 3D 招牌一样与路灯互动（shader 驱动，见 title_light.gdshader）：
	# 亮度 = 文字色 × (冷色环境光 + 暖色路灯 × 距离衰减)——灯灭时只剩暗冷光，灯亮时右侧被暖光扫亮。
	# 不用引擎 2D 光照：PointLight2D 对本构建的 Label 不生效（像素实测），shader 计算确定可控。
	_title_shader = ShaderMaterial.new()
	_title_shader.shader = load("res://scripts/ui/title_light.gdshader")
	_title_label = Label.new()
	_title_label.name = "TitleLabel"
	_title_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER   # 标题文字中心 = 列中心
	_title_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_apply_title_font()   # 字体+字号随语言（中文 156 / 英文 92，见 _apply_title_font）
	_title_label.add_theme_color_override("font_color", Color(0.86, 0.82, 0.74))
	_title_label.add_theme_color_override("shadow_color", Color(0.0, 0.0, 0.0, 0.75))
	_title_label.add_theme_constant_override("shadow_offset_y", 8)
	_title_label.custom_minimum_size = Vector2(0, 170)   # 156 号字行高：防跨语言切换布局抖动；宽度随文字自适应
	_title_label.modulate.a = 0.0
	_title_label.material = _title_shader
	content.add_child(_title_label)
	# 启动淡入（约 0.5~1s 内）
	var tw := create_tween()
	tw.tween_property(_title_label, "modulate:a", 1.0, 0.8).set_trans(Tween.TRANS_SINE)

	_build_lamp()

	var spacer := Control.new()
	spacer.custom_minimum_size = Vector2(0, 62)
	content.add_child(spacer)

	var buttons := VBoxContainer.new()
	buttons.name = "MenuButtons"
	buttons.custom_minimum_size = Vector2(352, 0)
	buttons.size_flags_horizontal = Control.SIZE_SHRINK_CENTER   # 列内居中：按钮组中心 = 列中心（标题宽窄都不漂移）
	buttons.add_theme_constant_override("separation", 16)
	content.add_child(buttons)

	# 开始游戏（RowStart：296 + 8 + 占位 48 = 352）
	var start_btn := _menu_button(296)
	start_btn.name = "开始游戏"
	start_btn.pressed.connect(_on_start_pressed)
	buttons.add_child(_menu_row(start_btn, "RowStart", true))
	_menu_buttons.append(start_btn)

	# 设置 + 语言（RowSettings：设置 296 + 8 + 地球方钮 48 = 352，与上下行同构）
	var settings_btn := _menu_button(296)
	settings_btn.name = "设置"
	settings_btn.pressed.connect(_on_settings_pressed)
	var settings_row: HBoxContainer = _menu_row(settings_btn, "RowSettings", false)
	buttons.add_child(settings_row)
	_menu_buttons.append(settings_btn)

	# 地球语言按钮：固定 48×48 小方钮，垂直居中于设置行，风格与主按钮一致（不显示当前语言）
	# 图标用居中 TextureRect 子节点绘制：Button 自带 icon 在"无文字纯图标"下按左缘绘制、
	# alignment 与 icon_max_width 均不生效（Godot 4.7 像素实测），TextureRect 由布局系统保证居中。
	# 鼠标穿透 + 悬停/按下调亮，等效原 icon_normal/hover/pressed 三色。
	_lang_button = _menu_button(48, 48)
	_lang_button.name = "LanguageGlobeButton"
	_lang_button.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	var globe := TextureRect.new()
	globe.name = "GlobeIcon"
	globe.texture = load(LANG_ICON)
	globe.set_anchors_preset(Control.PRESET_FULL_RECT)
	globe.expand_mode = TextureRect.EXPAND_IGNORE_SIZE   # 纹理 32×32 原尺寸绘制
	globe.stretch_mode = TextureRect.STRETCH_KEEP_CENTERED
	globe.mouse_filter = Control.MOUSE_FILTER_IGNORE
	globe.modulate = Color(0.72, 0.70, 0.66)
	_lang_button.add_child(globe)
	_lang_button.mouse_entered.connect(func() -> void: globe.modulate = Color(0.95, 0.90, 0.80))
	_lang_button.mouse_exited.connect(func() -> void: globe.modulate = Color(0.72, 0.70, 0.66))
	_lang_button.button_down.connect(func() -> void: globe.modulate = Color(0.98, 0.94, 0.86))
	_lang_button.button_up.connect(func() -> void: globe.modulate = Color(0.95, 0.90, 0.80))
	_lang_button.pressed.connect(_on_language_pressed)
	_lang_button.tooltip_text = tr("MENU_LANGUAGE")
	settings_row.add_child(_lang_button)
	_menu_buttons.append(_lang_button)

	# 退出游戏（RowQuit：296 + 8 + 占位 48 = 352）
	var quit_btn := _menu_button(296)
	quit_btn.name = "退出游戏"
	quit_btn.pressed.connect(_on_quit_pressed)
	buttons.add_child(_menu_row(quit_btn, "RowQuit", true))
	_menu_buttons.append(quit_btn)


# ---------- 标题路灯（恐怖氛围）----------
## 标题右侧的闪烁路灯：图形 + 受光 shader（title_light.gdshader）。
## 亮度 = 文字色 × (环境光 + 路灯 × 平方距离衰减) —— 右亮左暗的方向感，
## 闪烁由 _update_lamp_flicker 驱动 light_energy uniform。
## 路灯图形与光源位置每帧跟随标题文字右侧（_sync_lamp_positions），中英切换/缩放不漂移。
func _build_lamp() -> void:
	# 路灯图形（细线风格，与语言图标一致；灯芯暖点 = 光源世界位置）
	_lamp_visual = TextureRect.new()
	_lamp_visual.name = "LampIcon"
	_lamp_visual.texture = load(LAMP_ICON)
	_lamp_visual.custom_minimum_size = Vector2(110, 225)   # 高杆：杆向下延长 60px（用户要求），灯芯位置不变
	_lamp_visual.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_lamp_visual)
	# 灯芯发光层：同尺寸同位置完全重叠（bulb_icon.svg 与 lamp_icon.svg 同坐标系），
	# modulate 随 _flick_cur 同步——熄灭时灯芯一起变黑
	_bulb_visual = TextureRect.new()
	_bulb_visual.name = "BulbIcon"
	_bulb_visual.texture = load(BULB_ICON)
	_bulb_visual.custom_minimum_size = _lamp_visual.custom_minimum_size
	_bulb_visual.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_bulb_visual)
	_flick_rng.randomize()


## 路灯闪烁：随机事件驱动——正常亮段 / 短闪灭（常见）/ 双闪 / 长灭（罕见，最瘆人）。
## 能量向目标快速趋近 + 高频微抖模拟灯丝；写入 shader uniform，标题随之明暗。
func _update_lamp_flicker(delta: float) -> void:
	if _title_shader == null:
		return
	_flick_t -= delta
	if _flick_t <= 0.0:
		var r := _flick_rng.randf()
		if r < 0.55:                       # 正常段
			_flick_target = _flick_rng.randf_range(0.95, 1.15)
			_flick_t = _flick_rng.randf_range(0.4, 1.6)
		elif r < 0.85:                     # 短闪灭（常见）
			_flick_target = _flick_rng.randf_range(0.25, 0.5)
			_flick_t = _flick_rng.randf_range(0.06, 0.18)
		elif r < 0.97:                     # 双闪（连续短灭，靠概率自然连出）
			_flick_target = _flick_rng.randf_range(0.2, 0.35)
			_flick_t = 0.06
		else:                              # 长灭（罕见）
			_flick_target = _flick_rng.randf_range(0.08, 0.2)
			_flick_t = _flick_rng.randf_range(0.35, 0.9)
	var hum := 0.97 + 0.03 * sin(Time.get_ticks_msec() * 0.08)   # 灯丝感微抖
	_flick_cur = lerpf(_flick_cur, _flick_target * hum, clampf(delta * 20.0, 0.0, 1.0))
	_title_shader.set_shader_parameter("light_energy", _flick_cur)
	if _bulb_visual != null:
		_bulb_visual.modulate = Color(_flick_cur, _flick_cur, _flick_cur)   # 灯芯与光照同步明暗


## 路灯图形与 shader 光源位置跟随标题文字右侧（标题居中不变，文字宽度随语言变化）
func _sync_lamp_positions() -> void:
	if _title_label == null or _lamp_visual == null:
		return
	var tr := _title_label.get_global_rect()
	var cx := tr.position.x + tr.size.x * 0.5
	var cy := tr.position.y + tr.size.y * 0.5
	var lamp_x := cx + _title_text_width * 0.5 + 34
	_lamp_visual.position = Vector2(lamp_x, cy - 160)   # 高杆俯照：路灯整体在标题上方（用户要求再上移 120px）
	_bulb_visual.position = _lamp_visual.position       # 灯芯层与路灯完全重叠
	# 灯芯在 SVG 中位于 (20,56)/64×131 → 等比渲染 110×225 纹理中 (34.4, 96.2)（高杆仅灯杆向下延长，灯芯位置不变）；光源跟随灯芯（灯头朝左面向标题）
	_lamp_world_pos = _lamp_visual.position + Vector2(34.4, 96.2)
	# shader 的 VERTEX 即画布空间坐标（实测），直接传灯芯画布坐标
	_title_shader.set_shader_parameter("light_world_pos", _lamp_world_pos)


## 一行 = HBoxContainer（主按钮 296 + 间距 8 + 右侧 48 槽位 = 352 总宽，与上下行一致）。
## 地球钮放入 RowSettings 槽位；RowStart/RowQuit 放等宽不可见占位（GlobePlaceholder）——
## 三个主按钮等宽、三行总宽一致、地球钮不改变整列中心。
func _menu_row(btn: Button, row_name: String, with_placeholder: bool) -> HBoxContainer:
	var row := HBoxContainer.new()
	row.name = row_name
	row.custom_minimum_size = Vector2(352, 56)
	row.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	row.add_theme_constant_override("separation", 8)
	btn.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	row.add_child(btn)
	if with_placeholder:
		var ph := Control.new()
		ph.name = "GlobePlaceholder"
		ph.custom_minimum_size = Vector2(48, 56)
		ph.mouse_filter = Control.MOUSE_FILTER_IGNORE
		row.add_child(ph)
	return row


## 左下角版本号（软件版本不翻译）
func _build_version() -> void:
	var v := Label.new()
	v.name = "VersionLabel"
	v.text = "v" + str(ProjectSettings.get_setting("application/config/version", "0.1.0"))
	v.set_anchors_preset(Control.PRESET_BOTTOM_LEFT)
	v.offset_left = 24
	v.offset_top = -46
	v.offset_right = 300
	v.offset_bottom = -22
	v.add_theme_font_override("font", _font(FONT_BODY, 13, 1))
	v.add_theme_color_override("font_color", Color(0.5, 0.5, 0.52, 0.7))
	v.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	add_child(v)


# ---------- 主按钮 ----------
## 克制样式：透明底 + 底部发丝线；聚焦/悬停时左侧细线 + 文字变亮；无发光、无放大、无闪烁。
func _menu_button(min_w: int, h: int = 56) -> Button:
	var b := Button.new()
	b.custom_minimum_size = Vector2(min_w, h)
	b.add_theme_font_override("font", _font(FONT_BODY, 22, 4))
	b.add_theme_color_override("font_color", Color(0.72, 0.70, 0.66))
	b.add_theme_color_override("font_hover_color", Color(0.95, 0.90, 0.80))
	b.add_theme_color_override("font_pressed_color", Color(0.98, 0.94, 0.86))
	b.add_theme_color_override("font_focus_color", Color(0.95, 0.90, 0.80))
	var normal := StyleBoxFlat.new()
	normal.bg_color = Color(0.0, 0.0, 0.0, 0.0)
	normal.border_width_bottom = 1
	normal.border_color = Color(0.55, 0.5, 0.44, 0.28)
	var hover := normal.duplicate()
	hover.border_width_left = 3
	hover.border_color = Color(0.82, 0.62, 0.38, 0.75)
	hover.bg_color = Color(0.28, 0.24, 0.18, 0.10)
	var pressed := hover.duplicate()
	pressed.bg_color = Color(0.34, 0.28, 0.2, 0.18)
	b.add_theme_stylebox_override("normal", normal)
	b.add_theme_stylebox_override("hover", hover)
	b.add_theme_stylebox_override("pressed", pressed)
	b.add_theme_stylebox_override("focus", hover)
	b.focus_mode = Control.FOCUS_ALL   # 上下邻居交给 Godot 自动焦点导航
	return b


# ---------- 设置面板 ----------
func _build_settings_panel() -> void:
	_settings_panel = Control.new()
	_settings_panel.name = "SettingsPanel"
	_settings_panel.set_anchors_preset(Control.PRESET_FULL_RECT)
	_settings_panel.visible = false
	add_child(_settings_panel)

	var dim := ColorRect.new()
	dim.color = Color(0.0, 0.0, 0.0, 0.55)
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	_settings_panel.add_child(dim)

	var panel := PanelContainer.new()
	panel.name = "SettingsPanelContent"
	panel.set_anchors_preset(Control.PRESET_CENTER)
	panel.grow_horizontal = Control.GROW_DIRECTION_BOTH
	panel.grow_vertical = Control.GROW_DIRECTION_BOTH
	panel.position = Vector2(-300, 80)   # 面板整体略低于屏幕中央：不覆盖标题区
	panel.custom_minimum_size = Vector2(600, 0)
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.05, 0.055, 0.07, 0.97)
	sb.border_width_top = 1
	sb.border_width_bottom = 1
	sb.border_color = Color(0.5, 0.46, 0.42, 0.30)
	sb.content_margin_top = 26
	sb.content_margin_bottom = 26
	sb.content_margin_left = 36
	sb.content_margin_right = 36
	panel.add_theme_stylebox_override("panel", sb)
	_settings_panel.add_child(panel)

	var box := VBoxContainer.new()
	box.name = "SettingsVBox"
	box.add_theme_constant_override("separation", 14)
	panel.add_child(box)

	_settings_title = _make_label("", _font(FONT_TITLE, 38, 10), Color(0.88, 0.83, 0.74))
	_settings_title.custom_minimum_size = Vector2(0, 54)
	box.add_child(_settings_title)

	# 三档音量：滑块 0~1 线性（0 = 静音），转 dB 在 Settings 内处理
	for cfg in [["master_volume", "set_master_volume"], ["ambience_volume", "set_ambience_volume"], ["dialogue_volume", "set_dialogue_volume"]]:
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 12)
		var lab := Label.new()
		lab.custom_minimum_size = Vector2(150, 34)
		lab.add_theme_font_override("font", _font(FONT_BODY, 17, 2))
		lab.add_theme_color_override("font_color", Color(0.78, 0.76, 0.72))
		row.add_child(lab)
		var slider := HSlider.new()
		slider.name = "Slider_" + cfg[0]
		slider.custom_minimum_size = Vector2(240, 34)
		slider.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		slider.min_value = 0.0
		slider.max_value = 1.0
		slider.step = 0.01
		slider.value = float(Settings.get(cfg[0]))
		var pct := Label.new()
		pct.text = _pct_text(slider.value)
		pct.custom_minimum_size = Vector2(56, 34)
		pct.add_theme_font_override("font", _font(FONT_BODY, 14, 1))
		pct.add_theme_color_override("font_color", Color(0.6, 0.6, 0.6))
		row.add_child(slider)
		row.add_child(pct)
		_setting_row_labels[cfg[0]] = lab
		_pct_labels[cfg[0]] = pct
		var setter: String = cfg[1]
		slider.value_changed.connect(func(v: float):
			Settings.call(setter, v)
			pct.text = _pct_text(v))
		box.add_child(row)

	# 字幕开关
	var sub_row := HBoxContainer.new()
	sub_row.add_theme_constant_override("separation", 12)
	_subtitle_row_label = Label.new()
	_subtitle_row_label.custom_minimum_size = Vector2(150, 40)
	_subtitle_row_label.add_theme_font_override("font", _font(FONT_BODY, 17, 2))
	_subtitle_row_label.add_theme_color_override("font_color", Color(0.78, 0.76, 0.72))
	sub_row.add_child(_subtitle_row_label)
	_subtitle_btn = _toggle_button()
	_subtitle_btn.pressed.connect(_on_subtitle_toggled)
	sub_row.add_child(_subtitle_btn)
	box.add_child(sub_row)

	# 显示模式（窗口 / 全屏）
	var disp_row := HBoxContainer.new()
	disp_row.add_theme_constant_override("separation", 12)
	_display_row_label = Label.new()
	_display_row_label.custom_minimum_size = Vector2(150, 40)
	_display_row_label.add_theme_font_override("font", _font(FONT_BODY, 17, 2))
	_display_row_label.add_theme_color_override("font_color", Color(0.78, 0.76, 0.72))
	disp_row.add_child(_display_row_label)
	_display_btn = _toggle_button()
	_display_btn.pressed.connect(_on_display_toggled)
	disp_row.add_child(_display_btn)
	box.add_child(disp_row)

	box.add_child(_spacer(4))

	_settings_back_btn = _panel_button("")
	_settings_back_btn.name = "BackButton"
	_settings_back_btn.pressed.connect(_on_settings_back)
	box.add_child(_settings_back_btn)


func _spacer(h: int) -> Control:
	var s := Control.new()
	s.custom_minimum_size = Vector2(0, h)
	return s


func _pct_text(v: float) -> String:
	return "%d%%" % int(round(v * 100.0))


func _toggle_button() -> Button:
	var b := Button.new()
	b.custom_minimum_size = Vector2(110, 40)
	b.add_theme_font_override("font", _font(FONT_BODY, 17, 3))
	b.add_theme_color_override("font_color", Color(0.78, 0.76, 0.72))
	b.add_theme_color_override("font_hover_color", Color(0.95, 0.90, 0.80))
	b.add_theme_color_override("font_focus_color", Color(0.95, 0.90, 0.80))
	var normal := StyleBoxFlat.new()
	normal.bg_color = Color(0.16, 0.155, 0.15, 0.5)
	normal.border_width_bottom = 1
	normal.border_color = Color(0.55, 0.5, 0.44, 0.4)
	var hover := normal.duplicate()
	hover.bg_color = Color(0.3, 0.26, 0.2, 0.5)
	hover.border_color = Color(0.82, 0.62, 0.38, 0.8)
	b.add_theme_stylebox_override("normal", normal)
	b.add_theme_stylebox_override("hover", hover)
	b.add_theme_stylebox_override("pressed", hover.duplicate())
	b.add_theme_stylebox_override("focus", hover)
	b.focus_mode = Control.FOCUS_ALL
	return b


func _panel_button(text: String) -> Button:
	var b := Button.new()
	b.text = text
	b.custom_minimum_size = Vector2(180, 48)
	b.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	b.add_theme_font_override("font", _font(FONT_BODY, 18, 3))
	b.add_theme_color_override("font_color", Color(0.8, 0.78, 0.72))
	b.add_theme_color_override("font_hover_color", Color(1.0, 0.9, 0.75))
	b.add_theme_color_override("font_focus_color", Color(1.0, 0.9, 0.75))
	var normal := StyleBoxFlat.new()
	normal.bg_color = Color(0.0, 0.0, 0.0, 0.0)
	normal.border_width_bottom = 1
	normal.border_color = Color(0.5, 0.46, 0.4, 0.45)
	var hover := normal.duplicate()
	hover.bg_color = Color(0.32, 0.28, 0.2, 0.28)
	hover.border_color = Color(0.85, 0.75, 0.55, 0.8)
	b.add_theme_stylebox_override("normal", normal)
	b.add_theme_stylebox_override("hover", hover)
	b.add_theme_stylebox_override("pressed", hover.duplicate())
	b.add_theme_stylebox_override("focus", hover)
	b.focus_mode = Control.FOCUS_ALL
	return b


func _on_subtitle_toggled() -> void:
	Settings.set_subtitles_enabled(not Settings.subtitles_enabled)
	_refresh_texts()


func _on_display_toggled() -> void:
	Settings.set_fullscreen(not Settings.fullscreen)
	_refresh_texts()
	call_deferred("_restore_focus", _display_btn)   # 切换显示模式后不丢焦点


func _on_settings_pressed() -> void:
	if _transition_in_progress:
		return
	_play_click()
	_last_menu_focus = _get_focused_menu_button()
	_settings_panel.visible = true
	_settings_panel.modulate.a = 0.0
	create_tween().tween_property(_settings_panel, "modulate:a", 1.0, 0.2)
	call_deferred("_focus_settings_first")


func _focus_settings_first() -> void:
	var s := _settings_panel.find_child("Slider_master_volume", true, false) as Control
	if s != null:
		s.grab_focus()


func _on_settings_back() -> void:
	_play_click()
	_close_settings()


func _close_settings() -> void:
	_settings_panel.visible = false
	_restore_menu_focus()


# ---------- 语言面板 ----------
func _build_language_panel() -> void:
	_lang_panel = Control.new()
	_lang_panel.name = "LanguagePanel"
	_lang_panel.set_anchors_preset(Control.PRESET_FULL_RECT)
	_lang_panel.visible = false
	add_child(_lang_panel)

	var dim := ColorRect.new()
	dim.color = Color(0.0, 0.0, 0.0, 0.55)
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	_lang_panel.add_child(dim)

	var panel := PanelContainer.new()
	panel.name = "LanguagePanelContent"
	panel.set_anchors_preset(Control.PRESET_CENTER)
	panel.grow_horizontal = Control.GROW_DIRECTION_BOTH
	panel.grow_vertical = Control.GROW_DIRECTION_BOTH
	panel.position = Vector2(-160, 20)   # 小型面板：不覆盖整个标题
	panel.custom_minimum_size = Vector2(320, 0)
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.05, 0.055, 0.07, 0.97)
	sb.border_width_top = 1
	sb.border_width_bottom = 1
	sb.border_color = Color(0.5, 0.46, 0.42, 0.30)
	sb.content_margin_top = 22
	sb.content_margin_bottom = 22
	sb.content_margin_left = 30
	sb.content_margin_right = 30
	panel.add_theme_stylebox_override("panel", sb)
	_lang_panel.add_child(panel)

	var box := VBoxContainer.new()
	box.name = "LanguageVBox"
	box.add_theme_constant_override("separation", 10)
	panel.add_child(box)

	_lang_title = _make_label("", _font(FONT_TITLE, 30, 8), Color(0.88, 0.83, 0.74))
	_lang_title.custom_minimum_size = Vector2(0, 44)
	box.add_child(_lang_title)

	for item in [["LANGUAGE_CHINESE", "zh_CN"], ["LANGUAGE_ENGLISH", "en"]]:
		var b := _panel_button("")
		b.name = "Lang_" + item[1]
		b.custom_minimum_size = Vector2(220, 44)
		b.pressed.connect(func():
			Settings.set_locale(item[1]))
		box.add_child(b)
		_lang_items.append([b, item[0], item[1]])

	box.add_child(_spacer(4))

	_lang_back_btn = _panel_button("")
	_lang_back_btn.name = "LangBackButton"
	_lang_back_btn.pressed.connect(_on_language_back)
	box.add_child(_lang_back_btn)


func _on_language_pressed() -> void:
	if _transition_in_progress:
		return
	_play_click()
	_last_menu_focus = _get_focused_menu_button()
	_lang_panel.visible = true
	_lang_panel.modulate.a = 0.0
	create_tween().tween_property(_lang_panel, "modulate:a", 1.0, 0.2)
	call_deferred("_focus_language_first")


func _focus_language_first() -> void:
	if _lang_items.size() > 0:
		(_lang_items[0][0] as Button).grab_focus()


func _on_language_back() -> void:
	_play_click()
	_close_language_panel()


func _close_language_panel() -> void:
	_lang_panel.visible = false
	_restore_menu_focus()


# ---------- 退出确认 ----------
func _build_quit_confirm() -> void:
	_quit_confirm = Control.new()
	_quit_confirm.name = "QuitConfirm"
	_quit_confirm.set_anchors_preset(Control.PRESET_FULL_RECT)
	_quit_confirm.visible = false
	add_child(_quit_confirm)

	var dim := ColorRect.new()
	dim.color = Color(0.0, 0.0, 0.0, 0.55)
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	_quit_confirm.add_child(dim)

	var panel := PanelContainer.new()
	panel.name = "QuitPanelContent"
	panel.set_anchors_preset(Control.PRESET_CENTER)
	panel.grow_horizontal = Control.GROW_DIRECTION_BOTH
	panel.grow_vertical = Control.GROW_DIRECTION_BOTH
	panel.position = Vector2(-240, -40)
	panel.custom_minimum_size = Vector2(480, 0)
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.05, 0.055, 0.07, 0.97)
	sb.border_width_top = 1
	sb.border_width_bottom = 1
	sb.border_color = Color(0.5, 0.46, 0.42, 0.30)
	sb.content_margin_top = 30
	sb.content_margin_bottom = 30
	sb.content_margin_left = 36
	sb.content_margin_right = 36
	panel.add_theme_stylebox_override("panel", sb)
	_quit_confirm.add_child(panel)

	var box := VBoxContainer.new()
	box.name = "QuitVBox"
	box.add_theme_constant_override("separation", 24)
	panel.add_child(box)

	_quit_msg = _make_label("", _font(FONT_BODY, 20, 2), Color(0.85, 0.83, 0.78))
	_quit_msg.custom_minimum_size = Vector2(0, 44)
	box.add_child(_quit_msg)

	var row := HBoxContainer.new()
	row.name = "QuitButtons"
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_theme_constant_override("separation", 22)
	box.add_child(row)

	_quit_yes_btn = _panel_button("")
	_quit_yes_btn.name = "YesButton"
	_quit_yes_btn.pressed.connect(_on_quit_confirm)
	row.add_child(_quit_yes_btn)
	_quit_no_btn = _panel_button("")
	_quit_no_btn.name = "NoButton"
	_quit_no_btn.pressed.connect(_close_quit_confirm)
	row.add_child(_quit_no_btn)


func _on_quit_pressed() -> void:
	if _transition_in_progress:
		return
	_play_click()
	_last_menu_focus = _get_focused_menu_button()
	_quit_confirm.visible = true
	_quit_confirm.modulate.a = 0.0
	create_tween().tween_property(_quit_confirm, "modulate:a", 1.0, 0.2)
	call_deferred("_focus_quit_no")


func _focus_quit_no() -> void:
	# 默认焦点在"取消"：Enter 不会误触退出
	_quit_no_btn.grab_focus()


func _close_quit_confirm() -> void:
	_play_click()
	_quit_confirm.visible = false
	_restore_menu_focus()


func _on_quit_confirm() -> void:
	if _quitting:
		return
	_quitting = true
	get_tree().quit()


# ---------- 过渡淡黑 ----------
## 启动闪屏：黑底上 "Adib Mahmud" 淡入淡出后露出主界面（每局运行仅一次，可点击/按键跳过）
func _build_splash() -> void:
	if _splash_shown:
		return
	_splash_shown = true
	_splash = ColorRect.new()
	_splash.name = "SplashLayer"
	_splash.set_anchors_preset(Control.PRESET_FULL_RECT)
	_splash.color = Color(0.0, 0.0, 0.0, 1.0)
	_splash.mouse_filter = Control.MOUSE_FILTER_STOP
	_splash.gui_input.connect(_on_splash_gui_input)
	_splash_label = Label.new()
	_splash_label.name = "SplashName"
	_splash_label.set_anchors_preset(Control.PRESET_FULL_RECT)
	_splash_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_splash_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_splash_label.text = "Adib Mahmud"
	_splash_label.add_theme_font_size_override("font_size", 64)
	_splash_label.add_theme_color_override("font_color", Color(0.9, 0.84, 0.72))
	_splash_label.modulate.a = 0.0
	_splash_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_splash.add_child(_splash_label)
	add_child(_splash)
	_splash_active = true


func _play_splash() -> void:
	if not _splash_active or _splash == null:
		return
	if _splash_tween != null and _splash_tween.is_valid():
		_splash_tween.kill()
	_splash_tween = create_tween()
	_splash_label.modulate.a = 0.0
	_splash_tween.tween_property(_splash_label, "modulate:a", 1.0, 0.35).set_trans(Tween.TRANS_SINE)
	_splash_tween.tween_interval(0.6)
	_splash_tween.tween_property(_splash_label, "modulate:a", 0.0, 0.35).set_trans(Tween.TRANS_SINE)
	_splash_tween.tween_property(_splash, "color:a", 0.0, 0.5).set_trans(Tween.TRANS_SINE)
	_splash_tween.tween_callback(_on_splash_done)


func _skip_splash() -> void:
	if not _splash_active:
		return
	if _splash_tween != null and _splash_tween.is_valid():
		_splash_tween.kill()
	_splash_tween = create_tween()
	_splash_tween.tween_property(_splash, "color:a", 0.0, 0.2)
	_splash_tween.parallel().tween_property(_splash_label, "modulate:a", 0.0, 0.2)
	_splash_tween.tween_callback(_on_splash_done)


func _on_splash_done() -> void:
	_splash_active = false
	if _splash != null:
		_splash.visible = false
	if _fade != null:
		_start_fade_in()


func _start_fade_in() -> void:
	var tw := create_tween()
	tw.tween_property(_fade, "color:a", 0.0, 0.8).set_trans(Tween.TRANS_SINE)
	tw.tween_callback(func():
		_fade.mouse_filter = Control.MOUSE_FILTER_IGNORE)


func _on_splash_gui_input(event: InputEvent) -> void:
	if not _splash_active:
		return
	var pressed := false
	if event is InputEventMouseButton:
		pressed = event.pressed
	elif event is InputEventKey:
		pressed = event.pressed and not event.echo
	if pressed:
		_skip_splash()
		get_viewport().set_input_as_handled()


func _build_fade() -> void:
	_fade = ColorRect.new()
	_fade.name = "FadeLayer"
	_fade.set_anchors_preset(Control.PRESET_FULL_RECT)
	_fade.color = Color(0.0, 0.0, 0.0, 1.0)
	_fade.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(_fade)


# ---------- 菜单环境声（远处雨 + 极轻风 + 偶发远雷，各仅一份） ----------
func _build_ambience() -> void:
	# 注：rain_eaves/wind_low/thunder_rumble 含 await（yield_cb 为空时同步完成）
	_amb_rain = AudioStreamPlayer.new()
	_amb_rain.name = "MenuRain"
	_amb_rain.bus = "Ambient"
	_amb_rain.stream = await AudioSynthScript.rain_eaves()   # 远处屋檐细雨
	_amb_rain.volume_db = -34.0                              # 明显低于游戏内暴雨（约 -22~-10dB）
	add_child(_amb_rain)
	_amb_rain.play()

	_amb_wind = AudioStreamPlayer.new()
	_amb_wind.name = "MenuWind"
	_amb_wind.bus = "Ambient"
	_amb_wind.stream = await AudioSynthScript.wind_low()     # 极轻低风
	_amb_wind.volume_db = -44.0
	add_child(_amb_wind)
	_amb_wind.play()

	_amb_thunder = AudioStreamPlayer.new()
	_amb_thunder.name = "MenuThunder"
	_amb_thunder.bus = "Ambient"
	_amb_thunder.stream = await AudioSynthScript.thunder_rumble()   # 低沉远雷（7s，非近雷）
	_amb_thunder.volume_db = -52.0
	add_child(_amb_thunder)

	_thunder_timer = Timer.new()
	_thunder_timer.wait_time = randf_range(18.0, 36.0)
	_thunder_timer.timeout.connect(_play_distant_thunder)
	add_child(_thunder_timer)
	_thunder_timer.start()


func _play_distant_thunder() -> void:
	if _amb_thunder != null and not _amb_thunder.playing:
		_amb_thunder.pitch_scale = randf_range(0.9, 1.1)
		_amb_thunder.play()
	_thunder_timer.wait_time = randf_range(18.0, 36.0)
	_thunder_timer.start()


## 菜单环境声平滑淡出（开始游戏过渡用）
func _fade_out_ambience(dur: float) -> void:
	var tw := create_tween()
	tw.set_parallel(true)
	for p in [_amb_rain, _amb_wind, _amb_thunder]:
		if p != null:
			tw.tween_property(p, "volume_db", -60.0, dur)


# ---------- 主界面背景音乐 ----------
## 原创无缝循环背景音乐（见文件头 MUSIC_PATH 说明）。只在本场景播放一份：
## 挂在主菜单节点下，场景卸载即随节点释放停止（游戏开始后绝无残留）。
func _build_music() -> void:
	var stream := load(MUSIC_PATH) as AudioStream
	if stream == null:
		push_warning("[MainMenu] 背景音乐资源缺失：" + MUSIC_PATH)
		return
	_music = AudioStreamPlayer.new()
	_music.name = "MainMenuMusic"
	_music.bus = Settings.BUS_MUSIC   # 专属 Music Bus，由 Master Volume 总控
	stream.loop = true                # OGG 引擎侧循环（WAV 本身已无缝，双保险）
	_music.stream = stream
	_music.volume_db = -60.0          # 先静音：淡入由 _finish_ready 延迟驱动
	add_child(_music)


## 音乐淡入（主界面出现后约 1.5s 启动，2s 渐入目标音量）。
## 用 scene tree timer 延迟：不阻塞主线程、不参与加载流程。
func _fade_in_music() -> void:
	if _music == null or _music_faded_out:
		return
	_music.play()
	if _music_tween != null and _music_tween.is_valid():
		_music_tween.kill()
	_music_tween = create_tween()
	_music_tween.tween_property(_music, "volume_db", MUSIC_VOLUME_DB, MUSIC_FADE_IN_DUR) \
		.set_trans(Tween.TRANS_SINE)


## 音乐平滑淡出（开始游戏过渡用）：完成后 stop，防止静音播放与循环回绕。
func _fade_out_music(dur: float) -> void:
	if _music == null or not _music.playing:
		return
	_music_faded_out = true
	if _music_tween != null and _music_tween.is_valid():
		_music_tween.kill()
	_music_tween = create_tween()
	_music_tween.tween_property(_music, "volume_db", -60.0, dur).set_trans(Tween.TRANS_SINE)
	_music_tween.tween_callback(func():
		if _music != null:
			_music.stop())


## 加载失败返回主菜单时恢复音乐（loading_screen._on_back_to_menu 调用）。
## 重新淡入而非直接恢复音量，与首次进入体验一致。
func _resume_menu_music() -> void:
	if _music == null or _transition_in_progress:
		return
	_music_faded_out = false
	_fade_in_music()


# ---------- 点击音 ----------
func _build_click_sound() -> void:
	_click_player = AudioStreamPlayer.new()
	_click_player.name = "ClickPlayer"
	_click_player.bus = "UI"
	_click_player.stream = AudioSynthScript.click()   # 轻微自然短促点击
	_click_player.volume_db = -6.0
	add_child(_click_player)


func _play_click() -> void:
	if _click_player != null:
		_click_player.play()


# ---------- 开始游戏 ----------
func _on_start_pressed() -> void:
	if _transition_in_progress:
		return
	_transition_in_progress = true
	_play_click()
	_set_menu_input_enabled(false)
	# 环境声平滑停止；音乐约 1.2s 淡出后 stop；加载界面立即出现（覆盖本界面），后台加载游戏场景
	_fade_out_ambience(0.5)
	_fade_out_music(MUSIC_FADE_OUT_DUR)
	_show_loading_screen()


## 显示加载界面并启动后台加载（加载界面挂在 root 下，不随主菜单卸载；
## 完成后由加载界面淡出 → 切换当前场景 → 卸载本主菜单）。
func _show_loading_screen() -> void:
	var packed := load("res://ui/loading_screen.tscn") as PackedScene
	if packed == null:
		push_error("[MainMenu] 加载界面场景缺失")
		_transition_in_progress = false
		_set_menu_input_enabled(true)
		return
	var ls := packed.instantiate()
	get_tree().root.add_child(ls)
	ls.start_load(GAME_SCENE, self)


func _set_menu_input_enabled(v: bool) -> void:
	for b in _menu_buttons:
		(b as Button).disabled = not v
	_fade.mouse_filter = Control.MOUSE_FILTER_STOP if not v else Control.MOUSE_FILTER_IGNORE


# ---------- 输入 ----------
## W/S 与方向键选择：方向键走 Godot 内置焦点导航；W/S 手动映射
func _input(event: InputEvent) -> void:
	if not (event is InputEventKey) or not event.pressed or event.echo:
		return
	if event.keycode == KEY_W or event.keycode == KEY_S:
		if _settings_panel.visible or _lang_panel.visible or _quit_confirm.visible:
			return   # 面板内用方向键/Tab，W/S 不干扰滑块
		_move_focus(1 if event.keycode == KEY_S else -1)


func _unhandled_input(event: InputEvent) -> void:
	if _splash_active:
		if event is InputEventKey and event.pressed and not event.echo:
			_skip_splash()
		# fall through: Esc panel handling below still runs
	if not (event is InputEventKey) or not event.pressed or event.echo:
		return
	if event.keycode == KEY_ESCAPE:
		if _quit_confirm.visible:
			_close_quit_confirm()
		elif _lang_panel.visible:
			_close_language_panel()
		elif _settings_panel.visible:
			_close_settings()
		# 主界面 Esc 不做任何事：不退出、不开始、不打开面板


func _move_focus(dir: int) -> void:
	if _menu_buttons.is_empty():
		return
	var idx := 0
	for i in _menu_buttons.size():
		if (_menu_buttons[i] as Button).has_focus():
			idx = i
			break
	idx = posmod(idx + dir, _menu_buttons.size())
	(_menu_buttons[idx] as Button).grab_focus()


func _get_focused_menu_button() -> Button:
	for b in _menu_buttons:
		if (b as Button).has_focus():
			return b as Button
	return _menu_buttons[0] as Button


func _restore_menu_focus() -> void:
	if _last_menu_focus != null and is_instance_valid(_last_menu_focus):
		_last_menu_focus.grab_focus()
	_last_menu_focus = null


func _restore_focus(b: Control) -> void:
	if b != null and is_instance_valid(b):
		b.grab_focus()
