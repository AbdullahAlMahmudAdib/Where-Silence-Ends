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
	var t0 := 0.0
	while t0 < 8.0:
		if vt.get("_letter_paper") != null and bool(vt.get("letter_available")): break
		await create_timer(0.05, true).timeout
		t0 += 0.05
	var paper: Node3D = vt.get("_letter_paper")
	paper.interact()
	await create_timer(0.5, true).timeout
	var ui: Control = vt.get("_letter_ui")
	ui.close()
	await create_timer(0.5, true).timeout
	var stick: Node3D = vt.get("_stick_pickup")
	stick.interact()
	await create_timer(0.3, true).timeout
	var tke: Node3D = vt.get("_tree_key")
	var leaf_point: Node3D = tke.get("_interact_point")
	leaf_point.interact()
	await create_timer(2.0, true).timeout   # 等钥匙落地
	var key: Node3D = tke.get("_key")
	var kp: Vector3 = key.global_position
	print("DIAG: 钥匙位置=%s 碰撞形状=%s" % [kp, key.get_node("CollisionShape3D").shape.size if key.get_node_or_null("CollisionShape3D") else "无"])
	# 多角度射线测试
	for angle in [25.0, 35.0, 45.0, 55.0]:
		for dist in [1.0, 1.5, 2.0]:
			var ray := RayCast3D.new()
			ray.target_position = Vector3(0, -tan(deg_to_rad(angle)) * dist, -dist)
			ray.collision_mask = 3
			get_root().add_child(ray)
			ray.global_position = Vector3(kp.x, 1.62, kp.z + dist)
			ray.force_raycast_update()
			var hit = ray.get_collider()
			print("DIAG: %d° %dm -> %s" % [int(angle), dist, hit.name if hit else "无"])
	quit(0)
