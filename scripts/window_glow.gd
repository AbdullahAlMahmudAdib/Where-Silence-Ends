class_name WindowGlow
extends Node3D
## 窗户暖光：正常窗呼吸式微闪，特殊窗偶尔熄灭又亮起。

var mat: StandardMaterial3D
var flicker := false
var _t := 0.0
var _state := 1.0
var _target := 1.0
var _timer := 0.0


func _process(delta: float) -> void:
	_t += delta
	if mat == null:
		return
	if flicker:
		_timer -= delta
		if _timer <= 0.0:
			var roll := randf()
			if roll < 0.55:
				_target = randf_range(0.7, 1.0)
				_timer = randf_range(0.2, 1.4)
			elif roll < 0.8:
				_target = randf_range(0.1, 0.35)
				_timer = randf_range(0.1, 0.5)
			else:
				_target = 0.0
				_timer = randf_range(0.5, 1.8)
		_state = lerpf(_state, _target, 1.0 - exp(-delta * 8.0))
		mat.emission_energy_multiplier = _state
	else:
		mat.emission_energy_multiplier = 0.85 + 0.15 * sin(_t * 1.15)
