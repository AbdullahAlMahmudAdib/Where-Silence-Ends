class_name Wind
extends Node
## 风声系统：三层噪声叠加（低频轰鸣 / 中频呼啸 / 高频嘶响）
## 叠加树叶沙沙声，用慢速正弦组合模拟阵风起落，
## 同时动画化 Ambient 总线上低通滤波的截止频率。

const BUS := "Ambient"

const AudioSynthScript := preload("res://scripts/audio_synth.gd")

var _players: Array[AudioStreamPlayer] = []
var _rustle: AudioStreamPlayer
var _whistle: AudioStreamPlayer
var _t := 0.0
var _gust := 0.4
var _gust_smooth := 0.4
var _lp: AudioEffectLowPassFilter


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS  # 暂停菜单时风声不断

	# 三层风
	var layers := [
		[AudioSynthScript.wind_low(), -15.0, 0.035],
		[AudioSynthScript.wind_mid(), -18.0, 0.027],
		[AudioSynthScript.wind_hiss(), -27.0, 0.019],
	]
	for l in layers:
		var p := AudioStreamPlayer.new()
		p.bus = BUS
		p.stream = l[0]
		p.volume_db = -80.0
		add_child(p)
		p.play()
		_players.append(p)
		p.finished.connect(_loop_restart.bind(p))

	# 树叶沙沙
	_rustle = AudioStreamPlayer.new()
	_rustle.bus = BUS
	_rustle.stream = AudioSynthScript.rustle()
	_rustle.volume_db = -80.0
	add_child(_rustle)
	_rustle.play()
	_rustle.finished.connect(_loop_restart.bind(_rustle))

	# 远处哨声（阵风时触发）
	_whistle = AudioStreamPlayer.new()
	_whistle.bus = BUS
	_whistle.stream = AudioSynthScript.whistle_gust()
	_whistle.volume_db = -34.0
	add_child(_whistle)

	var bus_idx := AudioServer.get_bus_index(BUS)
	if bus_idx >= 0:
		for i in AudioServer.get_bus_effect_count(bus_idx):
			var e := AudioServer.get_bus_effect(bus_idx, i)
			if e is AudioEffectLowPassFilter:
				_lp = e
				break
	if _lp == null:
		_lp = AudioEffectLowPassFilter.new()
		AudioServer.add_bus_effect(bus_idx, _lp)
	_lp.cutoff_hz = 700.0


## 触发一声远处哨音（阵风来的信号）
func blow_whistle() -> void:
	if _whistle != null and not _whistle.playing:
		_whistle.play()
		_whistle.volume_db = -30.0 - randf() * 6.0


func _loop_restart(p: AudioStreamPlayer) -> void:
	p.play()


func _process(delta: float) -> void:
	_t += delta

	# 阵风信号：两个慢正弦相乘，产生一阵一阵的起落
	var g1 := 0.5 + 0.5 * sin(TAU * 0.043 * _t)
	var g2 := 0.5 + 0.5 * sin(TAU * 0.011 * _t + 2.1)
	var target := 0.18 + 0.82 * g1 * g2
	_gust = lerpf(_gust, target, 1.0 - exp(-delta * 2.5))
	_gust_smooth = lerpf(_gust_smooth, _gust, 1.0 - exp(-delta * 1.2))

	# 各层音量随风起伏（高处风更大）
	var lv := [-15.0 + 13.0 * _gust, -18.0 + 11.0 * _gust, -27.0 + 10.0 * pow(_gust, 1.4)]
	for i in _players.size():
		_players[i].volume_db = lv[i]
		# 细微的音高漂移，让风声更"活"
		_players[i].pitch_scale = [1.0, 0.9 + 0.1 * sin(_t * 0.31 + i), 1.04 + 0.12 * sin(_t * 0.17 + i)][i]

	# 树叶沙沙：风越大越响
	_rustle.volume_db = -22.0 + 9.0 * _gust

	# 低通滤波随阵风打开
	if _lp != null:
		_lp.cutoff_hz = lerpf(_lp.cutoff_hz, 500.0 + 2600.0 * _gust_smooth, 1.0 - exp(-delta * 1.5))
