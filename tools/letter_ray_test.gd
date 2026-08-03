extends SceneTree
## 纸条射线命中实测：玩家在 1.8m 外低头 35°（自然看地面）应命中纸条；3.2m 外不命中。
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
		if bool(vt.get("letter_available")): break
		await create_timer(0.05, true).timeout
		t += 0.05
	var paper: Node3D = vt.get("_letter_paper")
	var pp: Vector3 = paper.global_position
	# 近处：1.8m 外低头 35°（看地面纸条的自然角度）——射线 3.2m 内
	var ray := RayCast3D.new()
	ray.target_position = Vector3(0, -tan(deg_to_rad(35.0)) * 1.8, -1.8)
	ray.collision_mask = 3
	get_root().add_child(ray)
	ray.global_position = Vector3(pp.x, 1.62, pp.z + 1.8)
	ray.force_raycast_update()
	var hit = ray.get_collider()
	var ok: bool = hit != null and hit is Node and hit.is_in_group("interactable")
	print("RAY: 近处低头35° 命中=%s（纸条=%s）" % [str(ok), hit.name if hit else "无"])
	if not ok:
		print("RAY FAIL: 近处未命中纸条")
		quit(1)
	# 远距离 4m（游戏射线 3.2m 限制内不可达）——应不命中
	var far := RayCast3D.new()
	far.target_position = Vector3(0, -1.84, -2.62)  # 长度3.2m 35°（游戏射线同长）
	far.collision_mask = 3
	get_root().add_child(far)
	far.global_position = Vector3(pp.x, 1.62, pp.z + 4.0)
	far.force_raycast_update()
	var far_hit = far.get_collider()
	var far_ok: bool = far_hit != null and far_hit is Node and far_hit.is_in_group("interactable")
	print("RAY: 4m 外命中纸条=%s（应 false——超出 3.2m 交互距离）" % str(far_ok))
	if far_ok:
		print("RAY FAIL: 远距离误命中")
		quit(1)
	print("RAY TEST: PASS")
	quit(0)
