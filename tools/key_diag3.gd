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
	await create_timer(2.0, true).timeout
	var key: Node3D = tke.get("_key")
	var kp: Vector3 = key.global_position
	var knames: Array = []; for c in key.get_children(): knames.append(c.name); print("D3: 钥匙节点名=%s 位置=%s 子节点=%s" % [key.name, kp, str(knames)])
	var ray := RayCast3D.new()
	ray.target_position = Vector3(0, -tan(deg_to_rad(45.0)) * 1.5, -1.5)
	ray.collision_mask = 3
	get_root().add_child(ray)
	ray.global_position = Vector3(kp.x, 1.62, kp.z + 1.5)
	ray.force_raycast_update()
	var hit = ray.get_collider()
	print("D3: 45°1.5m 命中=%s is_key=%s interactable=%s parent=%s" % [
		hit.name if hit else "无", str(hit == key),
		str(hit.is_in_group("interactable")) if hit else "无",
		hit.get_parent().name if hit and hit.get_parent() else "无"])
	# 无遮挡直接对准盒中心
	var ray2 := RayCast3D.new()
	ray2.target_position = Vector3(0, -0.9, -1.2)
	ray2.collision_mask = 3
	get_root().add_child(ray2)
	ray2.global_position = Vector3(kp.x, 1.62, kp.z + 1.2)
	ray2.force_raycast_update()
	var hit2 = ray2.get_collider()
	print("D3: 修正角度 命中=%s is_key=%s" % [hit2.name if hit2 else "无", str(hit2 == key)])
	quit(0)
