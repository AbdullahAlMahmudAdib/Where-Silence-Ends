class_name LetterUI
extends Control
## 纸条阅读界面：中央纸页 + 轻微变暗背景（暴雨场景仍隐约可见）。
## 正文为儿童手写寻物纸条；E/Esc/收起按钮关闭；不暂停 SceneTree，仅锁定玩家移动。
## 首次阅读发出 letter_read_first_time（仅一次），重复阅读不重复发送。

signal letter_closed   # 关闭时发出（控制器恢复玩家控制）
signal letter_read_first_time   # 首次阅读完成（仅一次，为下一阶段预留接口）

const LETTER_TEXT := "爸爸，你还记得我们以前玩的找东西吗？\n\n从你来的地方开始数，\n[u]第四盏灯[/u]下面有一根木棍。\n\n拿着它，回到[u]第二盏灯[/u]，\n敲一敲离它最近的那棵树。\n\n钥匙藏在叶子里。"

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

	# 中央纸页（米白旧纸）
	_paper = Panel.new()
	_paper.custom_minimum_size = Vector2(560, 560)
	_paper.position = Vector2(0, 0)
	_paper.set_anchors_preset(Control.PRESET_CENTER)
	_paper.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_paper.grow_vertical = Control.GROW_DIRECTION_BOTH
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
	_text.set_anchors_preset(Control.PRESET_FULL_RECT)
	_text.position = Vector2(34, 40)
	_text.size = Vector2(492, 440)
	_text.bbcode_enabled = true
	_text.text = LETTER_TEXT
	_text.fit_content = true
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
	_close_btn.text = "收 起"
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
