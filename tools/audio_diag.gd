extends SceneTree
## 临时音频诊断（验证后删除）：雷声播放时总线峰值、监听器位置、3D vs 2D 播放对比

var main: Node
var storm: Node

func _initialize() -> void:
	main = (load("res://main.tscn") as PackedScene).instantiate()
	root.add_child(main)
	_run()

func _sample_peak(bus: String, seconds: float) -> float:
	var idx := AudioServer.get_bus_index(bus)
	var peak := -999.0
	for k in int(seconds * 60.0):
		peak = maxf(peak, AudioServer.get_bus_peak_volume_left_db(idx, 0))
		peak = maxf(peak, AudioServer.get_bus_peak_volume_right_db(idx, 0))
		await create_timer(1.0 / 60.0, true).timeout
	return peak

func _run() -> void:
	await create_timer(1.0, true).timeout
	main.ui._start_game()
	storm = main.storm
	main.player.global_position = Vector3(0, 0.1, 40.0)

	# 1) 等第一声雷：冲击段(0-1.5s)与滚雷持续段(1.5-4.5s)分别测总线电平，对比雨墙
	var t := 0.0
	var got := false
	while t < 40.0:
		if int(storm.stats["thunders"]) >= 1:
			var impact: float = await _sample_peak("Effects", 1.5)     # 冲击
			var roll: float = await _sample_peak("Effects", 3.0)       # 滚雷持续段
			var pamb: float = await _sample_peak("Ambient", 0.5)       # 雨墙
			print("STORM_THUNDER: impact=%.1fdB roll=%.1fdB rainwall=%.1fdB (roll-rain=%.1f)" % [impact, roll, pamb, roll - pamb])
			got = true
			break
		await create_timer(0.1, true).timeout
		t += 0.1
	if not got:
		print("NO_THUNDER_IN_40S")

	# 2) 手动 2D 雷（验证 WAV 内容与总线本身）
	var p2 := AudioStreamPlayer2D.new()
	p2.bus = "Effects"
	p2.stream = await AudioSynth.thunder_strike()
	p2.volume_db = 0.0
	root.add_child(p2)
	p2.play()
	var pk2: float = await _sample_peak("Effects", 2.5)
	print("MANUAL_2D: PEAK Effects=%.1fdB" % pk2)

	# 3) 手动 3D 雷在玩家脚下（验证 3D 定位通路）
	var p3 := AudioStreamPlayer3D.new()
	p3.bus = "Effects"
	p3.stream = await AudioSynth.thunder_strike()
	p3.volume_db = 0.0
	p3.unit_size = 50.0
	root.add_child(p3)
	p3.global_position = main.player.global_position + Vector3(0, 2, 0)
	p3.play()
	var pk3: float = await _sample_peak("Effects", 2.5)
	print("MANUAL_3D_AT_PLAYER: PEAK Effects=%.1fdB" % pk3)

	# 4) 总线音量
	print("MASTER=%.1fdB Effects=%.1fdB Ambient=%.1fdB" % [
		AudioServer.get_bus_volume_db(AudioServer.get_bus_index("Master")),
		AudioServer.get_bus_volume_db(AudioServer.get_bus_index("Effects")),
		AudioServer.get_bus_volume_db(AudioServer.get_bus_index("Ambient"))])
	quit(0)
