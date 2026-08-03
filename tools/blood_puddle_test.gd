extends SceneTree
## 血泊验证（headless）：触发一次 / 位置贴地不悬浮 / 颜色暗红 / 防重复 / 完成置位。
## 运行：godot --headless --path <project> --script res://tools/blood_puddle_test.gd

func _make_probe(dur: float = 0.5) -> AudioStreamWAV:
	var n := int(22050 * dur)
	var data := PackedByteArray()
	data.resize(n * 2)
	for i in n:
		data.encode_s16(i * 2, int(1500.0 * sin(TAU * 90.0 * i / 22050.0)))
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
	whisper.father_whisper_stream = _make_probe(0.5)
	vt.whoosh_stream = _make_probe(0.4)
	vt.impact_stream = _make_probe(0.6)
	player.global_position = Vector3(0.3, 0.1, 25.0)
	main.storm.set("state", 2)

	# 触发事件链 → 碎裂 → 血泊
	whisper._on_reveal_finished()
	var t := 0.0
	while t < 8.0:
		if bool(vt.get("blood_reveal_started")):
			break
		await create_timer(0.05, true).timeout
		t += 0.05
	print("BLOOD: 碎裂后血泊启动=%s" % str(vt.get("blood_reveal_started")))
	if not bool(vt.get("blood_reveal_started")):
		print("BLOOD FAIL: 血泊未启动")
		quit(1)
		return

	# 位置：对齐落点、y 略高于路面（0.105，防 Z-fighting）
	var broot: Node3D = vt.get("_blood_root")
	var impact: Vector3 = vt.get("_impact_pos")
	print("BLOOD: 落点=%s 血泊根位置=%s" % [impact, broot.global_position])
	if absf(broot.global_position.y - (0.1 + 0.005)) > 0.01 or broot.global_position.distance_to(impact) > 0.02:
		print("BLOOD FAIL: 位置未对齐/未贴地")
		quit(1)
		return
	if not broot.visible:
		print("BLOOD FAIL: 血泊不可见")
		quit(1)
		return
	# 子节点结构
	var kids: Array = []
	for c in broot.get_children():
		kids.append(c.name)
	print("BLOOD: 节点=%s" % str(kids))
	if "BloodMain" not in kids or "BloodRunnelA" not in kids:
		print("BLOOD FAIL: 节点结构不完整")
		quit(1)
		return

	# 纹理颜色（中心像素暗红）
	var tex: Texture2D = load("res://assets/textures/blood_main.png")
	var img: Image = tex.get_image()
	var c: Color = img.get_pixel(img.get_width() / 2, img.get_height() / 2)
	print("BLOOD: 主纹理中心色=(%.2f, %.2f, %.2f, %.2f)（应暗红 R≈0.3、G/B 低）" % [c.r, c.g, c.b, c.a])
	if c.r > 0.6 or c.g > 0.2 or c.b > 0.2:
		print("BLOOD FAIL: 颜色过亮/过红")
		quit(1)
		return

	# 完成置位（4.5s 后）
	t = 0.0
	while t < 6.0:
		if bool(vt.get("blood_reveal_finished")):
			break
		await create_timer(0.1, true).timeout
		t += 0.1
	print("BLOOD: 完成后 blood_reveal_finished=%s" % str(vt.get("blood_reveal_finished")))
	if not bool(vt.get("blood_reveal_finished")):
		print("BLOOD FAIL: 未完成")
		quit(1)
		return

	# 防重复：再次触发不重复
	var before: bool = vt.get("blood_reveal_started")
	vt._on_whisper_finished()
	await create_timer(1.5, true).timeout
	var after: bool = vt.get("blood_reveal_started")
	print("BLOOD: 重复触发 started=%s（应保持 true 不重复）" % str(after))
	if not before or not after or bool(vt.get("vase_in_flight")):
		print("BLOOD FAIL: 重复触发")
		quit(1)
		return
	print("BLOOD TEST: ALL PASS")
	quit(0)
