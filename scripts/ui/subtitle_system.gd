class_name SubtitleSystem
extends CanvasLayer
## 统一中文对白字幕系统：屏幕下方中央的电影式字幕（无底板，仅文字描边/阴影）。
##
## - 独立 CanvasLayer（layer=2）：高于游戏世界与交互提示（ui 层 1），低于最终
##   淡黑层 / 制作名单 / 暂停菜单（ui 顶层 layer=3）；
## - 固定在屏幕空间，不挂 Camera3D，不跟随三维声源，不使用世界坐标；
## - 只负责显示：不启动剧情、不播放语音、不决定房门何时打开；
## - 同一时间只显示一条字幕；新字幕出现前安全清理旧 Tween
##   （旧 Tween 不得在新字幕出现后继续修改透明度）；
## - 字幕由语音流程调用（show → 播放 → await finished → 保留 → hide），
##   不得另起独立 Timer 猜测剧情；
## - process_mode 默认（随场景暂停冻结）：暂停时字幕保持当前画面，
##   不继续自行淡出，恢复后继续正常时序。

const FONT_VARIANTS := ["Microsoft YaHei UI", "Microsoft YaHei", "PingFang SC", "Noto Sans CJK SC", "SimHei"]
const FONT_SIZE := 34           # 1080p 设计分辨率字号（随 canvas_items 拉伸自动缩放）
const FONT_SPACING := 3         # 字距
const FONT_COLOR := Color(0.93, 0.92, 0.88)   # 接近白的米白（非荧光白，克制不破坏雨夜氛围）
const OUTLINE_SIZE := 4         # 黑色轮廓（3~5px）
const OUTLINE_COLOR := Color(0.0, 0.0, 0.0, 0.9)
const SHADOW_COLOR := Color(0.0, 0.0, 0.0, 0.55)
const LINE_SPACING := 8         # 行距适中（最多两行）
const MAX_WIDTH_RATIO := 0.7    # 最大宽度 ≈ 屏幕宽 70%（65%~75% 规范内）
const BOTTOM_BAND_TOP := 0.78   # 底部 22% 高度带；字幕垂直居中于此 →
                                # 单行字幕底边距屏幕底约 8.8%（8%~12% 安全距离内）
const DESIGN_WIDTH := 1920.0    # 设计分辨率（project.godot stretch canvas_items）

## 语音结束后字幕保留时长（0.1~0.25s 规范，由语音流程持有并调用）
const HOLD_AFTER_AUDIO := 0.15
const FADE_IN := 0.12
const FADE_OUT := 0.15

var subtitles_enabled := true   # 默认开启（主界面设置可关）

var _label: Label
var _tween: Tween
var _current_key := ""          # 正在显示的翻译键（语言切换时即时刷新）


func _ready() -> void:
	layer = 2
	_build()


## 节点结构：
## SubtitleCanvasLayer (CanvasLayer layer=2, 本节点)
## └─ SubtitleRoot (Control 全屏, 不拦截鼠标)
##    └─ BottomMargin (Control 底部 22% 带, 不拦截鼠标)
##       └─ CenterContainer (铺满 BottomMargin)
##          └─ SubtitleLabel (Label, 最大宽 70%, 自动换行, 描边+阴影)
## 无面板（无半透明底板）——纯文字描边的电影字幕效果。
func _build() -> void:
	process_mode = Node.PROCESS_MODE_INHERIT   # 随暂停冻结（字幕暂停时保持画面）

	var root := Control.new()
	root.name = "SubtitleRoot"
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(root)

	var band := Control.new()
	band.name = "BottomMargin"
	band.set_anchors_preset(Control.PRESET_FULL_RECT)
	band.anchor_top = BOTTOM_BAND_TOP
	band.anchor_bottom = 1.0
	band.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(band)

	var center := CenterContainer.new()
	center.name = "CenterContainer"
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	band.add_child(center)

	_label = Label.new()
	_label.name = "SubtitleLabel"
	_label.custom_minimum_size = Vector2(DESIGN_WIDTH * MAX_WIDTH_RATIO, 0)
	_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	var sf := SystemFont.new()
	sf.font_names = PackedStringArray(FONT_VARIANTS)
	_label.add_theme_font_override("font", sf)
	_label.add_theme_font_size_override("font_size", FONT_SIZE)
	_label.add_theme_color_override("font_color", FONT_COLOR)
	_label.add_theme_color_override("font_outline_color", OUTLINE_COLOR)
	_label.add_theme_constant_override("outline_size", OUTLINE_SIZE)
	_label.add_theme_color_override("shadow_color", SHADOW_COLOR)
	_label.add_theme_constant_override("shadow_offset_y", 3)
	_label.add_theme_constant_override("line_spacing", LINE_SPACING)
	center.add_child(_label)

	visible = false   # 默认隐藏：开始页面 / 制作名单 / 无台词时不显示


# ---------- 对外接口 ----------

## 显示一条字幕（默认淡入 0.12s）。调用方负责与语音播放同步。
func show_subtitle(text: String) -> void:
	_current_key = ""
	display_subtitle(text, FADE_IN, FADE_OUT)


## 通过翻译键显示字幕（推荐）：语音流程只传键，字幕系统显示时 tr()——
## 语言切换（NOTIFICATION_TRANSLATION_CHANGED）后即时刷新当前字幕。
func show_subtitle_key(key: String) -> void:
	_current_key = key
	display_subtitle(tr(key), FADE_IN, FADE_OUT)


## 淡出并隐藏当前字幕（默认淡出 0.15s）。
func hide_subtitle() -> void:
	_kill_tween()
	_tween = create_tween()
	_tween.tween_property(_label, "modulate:a", 0.0, FADE_OUT)
	_tween.tween_callback(func() -> void:
		visible = false)


## 立即清空字幕（无淡出）：场景切换 / 重新开始 / 进入制作名单时调用。
func clear_subtitle_immediately() -> void:
	_kill_tween()
	visible = false
	_label.text = ""
	_label.modulate.a = 1.0


## 设置字幕开关（主界面设置面板调用）：关闭时安全清理现有字幕文字，
## 不影响语音播放与剧情等待（display_subtitle 内也已检查开关）。
func set_subtitles_enabled(v: bool) -> void:
	subtitles_enabled = v
	if not v:
		clear_subtitle_immediately()


## 带自定义淡入淡出的显示接口。新字幕出现前先安全清理上一条。
func display_subtitle(text: String, fade_in: float = FADE_IN, fade_out: float = FADE_OUT) -> void:
	if not subtitles_enabled:
		return
	_kill_tween()
	_label.text = text
	_label.modulate.a = 0.0
	visible = true
	_tween = create_tween()
	_tween.tween_property(_label, "modulate:a", 1.0, fade_in)


func _kill_tween() -> void:
	if _tween != null and _tween.is_valid():
		_tween.kill()
	_tween = null


## 语言切换通知：当前字幕用新语言重取（语音不受影响）
func _notification(what: int) -> void:
	if what == NOTIFICATION_TRANSLATION_CHANGED:
		if _current_key != "" and visible:
			_label.text = tr(_current_key)
