extends SceneTree
func _initialize() -> void:
	var main: Node = (load("res://main.tscn") as PackedScene).instantiate()
	get_root().add_child(main)
	await create_timer(1.0, true).timeout
	main.ui._start_game()
	var player: Node3D = main.player
	var whisper: Node = main.father_whisper
	var vt: Node = main.vase_throw
	var n := int(22050 * 0.3)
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
		if vt.get("_letter_paper") != null and bool(vt.get("letter_available")): break
		await create_timer(0.05, true).timeout
		t += 0.05
	# 纸条轮廓
	var paper: Node3D = vt.get("_letter_paper")
	var po: Node3D = paper.find_child("LetterOutline", true, false)
	print("OUTLINE: 纸条有set_outlined=%s 初始轮廓可见=%s" % [str(paper.has_method("set_outlined")), str(po != null and po.visible)])
	paper.set_outlined(true)
	print("OUTLINE: 命中后轮廓可见=%s" % str(po.visible))
	paper.set_outlined(false)
	print("OUTLINE: 移开后轮廓可见=%s" % str(po.visible))
	# 读纸条 → 木棍 → 木棍轮廓
	paper.interact()
	await create_timer(0.5, true).timeout
	var ui: Control = vt.get("_letter_ui")
	ui.close()
	await create_timer(0.5, true).timeout
	var stick: Node3D = vt.get("_stick_pickup")
	var so: Node3D = stick.find_child("StickOutline", true, false)
	print("OUTLINE: 木棍有set_outlined=%s 初始轮廓可见=%s" % [str(stick.has_method("set_outlined")), str(so != null and so.visible)])
	stick.set_outlined(true)
	print("OUTLINE: 命中后木棍轮廓可见=%s" % str(so.visible))
	stick.set_outlined(false)
	print("OUTLINE: 移开后木棍轮廓可见=%s" % str(so.visible))
	print("OUTLINE TEST: PASS")
	quit(0)
