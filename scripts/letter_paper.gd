class_name LetterPaper
extends StaticBody3D
## 血泊旁的纸条世界物件：旧作业本撕纸（程序纹理：纸纹/折痕/撕边/污渍）、
## 湿塑料感材质（roughness 低、无发光）、加入 interactable 组供玩家射线交互。
## 根节点即 StaticBody3D：射线命中本节点 → get_prompt()/interact() 直接可用。
## 位置固定（撞击点旁、花束边、血泊外），不随碎片漂移。

signal letter_paper_interacted   # 玩家按下 E 交互时发出（由控制器打开阅读 UI）

const PAPER_SIZE := Vector2(0.10, 0.14)   # 手写纸条尺寸（宽 10cm × 高 14cm）

var letter_available := false
var _outline: MeshInstance3D   # 黄线轮廓副本（射线命中时显示，平时隐藏）


const TILT_DEG := 65.0   # 纸条倾斜立起（靠碎片/花茎支撑观感）——平躺时相机水平射线打不到

func _ready() -> void:
	# 薄纸片：倾斜立起（底部贴路面，靠碎片支撑），手电可见、射线可命中
	var mi := MeshInstance3D.new()
	mi.name = "LetterMesh"
	var pm := PlaneMesh.new()
	pm.size = PAPER_SIZE
	mi.mesh = pm
	var mat := StandardMaterial3D.new()
	mat.albedo_texture = _paper_texture()
	mat.albedo_color = Color(1, 1, 1, 1)
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.roughness = 0.3            # 湿塑料表面：手电/闪电照射时轻微反光
	mat.metallic = 0.0
	mi.material_override = mat
	mi.rotation.x = deg_to_rad(TILT_DEG)   # 倾斜立起（纸片底部贴地）
	add_child(mi)

	# 交互碰撞体：0.6m 高的隐形宽容盒（视觉纸条仅 0.3m）——
	# 玩家在 1.5~2m 外自然低头看向地面即可命中，无需几乎垂直俯视
	var col := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = Vector3(0.25, 0.60, 0.25)
	col.shape = shape
	col.position = Vector3(0, 0.30, 0)
	add_child(col)
	add_to_group("interactable")

	# 黄线轮廓副本（背面放大细黄边；默认隐藏，射线命中时由 set_outlined 显示）
	_outline = MeshInstance3D.new()
	_outline.name = "LetterOutline"
	var om := PlaneMesh.new()
	om.size = PAPER_SIZE * 1.14
	_outline.mesh = om
	var outline_mat := StandardMaterial3D.new()
	outline_mat.albedo_color = Color(0.98, 0.80, 0.38, 0.85)   # 克制暖黄
	outline_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	outline_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	outline_mat.cull_mode = BaseMaterial3D.CULL_DISABLED         # 双面：从任何角度都可见放大黄边
	outline_mat.roughness = 0.8
	_outline.material_override = outline_mat
	_outline.rotation.x = mi.rotation.x
	_outline.position = mi.position
	_outline.visible = false
	add_child(_outline)


## 射线命中时显示、移开视线/超距立即隐藏（不闪烁、不常亮）
func set_outlined(on: bool) -> void:
	if _outline != null:
		_outline.visible = on


## 程序生成纸张纹理：米白旧纸 + 纸纹噪点 + 折痕线 + 撕边 + 污渍（原创，无版权问题）
func _paper_texture() -> ImageTexture:
	var s := 256
	var img := Image.create(s, s, false, Image.FORMAT_RGBA8)
	var rng := RandomNumberGenerator.new()
	rng.seed = 2026
	for y in s:
		for x in s:
			# 米白旧纸底 + 纸纹噪点
			var n := rng.randf_range(-0.06, 0.06)
			var paper := Color(0.84 + n, 0.80 + n, 0.68 + n)
			# 折痕（横向中线较暗）
			var fold := 1.0 - clampf(absf(y - s * 0.5) / (s * 0.045), 0.0, 1.0)
			paper = paper.darkened(fold * 0.22)
			# 边缘撕边（alpha：靠近边缘随机缺口）
			var edge := 1.0
			var dmin := minf(minf(x, s - 1 - x), minf(y, s - 1 - y))
			if dmin < 8:
				edge = clampf((dmin + rng.randf_range(-2.0, 1.0)) / 8.0, 0.0, 1.0)
			# 污渍（两处随机暗斑）
			var stain := 0.0
			for k in 2:
				var sx := 60 + k * 120 + int(rng.randf_range(-25, 25))
				var sy := 70 + k * 80 + int(rng.randf_range(-20, 20))
				var d2 := Vector2(x, y).distance_to(Vector2(sx, sy))
				if d2 < 26:
					stain += (1.0 - d2 / 26.0) * 0.35
			paper = paper.darkened(minf(stain, 0.3))
			img.set_pixel(x, y, Color(paper.r, paper.g, paper.b, edge * 0.98))
	return ImageTexture.create_from_image(img)


func get_prompt() -> String:
	return tr("INTERACT_READ_NOTE")


func interact() -> void:
	if not letter_available:
		return
	letter_paper_interacted.emit()
