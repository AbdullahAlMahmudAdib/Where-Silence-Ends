extends Node3D
## 世界边界围挡（WorldBoundaries）：封闭所有未搭建/不可游玩的区域。
## 只做边界与防穿越，不扩建地图、不改剧情流程。
##
## 节点结构：
##   WorldBoundaries
##   ├─ RoadStartBarrier     z=+111：村道口旧铁门（双开铁栏 + 水泥门柱 + 门底泥水）
##   │                            + 田野段倒塌围墙（替代原倒树/泥堆/碎石）
##   ├─ RoadEndBarrier       z=-111：倒树横断道路 + 塌方碎石泥堆 + 田野段倒塌围墙
##   │                            （佛影在其后 9m，80m 佛影完全可见于围挡之上）
##   ├─ HousesBoundary       x=21.5：房屋后方矮砖墙（复用 world_gen 砖墙）+ 每户后院木栅栏
##   ├─ BackTreeRows         边界后方树带（道路两端 + 房屋边界后；不可达，只遮挡视线，无碰撞）
##   └─ CourtyardVegetation  红灯笼户院子南北缘灌木（不侵入院门扫过区 GATE_CLEAR_RECT）
##
## 碰撞全部为不可见 StaticBody3D（默认 layer 1，与现有世界静态碰撞一致），
## 不创建任何可见黄色代理面；所有交互点（纸条/木棍/钥匙/院门/房门）均在围挡内侧。

const TextureGenScript := preload("res://scripts/texture_gen.gd")

const BARRIER_Z := 111.0      # 道路两端围挡 z（与两侧矮墙延伸端对齐）
const BARRIER_H := 1.4        # 围挡碰撞高（玩家无跳跃，>1m 即不可越过）
const HOUSE_WALL_X := 21.5    # 房屋后方边界墙 x（房屋碰撞盒后 0.5~3m，间隙处为巷子尽头）
const WET_BRICK := Color(0.16, 0.16, 0.18)   # 与 world_gen 灰缝同色

var _gen: Node3D             # world_gen 引用（复用砖墙/树木生成器）
var _wet: Array = []         # 雷暴湿润注册表（转发 world_gen.wet_mats）


## 由 world_gen.build() 调用（房屋已生成、两侧矮墙已延伸至 ±111 之后）
func build(gen: Node3D) -> void:
	_gen = gen
	_wet = gen.get("wet_mats")
	_build_road_barrier(1.0)     # RoadStartBarrier（z=+111）
	_build_road_barrier(-1.0)    # RoadEndBarrier（z=-111）
	_build_houses_boundary()     # HousesBoundary（x=21.5 矮砖墙 + 后院栅栏）
	_build_back_trees()          # BackTreeRows（道路两端 + 房屋边界后的树带）
	_build_courtyard_veg()       # CourtyardVegetation（红灯笼户院子南北缘）


# ============================================================
# 道路两端围挡，横跨 x∈[-2.75,21.5]：
#   起点（z=+111）：村道口旧铁门 + 田野段倒塌围墙（见 _build_start_gate）
#   终点（z=-111）：倒树 + 塌方 + 倒塌围墙
# ============================================================
func _build_road_barrier(dir: float) -> void:
	var root := Node3D.new()
	root.name = "RoadStartBarrier" if dir > 0.0 else "RoadEndBarrier"
	add_child(root)
	var z := BARRIER_Z * dir

	# ---- 连续不可见碰撞（分段，与两侧墙碰撞盒端部重叠）----
	var segs := [[-2.75, -0.5], [-0.5, 2.75], [2.75, 8.5], [8.5, 15.0], [15.0, 21.5]]
	for seg in segs:
		_add_col_box(root, Vector3((seg[0] + seg[1]) * 0.5, 0.7, z), Vector3(seg[1] - seg[0], BARRIER_H, 0.8))

	# ---- 道路段（x∈[-2.75,2.75]）----
	# 起点（dir>0）：村道口旧铁门；终点（dir<0）：倒树横断道路 + 泥堆 + 碎石
	var bark := StandardMaterial3D.new()
	bark.albedo_texture = TextureGenScript.bark()
	bark.albedo_color = Color(0.85, 0.85, 0.85, 1.0)
	bark.roughness = 1.0
	if dir > 0.0:
		_build_start_gate(root, z)
	else:
		var mud := StandardMaterial3D.new()
		mud.albedo_texture = TextureGenScript.dirt()
		mud.albedo_color = Color(0.62, 0.58, 0.52, 1.0)
		mud.roughness = 1.0
		# 主倒树（横躺，轴沿 x）
		var log := _make_log(bark, Vector3(0, 0.32, z), 6.8, 0.3)
		log.rotation.z = PI / 2.0
		root.add_child(log)
		# 第二棵斜压（轴沿 z，压在第一棵上）
		var log2 := _make_log(bark, Vector3(-0.9, 0.75, z - 0.15), 4.2, 0.22)
		log2.rotation.z = PI / 2.0
		log2.rotation.y = 0.35
		root.add_child(log2)
		# 断枝
		for off in [[1.9, -0.25], [-2.1, 0.3], [0.4, 0.45]]:
			var tw := _make_log(bark, Vector3(off[0], 0.18, z + off[1]), 1.6, 0.08)
			tw.rotation.z = PI / 2.0
			tw.rotation.y = randf() * TAU
			root.add_child(tw)
		# 泥堆（塌方土丘，压扁球体）
		for off in [[-2.3, 0.35], [2.4, -0.2], [0.1, -0.55]]:
			var mi := MeshInstance3D.new()
			var sm := SphereMesh.new()
			sm.radius = randf_range(0.5, 0.8)
			sm.height = sm.radius * 2.0
			mi.mesh = sm
			mi.material_override = mud
			mi.position = Vector3(off[0], sm.radius * 0.22, z + off[1])
			mi.scale = Vector3(randf_range(1.1, 1.6), 0.42, randf_range(1.0, 1.5))
			mi.rotation.y = randf() * TAU
			root.add_child(mi)
		# 碎石（被冲散的路面石块）
		for i in 6:
			_add_rock(root, Vector3(randf_range(-2.6, 2.6), 0.0, z + randf_range(-0.8, 0.8)), randf_range(0.3, 0.7))
		# 倒塌围墙的砖块（滚落到路面上）
		for i in 3:
			var bk := MeshInstance3D.new()
			var bm := BoxMesh.new()
			bm.size = Vector3(randf_range(0.25, 0.35), randf_range(0.14, 0.2), randf_range(0.55, 0.7))
			var bmat := StandardMaterial3D.new()
			bmat.albedo_texture = TextureGenScript.brick_face()
			bmat.albedo_color = Color(0.9, 0.9, 0.95, 1.0)
			bmat.roughness = 1.0
			bm.material = bmat
			bk.mesh = bm
			bk.material_override = bmat
			bk.position = Vector3(randf_range(-2.6, 2.6), randf_range(0.12, 0.25), z + randf_range(-0.5, 0.5))
			bk.rotation = Vector3(randf_range(-0.4, 0.4), randf() * TAU, randf_range(-0.4, 0.4))
			root.add_child(bk)

	# ---- 田野段（x∈[3,21.5]）：倒塌围墙 + 碎石 + 灌木 + 横木 ----
	# 断墙块：站立的整墙残段与倒塌碎段交替，随 x 分散
	var chunk_pos := [4.5, 7.5, 10.5, 13.5, 16.5, 19.5]
	var chunk_len := [3.0, 2.2, 3.4, 2.4, 3.0, 2.6]
	for ci in chunk_pos.size():
		var cx: float = chunk_pos[ci]
		var cl: float = chunk_len[ci]
		var standing := ci % 2 == 0
		var h := 1.05 if standing else randf_range(0.4, 0.75)
		var ch := MeshInstance3D.new()
		var cm := BoxMesh.new()
		cm.size = Vector3(0.32, h, cl)
		var cmat := _wall_chunk_mat()
		cm.material = cmat
		ch.mesh = cm
		ch.material_override = cmat
		ch.position = Vector3(cx + randf_range(-0.3, 0.3), h * 0.5 + (0.0 if standing else randf_range(-0.15, 0.0)), z + randf_range(-0.4, 0.4))
		if not standing:
			ch.rotation.x = randf_range(-0.25, 0.25)
			ch.rotation.y = randf_range(-0.2, 0.2)
		root.add_child(ch)
		# 墙顶压顶石（站立的段有）
		if standing:
			var cap := MeshInstance3D.new()
			var cm2 := BoxMesh.new()
			cm2.size = Vector3(0.44, 0.12, cl - 0.4)
			var cmat2 := _cap_mat()
			cm2.material = cmat2
			cap.mesh = cm2
			cap.material_override = cmat2
			cap.position = Vector3(ch.position.x, 1.05 + 0.06, ch.position.z)
			root.add_child(cap)
		# 段旁碎石堆
		_add_rock(root, Vector3(cx + 1.0, 0.0, z + randf_range(-0.5, 0.5)), randf_range(0.4, 0.8))
		_add_rock(root, Vector3(cx - 0.8, 0.0, z + randf_range(-0.6, 0.6)), randf_range(0.3, 0.6))
		# 段间灌木
		_add_bush(root, Vector3(cx + 1.6, 0.0, z + randf_range(-0.4, 0.4)), randf_range(0.5, 0.8))
	# 田野段横倒的圆木
	for off in [[12.0, -0.3], [17.8, 0.35]]:
		var fl := _make_log(bark, Vector3(off[0], 0.16, z + off[1]), 3.2, 0.16)
		fl.rotation.z = PI / 2.0
		fl.rotation.y = randf_range(-0.3, 0.3)
		root.add_child(fl)
	# 泥泞路面水洼（深色污渍，贴地；PlaneMesh 默认水平朝上，勿加 rotation.x）
	for off in [[5.5, 0.2], [15.0, -0.4]]:
		var p := MeshInstance3D.new()
		var pm := PlaneMesh.new()
		pm.size = Vector2(randf_range(2.0, 3.5), randf_range(1.2, 2.0))
		var pmat := StandardMaterial3D.new()
		pmat.albedo_color = Color(0.1, 0.09, 0.08, 0.75)
		pmat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		pmat.roughness = 0.35
		pm.material = pmat
		p.mesh = pm
		p.position = Vector3(off[0], 0.03, z + off[1])
		p.rotation_degrees = Vector3(0, randf() * 360.0, 0)
		root.add_child(p)


# ============================================================
# 起点村道口：旧铁栏杆大门（替代路段倒树/泥堆/碎石）
# ============================================================
## 中国农村村道口旧式双开铁栏门：
## 深灰绿旧铁 + 轻微锈斑 + 克制湿润反光（贴图 rust()，雷暴经 wet_mats 再湿）；
## 两侧水泥门柱（压顶石 + 根部污渍）立在矮砖墙端部；门底泥水/杂草衔接路肩；
## 门面与矮墙端部对齐（z=BARRIER_Z），不遮 z=110 的第一盏路灯。
func _build_start_gate(root: Node3D, z: float) -> void:
	# ---- 旧铁材质：深灰绿底 + 锈斑贴图 ----
	var iron := StandardMaterial3D.new()
	iron.albedo_texture = TextureGenScript.rust()
	iron.albedo_color = Color(0.88, 0.88, 0.9, 1.0)
	iron.metallic = 0.6
	iron.roughness = 0.55   # 雨夜自带克制弱反光，雷暴时再压湿
	_wet.append([iron, "iron", 0.55, iron.albedo_color])
	var hinge_mat := StandardMaterial3D.new()   # 铰链/轴：更暗的实铁
	hinge_mat.albedo_color = Color(0.08, 0.09, 0.1, 1.0)
	hinge_mat.metallic = 0.6
	hinge_mat.roughness = 0.6
	_wet.append([hinge_mat, "iron", 0.6, hinge_mat.albedo_color])

	# ---- 两侧水泥门柱（立在矮砖墙端部）----
	var concrete := StandardMaterial3D.new()
	concrete.albedo_texture = TextureGenScript.stone()
	concrete.albedo_color = Color(0.42, 0.42, 0.44, 1.0)
	concrete.roughness = 0.9
	_wet.append([concrete, "mortar", 0.9, concrete.albedo_color])
	var stain_mat := StandardMaterial3D.new()   # 柱根潮湿污渍（暗湿圈）
	stain_mat.albedo_color = Color(0.09, 0.11, 0.1, 1.0)
	stain_mat.roughness = 0.3
	for px in [-2.75, 2.75]:
		_add_box(root, Vector3(0.4, 2.35, 0.4), Vector3(px, 1.175, z), concrete)    # 柱身
		_add_box(root, Vector3(0.46, 0.14, 0.46), Vector3(px, 2.42, z), concrete)    # 压顶石
		_add_box(root, Vector3(0.42, 0.32, 0.42), Vector3(px, 0.16, z), stain_mat)   # 柱根湿渍
		# 柱脚杂草（门前侧 + 门后侧各一丛）与碎石，衔接路肩/矮墙
		for off in [[0.45, -0.9], [-0.5, 0.8]]:
			_add_bush(root, Vector3(px + off[0], 0.0, z + off[1]), randf_range(0.28, 0.42))
		_add_rock(root, Vector3(px + 0.5, 0.0, z - 0.7), randf_range(0.25, 0.4))
		_add_rock(root, Vector3(px - 0.55, 0.0, z + 0.6), randf_range(0.2, 0.35))
	# 右侧门柱后接一小段残墙（衔接到田野段倒塌围墙线）
	_add_box(root, Vector3(0.3, 1.0, 0.9), Vector3(3.2, 0.5, z), _wall_chunk_mat())
	_add_box(root, Vector3(0.4, 0.1, 1.1), Vector3(3.2, 1.02, z), _cap_mat())

	# ---- 双开铁栏门：左右两扇，铰在门柱、中缝闭合 ----
	for leaf in [-1.0, 1.0]:
		var x0: float = leaf * 2.75    # 铰侧（门柱侧）边缘 x
		var lx: float = leaf * 1.375   # 扇中心 x
		# 横梁：上 y=2.02 / 中 y=1.06 / 底 y=0.24
		for ry in [2.02, 1.06, 0.24]:
			_add_box(root, Vector3(2.75, 0.09, 0.05), Vector3(lx, ry, z), iron)
		# 细竖栏：16 根，间距 0.17；首根在门柱内缘外露，末根到中缝（两扇中缝 2cm 相贴）
		for i in 16:
			var bx: float = x0 - leaf * (0.19 + i * 0.17)
			_add_box(root, Vector3(0.045, 2.1, 0.04), Vector3(bx, 1.1, z), iron)
		# 铰链：上下各一（铁件跨门柱内缘，可见的挂铁）
		for hy in [1.95, 0.42]:
			_add_box(root, Vector3(0.12, 0.14, 0.07), Vector3(x0 - leaf * 0.2, hy, z), hinge_mat)

	# ---- 门底泥水/水迹（全部避开第一盏路灯光池范围：池 x∈[-1.15,3.85]、z≤110）----
	# 路面水洼（贴路面 y=0.17；路面 x∈[-1.65,-1.15] 是灯池以外的区域，放这里）
	for off in [[-1.4, 0.17, 0.45], [-2.2, 0.10, 0.6]]:   # [x, 贴面高度, 最大半宽]（后者在泥土路肩 y=0.10）
		var p := MeshInstance3D.new()
		var pm := PlaneMesh.new()
		pm.size = Vector2(off[2] * randf_range(0.8, 1.0), off[2] * randf_range(0.55, 0.75))
		var pmat := StandardMaterial3D.new()
		pmat.albedo_color = Color(0.1, 0.09, 0.08, 0.8)
		pmat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		pmat.roughness = 0.35
		pm.material = pmat
		p.mesh = pm
		p.material_override = pmat
		p.position = Vector3(off[0], off[1], z - 1.4)
		p.rotation_degrees = Vector3(0, randf() * 360.0, 0)
		root.add_child(p)
	# 门底中线一小片泥泞（道路尽头与门之间贴地 y=0.03；灯池已止于 z=110 不重叠）
	var g := MeshInstance3D.new()
	var gm := PlaneMesh.new()
	gm.size = Vector2(1.0, 0.55)
	var gmat := StandardMaterial3D.new()
	gmat.albedo_color = Color(0.09, 0.085, 0.07, 0.8)
	gmat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	gmat.roughness = 0.4
	gm.material = gmat
	g.mesh = gm
	g.material_override = gmat
	g.position = Vector3(0.4, 0.03, z - 0.25)
	g.rotation_degrees = Vector3(0, randf() * 360.0, 0)
	root.add_child(g)


## 田野段断墙的墙面材质（青灰 + 砖缝贴图，与倒塌围墙同色系）
func _wall_chunk_mat() -> StandardMaterial3D:
	var cm := StandardMaterial3D.new()
	cm.albedo_color = WET_BRICK
	cm.roughness = 1.0
	return cm


## 残墙压顶石材质（与田野段站立的墙段一致）
func _cap_mat() -> StandardMaterial3D:
	var cm := StandardMaterial3D.new()
	cm.albedo_color = Color(0.26, 0.25, 0.27)
	cm.roughness = 0.9
	return cm


# ============================================================
# 房屋后方边界：矮砖墙（x=21.5）+ 每户后院木栅栏 + 墙根灌木
# ============================================================
func _build_houses_boundary() -> void:
	var wall := Node3D.new()
	wall.name = "HousesBoundary"
	add_child(wall)
	# 主墙：复用 world_gen 矮砖墙（视觉 + 连续碰撞），父节点挂到本节点下
	_gen._build_brick_wall(HOUSE_WALL_X, -BARRIER_Z, BARRIER_Z, [], wall)

	# 每户后院木栅栏：沿 x 从房屋后角到边界墙，封死"绕到房后"的缝隙
	var wood := StandardMaterial3D.new()
	wood.albedo_color = Color(0.25, 0.17, 0.12)
	wood.roughness = 0.9
	_wet.append([wood, "fence", 0.9, wood.albedo_color])
	for h in _gen.get("houses"):
		var hh := h as Node3D
		var aabb := AABB()
		var first := true
		for mi in hh.find_children("*", "MeshInstance3D", true, false):
			var b: AABB = (mi as MeshInstance3D).mesh.get_aabb()
			aabb = b if first else aabb.merge(b)
			first = false
		if first:
			continue
		var back_x: float = hh.global_position.x + aabb.end.x + 0.15
		var z0: float = hh.global_position.z - aabb.size.z * 0.5 - 0.1
		var z1: float = hh.global_position.z + aabb.size.z * 0.5 + 0.1
		for fz in [z0, z1]:
			var len: float = HOUSE_WALL_X - back_x
			if len < 0.4:
				continue
			_add_fence_x(wall, Vector3((back_x + HOUSE_WALL_X) * 0.5, 0.0, fz), len, wood)

	# 墙根灌木（房屋与围墙之间露出的地方补密，避免"墙后突然空荡"）
	for i in 14:
		var bx := randf_range(HOUSE_WALL_X - 1.3, HOUSE_WALL_X + 0.6)
		var bz := randf_range(-108.0, 108.0)
		if absf(bz) < 8.0 and bx > HOUSE_WALL_X:
			continue  # 特户区块右侧保持简单
		_add_bush(wall, Vector3(bx, 0.0, bz), randf_range(0.45, 0.8))


# ============================================================
# 边界后方树带：不可达，只负责遮挡视线（手电照过去是树不是空地）
# ============================================================
func _build_back_trees() -> void:
	var trees := Node3D.new()
	trees.name = "BackTreeRows"
	add_child(trees)
	# 房屋边界后（x∈[23,28]，在边界墙 1.5m 后，与右侧原有树墙相接）
	for i in 11:
		var t: Node3D = _gen._make_tree(randf_range(13.0, 24.0), randi() % 3)
		t.position = Vector3(23.0 + randf() * 5.0, 0.0, randf_range(-108.0, 108.0))
		t.rotation.y = randf() * TAU
		trees.add_child(t)
	# 道路两端：沿路中轴延续的树带（"道路进入极密树林"）
	for dir in [1.0, -1.0]:
		for i in 7:
			var t: Node3D = _gen._make_tree(randf_range(12.0, 20.0), randi() % 3)
			var z: float = (BARRIER_Z + 2.0 + randf() * 8.0) * dir
			t.position = Vector3(randf_range(-3.4, 3.4), 0.0, z)
			t.rotation.y = randf() * TAU
			trees.add_child(t)
		# 道路末端佛影区（z=-120）：避开佛底座中轴（x∈[-2,2]）
		for i in 6:
			var t: Node3D = _gen._make_tree(randf_range(11.0, 18.0), randi() % 3)
			var z: float = (BARRIER_Z + 5.0 + randf() * 6.0) * dir
			var x: float = randf_range(-3.4, 3.4)
			if dir < 0.0 and absf(x) < 2.0:
				x = 2.0 + randf() * 1.4 if randf() < 0.5 else -2.0 - randf() * 1.4
			t.position = Vector3(x, 0.0, z)
			t.rotation.y = randf() * TAU
			trees.add_child(t)
		# 田野段（围挡右侧）后方的树带
		for i in 9:
			var t: Node3D = _gen._make_tree(randf_range(12.0, 22.0), randi() % 3)
			var z: float = (BARRIER_Z + 3.0 + randf() * 6.0) * dir
			t.position = Vector3(3.5 + randf() * 16.5, 0.0, z)
			t.rotation.y = randf() * TAU
			trees.add_child(t)


# ============================================================
# 红灯笼户院子南北缘：灌木 + 石块（不侵入院门扫过区）
# ============================================================
func _build_courtyard_veg() -> void:
	var root := Node3D.new()
	root.name = "CourtyardVegetation"
	add_child(root)
	# 院门扫过区 GATE_CLEAR_RECT：x∈[2.5,12.5], z∈[-5.5,1.5] —— 只在区外放
	for side in [[-1.0, -7.1], [1.0, 2.3]]:
		var dirz: float = side[0]
		var z0: float = side[1]
		for i in 3:
			_add_bush(root, Vector3(2.9 + randf() * 0.7, 0.0, z0 + dirz * randf_range(0.0, 1.1)), randf_range(0.4, 0.7))
		for i in 2:
			_add_rock(root, Vector3(3.0 + randf() * 0.6, 0.0, z0 + dirz * randf_range(1.0, 1.6)), randf_range(0.25, 0.45))


# ============================================================
# 基础构件
# ============================================================
## 不可见静态碰撞盒（StaticBody3D + BoxShape，默认 layer 1）
func _add_col_box(parent: Node, pos: Vector3, size: Vector3) -> void:
	var sb := StaticBody3D.new()
	var col := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = size
	col.shape = shape
	col.position = Vector3(0, size.y * 0.5, 0)
	sb.add_child(col)
	sb.position = pos
	parent.add_child(sb)


## 圆木（横躺，默认沿 y 旋转自由，轴朝 z；调用方 rotation.z=PI/2 躺平）
func _make_log(mat: StandardMaterial3D, pos: Vector3, len: float, r: float) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var cm := CylinderMesh.new()
	cm.top_radius = r * 0.85
	cm.bottom_radius = r
	cm.height = len
	cm.material = mat
	mi.mesh = cm
	mi.material_override = mat
	mi.position = pos
	return mi


## 石块（圆石，压扁随机）
func _add_rock(parent: Node, pos: Vector3, s: float) -> void:
	var mi := MeshInstance3D.new()
	var sm := SphereMesh.new()
	sm.radius = s
	sm.height = s * randf_range(0.6, 0.9)
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(0.3 + randf() * 0.05, 0.3 + randf() * 0.05, 0.31 + randf() * 0.05)
	mat.roughness = 1.0
	sm.material = mat
	mi.mesh = sm
	mi.material_override = mat
	mi.position = pos + Vector3(0, s * 0.35, 0)
	mi.scale = Vector3(randf_range(0.8, 1.3), randf_range(0.6, 0.9), randf_range(0.8, 1.3))
	mi.rotation = Vector3(randf_range(-0.2, 0.2), randf() * TAU, randf_range(-0.2, 0.2))
	parent.add_child(mi)


## 灌木（压扁球体，暗绿剪影——与 world_gen._make_bush 同风格）
func _add_bush(parent: Node, pos: Vector3, s: float) -> void:
	var mi := MeshInstance3D.new()
	var sm := SphereMesh.new()
	sm.radius = s
	sm.height = s * randf_range(1.1, 1.5)
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(0.05 + randf() * 0.03, 0.08 + randf() * 0.04, 0.04 + randf() * 0.02)
	mat.roughness = 1.0
	sm.material = mat
	mi.mesh = sm
	mi.material_override = mat
	mi.position = pos + Vector3(0, sm.height * 0.35, 0)
	mi.scale = Vector3(randf_range(0.8, 1.4), 0.6, randf_range(0.8, 1.4))
	mi.rotation.y = randf() * TAU
	parent.add_child(mi)


## 带材质的长方体（mesh + material_override 双设，同现有样式）
func _add_box(parent: Node, size: Vector3, pos: Vector3, mat: Material) -> void:
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = size
	bm.material = mat
	mi.mesh = bm
	mi.material_override = mat
	mi.position = pos
	parent.add_child(mi)


## 沿 x 的木栅栏（横杆 + 竖杆，同院前栅栏风格；带不可见碰撞）
func _add_fence_x(parent: Node, pos: Vector3, len: float, wood: StandardMaterial3D) -> void:
	var root := Node3D.new()
	root.position = pos
	parent.add_child(root)
	for y in [0.35, 0.85]:
		var rail := MeshInstance3D.new()
		var rm := BoxMesh.new()
		rm.size = Vector3(len, 0.07, 0.07)
		rm.material = wood
		rail.mesh = rm
		rail.material_override = wood
		rail.position = Vector3(0, y, 0)
		root.add_child(rail)
	var n := int(len / 0.9)
	for i in n:
		var post := MeshInstance3D.new()
		var pm := BoxMesh.new()
		pm.size = Vector3(0.06, 1.0, 0.06)
		pm.material = wood
		post.mesh = pm
		post.material_override = wood
		post.position = Vector3(-len * 0.5 + 0.45 + i * 0.9, 0.5, 0)
		root.add_child(post)
	_add_col_box(root, Vector3.ZERO, Vector3(len, 1.2, 0.1))
