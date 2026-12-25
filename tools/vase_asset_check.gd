extends SceneTree
## 花瓶资产导入检查：根名/动画/原点/花束（不修改资产）。
## 运行：godot --headless --path <project> --script res://tools/vase_asset_check.gd

func _initialize() -> void:
	var ps: PackedScene = load("res://assets/vase/vase_shatter_v001.glb")
	if ps == null:
		print("ASSET FAIL: GLB 无法加载")
		quit(1)
		return
	var root: Node3D = ps.instantiate()
	root.name = "VaseShatterAsset"
	get_root().add_child(root)
	await process_frame
	print("ASSET: 根节点名=%s" % root.name)
	print("ASSET: 根 transform=%s" % root.transform)
	# 子节点
	var names: Array = []
	for c in root.get_children():
		names.append(c.name)
	print("ASSET: 子节点=%s" % str(names))
	# AnimationPlayer + 动画
	var ap: AnimationPlayer = null
	for c in root.find_children("*", "AnimationPlayer", true, false):
		ap = c
		break
	if ap == null:
		print("ASSET FAIL: 无 AnimationPlayer")
		quit(1)
		return
	print("ASSET: AnimationPlayer=%s" % ap.name)
	print("ASSET: 动画列表=%s" % ap.get_animation_list())
	var anim: Animation = ap.get_animation(ap.get_animation_list()[0])
	print("ASSET: 动画名=%s 时长=%.2fs 帧=%d" % [ap.get_animation_list()[0], anim.length, int(anim.length * 24.0)])
	# 原点与包围盒
	var mesh_count := 0
	var shards := 0
	var has_bundle := false
	var aabb := AABB()
	for mi in root.find_children("*", "MeshInstance3D", true, false):
		mesh_count += 1
		if mi.name.begins_with("Shard"):
			shards += 1
		if mi.name == "Flower_Bundle":
			has_bundle = true
		var b: AABB = mi.get_aabb()
		b = mi.global_transform * b
		aabb = aabb.merge(b) if mesh_count > 1 else b
	print("ASSET: MeshInstance=%d Shard=%d 花束=%s" % [mesh_count, shards, str(has_bundle)])
	print("ASSET: 整体包围盒 pos=%s size=%s" % [aabb.position, aabb.size])
	print("ASSET: 包围盒中心=%s（撞击点应≈原点附近）" % (aabb.position + aabb.size / 2.0))
	# 断言（Phase 4 强化）：数量/动画/花束/原点不符必须失败
	var center: Vector3 = aabb.position + aabb.size / 2.0
	var anim_ok: bool = ap.has_animation("VaseAnim") and ap.get_animation("VaseAnim").length > 1.8 and ap.get_animation("VaseAnim").length < 2.1
	if not anim_ok or mesh_count != 35 or shards != 33 or not has_bundle \
			or absf(center.x) > 0.1 or absf(center.z) > 0.1 or center.y < 0.0 or center.y > 0.4:
		print("ASSET FAIL: VaseAnim_ok=%s meshes=%d shards=%d bundle=%s center=%s" % [str(anim_ok), mesh_count, shards, str(has_bundle), center])
		quit(1)
		return
	print("ASSET PASS")
	quit(0)
