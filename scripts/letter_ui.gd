class_name LetterUI
extends Control
## 纸条阅读界面：中央纸页 + 轻微变暗背景（暴雨场景仍隐约可见）。
## 正文为儿童手写寻物纸条；E/Esc/收起按钮关闭；不暂停 SceneTree，仅锁定玩家移动。
## 首次阅读发出 letter_read_first_time（仅一次），重复阅读不重复发送。

signal letter_closed   # 关闭时发出（控制器恢复玩家控制）
signal letter_read_first_time   # 首次阅读完成（仅一次，为下一阶段预留接口）

## 纸条正文：按段落拆为翻译键（NOTE_BODY_P1~P6），zh/en 各自保持段落与换行；
## 语言切换时通过 NOTIFICATION_TRANSLATION_CHANGED 即时刷新（再次查看即当前语言）。
const LETTER_KEYS := ["NOTE_BODY_P1", "NOTE_BODY_P2", "NOTE_BODY_P3", "NOTE_BODY_P4", "NOTE_BODY_P5", "NOTE_BODY_P6"]

var _dim: ColorRect
var _paper: Panel
var _text: RichTextLabel
var _close_btn: Button
var _controller: Node
var _player: Node3D

var letter_read := false
var _first_signal_sent := false


func setup(controller: Node, player: Node3D) -> void:
	_controller = controller
	_player = player
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE

	# 背景变暗（雨景仍隐约可见）
	_dim = ColorRect.new()
	_dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	_dim.color = Color(0.02, 0.02, 0.03, 0.55)
	add_child(_dim)

	# 中央纸页（米白旧纸）：绝对屏幕定位（设计分辨率 1920×1080，不依赖锚点——
	# 锚点中心在部分窗口/无头环境下计算偏移，统一用绝对坐标最可靠）
	_paper = Panel.new()
	_paper.custom_minimum_size = Vector2(560, 560)
	_paper.position = Vector2((1920 - 560) / 2.0, (1080 - 560) / 2.0)
	_paper.size = Vector2(560, 560)
	var paper_style := StyleBoxFlat.new()
	paper_style.bg_color = Color(0.85, 0.81, 0.69)
	paper_style.corner_radius_top_left = 3
	paper_style.corner_radius_top_right = 3
	paper_style.corner_radius_bottom_left = 3
	paper_style.corner_radius_bottom_right = 3
	_paper.add_theme_stylebox_override("panel", paper_style)
	add_child(_paper)

	# 正文（RichTextLabel 支持 [u] 下划线强调）
	_text = RichTextLabel.new()
	# 纯绝对定位（锚点全 0）：锚点预设+绝对坐标混用会让 right/bottom 锚点按纸张尺寸
	# 放大标签（实测 492×440 变 1052×1000），自动换行宽度随之失效、英文溢出纸张右缘
	_text.position = Vector2(34, 40)
	_text.size = Vector2(492, 440)
	_text.bbcode_enabled = true
	_text.fit_content = true
	_text.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART   # 按英文单词智能换行：残余超宽也不断词、不越界
	_refresh_note_text()
	_text.scroll_active = false
	_text.add_theme_font_size_override("normal_font_size", 23)
	_text.add_theme_color_override("default_color", Color(0.18, 0.13, 0.10))
	# 手写感：楷体优先（系统字体，无版权问题），行距拉开
	_text.add_theme_constant_override("line_separation", 12)
	var font := FontVariation.new()
	var sf := SystemFont.new()
	sf.font_names = PackedStringArray(["KaiTi", "楷体", "SimSun", "Songti SC", "Microsoft YaHei"])
	font.base_font = sf
	font.variation_embolden = 0.2
	_text.add_theme_font_override("normal_font", font)
	_paper.add_child(_text)

	# 收起按钮
	_close_btn = Button.new()
	_close_btn.text = tr("LETTER_CLOSE")
	_close_btn.position = Vector2(250, 520)
	_close_btn.size = Vector2(80, 32)
	_close_btn.add_theme_font_size_override("font_size", 16)
	_close_btn.pressed.connect(close)
	_paper.add_child(_close_btn)

	visible = false


## 打开纸条（锁定玩家控制，不暂停场景）
func open() -> void:
	if visible:
		return
	visible = true
	_dim.visible = true
	if _player != null:
		_player.input_enabled = false
	if _controller != null:
		_controller.set("letter_ui_open", true)
		_controller.set("letter_read", true)
	# 首次阅读信号（仅一次）
	if not _first_signal_sent:
		_first_signal_sent = true
		letter_read_first_time.emit()


func close() -> void:
	if not visible:
		return
	visible = false
	if _player != null:
		_player.input_enabled = true
	if _controller != null:
		_controller.set("letter_ui_open", false)
	letter_closed.emit()


func _unhandled_key_input(event: InputEvent) -> void:
	if not visible:
		return
	if event is InputEventKey and event.pressed and not event.echo:
		match event.keycode:
			KEY_E, KEY_ESCAPE:
				close()
				get_viewport().set_input_as_handled()


## 按当前语言拼纸条正文（段落 + 空行，保留 [u] 强调）；语言切换即时刷新。
## 英文 P4/P5 是同一句跨行（Take it back…/and tap…），段间只换行不空行；
## 中文两句各自成段、保留段间空行——正文结构按语言分开，内容仍在翻译文件里。
func _refresh_note_text() -> void:
	var parts: PackedStringArray = []
	var is_en := TranslationServer.get_locale().begins_with("en")
	for i in LETTER_KEYS.size():
		if i > 0:
			var sep := "\n\n"
			if is_en and i == 4:
				sep = "\n"
			parts.append(sep)
		parts.append(tr(LETTER_KEYS[i]))
	if _text != null:
		_text.text = "".join(parts)


func _notification(what: int) -> void:
	if what == NOTIFICATION_TRANSLATION_CHANGED:
		if _text != null:
			_refresh_note_text()
		if _close_btn != null:
			_close_btn.text = tr("LETTER_CLOSE")
