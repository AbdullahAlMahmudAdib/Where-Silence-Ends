extends SceneTree
## 花瓶投掷事件验证（headless）：A 正常事件 / B 空间 / C 状态防重复 / D 单实例性能。
## 用探针音频验证声音管道；完整风暴流程由父事件链保证（此处手动触发佛影消失信号加速）。
## 运行：godot --headless --path <project> --script res://tools/vase_throw_test.gd

func _make_probe(dur: float = 0.8) -> AudioStreamWAV:
	var n := int(22050 * dur)
	var data := PackedByteArray()
	data.resize(n * 2)
	for i in n:
		var s := int(2000.0 * sin(TAU * 90.0 * i / 22050.0))
		data.encode_s16(i * 2, s)
	var w := AudioStreamWAV.new()
	w.format = AudioStreamWAV.FORMAT_16_BITS
	w.mix_rate = 22050
	w.stereo = false
	w.data = data
	return w

func _initialize() -> void:
	var main: Node = (load("res://main.tscn") as PackedScene).instantiate()
	get_root().add_child(main)
	await create_timer(1.0, true).timeout
	main.ui._start_game()
	var player: Node3D = main.player
	var whisper: Node = main.father_whisper
	var vt: Node = main.vase_throw
	# 探针音频（测试管道；正式资源由 @export 提供）
	whisper.daughter_whisper_stream = _make_probe(0.8)
	vt.whoosh_stream = _make_probe(0.5)
	vt.impact_stream = _make_probe(0.9)

	# 玩家到道路区段（投掷/落点基准）
	player.global_position = Vector3(0.3, 0.1, 25.0)
	main.storm.set("state", 2)

	# ---- 测试 A：触发事件链（佛影消失 → 女孩童声 → 投掷 → 碎裂）----
	var t0 := Time.get_ticks_msec() / 1000.0
	whisper._on_reveal_finished()
	var t := 0.0
	while t < 8.0:
		if bool(vt.get("vase_shattered")):
			break
		await create_timer(0.05, true).timeout
		t += 0.05
	var t1 := Time.get_ticks_msec() / 1000.0
	print("THROW A: 事件链总耗时=%.2fs（女孩童声0.8+延迟0.7~1.1+飞行0.65≈2.4s）" % (t1 - t0))
	if not bool(vt.get("vase_shattered")):
		print("THROW FAIL A: 未碎裂")
		quit(1)
		return
	var ap: AnimationPlayer = null
	for c in vt.find_children("*", "AnimationPlayer", true, false):
		ap = c as AnimationPlayer
		break
	print("THROW A: 碎裂动画 is_playing=%s 当前=%s" % [str(ap.is_playing()), ap.current_animation])
	if ap == null or not ap.is_playing():
		print("THROW FAIL A: 碎裂动画未播放")
		quit(1)
		return
	# 落点检查
	var impact: Vector3 = vt.get("_impact_pos")
	print("THROW A: 落点=%s（应 y=0.16 路面、z=玩家前方 3.5）" % impact)
	if absf(impact.y - 0.16) > 0.05 or absf(impact.z - (25.0 - 3.5)) > 0.5:
		print("THROW FAIL A: 落点偏移")
		quit(1)
		return

	# ---- 测试 B：飞行中不穿玩家/相机 ----
	var flight: Node3D = vt.get("_flight_root")
	var min_dist := 99.0
	var cam: Camera3D = player.get("camera") as Camera3D
	for i in 30:
		await process_frame
		if flight != null:
			min_dist = minf(min_dist, flight.global_position.distance_to(player.global_position))
			min_dist = minf(min_dist, flight.global_position.distance_to(cam.global_position))
	print("THROW B: 飞行中距玩家/相机最小距离=%.2fm（应>1m 不穿模）" % min_dist)
	if min_dist < 1.0:
		print("THROW FAIL B: 花瓶穿过玩家/相机")
		quit(1)
		return

	# 等碎裂动画播完
	while ap.is_playing():
		await process_frame
	print("THROW B: 碎片动画播放完成，未循环")

	# ---- 测试 C：状态防重复 ----
	var before_shattered: bool = vt.get("vase_shattered")
	vt._on_whisper_finished()   # 再次发 finished
	await create_timer(2.5, true).timeout
	var in_flight: bool = vt.get("vase_in_flight")
	print("THROW C: 重复触发后 in_flight=%s shattered=%s（应 false/true 不重复）" % [str(in_flight), str(vt.get("vase_shattered"))])
	if in_flight:
		print("THROW FAIL C: 重复投掷")
		quit(1)
		return
	# 暂停恢复
	paused = true
	await create_timer(1.0, true).timeout
	paused = false
	await create_timer(1.0, true).timeout
	print("THROW C: 暂停恢复后 shattered=%s（应 true 不重复）" % str(vt.get("vase_shattered")))

	# ---- 测试 D：单实例 ----
	var shard_roots := 0
	for c in vt.find_children("*", "MeshInstance3D", true, false):
		if c.name.begins_with("Shard"):
			shard_roots += 1
	print("THROW D: 碎片 MeshInstance=%d（应 33，单实例无重复加载）" % shard_roots)
	if shard_roots != 33:
		print("THROW FAIL D: 碎片数量异常")
		quit(1)
		return
	print("THROW TEST: ALL PASS")
	quit(0)
