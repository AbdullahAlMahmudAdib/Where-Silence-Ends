extends SceneTree
func _initialize() -> void:
	var main: Node = (load("res://main.tscn") as PackedScene).instantiate()
	get_root().add_child(main)
	await create_timer(1.0, true).timeout
	main.ui._start_game()
	var player: Node3D = main.player
	var whisper: Node = main.father_whisper
	var vt: Node = main.vase_throw
	var n := int(22050 * 0.4)
	var data := PackedByteArray(); data.resize(n * 2)
	for i in n: data.encode_s16(i * 2, int(1500.0 * sin(TAU * 90.0 * i / 22050.0)))
	var w := AudioStreamWAV.new(); w.format = AudioStreamWAV.FORMAT_16_BITS; w.mix_rate = 22050; w.stereo = false; w.data = data
	whisper.daughter_whisper_stream = w
	vt.whoosh_stream = w
	vt.impact_stream = w
	player.global_position = Vector3(0.3, 0.1, 25.0)
	main.storm.set("state", 2)
	whisper._on_reveal_finished()
	var t := 0.0
	while t < 8.0:
		if bool(vt.get("blood_reveal_started")): break
		await create_timer(0.05, true).timeout
		t += 0.05
	var broot: Node3D = vt.get("_blood_root")
	for c in broot.get_children():
		var nrm: Vector3 = c.global_transform.basis.y
		print("ORIENT: %s 法线=%s（应≈+Y 水平）" % [c.name, nrm])
	# 流痕长轴（局部 +x → 世界）
	var ra: Node3D = broot.get_node("BloodRunnelA")
	var axis: Vector3 = ra.global_transform.basis.x
	print("ORIENT: BloodRunnelA 长轴=%s（应≈-Z 沿道路）" % axis)
	quit(0)
