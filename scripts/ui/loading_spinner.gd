extends Control
## 加载指示器：缓慢旋转的一段细弧线（无闪烁/跳脸；2.2s 一圈）。
## _draw 每帧重绘弧线角度，加载界面每帧调用 rotate_spinner(delta)。

var _t := 0.0


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE


func rotate_spinner(delta: float) -> void:
	_t += delta
	queue_redraw()


func _draw() -> void:
	var c := size * 0.5
	var r := minf(c.x, c.y) - 4.0
	var a := _t * TAU / 2.2
	# 一段约 200° 的弧（缺口柔和，避免完整圆环的"静止"感）
	draw_arc(c, r, a, a + TAU * 0.56, 24, Color(0.72, 0.62, 0.5, 0.85), 3.0, true)
