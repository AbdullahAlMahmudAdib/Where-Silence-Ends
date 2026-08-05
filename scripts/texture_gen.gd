class_name TextureGen
## 程序化贴图生成器：深夜场景的所有贴图都在运行时生成，
## 无需外部图片，保证视觉风格统一。
## 注意：同参数贴图生成一次后缓存复用（同一张图在场景中被大量引用，
## 逐份重算既慢又浪费内存；像素内容完全相同，视觉零变化）。

static var _cache: Dictionary = {}


## 按 key 缓存：首次调用执行 gen() 并缓存，之后直接返回同一 ImageTexture
static func _cached(key: String, gen: Callable) -> ImageTexture:
	if _cache.has(key):
		return _cache[key]
	var tex: ImageTexture = gen.call()
	tex.resource_local_to_scene = false
	_cache[key] = tex
	return tex


static func _noise_tex(size: int, seed_val: int, base: Color, spread: Color, freq: float = 0.03) -> ImageTexture:
	return _cached("noise_%d_%d" % [size, seed_val], func():
		var img := Image.create(size, size, false, Image.FORMAT_RGBA8)
		var noise := FastNoiseLite.new()
		noise.seed = seed_val
		noise.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
		noise.frequency = freq
		noise.fractal_octaves = 4
		noise.fractal_gain = 0.5
		for y in size:
			for x in size:
				var n := noise.get_noise_2dv(Vector2(x, y)) * 0.5 + 0.5
				var c := Color(
					base.r + spread.r * n,
					base.g + spread.g * n,
					base.b + spread.b * n,
					1.0)
				img.set_pixel(x, y, c)
		return ImageTexture.create_from_image(img))


## 深夜草地（极暗的墨绿）
static func grass(size: int = 512) -> ImageTexture:
	return _noise_tex(size, 11, Color(0.055, 0.075, 0.05), Color(0.03, 0.03, 0.02), 0.035)


## 落叶层（深棕 + 碎叶斑点，树林地面）
static func leaf_litter(size: int = 512) -> ImageTexture:
	return _cached("leaf_litter_%d" % size, func():
		var img := Image.create(size, size, false, Image.FORMAT_RGBA8)
		var noise := FastNoiseLite.new()
		noise.seed = 91
		noise.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
		noise.frequency = 0.05
		noise.fractal_octaves = 4
		for y in size:
			for x in size:
				var n := noise.get_noise_2dv(Vector2(x, y)) * 0.5 + 0.5
				var c := Color(0.10 + 0.05 * n, 0.07 + 0.04 * n, 0.045 + 0.025 * n)
				# 碎叶斑点（随机暗点模拟枯叶）
				if randf() < 0.07:
					c = c.darkened(0.55)
				elif randf() < 0.04:
					c = c.lightened(0.25)
				img.set_pixel(x, y, c)
		return ImageTexture.create_from_image(img))


## 树皮：深棕 + 纵向裂纹 + 节疤
static func bark(size: int = 256) -> ImageTexture:
	return _cached("bark_%d" % size, func():
		var img := Image.create(size, size, false, Image.FORMAT_RGBA8)
		var noise := FastNoiseLite.new()
		noise.seed = 91
		noise.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
		noise.frequency = 0.055
		noise.fractal_octaves = 4
		var streaks := FastNoiseLite.new()
		streaks.seed = 92
		streaks.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
		streaks.frequency = 0.014
		for y in size:
			for x in size:
				var n := noise.get_noise_2dv(Vector2(x, y)) * 0.5 + 0.5
				var s := streaks.get_noise_2dv(Vector2(x * 0.4, y * 3.2)) * 0.5 + 0.5
				var c := Color(0.17 + n * 0.06, 0.115 + n * 0.045, 0.075 + n * 0.03, 1.0)
				if s > 0.52:
					c = c.darkened(minf((s - 0.52) * 1.8, 0.6))  # 纵向裂纹
				# 节疤
				var kx := fmod(x, 72.0) - 36.0
				var ky := fmod(y, 96.0) - 48.0
				var kd := sqrt(kx * kx + ky * ky)
				if kd < 9.0:
					c = c.lerp(Color(0.09, 0.06, 0.045, 1.0), 1.0 - kd / 9.0)
				img.set_pixel(x, y, c)
		return ImageTexture.create_from_image(img))


## 白墙：米白 + 雨水渍痕 + 墙角苔藓
static func wall_white(size: int = 256) -> ImageTexture:
	return _cached("wall_white_%d" % size, func():
		var img := Image.create(size, size, false, Image.FORMAT_RGBA8)
		var noise := FastNoiseLite.new()
		noise.seed = 93
		noise.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
		noise.frequency = 0.05
		var stain := FastNoiseLite.new()
		stain.seed = 94
		stain.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
		stain.frequency = 0.012
		for y in size:
			for x in size:
				var n := noise.get_noise_2dv(Vector2(x, y)) * 0.5 + 0.5
				var c := Color(0.8 + n * 0.06, 0.79 + n * 0.05, 0.76 + n * 0.05, 1.0)
				# 从屋顶往下流的雨渍
				var st := stain.get_noise_2dv(Vector2(x * 0.35, y * 2.4)) * 0.5 + 0.5
				if st > 0.58:
					c = c.darkened(minf((st - 0.58) * 1.3, 0.35))
				# 墙根苔藓
				if y > size * 0.9:
					var m := noise.get_noise_2dv(Vector2(x, y)) * 0.5 + 0.5
					c = c.lerp(Color(0.32, 0.38, 0.26, 1.0), m * 0.45)
				img.set_pixel(x, y, c)
		return ImageTexture.create_from_image(img))


## 旧砖面：青灰底 + 粗糙噪点 + 污渍 + 苔藓斑（每块砖独立建模，材质带旧化）
static func brick_face(size: int = 128) -> ImageTexture:
	return _cached("brick_face_%d" % size, func():
		var img := Image.create(size, size, false, Image.FORMAT_RGBA8)
		var noise := FastNoiseLite.new()
		noise.seed = 97
		noise.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
		noise.frequency = 0.07
		noise.fractal_octaves = 4
		var moss := FastNoiseLite.new()
		moss.seed = 98
		moss.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
		moss.frequency = 0.03
		var stain := FastNoiseLite.new()
		stain.seed = 99
		stain.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
		stain.frequency = 0.015
		for y in size:
			for x in size:
				var n := noise.get_noise_2dv(Vector2(x, y)) * 0.5 + 0.5
				var c := Color(0.40 + n * 0.12, 0.39 + n * 0.11, 0.41 + n * 0.12, 1.0)
				# 深浅不均的斑块（烧砖色差）
				var s := stain.get_noise_2dv(Vector2(x, y)) * 0.5 + 0.5
				if s > 0.55:
					c = c.lerp(Color(0.22, 0.18, 0.16, 1.0), (s - 0.55) * 1.5)
				elif s < 0.3:
					c = c.lerp(Color(0.5, 0.47, 0.45, 1.0), (0.3 - s) * 1.5)
				# 苔藓斑
				var m := moss.get_noise_2dv(Vector2(x, y)) * 0.5 + 0.5
				if m > 0.6:
					c = c.lerp(Color(0.16, 0.21, 0.12, 1.0), (m - 0.6) * 2.2)
				# 细裂纹
				if n > 0.78 and randf() < 0.2:
					c = c.darkened(0.5)
				img.set_pixel(x, y, c)
		return ImageTexture.create_from_image(img))


## 青瓦：瓦楞起伏 + 纵横错缝
static func roof_tile(size: int = 256) -> ImageTexture:
	return _cached("roof_tile_%d" % size, func():
		var img := Image.create(size, size, false, Image.FORMAT_RGBA8)
		var noise := FastNoiseLite.new()
		noise.seed = 95
		noise.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
		noise.frequency = 0.09
		var row_h := 26
		for y in size:
			for x in size:
				var lx := x % 52
				var ridge := absf(sin(PI * lx / 26.0))  # 瓦楞起伏
				var n := noise.get_noise_2dv(Vector2(x, y)) * 0.5 + 0.5
				var c := Color(0.14 + n * 0.05, 0.145 + n * 0.05, 0.155 + n * 0.05, 1.0)
				c *= 0.88 + ridge * 0.22
				# 横缝（每行瓦之间）
				if y % row_h < 2:
					c = c.darkened(0.5)
				# 竖缝（错开的瓦垄缝）
				if (x + (y / row_h % 2) * 26) % 52 < 2:
					c = c.darkened(0.45)
				img.set_pixel(x, y, c)
		return ImageTexture.create_from_image(img))


## 深色泥土（路边肩）
static func dirt(size: int = 512) -> ImageTexture:
	return _noise_tex(size, 23, Color(0.13, 0.105, 0.075), Color(0.05, 0.04, 0.03), 0.028)


## 青石墙（带砖缝与苔藓）
static func stone(size: int = 256) -> ImageTexture:
	return _cached("stone_%d" % size, func():
		var img := Image.create(size, size, false, Image.FORMAT_RGBA8)
		var noise := FastNoiseLite.new()
		noise.seed = 55
		noise.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
		noise.frequency = 0.045
		noise.fractal_octaves = 4
		noise.fractal_gain = 0.5
		var moss := FastNoiseLite.new()
		moss.seed = 77
		moss.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
		moss.frequency = 0.02
		var cell := 34
		var rows := size / cell
		for y in size:
			for x in size:
				var row := y / cell
				var off := (cell / 2) if row % 2 == 0 else 0
				var lx := (x + off) % cell
				var ly := y % cell
				var joint := lx < 2 or lx > cell - 3 or ly < 2 or ly > cell - 3
				var n := noise.get_noise_2dv(Vector2(x, y)) * 0.5 + 0.5
				var m := moss.get_noise_2dv(Vector2(x, y)) * 0.5 + 0.5
				var c := Color(0.26 + n * 0.13, 0.25 + n * 0.12, 0.23 + n * 0.11, 1.0)
				if joint:
					c = Color(0.04, 0.04, 0.05, 1.0)
				else:
					# 苔藓斑块
					if m > 0.62:
						c = c.lerp(Color(0.12, 0.16, 0.09, 1.0), (m - 0.62) * 2.4)
				img.set_pixel(x, y, c)
		return ImageTexture.create_from_image(img))


## 旧铁门：深灰绿底 + 稀疏锈斑 + 竖向雨渍（克制的年久失修感，不锈穿）
static func rust(size: int = 256) -> ImageTexture:
	return _cached("rust_%d" % size, func():
		var img := Image.create(size, size, false, Image.FORMAT_RGBA8)
		var noise := FastNoiseLite.new()
		noise.seed = 133
		noise.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
		noise.frequency = 0.05
		noise.fractal_octaves = 4
		var patch := FastNoiseLite.new()   # 锈斑：低频斑块（稍大稍密，可见但不锈穿）
		patch.seed = 134
		patch.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
		patch.frequency = 0.016
		var stain := FastNoiseLite.new()   # 雨渍：竖向拉伸的高频条
		stain.seed = 135
		stain.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
		stain.frequency = 0.012
		for y in size:
			for x in size:
				var n := noise.get_noise_2dv(Vector2(x, y)) * 0.5 + 0.5
				# 深灰绿铁底
				var c := Color(0.145 + n * 0.05, 0.155 + n * 0.05, 0.13 + n * 0.045, 1.0)
				# 锈斑：斑块中心聚锈（暗橙→深棕），边缘淡——只有"轻微锈斑"不是大面锈蚀
				var p := patch.get_noise_2dv(Vector2(x, y)) * 0.5 + 0.5
				if p > 0.60:
					var rust_c := Color(0.30 + n * 0.10, 0.19 + n * 0.06, 0.09 + n * 0.03, 1.0)
					c = c.lerp(rust_c, minf((p - 0.60) * 2.8, 0.8))
				elif p > 0.54:
					c = c.lerp(Color(0.20 + n * 0.05, 0.16 + n * 0.04, 0.11 + n * 0.02, 1.0), (p - 0.54) * 4.0)
				# 竖向雨渍（深色细条，铁底上留下旧水痕）
				var st := stain.get_noise_2dv(Vector2(x * 0.5, y * 2.6)) * 0.5 + 0.5
				if st > 0.56:
					c = c.darkened(minf((st - 0.56) * 1.6, 0.38))
				img.set_pixel(x, y, c)
		return ImageTexture.create_from_image(img))


## 风化木板（路牌/门板）
static func wood(size: int = 256) -> ImageTexture:
	return _cached("wood_%d" % size, func():
		var img := Image.create(size, size, false, Image.FORMAT_RGBA8)
		var noise := FastNoiseLite.new()
		noise.seed = 37
		noise.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
		noise.frequency = 0.012
		noise.fractal_octaves = 3
		for y in size:
			for x in size:
				var plank := int(y) % (size / 4)
				var edge := smoothstep(2.0, 0.0, float(mini(plank, (size / 4) - 1 - plank)))
				var n := noise.get_noise_2dv(Vector2(x, y)) * 0.5 + 0.5
				var c := Color(0.30 + n * 0.14, 0.21 + n * 0.1, 0.145 + n * 0.06, 1.0)
				c.r *= 0.75 + 0.25 * edge
				c.g *= 0.75 + 0.25 * edge
				c.b *= 0.75 + 0.25 * edge
				img.set_pixel(x, y, c)
		return ImageTexture.create_from_image(img))


## 叶片（两色小椭圆，带中脉）
static func leaf() -> ImageTexture:
	return _cached("leaf", func():
		var size := 64
		var img := Image.create(size, size, false, Image.FORMAT_RGBA8)
		img.fill(Color(0, 0, 0, 0))
		var c := size / 2
		var a := 26.0
		var b := 9.0
		for y in size:
			for x in size:
				var dx := (x - c) / a
				var dy := (y - c) / b
				if dx * dx + dy * dy <= 1.0:
					var shade := Color(0.20, 0.27, 0.12, 1.0)
					if dy < 0.0:
						shade = Color(0.30, 0.36, 0.14, 1.0)
					# 中脉
					if absf(dx) < 0.06:
						shade = shade.darkened(0.35)
					# 随机斑驳
					if randf() < 0.25:
						shade = shade.darkened(randf() * 0.3)
					img.set_pixel(x, y, shade)
		return ImageTexture.create_from_image(img))


## 尘埃微粒（柔和的径向渐隐圆）
static func dust() -> ImageTexture:
	return _cached("dust", func():
		var size := 64
		var img := Image.create(size, size, false, Image.FORMAT_RGBA8)
		var c := size / 2.0
		for y in size:
			for x in size:
				var d := Vector2(x + 0.5, y + 0.5).distance_to(Vector2(c, c)) / (size / 2.0)
				var a := clampf(1.0 - d, 0.0, 1.0)
				img.set_pixel(x, y, Color(1.0, 0.97, 0.9, a * a * 0.85))
		return ImageTexture.create_from_image(img))


## 月光盘（核心暖白 → 淡蓝 → 透明）
static func moon() -> ImageTexture:
	return _cached("moon", func():
		var size := 256
		var img := Image.create(size, size, false, Image.FORMAT_RGBA8)
		var c := size / 2.0
		for y in size:
			for x in size:
				var d := Vector2(x + 0.5, y + 0.5).distance_to(Vector2(c, c)) / (size / 2.0)
				var col := Color(0.93, 0.96, 1.0, 1.0)
				if d > 0.62:
					col = Color(0.72, 0.82, 1.0, 0.0)
				else:
					col.a = clampf(1.0 - (d - 0.35) / 0.3, 0.0, 1.0)
					col.a *= col.a
				# 月面环形山阴影
				if d < 0.55 and fmod(Vector2(x, y).length(), 23.0) < 2.4:
					col.r *= 0.94
					col.g *= 0.95
					col.b *= 0.96
				img.set_pixel(x, y, col)
		return ImageTexture.create_from_image(img))


## 路灯下的光晕（地面光池）
static func light_pool() -> ImageTexture:
	return _cached("light_pool", func():
		var size := 128
		var img := Image.create(size, size, false, Image.FORMAT_RGBA8)
		var c := size / 2.0
		for y in size:
			for x in size:
				var d := Vector2(x + 0.5, y + 0.5).distance_to(Vector2(c, c)) / (size / 2.0)
				var a := clampf(1.0 - d * d, 0.0, 1.0)
				a = pow(a, 1.7)
				# 边缘破碎感（光被路面颗粒吃掉）
				var n := (hash_xy(x, y) - 0.5) * 0.5 + 0.75
				img.set_pixel(x, y, Color(1.0, 0.78, 0.5, a * n))
		return ImageTexture.create_from_image(img))


## 女孩窗前剪影贴图：年幼女孩上身剪影（头 + 及肩发轮廓 + 直筒上身）。
## 儿童身高体态、无清晰面孔、不发光；仅以肩部垂发轮廓轻微体现女孩特征，
## 无夸张裙摆/双马尾等符号化元素。2x 超采样绘制再下采样（软边抗锯齿）。
static func girl_silhouette() -> ImageTexture:
	return _cached("girl_silhouette", func():
		var big := 2
		var w := 256 * big
		var h := 400 * big
		var img := Image.create(w, h, false, Image.FORMAT_RGBA8)
		img.fill(Color(0, 0, 0, 0))
		var dark := Color(0.012, 0.014, 0.022, 1.0)
		var cx := 128.0
		for y in h:
			for x in w:
				var px := float(x) / big
				var py := float(y) / big
				# 头（儿童头略大）——无面孔，纯剪影
				var head := Vector2((px - cx) / 36.0, (py - 118.0) / 44.0).length_squared() <= 1.0
				# 头发：罩住头顶与两侧的椭圆 + 两侧垂发（及肩，不扎辫、无发饰）
				var hair := Vector2((px - cx) / 42.0, (py - 108.0) / 48.0).length_squared() <= 1.0
				var hair_l := Vector2((px - (cx - 40.0)) / 17.0, (py - 148.0) / 44.0).length_squared() <= 1.0
				var hair_r := Vector2((px - (cx + 40.0)) / 17.0, (py - 148.0) / 44.0).length_squared() <= 1.0
				# 颈 + 直筒上身（微扩，无裙摆；下身被窗台遮挡）
				var neck := px >= 116.0 and px <= 140.0 and py >= 156.0 and py <= 178.0
				var torso := py >= 170.0 and py <= 395.0 and absf(px - cx) <= 42.0 + (py - 170.0) / 225.0 * 14.0
				if head or hair or hair_l or hair_r or neck or torso:
					img.set_pixel(x, y, dark)
		img.resize(256, 400)   # 2x 下采样 → 边缘软过渡（不发光，纯暗色剪影）
		return ImageTexture.create_from_image(img))


## 在木板上绘制文字（路牌）：用离屏 SubViewport 渲染中文文字再合成到木纹上
func wood_sign_text(text: String, size: Vector2i = Vector2i(512, 256), font_size: int = 110) -> ImageTexture:
	# 无头（测试/CI）环境没有 GPU 渲染，退化为纯木纹路牌
	if DisplayServer.get_name() == "headless":
		var plain := wood(max(size.x, size.y) * 2).get_image()
		plain.resize(size.x, size.y)
		return ImageTexture.create_from_image(plain)
	var font := SystemFont.new()
	font.font_names = PackedStringArray(["SimSun", "Songti SC", "NSimSun", "Microsoft YaHei"])

	# 离屏渲染文字（阴影层 + 主字层）
	var vp := SubViewport.new()
	vp.size = size
	vp.transparent_bg = true
	vp.render_target_update_mode = SubViewport.UPDATE_ONCE
	vp.own_world_3d = false
	vp.disable_3d = true
	for layer in [["shadow", Vector2(4, 4), Color(0.03, 0.02, 0.015, 1.0)],
			["main", Vector2(0, 0), Color(0.82, 0.76, 0.64, 1.0)]]:
		var label := Label.new()
		label.text = text
		label.add_theme_font_override("font", font)
		label.add_theme_font_size_override("font_size", font_size)
		label.add_theme_color_override("font_color", layer[2])
		label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		label.set_anchors_preset(Control.PRESET_FULL_RECT)
		label.position += layer[1]
		label.name = layer[0]
		vp.add_child(label)
	var tree := Engine.get_main_loop() as SceneTree
	# 可能在 _ready 阶段调用，延迟挂载避免"父节点正忙于初始化子节点"
	tree.root.add_child.call_deferred(vp)
	await tree.process_frame
	await tree.process_frame
	await tree.process_frame
	var text_img: Image = null
	if vp.get_texture() != null:
		text_img = vp.get_texture().get_image()
	vp.queue_free()

	# 木纹底
	var wood_img := wood(max(size.x, size.y) * 2).get_image()
	wood_img.resize(size.x, size.y)
	# 文字像素叠到木板上（无头/离屏渲染失败时退化为纯木纹路牌）
	if text_img != null:
		for y in size.y:
			for x in size.x:
				var c := text_img.get_pixel(x, y)
				if c.a > 0.05:
					wood_img.set_pixel(x, y, c)
	return ImageTexture.create_from_image(wood_img)


static func hash_xy(x: int, y: int) -> float:
	var n := int(x * 374761393 + y * 668265263)
	n = (n ^ (n >> 13)) * 1274126177
	return float((n & 0xFFFFFFF) % 100000) / 100000.0
