class_name LightFlicker
extends OmniLight3D
## 路灯灯光脚本：
## - 正常灯：微弱的呼吸式明灭（老旧灯具）
## - 坏灯：抽搐式明灭 + 交流嗡鸣随亮度变化
## - 支持 flicker_boost() 被环境事件远程触发

@export var broken := false
@export var hum_player: AudioStreamPlayer3D

var _base_energy := 1.0
var _t := 0.0
var _state := 1.0
var _state_target := 1.0
var _state_timer := 0.0
var _boost := 0.0
var _hum_vol := -80.0
var _blackout := false
var _blackout_t := 0.0
var _off := false
var pool_node: MeshInstance3D   # 地面光池（断电时一并熄灭）


func _ready() -> void:
	_base_energy = light_energy
	_set_energy(1.0)


## 断电事件：快速抽搐闪烁约 2.5 秒后永久熄灭（全巷路灯联动）。
## 幂等：门口闪灯同时在路灯列表与房屋子节点里（全村断电会从两条路径调用），
## 已在断电动画中时不重置计时器，保证 2.5s 后准时熄灭。
func blackout() -> void:
	if _blackout:
		return
	_blackout = true
	_blackout_t = 2.5


## 复活：断电熄灭的灯重新亮起（红灯笼户门口闪灯用；路灯永不复活）
func revive() -> void:
	_off = false
	_blackout = false
	_blackout_t = 0.0
	_set_energy(_base_energy)
	if pool_node != null:
		pool_node.visible = true


func _process(delta: float) -> void:
	_t += delta
	_boost = maxf(0.0, _boost - delta)
	if _off:
		return
	if _blackout:
		_blackout_t -= delta
		var e := 0.0
		if _blackout_t > 0.0:
			if fmod(_t, 0.16) < 0.11:
				e = _base_energy * (0.35 + 0.65 * fmod(_t * 31.0, 1.0))
		_set_energy(e)
		if _blackout_t <= 0.0:
			_off = true
			if hum_player != null:
				_apply_hum(-80.0)
			if pool_node != null:
				pool_node.visible = false
		return

	if broken:
		# 坏灯：随机状态机，偶尔整个熄灭几秒再猛地亮回
		_state_timer -= delta
		if _state_timer <= 0.0:
			var roll := randf()
			if roll < 0.6:
				_state_target = randf_range(0.75, 1.05)
				_state_timer = randf_range(0.06, 0.3)
			elif roll < 0.78:
				_state_target = randf_range(0.2, 0.45)
				_state_timer = randf_range(0.05, 0.2)
			elif roll < 0.93:
				_state_target = 0.0
				_state_timer = randf_range(0.04, 0.35)
			else:
				_state_target = 0.0
				_state_timer = randf_range(0.8, 2.4)
			if _boost > 0.0:
				_state_timer *= 0.4  # 乱闪时更快
		_state = lerpf(_state, _state_target, 1.0 - exp(-delta * 22.0))
		var e := _state * _base_energy
		if _boost > 0.0:
			e *= 0.4 + 0.6 * fmod(_t * 23.0, 1.0)  # 高频乱闪
		_set_energy(e)
		if hum_player != null:
			var hum := 0.0
			if _state > 0.6:
				hum = 1.0
			elif _state > 0.2:
				hum = 0.45
			_apply_hum(lerpf(_hum_vol, -24.0 + 10.0 * hum, 1.0 - exp(-delta * 10.0)))
	else:
		# 正常灯：极其轻微的呼吸
		var breathe := 1.0 + 0.035 * sin(_t * 1.3) + 0.02 * sin(_t * 4.7 + 1.0)
		_set_energy(_base_energy * breathe)


func _set_energy(e: float) -> void:
	light_energy = e
	# 同步灯泡发光体（material_override 与 surface override 都要处理）
	for child in get_children():
		if child is MeshInstance3D:
			var mi := child as MeshInstance3D
			var mo: Material = mi.material_override
			if mo is BaseMaterial3D:
				mo.emission_energy_multiplier = e
			for i in mi.get_surface_override_material_count():
				var m: Material = mi.get_surface_override_material(i)
				if m is BaseMaterial3D:
					m.emission_energy_multiplier = e


func _apply_hum(v: float) -> void:
	_hum_vol = v
	hum_player.volume_db = v


## 被环境事件调用：亮一阵猛闪
func flicker_boost(duration: float) -> void:
	_boost = duration
