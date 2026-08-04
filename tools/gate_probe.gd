extends SceneTree
## 铁门渲染 ASCII 探针：远/手电/湿润三帧 ASCII + 数值检查：
## ① 远景帧：门区中央列亮度显著低于背景（铁门剪影可见）
## ② 手电帧：门区横排亮度呈竖栏周期交替（细竖栏结构可见）
## ③ 湿润帧：与手电帧同机位，比较门区亮度变化（材质反光差异）
## 运行：godot --path <project> --resolution 1280x720 --script res://tools/gate_probe.gd

func _ascii(img: Image, bw: int, bh: int, label: String) -> void:
	var W := img.get_width()
	var H := img.get_height()
	var cols := []
	cols.resize(bw)
	for cx in bw:
		cols[cx] = []
		cols[cx].resize(bh)
		for cy in bh:
			cols[cx][cy] = 0.0
	for y in H:
		var cy := int(float(y) / H * bh)
		for x in W:
			var cx := int(float(x) / W * bw)
			var c: Color = img.get_pixel(x, y)
			cols[cx][cy] = maxf(cols[cx][cy], c.r * 0.3 + c.g * 0.55 + c.b * 0.15)
	print("ASCII %s %dx%d" % [label, bw, bh])
	for cy in bh:
		var line := ""
		for cx in bw:
			var l: float = cols[cx][cy]
			if l > 0.75:
				line += "#"
			elif l > 0.3:
				line += "+"
			elif l > 0.08:
				line += "."
			else:
				line += " "
		print("%02d|%s|" % [cy, line])


func _region_stats(img: Image, x0: int, y0: int, x1: int, y1: int) -> Dictionary:
	var sum := 0.0
	var n := 0
	var mx := 0.0
	var mn := 1.0
	for y in range(y0, y1):
		for x in range(x0, x1):
			var c: Color = img.get_pixel(x, y)
			var l := c.r * 0.3 + c.g * 0.55 + c.b * 0.15
			sum += l
			mx = maxf(mx, l)
			mn = minf(mn, l)
			n += 1
	return {"mean": sum / n, "max": mx, "min": mn, "n": n}


func _initialize() -> void:
	var main: Node = (load("res://main.tscn") as PackedScene).instantiate()
	root.add_child(main)
	await create_timer(1.5, true).timeout
	main.ui._start_game()
	var player: Node3D = main.player
	player.input_enabled = false
	var light3d: Node3D = player.get("flashlight") as Node3D
	player.set("_flash_on", false)
	light3d.visible = false
	player.global_position = Vector3(0.0, 1.62, 99.0)
	player.rotation.y = PI
	await create_timer(0.8, true).timeout
	await process_frame
	var far: Image = root.get_texture().get_image()
	far.save_png("res://tools/gate_probe_far.png")

	player.global_position = Vector3(0.0, 1.62, 105.0)
	player.set("_flash_on", true)
	light3d.visible = true
	await create_timer(0.8, true).timeout
	await process_frame
	var flash: Image = root.get_texture().get_image()
	flash.save_png("res://tools/gate_probe_flash.png")

	main.storm.set("_wetness", 1.0)
	main.storm.call("_apply_wetness")
	await create_timer(0.8, true).timeout
	await process_frame
	var wet: Image = root.get_texture().get_image()
	wet.save_png("res://tools/gate_probe_wet.png")

	# ---------- 数值检查 ----------
	var W := far.get_width()
	var H := far.get_height()
	var gate_mid_x := W / 2          # 门面中心在屏幕中心附近
	var gate_top_y := int(H * 0.30)  # 门顶 ~2.5m / 视高 1.62m 于 12m 外 → 屏上约 30% 高处
	var gate_bot_y := int(H * 0.88)
	var sky_y := int(H * 0.18)
	var gate_col: Dictionary = _region_stats(far, gate_mid_x - 3, gate_top_y, gate_mid_x + 3, gate_bot_y)
	var sky: Dictionary = _region_stats(far, gate_mid_x - 3, sky_y - 3, gate_mid_x + 3, sky_y + 3)
	print("PROBE 远帧: 门面列 mean=%.3f（应<0.10 暗铁） 天空 mean=%.3f（应>门面）" % [gate_col.mean, sky.mean])
	print("PROBE %s: 铁门剪影可见" % ["PASS" if gate_col.mean < sky.mean * 0.8 and gate_col.mean < 0.12 else "FAIL"])

	# 手电帧门区：中部横排亮度交替（竖栏/间隙）
	var row_y := int(H * 0.62)
	var gate_x0 := int(W * 0.38)
	var gate_x1 := int(W * 0.62)
	var lums := []
	for x in range(gate_x0, gate_x1):
		var c: Color = flash.get_pixel(x, row_y)
		lums.append(c.r * 0.3 + c.g * 0.55 + c.b * 0.15)
	var trans := 0
	for i in range(1, lums.size()):
		if (lums[i] - lums[i - 1]) * (lums[i] - lums[i - 1]) > 0.0004:
			trans += 1
	print("PROBE 手电帧: 门区竖栏横排亮度交替次数=%d（应≥12，>0.02 幅度）" % trans)
	print("PROBE %s: 细竖栏结构可见" % ["PASS" if trans >= 12 else "FAIL"])

	# 湿润帧与手电帧门区亮度比较（材质反光应略变，但不爆炸）
	var fr: Dictionary = _region_stats(flash, gate_x0, gate_top_y, gate_x1, gate_bot_y)
	var wr: Dictionary = _region_stats(wet, gate_x0, gate_top_y, gate_x1, gate_bot_y)
	print("PROBE 湿润: 手电帧门区 mean=%.3f → 湿润帧 mean=%.3f（Δ=%.3f，应<0.08 克制变化）" % [fr.mean, wr.mean, absf(wr.mean - fr.mean)])
	print("PROBE %s: 湿润反光克制（非镜面爆炸）" % ["PASS" if absf(wr.mean - fr.mean) < 0.08 else "FAIL"])

	_ascii(far, 84, 30, "远帧")
	_ascii(flash, 84, 30, "手电帧")
	quit(0)
