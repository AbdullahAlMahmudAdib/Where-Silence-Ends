extends SceneTree
## 验证：钥匙掉落后的 rotation 与碰撞盒世界 AABB；rotation=2.4 时射线是否从盒顶飞过。

func _initialize() -> void:
	var main: Node = (load("res://main.tscn") as PackedScene).instantiate()
	get_root().add_child(main)
	await create_timer(0.8, true).timeout
	var hits: Dictionary = {}
	for rot_z in [0.0, 2.4]:
		var k: Node = (load("res://scripts/key_pickup.gd") as GDScript).new()
		k.name = "KeyPickup"
		get_root().add_child(k)
		k.global_position = Vector3(-2.0, 0.21, 59.4)
		k.rotation = Vector3(0, 0, rot_z)
		k.set("key_ready", true)
		await process_frame
		var aabb = k.get_node("CollisionShape3D").get_global_aabb() if k.get_node_or_null("CollisionShape3D") else null
		print("ROT: z=%.1f 盒AABB=%s 盒顶=%s" % [rot_z, str(aabb), str(aabb.end.y if aabb else "?")])
		var ray := RayCast3D.new()
		ray.target_position = Vector3(0, -tan(deg_to_rad(35.0)) * 1.5, -1.5)
		ray.collision_mask = 3
		get_root().add_child(ray)
		ray.global_position = Vector3(-2.0, 1.62, 60.9)
		ray.force_raycast_update()
		var hit = ray.get_collider()
		print("ROT: z=%.1f 35°1.5m 命中=%s" % [rot_z, str(hit == k)])
		hits[rot_z] = (hit == k)
		ray.queue_free()
		for ch in get_root().get_children():
			if ch != main:
				ch.queue_free()
		await create_timer(0.1, true).timeout
	# 断言（Phase 4 强化）：平放必须命中、翻转 2.4 必须从盒顶飞过（不命中）
	if hits.get(0.0) != true or hits.get(2.4) != false:
		print("ROT FAIL: 命中模式不符 hits=%s（应 0.0=true, 2.4=false）" % str(hits))
		quit(1)
		return
	print("ROT PASS")
	quit(0)
