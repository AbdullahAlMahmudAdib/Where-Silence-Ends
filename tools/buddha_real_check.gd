extends SceneTree
## 那伽即位佛 GLB 替换验证（headless）：AABB 总高/宽度/位置 + 灰基色法线材质检查。
## 运行：godot --headless --path <project> --script res://tools/buddha_real_check.gd

func _initialize() -> void:
	var main: Node = (load("res://main.tscn") as PackedScene).instantiate()
	root.add_child(main)
	await process_frame
	await process_frame
	var buddha: Node = main.buddha
	var broot: Node3D = buddha.get("buddha_root")
	var aabb := AABB()
	var first := true
	var mi_count := 0
	var normal_count := 0
	var shadow_off := 0
	for mi in broot.find_children("*", "MeshInstance3D", true, false):
		mi_count += 1
		var b: AABB = mi.get_aabb()
		b = mi.global_transform * b
		aabb = b if first else aabb.merge(b)
		first = false
		var mat: StandardMaterial3D = mi.material_override
		if mat != null:
			if mat.normal_texture != null:
				normal_count += 1
			if mat.albedo_color.is_equal_approx(Color(0.36, 0.35, 0.33)):
				pass
			print("  mat: albedo=%s rough=%.1f metallic=%.1f normal=%s" % [mat.albedo_color, mat.roughness, mat.metallic, mat.normal_texture != null])
		if mi.cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_OFF:
			shadow_off += 1
	print("CHECK: MeshInstances=%d (全部 12)  normal_materials=%d  shadow_off=%d/%d" % [mi_count, normal_count, shadow_off, mi_count])
	print("CHECK: AABB pos=%s size=%s" % [aabb.position, aabb.size])
	print("CHECK: 总高=%.1fm（应≈58） 最大宽=%.1fm（应≈36） 底部z=%.1f（应≈0）" % [aabb.size.y, aabb.size.x, aabb.position.y])
	print("CHECK: buddha_root 位置=%s（应 (0,0,-120)）" % [broot.global_position])
	print("BUDDHA REAL CHECK DONE")
	quit(0)
