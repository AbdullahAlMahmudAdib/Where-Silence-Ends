extends SceneTree
## 诊断：敲门后从玩家敲门位置渲染一帧，输出 ASCII 亮度/色相图，
## 客观检查剪影与窗户的位置关系（地面高度相机，正对窗户中心）。
## 运行：godot --path <project> --resolution 1280x720 --script res://tools/girl_pixel_probe.gd

func _initialize() -> void:
	var main: Node = (load("res://main.tscn") as PackedScene).instantiate()
	root.add_child(main)
	await create_timer(1.5, true).timeout
	main.ui._start_game()
	var world: Node = main.world
	var door: Node3D = world.special_door as Node3D
	var window: Node3D = world.special_window as Node3D
	var player: Node3D = main.player
	var gr: Node = main.girl_reveal
	main.storm.set("state", 2)
	var n := int(22050 * 0.8)
	var data := PackedByteArray()
	data.resize(n * 2)
	for i in n:
		data.encode_s16(i * 2, int(2000.0 * sin(TAU * 90.0 * i / 22050.0)))
	var w := AudioStreamWAV.new()
	w.format = AudioStreamWAV.FORMAT_16_BITS
	w.mix_rate = 22050
	w.data = data
	gr.dialogue_line1_stream = w
	gr.dialogue_line2_stream = w
	gr.dialogue_line3_stream = w
	main.vase_throw.set("courtyard_gate_opened", true)
	main.vase_throw.courtyard_gate_opened_signal.emit()
	player.global_position = door.global_position + Vector3(-1.8, 0.1, 0)
	player.rotation.y = -PI / 2.0
	var area: Node3D = world.special_door_interact_area as Node3D
	area.interact()
	var t := 0.0
	while t < 5.0:
		if world.special_house.find_child("GirlSilhouette", true, false) != null:
			break
		await create_timer(0.05, true).timeout
		t += 0.05
	var sil: Node3D = world.special_house.find_child("GirlSilhouette", true, false) as Node3D
	if sil == null:
		print("NO SILHOUETTE")
		quit(1)
		return
	player.set("_flash_on", false)
	(player.get("flashlight") as Node3D).visible = false
	# 地面高度正对窗户中心（窗户朝 -x，玩家在窗西侧 1.8m）
	player.global_position = Vector3(window.global_position.x - 1.8, 0.1, window.global_position.z)
	await create_timer(0.8, true).timeout   # 让玩家落地稳定
	var cam: Camera3D = player.get("camera")
	var aim: Vector3 = window.global_position + Vector3(0, 0, 0)
	var d: Vector3 = aim - cam.global_position
	player.rotation.y = atan2(-d.x, -d.z)
	player.head.rotation.x = asin(d.y / cam.global_position.distance_to(aim))
	await create_timer(0.6, true).timeout
	await process_frame
	print("CAM pos=%s 窗=%s 剪影=%s 瞄准偏移=%.2f" % [cam.global_position, window.global_position, sil.global_position, d.length()])
	root.get_texture().get_image().save_png("res://tools/girl_pixel.png")
	_dump_ascii("res://tools/girl_pixel.png")
	quit(0)


func _dump_ascii(path: String) -> void:
	var img := Image.load_from_file(path)
	var W := img.get_width()
	var H := img.get_height()
	var bw := 56
	var bh := 26
	var cols := []
	var warm_map := []
	cols.resize(bw)
	warm_map.resize(bw)
	for cx in bw:
		cols[cx] = []
		cols[cx].resize(bh)
		warm_map[cx] = []
		warm_map[cx].resize(bh)
		for cy in bh:
			cols[cx][cy] = 0.0
			warm_map[cx][cy] = 0
	for y in H:
		var cy := int(float(y) / H * bh)
		for x in W:
			var cx := int(float(x) / W * bw)
			var c: Color = img.get_pixel(x, y)
			var l := c.r * 0.3 + c.g * 0.55 + c.b * 0.15
			cols[cx][cy] = maxf(cols[cx][cy], l)
			if c.r > 0.5 and c.g > 0.3 and c.b < 0.55 and c.r > c.g:
				warm_map[cx][cy] += 1
	print("ASCII %dx%d（W=暖黄 #=亮 +=灰 .=暗）" % [bw, bh])
	for cy in bh:
		var line := ""
		for cx in bw:
			var l: float = cols[cx][cy]
			var wc: int = warm_map[cx][cy]
			if wc > 60:
				line += "W"
			elif l > 0.8:
				line += "#"
			elif l > 0.25:
				line += "+"
			elif l > 0.06:
				line += "."
			else:
				line += " "
		print("%02d|%s|" % [cy, line])
