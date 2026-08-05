class_name WindowGlow
extends Node3D
## 窗户暖光：正常窗呼吸式微闪，特殊窗偶尔熄灭又亮起。
## steady_level ≥ 0 时锁定为该亮度（不闪不呼吸）——最终阶段"房屋灯光亮起"。
## lit=false（全巷断电黑窗）：无论 steady_level/呼吸/闪烁一律强制变黑——emission
## 归零 + 反照率压成不透明纯黑（材质是 UNSHADED，emission 归零后 albedo 仍直接
## 可见，只关 emission 窗户依旧发黄，必须连 albedo 一起压黑才真正"黑窗"）。
## lit=true（敲门后仅红灯笼户恢复）：回到 steady_level/呼吸/闪烁原状态。

var mat: StandardMaterial3D
var flicker := false
var steady_level := -1.0
var lit := true                    # 断电黑窗开关：统一 set_lit 驱动（false=强制黑窗）
var base_albedo := Color(1.0, 0.72, 0.42, 0.95)   # 亮窗反照率（建房时按实际捕获，恢复用）
var _t := 0.0
var _state := 1.0
var _target := 1.0
var _timer := 0.0


## 统一亮/灭入口（全巷断电 set_village_power / 敲门后 _lights_on 都用它）：
## 灭=强制黑窗（emission 归零 + albedo 不透明纯黑，不留"透明洞"）；
## 亮=恢复 base_albedo，亮度回到当前 steady_level/呼吸/闪烁模式。
func set_lit(v: bool) -> void:
	lit = v
	if mat == null:
		return
	if v:
		mat.albedo_color = base_albedo
	else:
		mat.emission_energy_multiplier = 0.0
		mat.albedo_color = Color(0.0, 0.0, 0.0, 1.0)


func _process(delta: float) -> void:
	_t += delta
	if mat == null:
		return
	if not lit:
		# 黑窗：帧级幂等拉黑（即使被其他系统改回也立即恢复黑窗）
		mat.emission_energy_multiplier = 0.0
		mat.albedo_color = Color(0.0, 0.0, 0.0, 1.0)
		return
	if mat.albedo_color != base_albedo:
		mat.albedo_color = base_albedo   # 恢复被拉黑改掉的反照率
	if steady_level >= 0.0:
		mat.emission_energy_multiplier = steady_level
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
