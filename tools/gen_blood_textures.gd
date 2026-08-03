extends SceneTree
## 生成血泊纹理（原创程序生成，无版权问题）：初始血迹 / 不规则主血泊 / 雨水流痕。
## 颜色为暗酒红/黑红（低照度接近黑），带透明 Alpha 与不规则边缘。
## 运行：godot --headless --path <project> --script res://tools/gen_blood_textures.gd

const W := 512
const H := 512
const BLOOD := Color(0.50, 0.08, 0.09)   # 暗酒红（反照率提高：月光/环境光下可见，仍非鲜红）

var _rng := RandomNumberGenerator.new()

func _vnoise(x: float, y: float, seedv: int) -> float:
	# 简单值噪声：网格伪随机 + 平滑插值
	_rng.seed = seedv
	var gx := int(floor(x)); var gy := int(floor(y))
	var fx := x - gx; var fy := y - gy
	var f := func(ix: int, iy: int) -> float:
		_rng.seed = seedv + ix * 73856093 + iy * 19349663
		return _rng.randf()
	var v00: float = f.call(gx, gy); var v10: float = f.call(gx + 1, gy)
	var v01: float = f.call(gx, gy + 1); var v11: float = f.call(gx + 1, gy + 1)
	fx = fx * fx * (3.0 - 2.0 * fx); fy = fy * fy * (3.0 - 2.0 * fy)
	return lerpf(lerpf(v00, v10, fx), lerpf(v01, v11, fx), fy)

func _fbm(x: float, y: float, seedv: int, octaves: int = 4) -> float:
	var s := 0.0; var amp := 1.0; var freq := 1.0; var norm := 0.0
	for i in octaves:
		s += _vnoise(x * freq, y * freq, seedv + i * 101) * amp
		norm += amp; amp *= 0.5; freq *= 2.0
	return s / norm

## 主血泊：中心多斑点合并 + 边缘细分支
func _main_pool() -> Image:
	var img := Image.create(W, H, false, Image.FORMAT_RGBA8)
	var cx := W * 0.5; var cy := H * 0.5
	var rng2 := RandomNumberGenerator.new()
	rng2.seed = 31
	for y in H:
		for x in W:
			var nx := (x - cx) / W * 4.0
			var ny := (y - cy) / H * 4.0
			var dist := sqrt(nx * nx + ny * ny)
			var blob := 0.0
			# 4 个偏移斑点合并 → 不规则整体
			for k in 4:
				var ox := rng2.randf_range(-0.9, 0.9)
				var oy := rng2.randf_range(-0.9, 0.9)
				var d2 := sqrt((nx - ox) * (nx - ox) + (ny - oy) * (ny - oy))
				blob = maxf(blob, 1.0 - d2 / 1.35)
			# 边缘噪声扰动 → 细分支
			var edge := _fbm(nx * 1.5 + 5.0, ny * 1.5 + 7.0, 42)
			var val := blob * 0.7 + edge * 0.3
			var a := clampf((val - 0.30) / 0.3, 0.0, 1.0)   # 阈值降低 → 血泊形状更大更明显
			a = pow(a, 0.75)   # 边缘羽化
			img.set_pixel(x, y, Color(BLOOD.r, BLOOD.g, BLOOD.b, a * 0.96))
	return img

## 初始小血迹：单个小斑点
func _initial_pool() -> Image:
	var img := Image.create(W, H, false, Image.FORMAT_RGBA8)
	for y in H:
		for x in W:
			var nx := (x - W * 0.5) / W * 3.0
			var ny := (y - H * 0.5) / H * 3.0
			var dist := sqrt(nx * nx + ny * ny)
			var edge := _fbm(nx * 2.0 + 3.0, ny * 2.0 + 9.0, 17)
			var val := (1.0 - dist / 1.0) * 0.8 + edge * 0.2
			var a := clampf((val - 0.30) / 0.32, 0.0, 1.0)
			img.set_pixel(x, y, Color(BLOOD.r, BLOOD.g, BLOOD.b, a * 0.96))
	return img

## 雨水流痕：细长条沿一个方向 + 少量分叉
func _runnel() -> Image:
	var img := Image.create(W, H, false, Image.FORMAT_RGBA8)
	for y in H:
		for x in W:
			# 沿 +x 延伸的细条，中心线带噪声弯曲
			var t := float(x) / W * 5.0
			var bend := (_fbm(t * 0.8, float(y) / H * 2.0, 55) - 0.5) * 1.2
			var cy := H * 0.5 + bend * H * 0.08
			var wdt := H * 0.05 * (0.6 + _fbm(t * 1.5, 3.0, 66) * 0.8)
			var a := clampf(1.0 - absf(y - cy) / wdt, 0.0, 1.0)
			a = pow(a, 0.7)
			# 头部渐弱（延伸感）
			a *= clampf(t / 0.6, 0.0, 1.0)
			img.set_pixel(x, y, Color(BLOOD.r, BLOOD.g, BLOOD.b, a * 0.85))
	return img

func _save(img: Image, path: String) -> void:
	img.save_png(path)
	print("TEXTURE WRITTEN " + path)

func _initialize() -> void:
	_save(_initial_pool(), "res://assets/textures/blood_initial.png")
	_save(_main_pool(), "res://assets/textures/blood_main.png")
	_save(_runnel(), "res://assets/textures/blood_runnel.png")
	quit(0)
