extends SceneTree
func _initialize() -> void:
	var main: Node = (load("res://main.tscn") as PackedScene).instantiate()
	get_root().add_child(main)
	await create_timer(1.0, true).timeout
	main.ui._start_game()
	var player: Node3D = main.player
	var whisper: Node = main.father_whisper
	var vt: Node = main.vase_throw
	# 探针
	var n := int(22050 * 0.4)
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
		if bool(vt.get("blood_reveal_started")): break
		await create_timer(0.05, true).timeout
		t += 0.05
	# 血泊材质状态
	var broot: Node3D = vt.get("_blood_root")
	for c in broot.get_children():
		var mi := c as MeshInstance3D
		var mat := mi.material_override as StandardMaterial3D
		print("DIAG: %s visible=%s pos=%s mat alpha=%.2f tex=%s roughness=%.2f" % [c.name, mi.visible, c.global_position, mat.albedo_color.a, mat.albedo_texture.resource_path if mat.albedo_texture else "null", mat.roughness])
	# 碎片材质（玻璃是否遮挡）
	var shard_mat := ""
	for mi in vt.find_children("*", "MeshInstance3D", true, false):
		if mi.name.begins_with("Shard"):
			var sm: Material = mi.mesh.surface_get_material(0)
			if sm is StandardMaterial3D:
				shard_mat = "transparency=%d rough=%.2f" % [(sm as StandardMaterial3D).transparency, (sm as StandardMaterial3D).roughness]
			break
	print("DIAG: 碎片材质:", shard_mat)
	# 纹理 alpha 统计
	var img: Image = (load("res://assets/textures/blood_main.png") as Texture2D).get_image()
	var opaque := 0
	for y in range(0, img.get_height(), 8):
		for x in range(0, img.get_width(), 8):
			if img.get_pixel(x, y).a > 0.5: opaque += 1
	print("DIAG: 主纹理不透明像素占比=%.0f%%" % (100.0 * opaque / (64 * 64)))
	await create_timer(5.0, true).timeout
	print("DIAG: 5s 后材质状态：")
	for c in broot.get_children():
		var mi := c as MeshInstance3D
		var mat := mi.material_override as StandardMaterial3D
		print("DIAG: %s alpha=%.2f scale=%s" % [c.name, mat.albedo_color.a, mi.scale])
	quit(0)
