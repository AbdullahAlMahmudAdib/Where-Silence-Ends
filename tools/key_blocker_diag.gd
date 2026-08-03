extends SceneTree
## 钥匙遮挡物诊断：多次实例化随机世界，每次在固定落点放钥匙，
## 从北侧 1.5m 低头 35° 发射线，统计命中率；打印遮挡物（名字/位置/形状）。

func _initialize() -> void:
	for run in 4:
		var main: Node = (load("res://main.tscn") as PackedScene).instantiate()
		get_root().add_child(main)
		await create_timer(0.8, true).timeout
		var k: Node = (load("res://scripts/key_pickup.gd") as GDScript).new()
		k.name = "KeyPickup"
		get_root().add_child(k)
		k.global_position = Vector3(-2.0, 0.21, 59.4)
		k.set("key_ready", true)
		await process_frame

		var ray := RayCast3D.new()
		ray.target_position = Vector3(0, -tan(deg_to_rad(35.0)) * 1.5, -1.5)
		ray.collision_mask = 3
		get_root().add_child(ray)
		ray.global_position = Vector3(-2.0, 1.62, 60.9)
		ray.force_raycast_update()
		var hit = ray.get_collider()
		var ok: bool = hit == k
		print("RUN%d: 命中钥匙=%s 命中物=%s" % [run, str(ok), hit.name if hit else "无"])
		if not ok and hit:
			var cs: CollisionShape3D = hit.get_node_or_null("CollisionShape3D") if hit is Node else null
			var sz := ""
			if cs and cs.shape is BoxShape3D:
				sz = " size=%s" % cs.shape.size
			print("  遮挡物=%s 位置=%s%s" % [hit.name, hit.global_position if hit is Node3D else "?", sz])
		# 钥匙北侧楔形区（玩家来路方向）内的所有带碰撞物体
		var space := main.get_world_3d().direct_space_state as PhysicsDirectSpaceState3D
		var box := PhysicsShapeQueryParameters3D.new()
		var bsh := BoxShape3D.new()
		bsh.size = Vector3(3.0, 2.5, 4.5)
		box.shape = bsh
		box.transform = Transform3D(Basis(), Vector3(-2.0, 1.2, 59.4 + 1.3))
		for r in space.intersect_shape(box, 32):
			var c: Object = r.get("collider")
			if c is Node and c != k:
				print("  北侧碰撞体=%s 位置=%s" % [c.name, c.global_position if c is Node3D else "?"])
		# 清理本轮的 main 和 key
		for ch in get_root().get_children():
			ch.queue_free()
		await create_timer(0.2, true).timeout
	quit(0)
