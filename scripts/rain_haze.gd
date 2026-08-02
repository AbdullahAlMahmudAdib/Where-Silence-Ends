class_name StormHaze
extends Node
## 远景雨幕：复用现有雾系统做轻微渐变——暴雨中 20 米外轮廓柔化、远景对比度轻微下降，
## 但绝不把雾提到看不清道路与红灯笼屋的程度；只改参数，不创建任何 FogVolume。
## 遮蔽强度随距离自然增加（指数雾）；闪电时短暂增强，结束后平滑恢复。

var _env: Environment
var _fog_density_base := 0.006
var _fog_height_base := 0.016
var _fog_light_base := Color(0.05, 0.07, 0.11)
var _fog_light_energy_base := 0.6
var _target := 0.0
var _flash := 0.0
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


## 当前闪电强度（0..1+，由 RainVisual_v2 传入，用于短暂增强雨幕）
func set_flash(v: float) -> void:
	_flash = v


func _process(delta: float) -> void:
	if _env == null:
		return
	# 平滑渐变（时间常数约 1s，满足暴雨 0.5~1.5s 内增强）；闪电短暂加成后自动回落
	var lvl := clampf(_target + minf(_flash, 1.0) * 0.25, 0.0, 1.0)
	_level = lerpf(_level, lvl, 1.0 - exp(-delta * 1.2))
	if _level < 0.001:
		return
	# 轻微提升雾密度与高度雾：远处柔化、轮廓变软，近处道路与红灯笼仍清晰
	_env.fog_density = lerpf(_fog_density_base, 0.013, _level)
	_env.fog_height_density = lerpf(_fog_height_base, 0.026, _level)
	# 蓝灰色空气散射（轻微），不改月光基础色调与夜景风格
	_env.fog_light_color = _fog_light_base.lerp(Color(0.115, 0.13, 0.175), _level)
	_env.fog_light_energy = lerpf(_fog_light_energy_base, 0.85, _level)
