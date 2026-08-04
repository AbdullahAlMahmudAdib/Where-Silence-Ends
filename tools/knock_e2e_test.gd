extends SceneTree
## 敲门声端到端验证（headless）：风暴进行中敲门 →
## A KnockAudioPlayer 存在且 playing、参数（0dB/unit 2/max 15）/
## B 声源贴近真门（距交互区 <0.3m）/
## C 敲门期间道路雨击（高频雨声）压降 ≥1dB，1.6s 后恢复原公式/
## D 三次敲击节奏落在单条 0.9s 音频内（t=0/0.35/0.80，无截断）/
## E 雨天音量下音频资源非空（door_knock_three 长度 0.9s，可闻频段非零）。
## 运行：godot --headless --path <project> --script res://tools/knock_e2e_test.gd

var main: Node

func _make_probe(dur: float = 0.8) -> AudioStreamWAV:
	var n := int(22050 * dur)
	var data := PackedByteArray()
	data.resize(n * 2)
	for i in n:
		data.encode_s16(i * 2, int(2000.0 * sin(TAU * 90.0 * i / 22050.0)))
	var w := AudioStreamWAV.new()
	w.format = AudioStreamWAV.FORMAT_16_BITS
	w.mix_rate = 22050
	w.data = data
	return w

func _initialize() -> void:
	main = (load("res://main.tscn") as PackedScene).instantiate()
	root.add_child(main)
	await create_timer(1.0, true).timeout
	main.ui._start_game()
	var world: Node = main.world
	var gr: Node = main.girl_reveal
	var storm: Node = main.storm
	var area: Node3D = world.special_door_interact_area as Node3D
	main.vase_throw.set("courtyard_gate_opened", true)
	main.vase_throw.courtyard_gate_opened_signal.emit()
	gr.dialogue_line1_stream = _make_probe(0.8)
	gr.dialogue_line2_stream = _make_probe(0.8)
	gr.dialogue_line3_stream = _make_probe(0.8)
	# 直接进入风暴活跃态：雨势拉满（与真实 T=2.15s 后一致）
	storm.set("state", 2)
	storm.set("_rain_level", 1.0)
	await create_timer(0.3, true).timeout
	# 玩家在真门口（院内，敲门位置）
	var player: Node3D = main.player
	player.global_position = (world.special_door as Node3D).global_position + Vector3(-1.8, 0.1, 0)
	# 记录敲门前的道路雨击音量
	var rain_road: AudioStreamPlayer3D = storm.get("_rain_road")
	var vol_before: float = rain_road.volume_db
	area.interact()
	# ---- A/B：敲门播放器参数与位置 ----
	var t := 0.0
	while t < 1.5:
		if gr.get_node_or_null("KnockAudioPlayer") != null:
			break
		await create_timer(0.05, true).timeout
		t += 0.05
	var kp: AudioStreamPlayer3D = gr.get_node_or_null("KnockAudioPlayer") as AudioStreamPlayer3D
	if kp == null:
		print("KNOCK FAIL A: KnockAudioPlayer 未创建")
		quit(1)
		return
	var pos_ok: bool = kp.global_position.distance_to(area.global_position) < 0.3
	print("KNOCK A: 播放中=%s vol=%.1fdB unit=%.1f max=%.1f bus=%s 声源距交互区=%.2fm（应<0.3 贴近真门）" % [
		str(kp.playing), kp.volume_db, kp.unit_size, kp.max_distance, kp.bus, kp.global_position.distance_to(area.global_position)])
	if not kp.playing or kp.volume_db != 0.0 or kp.unit_size != 2.0 or kp.max_distance != 15.0 or not pos_ok:
		print("KNOCK FAIL A/B: 播放器参数或位置错误")
		quit(1)
		return
	# ---- C：敲门期间道路雨击压降，1.6s 后恢复 ----
	var duck_min := 999.0
	var t2 := 0.0
	while t2 < 2.5:
		duck_min = minf(duck_min, rain_road.volume_db - vol_before)
		await create_timer(0.05, true).timeout
		t2 += 0.05
	var duck_ok: bool = duck_min <= -1.0 and duck_min > -3.0
	var restored: bool = absf(rain_road.volume_db - vol_before) < 0.01
	print("KNOCK C: 雨击最大压降=%.2fdB（应 1~2dB） 2.5s 后恢复原音量=%s（vol=%.2f vs 前 %.2f）" % [duck_min, str(restored), rain_road.volume_db, vol_before])
	if not duck_ok or not restored:
		print("KNOCK FAIL C: 雨声压降/恢复不符合要求")
		quit(1)
		return
	# ---- D/E：音频内容（三次敲击节奏 + 可闻频段） ----
	var AudioSynthScript := preload("res://scripts/audio_synth.gd")
	var wav: AudioStreamWAV = AudioSynthScript.door_knock_three()
	var dlen: float = wav.get_length()
	var bytes: PackedByteArray = wav.data
	var sr := wav.mix_rate
	var n := bytes.size() / 2
	var all := PackedFloat32Array()
	all.resize(n)
	for i in n:
		all[i] = bytes.decode_s16(i * 2) / 32767.0
	# 三处敲击峰值（t=0 / 0.35 / 0.80 ±0.12s 窗口）
	var peaks: Array = []
	for k in [0.0, 0.35, 0.8]:
		var i0 := int(k * sr)
		var i1: int = mini(i0 + int(0.12 * sr), n)
		var pk := 0.0
		for i in range(i0, i1):
			pk = maxf(pk, absf(all[i]))
		peaks.append(pk)
	# 可闻频段（150-4000Hz）RMS：低通差分法
	var lhi: PackedFloat32Array = AudioSynthScript.lowpass(all.duplicate(), 4000.0)
	var llo: PackedFloat32Array = AudioSynthScript.lowpass(all.duplicate(), 150.0)
	var audible := 0.0
	for i in n:
		var v: float = lhi[i] - llo[i]
		audible += v * v
	audible = sqrt(audible / n)
	var audible_ok: bool = audible > 0.04
	print("KNOCK D: 三次敲击峰值=%.2f/%.2f/%.2f（应都在 0.15 以上） 音频长=%.2fs（单条含三击，无截断）" % [peaks[0], peaks[1], peaks[2], dlen])
	print("KNOCK E: 可闻频段(150-4000Hz) rms=%.3f（应>0.04，暴雨中可听）" % audible)
	if peaks[0] < 0.15 or peaks[1] < 0.15 or peaks[2] < 0.15 or dlen < 0.8 or not audible_ok:
		print("KNOCK FAIL D/E: 三次敲击或可闻频段不足")
		quit(1)
		return
	print("KNOCK E2E TEST: ALL PASS")
	quit(0)
