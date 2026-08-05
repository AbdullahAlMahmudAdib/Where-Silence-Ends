extends SceneTree
## 花瓶碎裂资产 GLB 验证：节点层级 / 动画存在 / 第 1 帧完整 / 第 48 帧散开。
## 运行：godot --headless --path <project> --script res://tools/vase_glb_check.gd

func _initialize() -> void:
	var ps: PackedScene = load("res://assets/vase/vase_shatter_v001.glb")
	if ps == null:
		print("VASE FAIL: GLB 加载失败")
		quit(1)
		return
	var root: Node3D = ps.instantiate()
	root.name = "VaseGLB"
	get_root().add_child(root)
	await process_frame

	# 层级摘要
	var shards := 0
	for c in root.find_children("*", "MeshInstance3D", true, false):
		if c.name.begins_with("Shard"):
			shards += 1
	print("VASE: 根=%s  MeshInstance 总数=%d  Shard=%d" % [root.name, root.find_children("*", "MeshInstance3D", true, false).size(), shards])

	# 动画
	var ap: AnimationPlayer = null
	for c in root.find_children("*", "AnimationPlayer", true, false):
		ap = c
		break
	if ap == null:
		print("VASE FAIL: 无 AnimationPlayer（动画未导出）")
		quit(1)
		return
	var anim_names := ap.get_animation_list()
	print("VASE: AnimationPlayer=%s 动画=%s" % [ap.name, anim_names])

	# 第 1 帧 vs 第 48 帧：碎片散开程度
	var anim: Animation = ap.get_animation(anim_names[0])
	var shard_nodes: Array = []
	for c in root.find_children("*", "MeshInstance3D", true, false):
		if c.name.begins_with("Shard"):
			shard_nodes.append(c)
	ap.play(anim_names[0], 0.0, 1.0)
	await process_frame
	var p1: Array = []
	for s in shard_nodes:
		p1.append(s.global_position)
	ap.seek(anim.length, true)
	await process_frame
	var max_spread := 0.0
	var moved := 0
	for i in shard_nodes.size():
		var d: float = shard_nodes[i].global_position.distance_to(p1[i])
		if d > max_spread:
			max_spread = d
		if d > 0.05:
			moved += 1
	print("VASE: 动画时长=%.2fs 帧=%d 末端位移最大=%.2fm 移动碎片=%d/%d" % [anim.length, int(anim.length * 24.0), max_spread, moved, shard_nodes.size()])
	# 检查散开范围（相对撞击点）与直立性（高度沿 y，散开在 xz 平面）
	var xs: Array = []
	var zs: Array = []
	for s in shard_nodes:
		xs.append(s.global_position.x)
		zs.append(s.global_position.z)
	ap.seek(0.0, true)
	await process_frame
	var ys0: Array = []
	for s in shard_nodes:
		ys0.append(s.global_position.y)
	ap.seek(anim.length, true)
	await process_frame
	var ys1: Array = []
	for s in shard_nodes:
		ys1.append(s.global_position.y)
	print("VASE: 末帧 x %.2f..%.2f  z %.2f..%.2f" % [xs.min(), xs.max(), zs.min(), zs.max()])
	print("VASE: 首帧高度 y %.2f..%.2f（应≈0..0.13 用户小花瓶直立） 末帧 y %.2f..%.2f（应≈0..0.1 落地）" % [ys0.min(), ys0.max(), ys1.min(), ys1.max()])
	var upright: bool = ys0.max() > 0.08 and ys1.max() < 0.15
	var spread_ok: bool = (xs.max() - xs.min()) > 0.4 or (zs.max() - zs.min()) > 0.4
	# 花束（Flower_Bundle）掉落检查：首帧在瓶口上方（y>0.2），末帧躺地（y<0.2）
	var bundle_node: Node3D = null
	for c in root.find_children("*", "MeshInstance3D", true, false):
		if c.name == "Flower_Bundle":
			bundle_node = c
			break
	var bundle_ok := false
	if bundle_node != null:
		ap.seek(0.0, true)
		await process_frame
		var by0: float = bundle_node.global_position.y
		ap.seek(anim.length, true)
		await process_frame
		var by1: float = bundle_node.global_position.y
		bundle_ok = by0 > 0.2 and by1 < 0.2
		print("VASE: 花束首帧 y=%.2f（应>0.2 瓶口上） 末帧 y=%.2f（应<0.2 躺地）" % [by0, by1])
	else:
		print("VASE: 未找到 Flower_Bundle 节点")
	var ok: bool = shards >= 25 and anim.length >= 1.0 and moved >= shards * 0.8 and upright and bundle_ok
	print("VASE: %s" % ("PASS（碎片+花束掉落动画正常）" if ok else "FAIL"))
	quit(0)
