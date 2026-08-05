extends Node3D
## 场景生成器：在运行时搭建整条乡间小巷。
## 左侧一排树（Blender 写实 GLB），右侧中国农村民居（Blender GLB），
## 路灯幽暗，月光与雾。

const LeafSystemScript := preload("res://scripts/leaf_system.gd")
const DoorScript := preload("res://scripts/door.gd")
const DoorInteractAreaScript := preload("res://scripts/door_interact_area.gd")
const CourtyardGateScript := preload("res://scripts/courtyard_gate.gd")
const LightFlickerScript := preload("res://scripts/light_flicker.gd")
const WindowGlowScript := preload("res://scripts/window_glow.gd")
const TextureGenScript := preload("res://scripts/texture_gen.gd")
const AudioSynthScript := preload("res://scripts/audio_synth.gd")
const WorldBoundariesScript := preload("res://scripts/world_boundaries.gd")

const ROAD_HALF := 1.65          # 路面半宽
const LANE_LEN := 220.0          # 巷子全长（z 从 -110 到 +110）
const LAMP_SPACING := 17.0
const LAMP_X := 3.05
const BARRIER_Z := 111.0         # 世界围挡 z（world_boundaries.gd 同值）：矮墙延伸/道路端围挡对齐

# Blender 生成的写实树 GLB（0-3 阔叶 / 4-6 松树 / 7-9 老树）
const TREE_GLBS := [
	"res://assets/trees/tree_00.glb", "res://assets/trees/tree_01.glb",
	"res://assets/trees/tree_02.glb", "res://assets/trees/tree_03.glb",
	"res://assets/trees/tree_04.glb", "res://assets/trees/tree_05.glb",
	"res://assets/trees/tree_06.glb", "res://assets/trees/tree_07.glb",
	"res://assets/trees/tree_08.glb", "res://assets/trees/tree_09.glb",
	"res://assets/trees/tree_10.glb",
]
## 各树变体的生成高度（米），用于按目标高度缩放
const TREE_HEIGHTS := [10.5, 8.5, 12.0, 9.5, 11.0, 9.0, 13.0, 8.0, 9.5, 7.0, 6.0]

# Blender 生成的中国农村民居 GLB
const HOUSE_GLBS := [
	"res://assets/houses/house_00.glb", "res://assets/houses/house_01.glb",
	"res://assets/houses/house_02.glb", "res://assets/houses/house_03.glb",
	"res://assets/houses/house_04.glb", "res://assets/houses/house_05.glb",
]
## 各房屋变体的 [面宽, 进深, 层数]
const HOUSE_WH := [
	[12.0, 8.0, 1], [13.5, 8.5, 2], [11.5, 7.5, 1],
	[14.0, 9.0, 2], [12.5, 8.0, 2], [11.0, 7.5, 1],
]

var houses: Array = []           # 房屋根节点（环境事件定位用）
var lights: Array = []           # 所有路灯灯光（阴影优化用）
var flicker_lights: Array = []   # 坏灯（乱闪事件用）
var leaf_wind_mats: Array = []   # 叶片风动画材质（wind.gd 逐帧更新风力）
var trees: Array = []            # 所有树节点（3D 树叶摩擦声源定位用）
var wet_mats: Array = []         # 湿润材质注册表：[mat, kind, base_rough, base_albedo]（雷暴系统按 rain_wetness 调整）
var special_house: Node3D        # 红灯笼那户人家（雷暴叙事引导定位用）
var special_door: Node3D         # 该户门洞锚点（HouseDoorRoot，贴前墙门洞前缘）
var special_door_interact_area: Node3D  # 该户门口敲门交互区（HouseDoorInteractArea）
var special_lantern: Node3D      # 该户红灯笼（雷暴中摇摆）
var special_lantern_mat: StandardMaterial3D  # 红灯笼发光材质（断电/复明联动）
var special_lantern_light: OmniLight3D       # 红灯笼灯光（断电/复明联动）
var special_window: Node3D       # 该户一层第一扇窗（闪灯窗，最终阶段女儿剪影位）
var special_window_glow: Node3D  # 该窗的 WindowGlow（女儿出现后停闪）
var courtyard_gate: Node3D       # 院墙门（CourtyardGate，红灯笼户正对处）
var window_glows: Array = []          # 统一注册表：全村窗户亮光（每扇窗一个 WindowGlow，
	                                  # 全巷断电 set_lit(false) / 敲门后单户恢复都从这里驱动）
var house_glow_counts: Dictionary = {}  # 房屋 → 该户窗户 glow 数量（调试/验收报告用）
var _t := 0.0


func build() -> void:
	_build_ground()
	_build_road()
	_build_trees()
	_build_houses()
	_build_boundary_walls()
	_build_courtyard_gate()
	_build_streetlights()
	_build_puzzle_tree()
	_build_scatter()
	_build_left_grass()
	_build_world_boundaries()
	_build_moon()
	_report_window_glow_registry()
	var leaves: Node3D = LeafSystemScript.new()
	add_child(leaves)


## 把带起止参数的子构建器包装成无参阶段闭包（参数在创建时按值捕获）
func _stage_chunk(fn: Callable, r0: int, r1: int) -> Callable:
	return func(): fn.call(r0, r1)


## 分阶段构建（加载流程用）：与 build() 生成内容完全相同、随机序列逐项一致，
## 但按阶段切块返回；main.gd 每阶段执行后让出一帧并汇报进度。
## 返回的 Callable 数组按顺序执行后即完成全部世界生成（含月亮/叶片系统）。
func build_stages() -> Array:
	var st: Array = []
	var forest := func(r0: int, r1: int): _build_left_forest(r0, r1)
	var wall := func(r0: int, r1: int): _build_right_tree_wall(r0, r1)
	var houses_fn := func(r0: int, r1: int): _build_houses(r0, r1)
	var lamps := func(r0: int, r1: int): _build_streetlights(r0, r1)
	var scatter_fn := func(r0: int, r1: int): _build_scatter(r0, r1)
	var grass_fn := func(r0: int, r1: int): _build_left_grass(r0, r1)
	st.append(func(): _build_ground())
	st.append(func(): _build_road())
	# 行道树（约 12 棵，独立一阶段；GLB 由加载界面预载）
	st.append(func(): _build_roadside_trees())
	# 左侧树林：300 棵分 12 块（每块 25 棵，约一帧）
	for c in [[0, 25], [25, 50], [50, 75], [75, 100], [100, 125], [125, 150],
			[150, 175], [175, 200], [200, 225], [225, 250], [250, 275], [275, 300]]:
		st.append(_stage_chunk(forest, c[0], c[1]))
	# 右侧树墙 40 棵分 2 块 + 地平线林带 24 棵
	st.append(_stage_chunk(wall, 0, 20))
	st.append(_stage_chunk(wall, 20, 40))
	st.append(func(): _build_horizon_trees())
	# 房屋：7 户逐户一阶段（GLB 已预载）
	for i in 7:
		st.append(_stage_chunk(houses_fn, i, i + 1))
	st.append(func(): _build_boundary_walls())
	st.append(func(): _build_courtyard_gate())
	# 路灯：14 盏分 5 块
	for c in [[0, 3], [3, 6], [6, 9], [9, 12], [12, 14]]:
		st.append(_stage_chunk(lamps, c[0], c[1]))
	st.append(func(): _build_puzzle_tree())
	# 散落杂物：58 项分 6 块
	for c in [[0, 10], [10, 20], [20, 30], [30, 40], [40, 50], [50, 58]]:
		st.append(_stage_chunk(scatter_fn, c[0], c[1]))
	# 左侧树林地面细节：335 项分 14 块
	for c in [[0, 25], [25, 50], [50, 75], [75, 100], [100, 125], [125, 150],
			[150, 175], [175, 200], [200, 225], [225, 250], [250, 275],
			[275, 300], [300, 320], [320, 335]]:
		st.append(_stage_chunk(grass_fn, c[0], c[1]))
	st.append(func(): _build_world_boundaries())
	st.append(func(): _build_moon_and_leaves())
	return st


func _build_moon_and_leaves() -> void:
	_build_moon()
	_report_window_glow_registry()
	var leaves: Node3D = LeafSystemScript.new()
	add_child(leaves)


## 敲树互动专用树：固定生成在第二盏灯（lamp_index=3, z=59）正对面的墙边——
## 灯在右侧（x=3.05），树在左侧墙外（x=-5.2），z 与灯对齐；树冠伸到墙边，
## 玩家在墙内可敲到低枝。puzzle_key_tree 唯一标识（不依赖随机树）。
func _build_puzzle_tree() -> void:
	var t: Node3D = _make_tree(10.0, 1)
	t.position = Vector3(-5.2, 0.0, 59.0)   # 第二盏灯正对面（左侧墙外，z 对齐）
	t.rotation.y = 0.0
	add_child(t)
	_add_trunk_collider(t.position, 1.0)
	t.set_meta("puzzle_key_tree", true)
	print("[World] 敲树互动树已生成：%s（第二盏灯 z=59 正对面）" % t.name)


# ---------- 两侧连续矮砖墙：每块砖独立建模摆放（MultiMesh 合并渲染），错缝顺砌 ----------
func _build_boundary_walls() -> void:
	# z 延伸至 ±111：与道路两端围挡（WorldBoundaries RoadStart/RoadEndBarrier）端部重叠，
	# 封死"绕过墙端钻入树林/田野"的入口（原 -107~107 两端各有 3~4m 缺口）。
	_build_brick_wall(-(ROAD_HALF + 1.1), -BARRIER_Z, BARRIER_Z)  # 左侧：路肩外 1.1m
	# 右侧：特殊户（红灯笼，z=-2.0）正对处开院门门洞（z∈[-3.5,-0.5]，宽 3.0m，正对房屋正门）
	_build_brick_wall(ROAD_HALF + 1.1, -BARRIER_Z, BARRIER_Z, [-3.5, -0.5])


func _build_brick_wall(wx: float, z0: float, z1: float, gap: Array = [], parent: Node3D = null) -> void:
	# 缺口：gap=[gap_z0, gap_z1] 在墙中开一段门洞（碰撞/视觉均断开）
	# parent：可选父节点（WorldBoundaries 复用本生成器时挂到围挡子树下）
	if parent == null:
		parent = self
	var segs: Array = []
	if gap.is_empty():
		segs = [[z0, z1]]
	else:
		if gap[0] > z0:
			segs.append([z0, gap[0]])
		if gap[1] < z1:
			segs.append([gap[1], z1])
	# 墙体基础：一块深色平面（灰缝底色），砖块凸出其上，砖缝由底色形成
	var mortar_mat := StandardMaterial3D.new()
	mortar_mat.albedo_color = Color(0.16, 0.16, 0.18)
	mortar_mat.roughness = 1.0
	wet_mats.append([mortar_mat, "mortar", 1.0, mortar_mat.albedo_color])
	for seg in segs:
		var back := MeshInstance3D.new()
		var back_mesh := BoxMesh.new()
		back_mesh.size = Vector3(0.16, 1.05, seg[1] - seg[0])
		back_mesh.material = mortar_mat
		back.mesh = back_mesh
		back.position = Vector3(wx, 0.525, (seg[0] + seg[1]) * 0.5)
		parent.add_child(back)

	# 砖材质：青砖旧化纹理，亮度足够；带按世界高度的湿润着色（雷暴时只湿下部）
	var brick_mat := ShaderMaterial.new()
	brick_mat.shader = _wet_brick_shader()
	brick_mat.set_shader_parameter("albedo_tex", TextureGenScript.brick_face())
	brick_mat.set_shader_parameter("brick_color", Color(1.7, 1.7, 1.75, 1.0))
	brick_mat.set_shader_parameter("rain_wetness", 0.0)
	wet_mats.append([brick_mat, "brick", 0.0, Color.WHITE])

	# 砖：3 层错缝顺砌（矮墙，不挡视线），每块砖凸出墙面，形成明显砖缝与明暗
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = true
	var brick := BoxMesh.new()
	brick.size = Vector3(0.3, 0.3, 0.7)
	mm.mesh = brick
	var rows := 3
	var bricks_per := int((z1 - z0) / 0.78) + 2
	mm.instance_count = rows * bricks_per
	var idx := 0
	for row in rows:
		var y := 0.15 + row * 0.335  # 砖高 0.3，行距 0.335 → 3.5cm 灰缝
		var off := 0.39 if row % 2 == 1 else 0.0  # 错缝半砖
		for b in bricks_per:
			if randf() < 0.03:
				continue  # 缺砖豁口
			var z := z0 - 0.39 + b * 0.78 + off
			if z > z1 + 0.7:
				continue
			if not gap.is_empty() and z > gap[0] - 0.5 and z < gap[1] + 0.5:
				continue  # 门洞缺口：不铺砖
			# 每块砖独立建模：凸出幅度（关键！形成砖缝阴影）、旋转、尺寸、颜色
			var xform := Transform3D(
				Basis.from_euler(Vector3(0, randf_range(-0.04, 0.04), 0)),
				Vector3(wx + randf_range(-0.02, 0.02), y + randf_range(-0.012, 0.012), z + randf_range(-0.03, 0.03)))
			xform = xform.scaled(Vector3(randf_range(0.9, 1.08), randf_range(0.86, 1.12), randf_range(0.85, 1.1)))
			mm.set_instance_transform(idx, xform)
			# 色差：明暗大范围 + 冷暖/苔藓偏色
			var shade := randf_range(0.65, 1.4)
			var warm := randf_range(0.9, 1.15)
			var green := randf_range(0.85, 1.1)
			if randf() < 0.2:
				green *= randf_range(0.8, 1.4)  # 苔藓发绿
			mm.set_instance_color(idx, Color(shade, shade * green, shade * warm, 1.0))
			idx += 1
	mm.instance_count = idx
	var mmi := MultiMeshInstance3D.new()
	mmi.multimesh = mm
	mmi.material_override = brick_mat
	parent.add_child(mmi)

	# 墙顶压顶石（整石条，微暗）
	var cap_mat := StandardMaterial3D.new()
	cap_mat.albedo_color = Color(0.26, 0.25, 0.27)
	cap_mat.roughness = 0.9
	wet_mats.append([cap_mat, "cap", 0.9, cap_mat.albedo_color])
	var z := z0
	while z < z1:
		if not gap.is_empty() and z + 1.6 > gap[0] and z + 1.6 < gap[1]:
			z += 3.2
			continue  # 门洞缺口：不铺压顶石
		var cap := MeshInstance3D.new()
		var cm := BoxMesh.new()
		cm.size = Vector3(0.42, 0.13, 3.2)
		cm.material = cap_mat
		cap.mesh = cm
		cap.position = Vector3(wx + randf_range(-0.01, 0.01), 1.05, z + 1.6)
		cap.rotation.y = randf_range(-0.01, 0.01)
		parent.add_child(cap)
		z += 3.2

	# 连续碰撞体（有门洞缺口时分段，保证墙体全程无缺口、门洞处畅通）
	for seg in segs:
		var sb := StaticBody3D.new()
		var col := CollisionShape3D.new()
		var shape := BoxShape3D.new()
		shape.size = Vector3(0.8, 1.2, seg[1] - seg[0])
		col.shape = shape
		col.position = Vector3(wx, 0.6, (seg[0] + seg[1]) * 0.5)
		sb.add_child(col)
		parent.add_child(sb)


# ---------- 世界边界围挡（WorldBoundaries）：封闭未搭建/不可游玩区域 ----------
## 在 _build_left_grass 之后调用（房屋已生成）。围挡逻辑全部收在 world_boundaries.gd，
## 不散落到雨/字幕/剧情脚本。
func _build_world_boundaries() -> void:
	var wb: Node3D = WorldBoundariesScript.new()
	wb.name = "WorldBoundaries"
	add_child(wb)
	wb.build(self)
	print("[World] 世界围挡已生成：%s" % wb.name)


## 红灯笼房屋院墙门：铰链在门洞南端 (GATE_X, 0, -3.5)，门板覆盖门洞 z∈[-3.5,-0.5]、
## 向院内（+x）开启。墙洞已在 _build_boundary_walls 的 gap 参数中开出。
func _build_courtyard_gate() -> void:
	var gate: Node3D = CourtyardGateScript.new()
	gate.name = "CourtyardGate"
	gate.position = Vector3(ROAD_HALF + 1.1, 0.0, -3.5)   # 铰链 = 门洞南端
	add_child(gate)
	gate.register_wet(wet_mats)   # 门板材质加入雷暴湿润（同栅栏）
	courtyard_gate = gate
	print("[World] 院门已生成：%s（铰链 %s）" % [gate.name, gate.position])


# ---------- 地面 ----------
func _build_ground() -> void:
	var mat := StandardMaterial3D.new()
	mat.albedo_texture = TextureGenScript.grass()
	mat.albedo_color = Color(0.75, 0.8, 0.78, 1.0)
	mat.roughness = 1.0
	var plane := MeshInstance3D.new()
	var plane_mesh := PlaneMesh.new()
	plane_mesh.size = Vector2(520, 520)
	plane_mesh.material = mat
	plane.mesh = plane_mesh
	add_child(plane)
	# 地面碰撞
	var sb := StaticBody3D.new()
	var col := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = Vector3(520, 1, 520)
	col.shape = shape
	col.position = Vector3(0, -0.5, 0)
	sb.add_child(col)
	add_child(sb)


# ---------- 路面与路肩 ----------
func _build_road() -> void:
	# 柏油路
	var asphalt := StandardMaterial3D.new()
	asphalt.albedo_texture = load("res://assets/textures/asphalt_diff.jpg")
	asphalt.roughness_texture = load("res://assets/textures/asphalt_rough.jpg")
	asphalt.normal_texture = load("res://assets/textures/asphalt_normal.jpg")
	asphalt.albedo_color = Color(0.5, 0.53, 0.58, 1.0)  # 夜里压暗
	asphalt.roughness = 1.0
	asphalt.uv1_scale = Vector3(2.0, LANE_LEN * 0.38, 1.0)  # 沿巷子拉伸平铺
	wet_mats.append([asphalt, "road", 1.0, asphalt.albedo_color])
	var road := MeshInstance3D.new()
	var road_mesh := BoxMesh.new()
	road_mesh.size = Vector3(ROAD_HALF * 2, 0.16, LANE_LEN)
	road_mesh.material = asphalt
	road.mesh = road_mesh
	road.position = Vector3(0, 0.08, 0)
	add_child(road)
	# 路碰撞（顶面与路面视觉一致，不形成爬不上去的台阶）
	var sb := StaticBody3D.new()
	var col := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = Vector3(ROAD_HALF * 2, 0.16, LANE_LEN)
	col.shape = shape
	col.position = Vector3(0, 0.08, 0)
	sb.add_child(col)
	add_child(sb)

	# 两侧泥土路肩（带碰撞：高度低于路面，玩家可以自由走上走下）
	var dirt_mat := StandardMaterial3D.new()
	dirt_mat.albedo_texture = TextureGenScript.dirt()
	dirt_mat.roughness = 1.0
	dirt_mat.uv1_scale = Vector3(2.0, LANE_LEN * 0.2, 1.0)
	wet_mats.append([dirt_mat, "dirt", 1.0, dirt_mat.albedo_color])
	for side in [-1.0, 1.0]:
		var shoulder := MeshInstance3D.new()
		var sh_mesh := BoxMesh.new()
		sh_mesh.size = Vector3(1.5, 0.1, LANE_LEN)
		sh_mesh.material = dirt_mat
		shoulder.mesh = sh_mesh
		shoulder.position = Vector3(side * (ROAD_HALF + 0.75), 0.04, 0)
		add_child(shoulder)
		var sh_sb := StaticBody3D.new()
		var sh_col := CollisionShape3D.new()
		var sh_shape := BoxShape3D.new()
		sh_shape.size = Vector3(1.5, 0.18, LANE_LEN)
		sh_col.shape = sh_shape
		sh_col.position = Vector3(side * (ROAD_HALF + 0.75), 0.09, 0)
		sh_sb.add_child(sh_col)
		add_child(sh_sb)


# ---------- 树：左侧一片树林 + 右侧树墙 + 地平线林带（Blender 写实 GLB）----------
func _build_trees() -> void:
	_build_roadside_trees()
	_build_left_forest(0, 300)
	_build_right_tree_wall(0, 40)
	_build_horizon_trees()


## 行道树：紧贴路肩的一排大树（范围收在石墙之内）。
## 整排独立一阶段（约 12 棵；顺序与随机序列与 build() 一致）。
func _build_roadside_trees() -> void:
	var z := -LANE_LEN * 0.5 + 3.0
	var i := 0
	while z < LANE_LEN * 0.5 - 4.0:
		var h := randf_range(8.0, 13.0)
		var t: Node3D = _make_tree(h, i % 3)
		t.position = Vector3(-(ROAD_HALF + 3.4) - randf_range(0.0, 2.4), 0, z + randf_range(-1.2, 1.2))  # 在石墙之后
		t.rotation.y = randf() * TAU
		add_child(t)
		_add_trunk_collider(t.position, h * 0.1)
		i += 1
		z += randf_range(3.6, 5.2)  # 加密：树与树之间不留能钻过去的缝


## 右侧深处的树墙（避开放大的房屋区），支持按棵范围分块
func _build_right_tree_wall(n0: int, n1: int) -> void:
	for n in range(n0, n1):
		var h := randf_range(13.0, 24.0)
		var t: Node3D = _make_tree(h, randi() % 3)
		var dx: float = 30.0 + randf_range(0.0, 22.0)
		t.position = Vector3(dx, 0, randf_range(-LANE_LEN * 0.55, LANE_LEN * 0.55))
		t.rotation.y = randf() * TAU
		add_child(t)


## 更远处的地平线林带（巨大剪影，隐入雾中），独立一阶段
func _build_horizon_trees() -> void:
	for k in 24:
		var t: Node3D = _make_tree(randf_range(20.0, 40.0), randi() % 3)
		var side := 1.0 if randf() < 0.5 else -1.0
		t.position = Vector3(side * randf_range(34.0, 95.0), 0, randf_range(-170.0, 170.0))
		add_child(t)


## 左侧树林：从墙后整片铺开，密度随深度衰减（路边最密）；
## 以阔叶冠层大树为主，混入松树与老树，树型随机旋转。
## k0/k1：按棵范围（分阶段用，与 build() 的完整范围随机序列一致）。
func _build_left_forest(k0: int, k1: int) -> void:
	for k in range(k0, k1):
		var x := -8.0 - pow(randf(), 1.6) * 110.0  # 越深越稀疏
		var z := randf_range(-LANE_LEN * 0.55, LANE_LEN * 0.55)
		var roll := randf()
		var style := 0
		var h: float
		if roll < 0.55:
			style = 0  # 阔叶冠层
			h = randf_range(14.0, 26.0)
		elif roll < 0.85:
			style = 1  # 松树
			h = randf_range(11.0, 22.0)
		else:
			style = 2  # 老树
			h = randf_range(9.0, 18.0)
		var t: Node3D = _make_tree(h, style)
		t.position = Vector3(x, 0, z)
		t.rotation.y = randf() * TAU
		add_child(t)


## 生成一棵树：全部替换为新阔叶树 tree_10，按目标高度缩放；树皮随机色调（纹理乘色）
func _make_tree(height: float, style: int) -> Node3D:
	var idx := 10
	var t: Node3D = load(TREE_GLBS[idx]).instantiate()
	var s: float = height / TREE_HEIGHTS[idx] * randf_range(0.88, 1.12)
	t.scale = Vector3.ONE * s
	for mi in t.find_children("*", "MeshInstance3D", true, false):
		var m: Mesh = mi.mesh
		for surf in m.get_surface_count():
			var mat: Material = m.surface_get_material(surf)
			if mat and "Bark" in mat.resource_name:
				var dup: StandardMaterial3D = mat.duplicate()
				# 暖棕色调变化（r >= g >= b，保持树皮色相，杜绝染绿）
				var r := randf_range(0.85, 1.15)
				var g := r * randf_range(0.78, 0.95)
				var b := g * randf_range(0.72, 0.9)
				dup.albedo_color = Color(r, g, b)
				mi.set_surface_override_material(surf, dup)
	# 叶片挂风动画着色器（随风抖动）
	_apply_leaf_wind(t)
	trees.append(t)
	return t


const TREE_WIND_SHADER := """shader_type spatial;
render_mode cull_disabled;
uniform vec4 albedo : source_color = vec4(0.1, 0.24, 0.075, 1.0);
uniform float wind_strength : hint_range(0.0, 1.0) = 0.0;
uniform float wind_phase : hint_range(0.0, 6.28) = 0.0;

void vertex() {
	// 每棵树相位不同（按世界位置），相邻叶片相位也错开 → 各自抖动
	float ph = wind_phase + MODEL_MATRIX[3].x * 0.7 + MODEL_MATRIX[3].z * 1.3;
	float h = clamp((VERTEX.y - 1.0) / 5.0, 0.0, 1.0);   // 越高摆幅越大
	float amp = wind_strength * (0.012 + 0.05 * h);
	float t = TIME * 2.2;
	VERTEX.x += (sin(t + ph + VERTEX.y * 0.8 + VERTEX.z * 0.6) * 0.7 + sin(t * 1.7 + ph * 2.0) * 0.3) * amp;
	VERTEX.z += (cos(t * 1.3 + ph + VERTEX.x * 0.5) * 0.6 + cos(t * 2.1 + ph * 1.3) * 0.4) * amp;
}

void fragment() {
	ALBEDO = albedo.rgb;
	ROUGHNESS = 0.6;
}
"""

var _wind_shader: Shader


func _leaf_wind_shader() -> Shader:
	if _wind_shader == null:
		_wind_shader = Shader.new()
		_wind_shader.code = TREE_WIND_SHADER
	return _wind_shader


## 把树的叶片材质替换为风动画着色器（树皮不动），记录到 leaf_wind_mats 供 Wind 更新
func _apply_leaf_wind(t: Node3D) -> void:
	var sh := _leaf_wind_shader()
	for mi in t.find_children("*", "MeshInstance3D", true, false):
		var m: Mesh = mi.mesh
		for surf in m.get_surface_count():
			var mat: Material = m.surface_get_material(surf)
			if mat == null or not ("Leaf" in mat.resource_name):
				continue
			var sm := ShaderMaterial.new()
			sm.shader = sh
			if mat is BaseMaterial3D:
				sm.set_shader_parameter("albedo", (mat as BaseMaterial3D).albedo_color)
			sm.set_shader_parameter("wind_strength", 0.0)
			sm.set_shader_parameter("wind_phase", randf() * TAU)
			mi.set_surface_override_material(surf, sm)
			leaf_wind_mats.append(sm)


# ---------- 雷暴湿润：砖墙按世界高度只湿下部 ----------
const WET_BRICK_SHADER := """shader_type spatial;
uniform sampler2D albedo_tex : source_color;
uniform vec4 brick_color : source_color = vec4(1.0, 1.0, 1.0, 1.0);
uniform float rain_wetness : hint_range(0.0, 1.0) = 0.0;

varying vec3 world_pos;

void vertex() {
	world_pos = (INV_VIEW_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	vec3 albedo = texture(albedo_tex, UV).rgb * brick_color.rgb;
	// 墙高约 1.05m：只湿下部约 40%（世界 Y 越低越湿），rain_wetness=0 时与原来完全一致
	float h = 1.0 - clamp(world_pos.y / 1.1, 0.0, 1.0);
	float wet = rain_wetness * smoothstep(0.35, 0.95, h);
	ALBEDO = mix(albedo, albedo * 0.78, wet);
	ROUGHNESS = mix(0.95, 0.42, wet);
	SPECULAR = mix(0.0, 0.5, wet);
}
"""

var _wet_brick_shader_res: Shader


func _wet_brick_shader() -> Shader:
	if _wet_brick_shader_res == null:
		_wet_brick_shader_res = Shader.new()
		_wet_brick_shader_res.code = WET_BRICK_SHADER
	return _wet_brick_shader_res


## 收集房屋表面材质（非自发光）→ 湿润注册表。
## 做法：复制一份材质挂 surface override，GLB 内原始材质原封不动（同 _make_tree 的树皮/叶片处理）。
func _register_house_wet_materials(house: Node3D) -> void:
	for mi in house.find_children("*", "MeshInstance3D", true, false):
		var m: Mesh = mi.mesh
		if m == null:
			continue
		for surf in m.get_surface_count():
			var mat: Material = m.surface_get_material(surf)
			if mat == null or not (mat is BaseMaterial3D):
				continue
			var bm := mat as BaseMaterial3D
			if bm.emission_enabled:
				continue  # 窗户/灯笼/灯泡等发光面不管
			if bm.transparency != BaseMaterial3D.TRANSPARENCY_DISABLED:
				continue  # 门缝光等透明面不管
			var dup: StandardMaterial3D = bm.duplicate()
			mi.set_surface_override_material(surf, dup)
			wet_mats.append([dup, "house", bm.roughness, bm.albedo_color])


func _add_trunk_collider(pos: Vector3, r: float) -> void:
	var sb := StaticBody3D.new()
	sb.position = pos
	var col := CollisionShape3D.new()
	var shape := CylinderShape3D.new()
	shape.radius = maxf(r, 0.4)
	shape.height = 3.5
	col.shape = shape
	col.position = Vector3(0, shape.height * 0.5, 0)
	sb.add_child(col)
	add_child(sb)


# ---------- 右侧房屋：Blender 生成的中国农村民居 GLB ----------
func _build_houses(i0: int = 0, i1: int = 7) -> void:
	var house_zs := [-86.0, -58.0, -30.0, -2.0, 26.0, 54.0, 82.0]
	var special_idx := 3  # 中间那户是最"特别"的
	for idx in range(i0, i1):
		var hz: float = house_zs[idx]
		var is_special := idx == special_idx
		var hidx := 1 if is_special else randi() % HOUSE_GLBS.size()  # 特别户固定用两层青砖
		var house: Node3D = load(HOUSE_GLBS[hidx]).instantiate()
		house.position = Vector3(14.5 + randf_range(0.0, 2.0), 0, hz)
		add_child(house)
		houses.append(house)
		var wh: Array = HOUSE_WH[hidx]
		# x 向收缩到墙面（此前 +1.2 让碰撞盒突出前墙 0.6m，会抢在门口木门前被
		# 交互射线命中，导致 [E] 敲门永远不显示——按真实墙面收口）
		_add_house_collider_box(house, Vector3(wh[1], wh[2] * 3.3 + 2.8, wh[0] + 1.8))
		_add_window_glows(house, wh, is_special)  # 夜里窗户暖光
		_build_slate_path(hz, wh[1])   # 门前石板路
		_build_fence(hz, wh[0])        # 院前木栅栏
		if is_special:
			_build_special_house(house, wh)
		_register_house_wet_materials(house)  # 房屋表面材质 → 湿润注册表（复制 override，不替换 GLB 原材质）


## 给 GLB 房屋的正面贴上暖光窗（夜间发光，支持呼吸式明灭）
func _add_window_glows(house: Node3D, wh: Array, is_special: bool) -> void:
	var w: float = wh[0]
	var d: float = wh[1]
	var floors: int = wh[2]
	var front := -d * 0.5 - 0.16
	var win_zs := [w * 0.28, -w * 0.28]
	var wi := 0
	for fl in floors:
		var wy := fl * 3.3 + 1.8
		for wz in win_zs:
			var q := MeshInstance3D.new()
			q.name = "WindowQuad%d" % wi
			var qm := PlaneMesh.new()
			qm.orientation = PlaneMesh.FACE_Z   # 竖直面（默认 FACE_Y 水平会躺倒成"垂直于墙的横条"）
			qm.size = Vector2(1.15, 1.35)
			var mat := StandardMaterial3D.new()
			mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
			mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
			mat.albedo_color = Color(1.0, 0.72, 0.42, 0.95)
			mat.emission_enabled = true
			mat.emission = Color(1.0, 0.68, 0.34)
			mat.emission_energy_multiplier = randf_range(0.9, 1.4)
			qm.material = mat
			q.mesh = qm
			q.position = Vector3(front, wy, wz)
			q.rotation.y = -PI / 2.0  # 面向 -x（朝路）
			house.add_child(q)
			var glow: Node3D = WindowGlowScript.new()
			glow.name = "WindowGlow%d" % wi
			glow.mat = mat
			glow.base_albedo = mat.albedo_color   # 捕获亮窗反照率（断电黑窗后恢复用）
			glow.flicker = is_special and fl == 0 and wi == 0
			house.add_child(glow)
			window_glows.append(glow)                          # 统一注册：断电全灭/单户恢复都走注册表
			house_glow_counts[house] = house_glow_counts.get(house, 0) + 1
			if is_special and fl == 0 and wi == 0:
				special_window = q          # 最终阶段女儿剪影位
				special_window_glow = glow
			wi += 1


# ---------- 特别的那户人家（红灯笼 + 门洞 + 门口闪灯）----------
func _build_special_house(house: Node3D, wh: Array) -> void:
	var w: float = wh[0]
	var d: float = wh[1]
	var floors: int = wh[2]
	var wall_h := floors * 3.3
	var roof_h := 2.0 + w * 0.09
	var front := -d * 0.5

	# 门洞锚点（HouseDoorRoot）：贴在真实墙面（front=-d*0.5）。GLB（house_01.glb）
	# 墙面就在规格面——没有 1.32m 凸出（凸出的只有门槛，门槛 x∈[-5.575,-5.45]）。
	# 墙面上是 GLB 内建的一扇闭合木门（wood surface 中 1.5×2.3 的门板，与窗框
	# 共享同一 surface，非独立网格——无法单独旋转，开门动画需先在 Blender 中
	# 把门板拆成独立对象）。唯一交互是敲门（交互区/真门碰撞 → 敲门序列）。
	var door: StaticBody3D = DoorScript.new()
	door.position = Vector3(front, 0, 0)
	door.rotation.y = -PI / 2.0
	door.build_door()
	house.add_child(door)
	special_door = door
	special_house = house

	# 敲门交互区（HouseDoorInteractArea）：紧贴真门表面——面向玩家的一面在
	# 门板前 0.06m（0.03~0.08 规范内），覆盖整扇门 + 门框（1.7×2.5）。
	# 射线命中真门任意可见位置都解析到这里；RealHouseDoorCollision 同转发。
	var area := DoorInteractAreaScript.new()
	area.name = "HouseDoorInteractArea"
	area.position = Vector3(0, 1.25, 0.14)
	door.add_child(area)
	var area_col := CollisionShape3D.new()
	var area_shape := BoxShape3D.new()
	area_shape.size = Vector3(1.7, 2.5, 0.1)
	area_col.shape = area_shape
	area.add_child(area_col)
	special_door_interact_area = area

	# 门口闪烁的灯泡（"灯丝快断"那种）
	var flicker_light: OmniLight3D = LightFlickerScript.new()
	flicker_light.broken = true
	flicker_light.light_color = Color(1.0, 0.8, 0.5)
	flicker_light.light_energy = 0.9
	flicker_light.omni_range = 6.0
	flicker_light.position = Vector3(front - 1.0, wall_h * 0.55, -1.2)
	flicker_light.set_meta("always_shadow", true)
	house.add_child(flicker_light)
	var hum := AudioStreamPlayer3D.new()
	hum.bus = "Effects"
	hum.stream = AudioSynth.lamp_hum()
	hum.max_distance = 20.0
	hum.unit_size = 3.0
	hum.volume_db = -80.0
	flicker_light.add_child(hum)
	flicker_light.hum_player = hum
	hum.play.call_deferred()  # 房屋可能还没入树，延迟到入树后播放
	lights.append(flicker_light)
	flicker_lights.append(flicker_light)

	# 房檐下挂一盏红灯笼
	var lantern := Node3D.new()
	lantern.position = Vector3(front - 0.55, wall_h + roof_h * 0.4, 1.6)
	house.add_child(lantern)
	special_lantern = lantern
	var lantern_mat := StandardMaterial3D.new()
	lantern_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	lantern_mat.albedo_color = Color(1.0, 0.16, 0.1, 1.0)
	lantern_mat.emission_enabled = true
	lantern_mat.emission = Color(1.0, 0.1, 0.05)
	lantern_mat.emission_energy_multiplier = 1.6
	special_lantern_mat = lantern_mat
	var body := MeshInstance3D.new()
	var sphere := SphereMesh.new()
	sphere.radius = 0.24
	sphere.height = 0.5
	body.mesh = sphere
	body.material_override = lantern_mat
	body.position = Vector3(0, -0.28, 0)
	lantern.add_child(body)
	var cap := MeshInstance3D.new()
	var cyl := CylinderMesh.new()
	cyl.top_radius = 0.16
	cyl.bottom_radius = 0.2
	cyl.height = 0.08
	cap.mesh = cyl
	cap.position = Vector3(0, -0.02, 0)
	lantern.add_child(cap)
	var lantern_light := OmniLight3D.new()
	lantern_light.light_color = Color(1.0, 0.2, 0.12)
	lantern_light.light_energy = 0.55
	lantern_light.omni_range = 3.2
	lantern_light.position = Vector3(0, -0.3, 0)
	lantern.add_child(lantern_light)
	special_lantern_light = lantern_light


# ---------- 全村供电控制（全巷断电全灭 / 敲门后仅红灯笼户复明）----------
## 断电时序（ambience._blackout_lights，玩家走到第二盏路灯时）：
##   set_village_power(false)：window_glows 注册表逐扇 set_lit(false) 强制黑窗
##   （emission 归零 + albedo 压黑）+ 所有门口/门廊灯断电 + 红灯笼灭。
## 敲门时序（girl_reveal._lights_on）：
##   红灯笼户窗户锁定稳定亮光（steady_level=1.7）并 set_lit(true) 解除黑窗 +
##   门口闪灯复活转稳定 + light_lantern_house()（仅红灯笼复明）——
##   其他房屋保持停电黑暗，路灯永不复活。

## 全村断电（powered=false）/恢复（powered=true，游戏流程中不调用恢复全村的函数）。
## 统一入口：window_glows 注册表逐扇 set_lit——false 时 emission 归零 + albedo 压成
## 不透明纯黑（UNSHADED 材质只关 emission 不够，albedo 仍直接可见，必须一起压黑）；
## 每扇窗户的 StandardMaterial3D 都是独立创建的（不共享），单户恢复互不影响；
## 挂 LightFlicker 的灯（路灯/门口闪灯）调用 blackout()/revive()（幂等）。
func set_village_power(powered: bool) -> void:
	var turned := 0
	for g in window_glows:
		if g.has_method("set_lit"):
			g.set_lit(powered)
			turned += 1
	for h in houses:
		for c in h.get_children():
			if c.get_script() == LightFlickerScript:
				if powered:
					if c.has_method("revive"):
						c.revive()
				else:
					c.blackout()
	if special_lantern_mat != null:
		special_lantern_mat.emission_energy_multiplier = 1.6 if powered else 0.0
	if special_lantern_light != null:
		special_lantern_light.light_energy = 0.55 if powered else 0.0
	print("[World] 全村供电%s：%d/%d 扇窗户%s（%d 户）" % ["恢复" if powered else "切断", turned, window_glows.size(), "复明" if powered else "黑窗", houses.size()])


## 敲门后只点亮挂红灯笼的房屋：只操作该户明确节点列表（红灯笼材质+灯光），
## 不遍历所有房屋、不点亮路灯。窗户与门口闪灯由 girl_reveal._lights_on 处理。
func light_lantern_house() -> void:
	if special_lantern_mat != null:
		special_lantern_mat.emission_energy_multiplier = 1.6
	if special_lantern_light != null:
		special_lantern_light.light_energy = 0.55
	print("[World] 红灯笼复明（敲门后，仅红灯笼户）")


## 调试/验收报告：统一注册的房屋与窗户数量、每户窗数、未注册的发光面片检查。
## 建房全部完成后调用一次（build() 与 build_stages 末段 _build_moon_and_leaves 均触发）。
## 发光面片白名单外的才是漏注册（红灯笼 body 用 special_lantern_mat，另行直控）。
func _report_window_glow_registry() -> void:
	var glow_mats := {}
	for g in window_glows:
		if g.mat != null:
			glow_mats[g.mat] = true
	var unreg: Array = []
	for h in houses:
		for c in h.get_children():
			if c is MeshInstance3D and c.mesh != null:
				var ms: Array = []
				if c.material_override != null:
					ms.append(c.material_override)
				for s in c.mesh.get_surface_count():
					ms.append(c.mesh.surface_get_material(s))
				for m in ms:
					if m is StandardMaterial3D and m.emission_enabled \
							and m != special_lantern_mat and not glow_mats.has(m):
						unreg.append("%s:%s" % [h.name, c.name])
						break
	var per_house: Array = []
	for h in houses:
		per_house.append("%s=%d" % [h.name, house_glow_counts.get(h, 0)])
	print("[World] 窗户亮光统一注册：%d 户 / %d 扇窗（%s）；未注册发光面片 %d%s" % [
		houses.size(), window_glows.size(), ", ".join(per_house),
		unreg.size(), "" if unreg.is_empty() else " -> " + str(unreg)])


## 门前石板路（几块石板从门口铺到墙边）
func _build_slate_path(hz: float, d: float) -> void:
	var slate_mat := StandardMaterial3D.new()
	slate_mat.albedo_color = Color(0.4, 0.4, 0.42)
	slate_mat.roughness = 0.95
	wet_mats.append([slate_mat, "slate", 0.95, slate_mat.albedo_color])
	for i in 7:
		var x := 3.0 - (i + 0.5) * 1.45
		var s := MeshInstance3D.new()
		var sm := BoxMesh.new()
		sm.size = Vector3(1.25, 0.06, randf_range(0.7, 1.0))
		sm.material = slate_mat
		s.mesh = sm
		s.position = Vector3(x, 0.03, hz + randf_range(-0.15, 0.15))  # 顶面 0.06，避开路肩顶 0.09 的共面
		s.rotation.y = randf_range(-0.06, 0.06)
		add_child(s)


## 院前木栅栏（横杆 + 竖杆，门洞留空）
func _build_fence(hz: float, w: float) -> void:
	var fence_x := 3.7
	var wood_mat := StandardMaterial3D.new()
	wood_mat.albedo_color = Color(0.25, 0.17, 0.12)
	wood_mat.roughness = 0.9
	wet_mats.append([wood_mat, "fence", 0.9, wood_mat.albedo_color])
	var half := w * 0.5 + 1.0
	# 上下横杆两段（门洞 z ±2.6 断开）
	for seg in [[-half, -2.6], [2.6, half]]:
		var z0: float = hz + seg[0]
		var z1: float = hz + seg[1]
		for y in [0.35, 0.85]:
			var rail := MeshInstance3D.new()
			var rm := BoxMesh.new()
			rm.size = Vector3(0.07, 0.07, z1 - z0)
			rm.material = wood_mat
			rail.mesh = rm
			rail.position = Vector3(fence_x, y, (z0 + z1) * 0.5)
			add_child(rail)
		# 竖杆
		var n := int((z1 - z0) / 0.9)
		for i in n:
			var post := MeshInstance3D.new()
			var pm := BoxMesh.new()
			pm.size = Vector3(0.06, 1.0, 0.06)
			pm.material = wood_mat
			post.mesh = pm
			post.position = Vector3(fence_x, 0.5, z0 + 0.45 + i * 0.9)
			add_child(post)


# ---------- 路灯 ----------
func _build_streetlights(i0: int = 0, i1: int = 14) -> void:
	var n := int(LANE_LEN / LAMP_SPACING) + 1
	for i in range(i0, i1):
		var z := LANE_LEN * 0.5 - i * LAMP_SPACING
		var side := -1.0 if i % 2 == 0 else 1.0
		var broken := i == 4 or i == 9
		var dead := i == 7
		_make_light(Vector3(side * LAMP_X, 0, z), side, broken, dead, i)


func _make_light(pos: Vector3, side: float, broken: bool, dead: bool, lamp_index: int) -> void:
	var arm_sign := -side  # 灯臂伸向路面方向
	var pole_mat := StandardMaterial3D.new()
	pole_mat.albedo_color = Color(0.09, 0.11, 0.14)
	pole_mat.roughness = 0.55
	pole_mat.metallic = 0.4

	var pole := MeshInstance3D.new()
	var pm := CylinderMesh.new()
	pm.top_radius = 0.055
	pm.bottom_radius = 0.085
	pm.height = 4.7
	pole.mesh = pm
	pole.material_override = pole_mat
	pole.position = pos + Vector3(0, 2.35, 0)
	add_child(pole)

	var arm := MeshInstance3D.new()
	var am := BoxMesh.new()
	am.size = Vector3(1.25, 0.07, 0.07)
	arm.mesh = am
	arm.material_override = pole_mat
	arm.position = pos + Vector3(arm_sign * 0.62, 4.42, 0)
	add_child(arm)

	var head := MeshInstance3D.new()
	var hm := BoxMesh.new()
	hm.size = Vector3(0.34, 0.13, 0.2)
	head.mesh = hm
	head.material_override = pole_mat
	head.position = pos + Vector3(arm_sign * 1.28, 4.5, 0)
	head.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF   # 灯头装饰件不投阴影（避免灯下暗区）
	add_child(head)

	var bulb_pos := pos + Vector3(arm_sign * 1.22, 4.4, 0)
	var bulb := MeshInstance3D.new()
	var bm := SphereMesh.new()
	bm.radius = 0.075
	bm.height = 0.15
	var bulb_mat := StandardMaterial3D.new()
	bulb_mat.emission_enabled = true
	if dead:
		bulb_mat.emission = Color(0.2, 0.2, 0.22)
		bulb_mat.emission_energy_multiplier = 0.4
	else:
		bulb_mat.emission = Color(1.0, 0.82, 0.55)
		bulb_mat.emission_energy_multiplier = 2.6
	bm.material = bulb_mat
	bulb.mesh = bm
	bulb.material_override = bulb_mat
	bulb.position = bulb_pos
	bulb.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF   # 发光体不投阴影
	add_child(bulb)

	# 路灯杆碰撞
	var sb := StaticBody3D.new()
	var col := CollisionShape3D.new()
	var shape := CylinderShape3D.new()
	shape.radius = 0.13
	shape.height = 4.7
	col.shape = shape
	col.position = pos + Vector3(0, 2.35, 0)
	sb.add_child(col)
	add_child(sb)

	if dead:
		return

	# 灯光（坏灯直接用 LightFlicker 构建）
	var light
	if broken:
		light = LightFlickerScript.new()
		light.broken = true
		light.set_meta("always_shadow", true)
		var hum := AudioStreamPlayer3D.new()
		hum.bus = "Effects"
		hum.stream = AudioSynthScript.lamp_hum()
		hum.max_distance = 22.0
		hum.unit_size = 3.5
		hum.volume_db = -80.0
		light.add_child(hum)
		light.hum_player = hum
		flicker_lights.append(light)
	else:
		light = LightFlickerScript.new()   # 正常灯也挂脚本：支持断电事件（正常呼吸逻辑不变）
	light.light_color = Color(1.0, 0.8, 0.52)
	light.light_energy = 1.6
	light.omni_range = 10.0
	light.omni_attenuation = 0.45   # 0.9 衰减过强（灯高 4.4m 时地面光强仅 ~4%）；0.45 下地面 ~13% 真实照亮
	# 灯光源放在灯泡位置（灯头盒体下方）——若放在灯头之上，开阴影的灯（前两盏）会把
	# 灯头投影到正下方，形成"灯下圆形暗区"
	light.position = bulb_pos
	light.set_meta("lamp_index", lamp_index)   # 稳定标识：从道路起点端（z=110）计数的路灯序号
	add_child(light)
	# 坏灯的嗡鸣此时才可播放（节点已在树内）
	if broken and light.hum_player != null:
		light.hum_player.play()
	# 灯泡发光体挂到灯下，坏灯的明灭会带动它
	bulb.get_parent().remove_child(bulb)
	light.add_child(bulb)
	bulb.position = Vector3(0, -0.15, 0)
	lights.append(light)

	# 地面光池（第一盏灯 z=110 紧邻起点围挡：收短光池止于路面尽头 z=110，
	# 不越过村口铁门线——否则无光照阴影的发光平面会浮在门底地面形成异常光贴图）
	var pool_pos_z := pos.z
	var pool_z_size := 5.0
	if lamp_index == 0:
		pool_pos_z = LANE_LEN * 0.5 - 1.25   # 108.75 → 光池 z∈[107.5,110.0]
		pool_z_size = 2.5
	var pool := MeshInstance3D.new()
	var qm := QuadMesh.new()
	qm.size = Vector2(5.0, pool_z_size)
	var pool_mat := StandardMaterial3D.new()
	pool_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	pool_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	pool_mat.albedo_texture = TextureGenScript.light_pool()
	pool_mat.albedo_color = Color(1.0, 0.75, 0.5, 1.0)
	qm.material = pool_mat
	pool.mesh = qm
	pool.position = Vector3(arm_sign * 1.35, 0.05, pool_pos_z)
	pool.rotation_degrees = Vector3(-90, 0, 0)
	add_child(pool)
	light.pool_node = pool   # 断电事件联动熄灭光池


# ---------- 散落的杂物：全部程序化建模（石块、草丛、树桩、横木、干草堆、石井、石磨）----------
## 红灯笼房屋区块（院门开启扫过区 + 院内通道）：不生成地面装饰物，防门板穿模
const GATE_CLEAR_RECT := Rect2(2.5, -5.5, 10.0, 7.0)   # x∈[2.5,12.5], z∈[-5.5,1.5]

func _in_gate_clear(p: Vector3) -> bool:
	return GATE_CLEAR_RECT.has_point(Vector2(p.x, p.z))


func _build_scatter(k0: int = 0, k1: int = 58) -> void:
	for k in range(k0, k1):
		_scatter_item(k)


## 散落杂物第 k 项（0-25 石块 / 26-41 草丛 / 42-48 树桩 / 49-53 横木 /
## 54-55 干草堆 / 56 石井 / 57 石磨）。随机序列与整体生成完全一致。
func _scatter_item(k: int) -> void:
	if k < 26:
		var side := 1.0 if randf() < 0.5 else -1.0
		var p := Vector3(side * randf_range(3.4, 20.0), 0, randf_range(-104.0, 104.0))
		if _in_gate_clear(p):
			return   # 红灯笼房子区块：不生成
		_make_rock(p, randf_range(0.35, 1.1))
	elif k < 42:
		var side := 1.0 if randf() < 0.5 else -1.0
		var p := Vector3(side * randf_range(3.2, 12.0), 0, randf_range(-104.0, 104.0))
		if _in_gate_clear(p):
			return   # 红灯笼房子区块：不生成
		_make_grass_clump(p, randf_range(0.8, 1.6))
	elif k < 49:
		var p := Vector3(randf_range(-20.0, 20.0), 0, randf_range(-100.0, 100.0))
		if _in_gate_clear(p):
			return   # 红灯笼房子区块：不生成
		_make_stump(p)
	elif k < 54:
		var p := Vector3(randf_range(-18.0, 18.0), 0, randf_range(-100.0, 100.0))
		if _in_gate_clear(p):
			return   # 红灯笼房子区块：不生成
		_make_log(p)
	elif k < 56:
		var p := Vector3(4.5 + (k - 54) * 14.0, 0, -18.0 + (k - 54) * 47.0)
		if _in_gate_clear(p):
			return   # 红灯笼房子区块：不生成
		_make_haystack(p, randf_range(0.9, 1.3))
	elif k == 56:
		# 石井（右侧墙边，村里常见的）
		if not _in_gate_clear(Vector3(3.4, 0, 12.0)):
			_build_well(Vector3(3.4, 0, 12.0))
	else:
		# 石磨（左侧墙边）
		_build_millstone(Vector3(-3.4, 0, -58.0))


## 石块：不规则盒子 + 圆石混合堆叠
func _make_rock(pos: Vector3, s: float) -> void:
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(0.3 + randf() * 0.05, 0.3 + randf() * 0.05, 0.31 + randf() * 0.05)
	mat.roughness = 1.0
	for k in 3:
		var mi := MeshInstance3D.new()
		var mesh: Mesh
		var bs := Vector3(s * randf_range(0.5, 1.1), s * randf_range(0.4, 0.8), s * randf_range(0.5, 1.1))
		if k == 0:
			var bm := BoxMesh.new()
			bm.size = bs
			mesh = bm
		else:
			var sm := SphereMesh.new()
			sm.radius = bs.x * 0.5
			sm.height = bs.y
			mesh = sm
		mi.mesh = mesh
		mi.material_override = mat
		mi.position = pos + Vector3(randf_range(-0.3, 0.3) * s, bs.y * 0.5 * (0.4 + 0.3 * float(k)), randf_range(-0.3, 0.3) * s)
		mi.rotation = Vector3(randf_range(-0.25, 0.25), randf() * TAU, randf_range(-0.25, 0.25))
		add_child(mi)


## 草丛：一小簇叶子面片
func _make_grass_clump(pos: Vector3, s: float) -> void:
	var mat := StandardMaterial3D.new()
	mat.albedo_texture = TextureGenScript.leaf()
	mat.albedo_color = Color(0.22, 0.32, 0.15)
	mat.roughness = 1.0
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	mat.vertex_color_use_as_albedo = true
	var count := 22
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = true
	var quad := QuadMesh.new()
	quad.size = Vector2(1.0, 1.0)
	mm.mesh = quad
	mm.instance_count = count
	for i in count:
		var a := randf() * TAU
		var r := randf() * 0.55 * s
		var p := Vector3(cos(a) * r, randf_range(0.06, 0.22) * s, sin(a) * r)
		var xform := Transform3D(Basis.from_euler(Vector3(randf() * 0.5, a, randf() * 0.5)), p)
		var sz := s * randf_range(0.09, 0.18)
		mm.set_instance_transform(i, xform.scaled(Vector3(sz, sz * randf_range(1.2, 2.0), sz)))
		var shade := randf_range(0.6, 1.15)
		mm.set_instance_color(i, Color(shade, shade * 1.1, shade * 0.85, 1.0))
	var mmi := MultiMeshInstance3D.new()
	mmi.multimesh = mm
	mmi.material_override = mat
	mmi.position = pos
	add_child(mmi)


## 左侧树林地面：落叶层 + 泥土色块 + 高草丛 + 常规草 + 断枝 + 灌木 + 石块
## （野外树林地面 = 枯叶层/裸土/草丛/落枝/低矮灌丛/碎石，靠路密、深处渐疏）
func _build_left_grass(k0: int = 0, k1: int = 335) -> void:
	for k in range(k0, k1):
		_grass_item(k)


## 左侧树林地面第 k 项（0-29 泥土色块 / 30-69 落叶层 / 70-189 高草丛 /
## 190-249 常规草簇 / 250-294 断枝 / 295-316 灌木 / 317-334 碎石）。
## 随机序列与整体生成完全一致。
func _grass_item(k: int) -> void:
	if k < 30:
		# 泥土色块（PlaneMesh 默认平躺，只绕 Z 转）
		var x := -(2.8 + randf() * 26.0)
		var z := randf_range(-104.0, 104.0)
		var patch := MeshInstance3D.new()
		var pm := PlaneMesh.new()
		pm.size = Vector2(randf_range(1.5, 4.5), randf_range(1.5, 4.5))
		var mat := StandardMaterial3D.new()
		mat.albedo_texture = TextureGenScript.dirt()
		mat.roughness = 1.0
		pm.material = mat
		patch.mesh = pm
		patch.position = Vector3(x, 0.09, z)   # 抬升远离地面，避免 Z-fighting
		patch.rotation_degrees = Vector3(0, 0, randf() * 360.0)
		add_child(patch)
	elif k < 70:
		# 落叶层（深棕碎叶斑块）
		var x := -(2.8 + randf() * 28.0)
		var z := randf_range(-104.0, 104.0)
		var patch := MeshInstance3D.new()
		var pm := PlaneMesh.new()
		pm.size = Vector2(randf_range(2.0, 6.0), randf_range(2.0, 6.0))
		var mat := StandardMaterial3D.new()
		mat.albedo_texture = TextureGenScript.leaf_litter()
		mat.roughness = 1.0
		pm.material = mat
		patch.mesh = pm
		patch.position = Vector3(x, 0.07, z)   # 抬升远离地面，避免 Z-fighting
		patch.rotation_degrees = Vector3(0, 0, randf() * 360.0)
		add_child(patch)
	elif k < 190:
		# 高草丛（十字双面片，0.4-1.2m）
		var x := -(2.9 + pow(randf(), 1.5) * 27.0)
		var z := randf_range(-105.0, 105.0)
		_make_tall_grass_clump(Vector3(x, 0, z), randf_range(0.9, 1.8))
	elif k < 250:
		# 常规草簇
		var x := -(2.9 + pow(randf(), 1.5) * 27.0)
		var z := randf_range(-105.0, 105.0)
		_make_grass_clump(Vector3(x, 0, z), randf_range(0.7, 1.7))
	elif k < 295:
		# 断枝（横卧细木）
		var x := -(2.8 + randf() * 30.0)
		var z := randf_range(-104.0, 104.0)
		_make_twig(Vector3(x, 0, z))
	elif k < 317:
		# 低矮灌木丛
		var x := -(3.0 + randf() * 30.0)
		var z := randf_range(-104.0, 104.0)
		_make_bush(Vector3(x, 0, z))
	else:
		# 碎石
		var x := -(2.8 + randf() * 28.0)
		var z := randf_range(-104.0, 104.0)
		_make_rock(Vector3(x, 0, z), randf_range(0.25, 0.6))


## 断枝：细长圆柱横卧地面（树皮贴图）
func _make_twig(pos: Vector3) -> void:
	var mat := StandardMaterial3D.new()
	mat.albedo_texture = TextureGenScript.bark()
	mat.albedo_color = Color(0.7, 0.7, 0.7, 1.0)
	mat.roughness = 1.0
	var len := randf_range(0.4, 1.3)
	var r := randf_range(0.015, 0.035)
	var twig := MeshInstance3D.new()
	var cm := CylinderMesh.new()
	cm.top_radius = r * 0.75
	cm.bottom_radius = r
	cm.height = len
	cm.material = mat
	twig.mesh = cm
	twig.position = pos + Vector3(0, r, 0)
	twig.rotation = Vector3(PI / 2 + randf_range(-0.3, 0.3), randf() * TAU, randf_range(-0.2, 0.2))
	add_child(twig)


## 低矮灌木丛：压扁球体（暗绿，夜晚剪影）
func _make_bush(pos: Vector3) -> void:
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(0.05 + randf() * 0.03, 0.08 + randf() * 0.04, 0.04 + randf() * 0.02)
	mat.roughness = 1.0
	var bush := MeshInstance3D.new()
	var sm := SphereMesh.new()
	sm.radius = randf_range(0.22, 0.45)
	sm.height = sm.radius * randf_range(1.1, 1.5)
	sm.material = mat
	bush.mesh = sm
	bush.position = pos + Vector3(0, sm.height * 0.35, 0)
	bush.scale = Vector3(randf_range(0.8, 1.4), 0.6, randf_range(0.8, 1.4))
	bush.rotation.y = randf() * TAU
	add_child(bush)


## 高草丛：十字交叉双面片草叶（单簇 30 株，高 0.4-1.2m，任何角度都有体积感）
func _make_tall_grass_clump(pos: Vector3, s: float) -> void:
	var mat := StandardMaterial3D.new()
	mat.albedo_texture = TextureGenScript.leaf()
	mat.albedo_color = Color(0.32, 0.42, 0.18)
	mat.roughness = 1.0
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	mat.vertex_color_use_as_albedo = true
	# 十字草叶网格：两片互成 90° 的面片（高 1，宽 1，原点在根部）
	var blade := ArrayMesh.new()
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = PackedVector3Array([
		Vector3(-0.5, 0, 0), Vector3(0.5, 0, 0), Vector3(0.5, 1, 0), Vector3(-0.5, 1, 0),
		Vector3(0, 0, -0.5), Vector3(0, 0, 0.5), Vector3(0, 1, 0.5), Vector3(0, 1, -0.5),
	])
	arrays[Mesh.ARRAY_INDEX] = PackedInt32Array([0, 1, 2, 0, 2, 3, 4, 5, 6, 4, 6, 7])
	arrays[Mesh.ARRAY_TEX_UV] = PackedVector2Array([
		Vector2(0, 0), Vector2(1, 0), Vector2(1, 1), Vector2(0, 1),
		Vector2(0, 0), Vector2(1, 0), Vector2(1, 1), Vector2(0, 1),
	])
	blade.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	var count := 30
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = true
	mm.mesh = blade
	mm.instance_count = count
	for i in count:
		var a := randf() * TAU
		var r := randf() * 0.8 * s
		var p := Vector3(cos(a) * r, randf_range(0.1, 0.4) * s, sin(a) * r)
		var xform := Transform3D(Basis.from_euler(Vector3(randf() * 0.35, a, randf() * 0.35)), p)
		var sz := s * randf_range(0.16, 0.34)
		mm.set_instance_transform(i, xform.scaled(Vector3(sz, sz * randf_range(1.8, 2.6), sz)))
		var shade := randf_range(0.85, 1.4)
		mm.set_instance_color(i, Color(shade, shade * 1.12, shade * 0.8, 1.0))
	var mmi := MultiMeshInstance3D.new()
	mmi.multimesh = mm
	mmi.material_override = mat
	mmi.position = pos
	add_child(mmi)


## 树桩
func _make_stump(pos: Vector3) -> void:
	var mat := StandardMaterial3D.new()
	mat.albedo_texture = TextureGenScript.bark()
	mat.albedo_color = Color(0.85, 0.85, 0.85, 1.0)
	mat.roughness = 1.0
	var r := randf_range(0.22, 0.38)
	var h := randf_range(0.35, 0.6)
	var stump := MeshInstance3D.new()
	var sm := CylinderMesh.new()
	sm.top_radius = r * 0.85
	sm.bottom_radius = r
	sm.height = h
	sm.material = mat
	stump.mesh = sm
	stump.position = pos + Vector3(0, h * 0.5, 0)
	add_child(stump)
	# 锯面（浅色）
	var top := MeshInstance3D.new()
	var tm := CylinderMesh.new()
	tm.top_radius = r * 0.8
	tm.bottom_radius = r * 0.8
	tm.height = 0.04
	var top_mat := StandardMaterial3D.new()
	top_mat.albedo_color = Color(0.42, 0.36, 0.28)
	top_mat.roughness = 1.0
	tm.material = top_mat
	top.mesh = tm
	top.position = pos + Vector3(0, h + 0.02, 0)
	add_child(top)


## 横倒的木头
func _make_log(pos: Vector3) -> void:
	var mat := StandardMaterial3D.new()
	mat.albedo_texture = TextureGenScript.bark()
	mat.albedo_color = Color(0.85, 0.85, 0.85, 1.0)
	mat.roughness = 1.0
	var len := randf_range(1.8, 3.0)
	var log := MeshInstance3D.new()
	var lm := CylinderMesh.new()
	lm.top_radius = randf_range(0.1, 0.15)
	lm.bottom_radius = randf_range(0.12, 0.18)
	lm.height = len
	lm.material = mat
	log.mesh = lm
	log.position = pos + Vector3(0, 0.15, 0)
	log.rotation.z = PI / 2.0 + randf_range(-0.05, 0.05)
	log.rotation.y = randf() * TAU
	add_child(log)


## 干草堆（麦垛）
func _make_haystack(pos: Vector3, s: float) -> void:
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(0.24, 0.2, 0.13)
	mat.roughness = 1.0
	var body := MeshInstance3D.new()
	var bm := CylinderMesh.new()
	bm.top_radius = 0.55 * s
	bm.bottom_radius = 1.05 * s
	bm.height = 1.3 * s
	bm.material = mat
	body.mesh = bm
	body.position = pos + Vector3(0, 0.65 * s, 0)
	add_child(body)
	var top := MeshInstance3D.new()
	var tm := SphereMesh.new()
	tm.radius = 0.6 * s
	tm.height = 0.7 * s
	tm.material = mat
	top.mesh = tm
	top.position = pos + Vector3(0, 1.25 * s, 0)
	add_child(top)


## 石井：井台 + 井架 + 茅草顶 + 水桶
func _build_well(pos: Vector3) -> void:
	var stone_mat := StandardMaterial3D.new()
	stone_mat.albedo_color = Color(0.34, 0.34, 0.36)
	stone_mat.roughness = 0.95
	var base := MeshInstance3D.new()
	var bm := CylinderMesh.new()
	bm.top_radius = 0.72
	bm.bottom_radius = 0.85
	bm.height = 0.55
	bm.material = stone_mat
	base.mesh = bm
	base.position = pos + Vector3(0, 0.275, 0)
	add_child(base)
	var rim := MeshInstance3D.new()
	var rm := CylinderMesh.new()
	rm.top_radius = 0.42
	rm.bottom_radius = 0.48
	rm.height = 0.3
	rm.material = stone_mat
	rim.mesh = rm
	rim.position = pos + Vector3(0, 0.6, 0)
	add_child(rim)
	# 井架
	var wood_mat := StandardMaterial3D.new()
	wood_mat.albedo_color = Color(0.2, 0.13, 0.09)
	wood_mat.roughness = 0.9
	for side in [-1.0, 1.0]:
		var post := MeshInstance3D.new()
		var pm := CylinderMesh.new()
		pm.top_radius = 0.05
		pm.bottom_radius = 0.06
		pm.height = 2.2
		pm.material = wood_mat
		post.mesh = pm
		post.position = pos + Vector3(0, 1.1, side * 0.55)
		add_child(post)
	var beam := MeshInstance3D.new()
	var bmm := BoxMesh.new()
	bmm.size = Vector3(0.1, 0.1, 1.3)
	bmm.material = wood_mat
	beam.mesh = bmm
	beam.position = pos + Vector3(0, 2.15, 0)
	add_child(beam)
	# 井绳与水桶
	var rope := MeshInstance3D.new()
	var rmm := CylinderMesh.new()
	rmm.top_radius = 0.012
	rmm.bottom_radius = 0.012
	rmm.height = 0.9
	var rope_mat := StandardMaterial3D.new()
	rope_mat.albedo_color = Color(0.15, 0.12, 0.09)
	rmm.material = rope_mat
	rope.mesh = rmm
	rope.position = pos + Vector3(0, 1.5, 0)
	add_child(rope)
	var bucket := MeshInstance3D.new()
	var bcm := CylinderMesh.new()
	bcm.top_radius = 0.14
	bcm.bottom_radius = 0.1
	bcm.height = 0.22
	var bucket_mat := StandardMaterial3D.new()
	bucket_mat.albedo_color = Color(0.22, 0.15, 0.1)
	bcm.material = bucket_mat
	bucket.mesh = bcm
	bucket.position = pos + Vector3(0, 0.95, 0)
	add_child(bucket)
	# 井顶小茅草棚
	var shed := MeshInstance3D.new()
	var sm := PrismMesh.new()
	sm.size = Vector3(1.7, 1.9, 0.8)
	var shed_mat := StandardMaterial3D.new()
	shed_mat.albedo_color = Color(0.2, 0.18, 0.13)
	shed_mat.roughness = 1.0
	sm.material = shed_mat
	shed.mesh = sm
	shed.position = pos + Vector3(0, 2.6, 0)
	shed.rotation.y = PI / 2.0
	add_child(shed)


## 石磨：上下两盘 + 推杆
func _build_millstone(pos: Vector3) -> void:
	var stone_mat := StandardMaterial3D.new()
	stone_mat.albedo_color = Color(0.33, 0.33, 0.35)
	stone_mat.roughness = 0.95
	var lower := MeshInstance3D.new()
	var lm := CylinderMesh.new()
	lm.top_radius = 0.52
	lm.bottom_radius = 0.6
	lm.height = 0.3
	lm.material = stone_mat
	lower.mesh = lm
	lower.position = pos + Vector3(0, 0.15, 0)
	add_child(lower)
	var upper := MeshInstance3D.new()
	var um := CylinderMesh.new()
	um.top_radius = 0.4
	um.bottom_radius = 0.46
	um.height = 0.22
	um.material = stone_mat
	upper.mesh = um
	upper.position = pos + Vector3(0, 0.42, 0)
	add_child(upper)
	# 推杆
	var bar := MeshInstance3D.new()
	var bm := CylinderMesh.new()
	bm.top_radius = 0.04
	bm.bottom_radius = 0.05
	bm.height = 1.6
	var wood_mat := StandardMaterial3D.new()
	wood_mat.albedo_color = Color(0.22, 0.15, 0.1)
	bm.material = wood_mat
	bar.mesh = bm
	bar.position = pos + Vector3(0.75, 0.5, 0)
	bar.rotation.z = -0.35
	bar.rotation.y = 0.3
	add_child(bar)


# ---------- 月亮 ----------
func _build_moon() -> void:
	var moon_dir := Vector3(-0.35, 0.42, -0.84).normalized()
	var disk := MeshInstance3D.new()
	var qm := QuadMesh.new()
	qm.size = Vector2(95.0, 95.0)
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.albedo_texture = TextureGenScript.moon()
	mat.albedo_color = Color(0.9, 0.93, 1.0, 0.9)
	qm.material = mat
	disk.mesh = qm
	disk.position = moon_dir * 400.0
	disk.look_at_from_position(disk.position, Vector3.ZERO, Vector3.UP)
	disk.rotate_y(PI)  # 板面朝原点（否则从地面看是背面被剔除）
	add_child(disk)
	set_meta("moon_dir", moon_dir)


# ---------- 工具 ----------
func _add_house_collider_box(house: Node3D, size: Vector3) -> void:
	var sb := StaticBody3D.new()
	sb.position = house.position + Vector3(0, size.y * 0.5, 0)
	var col := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = size
	col.shape = shape
	sb.add_child(col)
	add_child(sb)
