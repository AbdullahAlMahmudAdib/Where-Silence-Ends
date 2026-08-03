extends SceneTree
## 玩家真实射线诊断：完整复现玩家 ray 条件（挂在 head 下、exclude_parent、mask=3、
## 玩家 capsule 碰撞体、从体内发射），站在钥匙南北两侧各距离各低头角度，
## 打印玩家 ray 命中物，并与 direct space state 射线对照。
## 运行：godot --headless --path <project> --script res://tools/key_player_ray_diag.gd

func _probe(dur: float = 0.3) -> AudioStreamWAV:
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
	whisper.daughter_whisper_stream = _probe()
	vt.whoosh_stream = _probe()
	vt.impact_stream = _probe()
	player.global_position = Vector3(0.3, 0.1, 25.0)
	main.storm.set("state", 2)
	player_scene = player

	# ---- 事件链：纸条 → 木棍 ----
	whisper._on_reveal_finished()
	var t_wait := 0.0
	while t_wait < 8.0:
		if vt.get("_letter_paper") != null and bool(vt.get("letter_available")):
			break
		await create_timer(0.05, true).timeout
		t_wait += 0.05
	var paper: Node3D = vt.get("_letter_paper")
	paper.interact()
	await create_timer(0.5, true).timeout
	var ui: Control = vt.get("_letter_ui")
	ui.close()
	await create_timer(0.5, true).timeout
	var stick: Node3D = vt.get("_stick_pickup")
	stick.interact()
	await create_timer(0.3, true).timeout

	# ---- 敲树 → 等钥匙落地 ----
	var tke: Node3D = vt.get("_tree_key")
	var leaf_point: Node3D = tke.get("_interact_point")
	leaf_point.interact()
	var t_drop := 0.0
	while t_drop < 3.0:
		if bool(tke.get("key_dropped")):
			break
		await create_timer(0.05, true).timeout
		t_drop += 0.05
	var key: Node3D = tke.get("_key")
	var kp: Vector3 = key.global_position
	var head: Node3D = player.get("head")
	var p_ray: RayCast3D = player.get("ray")
	var col := _find_col(key)
	var cap: CapsuleShape3D = (_find_col(player).shape as CapsuleShape3D)
	print("PRAY: 钥匙 pos=%s key_ready=%s visible=%s 盒=pos%s size=%s" % [
		kp, str(key.get("key_ready")), str(key.visible),
		col.position if col else "无", col.shape.size if col else "无"])
	print("PRAY: 玩家 ray mask=%d target=%s exclude_parent=%s enabled=%s" % [
		p_ray.collision_mask, p_ray.target_position, str(p_ray.exclude_parent), str(p_ray.enabled)])
	print("PRAY: 玩家 capsule r=%.2f h=%.2f 顶=%f（眼 1.62 在体内=%s）" % [
		cap.radius, cap.height, 0.88 + cap.height * 0.5, str(1.62 < 0.88 + cap.height * 0.5)])

	var angles := [25.0, 35.0, 45.0, 55.0]

	# ---- 北侧（玩家来路）：站在 kp.z+dist，朝 -z 低头 ----
	for dist in [1.0, 1.5, 2.0, 2.5]:
		for ang in angles:
			player.rotation = Vector3.ZERO
			player.global_position = Vector3(kp.x, 0.25, kp.z + dist)
			await _settle()
			head.rotation.x = -deg_to_rad(ang)
			await process_frame
			p_ray.force_raycast_update()
			var hit = p_ray.get_collider()
			var dhit := _direct_compare(p_ray)
			print("PRAY: 北 dist=%.1f %d° 玩家y=%.2f 玩家ray=%s 对照=%s" % [dist, int(ang), player.global_position.y, _desc(hit), _desc(dhit)])

	# ---- 南侧：站在 kp.z-dist，朝 +z 低头 ----
	for dist in [1.0, 1.5, 2.0]:
		for ang in angles:
			player.rotation = Vector3(0, deg_to_rad(180.0), 0)
			player.global_position = Vector3(kp.x, 0.25, kp.z - dist)
			await _settle()
			head.rotation.x = -deg_to_rad(ang)
			await process_frame
			p_ray.force_raycast_update()
			var hit = p_ray.get_collider()
			var dhit := _direct_compare(p_ray)
			print("PRAY: 南 dist=%.1f %d° 玩家y=%.2f 玩家ray=%s 对照=%s" % [dist, int(ang), player.global_position.y, _desc(hit), _desc(dhit)])

	quit(0)


## 等玩家落地（物理帧）
func _settle() -> void:
	for i in 14:
		await physics_frame


## 从玩家 ray 起点沿其方向做 direct space state 射线（mask 全开，含玩家身体）
func _direct_compare(p_ray: RayCast3D) -> Object:
	var from: Vector3 = p_ray.global_position
	var to: Vector3 = from + p_ray.global_transform.basis * Vector3(0, 0, -3.2)
	var q := PhysicsRayQueryParameters3D.create(from, to)
	var dhit = player_scene.get_world_3d().direct_space_state.intersect_ray(q)
	return dhit.get("collider") if dhit else null


var player_scene: Node3D = null   # 引用 main.player 供 _direct_compare 用


func _find_col(node: Node) -> CollisionShape3D:
	for c in node.get_children():
		if c is CollisionShape3D:
			return c
	return null


func _desc(o: Object) -> String:
	if o == null:
		return "无"
	return "%s(组=%s)" % [o.name, str((o as Node).get_groups())]
