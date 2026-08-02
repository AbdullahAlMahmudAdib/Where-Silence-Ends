class_name StormHaze
extends Node
## 暴雨空气层：复用现有雾系统做轻微渐变——暴雨中远处树林与房屋轮廓被雨幕柔化，
## 但绝不把雾提到看不清道路的程度；只改参数，不创建任何 FogVolume。

var _env: Environment
var _fog_density_base := 0.006
var _fog_height_base := 0.016
var _fog_light_base := Color(0.05, 0.07, 0.11)
var _fog_light_energy_base := 0.6
var _target := 0.0
var _level := 0.0


func setup(env: Environment) -> void:
	_env = env
	if env != null:
		_fog_density_base = env.fog_density
		_fog_height_base = env.fog_height_density
		_fog_light_base = env.fog_light_color
		_fog_light_energy_base = env.fog_light_energy


## 目标强度 0..1（雨势 + 阵风的组合，由 RainVisual_v2 传入）
func set_target(v: float) -> void:
	_target = v


func _process(delta: float) -> void:
	if _env == null:
		return
	_level = lerpf(_level, _target, 1.0 - exp(-delta * 1.2))   # 平滑渐变，无跳变
	if _level < 0.001:
		return
	# 轻微提升雾密度与高度雾：远处柔化，近处道路仍清晰
	_env.fog_density = lerpf(_fog_density_base, 0.011, _level)
	_env.fog_height_density = lerpf(_fog_height_base, 0.022, _level)
	# 蓝灰色空气散射（轻微）
	_env.fog_light_color = _fog_light_base.lerp(Color(0.1, 0.115, 0.155), _level)
	_env.fog_light_energy = lerpf(_fog_light_energy_base, 0.78, _level)
