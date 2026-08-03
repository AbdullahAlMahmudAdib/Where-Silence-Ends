class_name BloodPuddle
extends Node3D
## 血泊渗出效果（Compatibility 渲染器：薄平面网格，略高于道路防 Z-fighting）。
## 三阶段假动画：初始渗出 → 主血泊形成 → 雨水流痕延伸。一局一次。
## 颜色暗酒红/黑红、无 emission、粗糙度低（湿润高光）。

signal blood_finished   # 全部阶段完成后发出（供花瓶控制器置位 blood_reveal_finished）

const ROAD_SURFACE_Y := 0.16  # 道路表面实际高度（BoxMesh y=0.08 + 半厚 0.08）
const ROAD_OFFSET := 0.005   # 薄平面高于道路表面 5mm（0.16 → 0.165，防 Z-fighting）

const TEX_INITIAL := "res://assets/textures/blood_initial.png"
const TEX_MAIN := "res://assets/textures/blood_main.png"
const TEX_RUNNEL := "res://assets/textures/blood_runnel.png"

var blood_reveal_finished := false

var _initial_mat: StandardMaterial3D
var _main_mat: StandardMaterial3D
var _runnel_a_mat: StandardMaterial3D
var _runnel_b_mat: StandardMaterial3D
var _main_plane: MeshInstance3D
var _runnel_a: MeshInstance3D
var _runnel_b: MeshInstance3D
var _runnel_dir := Vector3.FORWARD   # 流痕方向（道路延伸方向 -z）


func _make_plane(name: String, size: Vector2, tex_path: String, roughness: float) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.name = name
	var pm := PlaneMesh.new()
	pm.size = size
	mi.mesh = pm
	var mat := StandardMaterial3D.new()
	mat.albedo_texture = load(tex_path)
	mat.albedo_color = Color(1, 1, 1, 0)   # 初始透明（alpha 由动画控制）
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.roughness = roughness               # 湿润感（低粗糙 → 克制高光）
	mat.metallic = 0.0
	mi.material_override = mat
	# PlaneMesh 默认水平（XZ 面、法线 +Y），不需要旋转——勿加 rotation.x 否则平面竖立
	add_child(mi)
	return mi


func _ready() -> void:
	visible = false
	# 节点结构：BloodInitial / BloodMain / BloodRunnelA / BloodRunnelB
	# 平面尺寸放大：纹理形状占 ~45% → 主血泊实际 ~1.2m（规格 0.8-1.3），初始 ~0.4m
	_initial_mat = _make_plane("BloodInitial", Vector2(0.6, 0.6), TEX_INITIAL, 0.5).material_override as StandardMaterial3D
	var main_mi := _make_plane("BloodMain", Vector2(1.8, 1.8), TEX_MAIN, 0.32)
	_main_mat = main_mi.material_override as StandardMaterial3D
	_main_plane = main_mi
	var ra := _make_plane("BloodRunnelA", Vector2(1.5, 0.30), TEX_RUNNEL, 0.38)
	_runnel_a = ra
	_runnel_a_mat = ra.material_override as StandardMaterial3D
	var rb := _make_plane("BloodRunnelB", Vector2(0.9, 0.22), TEX_RUNNEL, 0.42)
	_runnel_b = rb
	_runnel_b_mat = rb.material_override as StandardMaterial3D
	# 流痕沿道路方向（-z）：绕法线轴（Y）旋转平面内方向，保持水平
	_runnel_a.rotation.y = PI / 2.0    # 纹理长轴（+x）转到 -z
	_runnel_b.rotation.y = PI / 2.0
	_runnel_a.position = Vector3(0.25, 0, -0.55)
	_runnel_b.position = Vector3(-0.35, 0, -0.35)
	_runnel_a.scale = Vector3(0.3, 1.0, 0.3)
	_runnel_b.scale = Vector3(0.2, 1.0, 0.2)


## 启动血泊（三阶段；由花瓶控制器在碎裂后调用）
func start_blood(impact: Vector3) -> void:
	if visible:
		return
	global_position = Vector3(impact.x, ROAD_SURFACE_Y + ROAD_OFFSET, impact.z)   # 贴路面（0.165）
	visible = true
	blood_reveal_finished = false

	# 阶段 1：初始渗出（碎裂后 0.15~0.3s，0.3~0.5s 淡入）
	var t1 := create_tween()
	t1.tween_interval(randf_range(0.15, 0.30))
	t1.tween_property(_initial_mat, "albedo_color:a", 0.95, randf_range(0.3, 0.5))

	# 阶段 2：主血泊形成（0.6~0.9s 后开始，1.8~2.8s 形成：alpha 渐入 + 尺寸缓慢扩散）
	var t2 := create_tween()
	t2.tween_interval(randf_range(0.6, 0.9))
	t2.tween_property(_main_mat, "albedo_color:a", 0.92, 1.5)
	t2.parallel().tween_property(_main_plane, "scale", Vector3.ONE, 2.3)

	# 阶段 3：雨水流痕（主血泊基本形成后，1.0~1.8s 延伸）
	var t3 := create_tween()
	t3.tween_interval(2.6)
	t3.tween_property(_runnel_a_mat, "albedo_color:a", 0.8, 1.2)
	t3.parallel().tween_property(_runnel_a, "scale", Vector3(1.0, 1.0, 1.0), 1.4)
	var t4 := create_tween()
	t4.tween_interval(3.0)
	t4.tween_property(_runnel_b_mat, "albedo_color:a", 0.6, 1.0)
	t4.parallel().tween_property(_runnel_b, "scale", Vector3(0.7, 1.0, 0.7), 1.2)

	# 全部完成后置位并发出信号
	var done := create_tween()
	done.tween_interval(4.5)
	done.tween_callback(func() -> void:
		blood_reveal_finished = true
		blood_finished.emit())
	print("[BloodPuddle] 血泊开始：位置=%s" % global_position)
