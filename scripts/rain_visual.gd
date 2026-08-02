class_name RainVisualV2
extends Node3D
## 雨滴视觉层 v2（第三轮有限视觉修正，不动雷暴逻辑/音频/湿润/路灯）：
## Rain_Mid 中景主雨 / Rain_Near 近景高速雨 / Rain_Splash 地面飞溅 / Storm_Haze_Controller 远景雨幕。
## 本轮修正：
## - 雨线材质改为径向柔边纹理（头尾与左右边缘都渐隐），低亮度蓝灰，无自发光；
## - 启用 vertex_color_use_as_albedo，让 color_initial_ramp 的每根明暗差异真正生效；
## - Rain_Mid 增密（2200→3200），基础宽度收窄到 0.005m，细雨线为主；
## - Rain_Near 基础宽 0.008m、缩放上限 1.1、透明度 0.07→0.04（限宽限长不删雨）；
## - Rain_Splash 由实心方块改为柔边小圆点（0.012~0.048m）+ 展开淡出；
## - 闪电联动：只短暂提高材质透明度（色相不变，绝不发白）。
## 结构不变；相机周围不设任何无雨半径；所有发射器 local_coords=false。

const WIND_H := Vector3(-0.4472, 0.0, -0.8944)   # 与 storm.gd RAIN_WIND_H 一致：风从东北来

var _storm: Node
var _player: Node3D
var _env: Environment
var _rain_level := 0.0
var _gust := 0.0
var _gust_smooth := 0.0

var _mid: GPUParticles3D
var _mid_mat: StandardMaterial3D
var _near: GPUParticles3D
var _near_mat: StandardMaterial3D
var _splash: GPUParticles3D
var _splash_mat: StandardMaterial3D
var _haze: Node


func setup(storm: Node) -> void:
	_storm = storm
	_player = storm.get("_player") as Node3D
	_env = storm.get("_env")


func _ready() -> void:
	_build_mid()
	_build_near()
	_build_splash()
	_build_haze()


## 阵风信号（storm 每帧传入，与音频/叶片共用同一个 gust_level）
func set_gust(g: float) -> void:
	_gust = g


## 雨势 0..1（storm 的 _rain_level tween 驱动 → amount_ratio 渐入）
func set_rain_level(v: float) -> void:
	_rain_level = v


func _process(delta: float) -> void:
	if _player == null:
		return
	_gust_smooth = lerpf(_gust_smooth, _gust, 1.0 - exp(-delta * 1.2))
	var flash: float = _storm.get("_flash") if _storm != null else 0.0

	var pl: Vector3 = _player.global_position
	# 发射器跟随玩家；粒子本身是世界坐标（local_coords=false），旧雨滴留在原地
	_mid.global_position = pl + Vector3(0, 9.0, 0)
	_near.global_position = pl + Vector3(0, 6.5, 0)
	_splash.global_position = pl + Vector3(0, 0.12, 0)

	# 雨向：固定风向 + 阵风加大水平分量（平滑渐变，无跳变）
	var hscale := 0.12 + _gust_smooth * 0.16
	var dir := Vector3(WIND_H.x * hscale, -1.0, WIND_H.z * hscale).normalized()
	var pm: ParticleProcessMaterial = _mid.process_material
	if absf(pm.direction.angle_to(dir)) > 0.001:
		pm.direction = dir
		(_near.process_material as ParticleProcessMaterial).direction = dir

	# 密度：阵风短暂提高 10~25%，平滑恢复；近景雨阵风时增多；飞溅随阵风略增
	var boost := 1.0 + 0.22 * _gust_smooth
	_mid.amount_ratio = _rain_level * boost
	_near.amount_ratio = _rain_level * clampf(0.35 + _gust_smooth * 1.3, 0.0, 1.0)
	_splash.amount_ratio = _rain_level * (1.0 + 0.15 * _gust_smooth)

	# 闪电联动：只短暂提高可见度（透明度），颜色保持蓝灰 → 绝不会发白
	var f := minf(flash, 1.0)
	_mid_mat.albedo_color.a = 0.16 * (1.0 + f * 0.6)
	_near_mat.albedo_color.a = 0.04 * (1.0 + f * 0.4)
	_splash_mat.albedo_color.a = 0.1 * (1.0 + f * 0.5)

	# 远景雨幕
	_haze.set_flash(flash)
	_haze.set_target(_rain_level * (0.55 + 0.45 * _gust_smooth))


# ---------- 工具 ----------
## 柔边纹理：径向渐变（中心实、边缘渐隐）→ 雨线头尾与左右都柔化，飞溅是软圆点
func _soft_tex(w: int, h: int) -> Texture2D:
	var gt := GradientTexture2D.new()
	gt.width = w
	gt.height = h
	gt.fill = GradientTexture2D.FILL_RADIAL
	gt.fill_from = Vector2(0.5, 0.5)
	gt.fill_to = Vector2(0.5, 0.0)
	var g := Gradient.new()
	g.set_color(0, Color(1, 1, 1, 1.0))
	g.set_color(1, Color(1, 1, 1, 0.0))
	gt.gradient = g
	return gt


## 4.7 的曲线/渐变属性都是 GradientTexture1D 封装
func _grad_tex(g: Gradient) -> GradientTexture1D:
	var gt := GradientTexture1D.new()
	gt.gradient = g
	gt.width = 64
	return gt


## 雨线材质：低亮度蓝灰、无自发光、柔边纹理；启用粒子颜色（明暗随机生效）
func _streak_material(base: Color, alpha: float) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.albedo_texture = _soft_tex(32, 128)
	m.albedo_color = base
	m.albedo_color.a = alpha
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	m.vertex_color_use_as_albedo = true   # 关键：让 color_initial_ramp 的明暗差异真正生效
	return m


# ---------- 中景雨：主要雨层（增密、细雨线）----------
func _build_mid() -> void:
	_mid = GPUParticles3D.new()
	_mid.name = "Rain_Mid"
	var p := ParticleProcessMaterial.new()
	p.direction = Vector3(0, -1, 0)
	p.spread = 4.0                     # 每根雨线角度微差，不完全平行
	p.initial_velocity_min = 20.0      # 向下 20~30 m/s
	p.initial_velocity_max = 30.0
	p.gravity = Vector3(0, -2.0, 0)
	p.lifetime_randomness = 0.35       # 寿命随机 → 间距/透明度不规则
	p.use_scale_3d = true
	p.scale_3d_min = Vector3(0.6, 0.5, 1.0)   # 宽 0.003~0.006m，长 0.25~0.625m（有随机但克制）
	p.scale_3d_max = Vector3(1.2, 1.25, 1.0)
	var alpha := Gradient.new()        # 出生/死亡快速渐入渐出
	alpha.set_color(0, Color(1, 1, 1, 0.0))
	alpha.set_color(1, Color(1, 1, 1, 0.0))
	alpha.add_point(0.06, Color(1, 1, 1, 1.0))
	alpha.add_point(0.5, Color(1, 1, 1, 0.55))
	alpha.add_point(0.94, Color(1, 1, 1, 1.0))
	p.alpha_curve = _grad_tex(alpha)
	var init := Gradient.new()         # 每根明暗随机（低亮度蓝灰，非纯白）
	init.set_color(0, Color(0.42, 0.47, 0.57, 1.0))
	init.set_color(1, Color(0.62, 0.67, 0.78, 1.0))
	p.color_initial_ramp = _grad_tex(init)
	p.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	p.emission_box_extents = Vector3(14.0, 8.0, 17.0)   # 28×16×34m，只覆盖玩家周围
	_mid.process_material = p
	_mid.amount = 3200                 # 较上轮 2200 提高约 45%（30%~60% 区间）
	_mid.lifetime = 1.0
	_mid.randomness = 0.3              # 发射时刻随机 → 无固定间距
	_mid.preprocess = 0.0              # 不从填满的雨盒开始
	_mid.emitting = true
	_mid.amount_ratio = 0.0
	_mid.local_coords = false
	_mid.transform_align = GPUParticles3D.TRANSFORM_ALIGN_Z_BILLBOARD_Y_TO_VELOCITY
	var quad := QuadMesh.new()
	quad.size = Vector2(0.005, 0.5)    # 基础宽度 0.005m，远小于最大异常雨线
	_mid.draw_pass_1 = quad
	_mid_mat = _streak_material(Color(0.55, 0.6, 0.7, 1.0), 0.16)
	_mid.material_override = _mid_mat
	_mid.visibility_aabb = AABB(Vector3(-22, -42, -25), Vector3(44, 54, 50))
	add_child(_mid)


# ---------- 近景雨：少量高速雨丝（限宽限长，不设无雨区）----------
func _build_near() -> void:
	_near = GPUParticles3D.new()
	_near.name = "Rain_Near"
	var p := ParticleProcessMaterial.new()
	p.direction = Vector3(0, -1, 0)
	p.spread = 5.0
	p.initial_velocity_min = 24.0      # 24~32 m/s，比中景更快
	p.initial_velocity_max = 32.0
	p.gravity = Vector3(0, -2.0, 0)
	p.lifetime_randomness = 0.3
	p.use_scale_3d = true
	p.scale_3d_min = Vector3(0.8, 0.9, 1.0)   # 宽度上限受限：0.0064~0.008m；长 0.45~0.55m
	p.scale_3d_max = Vector3(1.0, 1.1, 1.0)   # 禁止极端放大（旧版 y 上限 2.0）
	var alpha := Gradient.new()
	alpha.set_color(0, Color(1, 1, 1, 0.0))
	alpha.set_color(1, Color(1, 1, 1, 0.0))
	alpha.add_point(0.08, Color(1, 1, 1, 1.0))
	alpha.add_point(0.92, Color(1, 1, 1, 1.0))
	p.alpha_curve = _grad_tex(alpha)
	var init := Gradient.new()
	init.set_color(0, Color(0.4, 0.45, 0.55, 1.0))   # 上限压低：近景更暗更柔
	init.set_color(1, Color(0.6, 0.65, 0.75, 1.0))
	p.color_initial_ramp = _grad_tex(init)
	p.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	p.emission_box_extents = Vector3(4.0, 3.5, 4.0)   # 覆盖相机附近（盒底离地 3m，不在近裁剪面上生成）
	_near.process_material = p
	_near.amount = 160                 # 少于中景
	_near.lifetime = 0.5
	_near.randomness = 0.4
	_near.preprocess = 0.0
	_near.emitting = true
	_near.amount_ratio = 0.0
	_near.local_coords = false
	_near.transform_align = GPUParticles3D.TRANSFORM_ALIGN_Z_BILLBOARD_Y_TO_VELOCITY
	var quad := QuadMesh.new()
	quad.size = Vector2(0.008, 0.5)
	_near.draw_pass_1 = quad
	_near_mat = _streak_material(Color(0.6, 0.65, 0.75, 1.0), 0.04)   # 透明度较上轮 0.07 降约 43%
	_near.material_override = _near_mat
	_near.visibility_aabb = AABB(Vector3(-10, -30, -10), Vector3(20, 40, 20))
	add_child(_near)


# ---------- 地面飞溅：柔边小圆点（替换白色方块）----------
func _build_splash() -> void:
	_splash = GPUParticles3D.new()
	_splash.name = "Rain_Splash"
	var p := ParticleProcessMaterial.new()
	p.direction = Vector3(0, 1, 0)     # 短竖向反弹 + 小散射
	p.spread = 30.0
	p.initial_velocity_min = 0.4       # 弹不高、不成烟花
	p.initial_velocity_max = 1.4
	p.gravity = Vector3(0, -9.8, 0)
	p.lifetime_randomness = 0.5
	p.use_scale_3d = true
	p.scale_3d_min = Vector3(0.3, 0.3, 0.3)   # 0.012~0.048m 小水点（0.04 quad × 0.3~1.2）
	p.scale_3d_max = Vector3(1.2, 1.2, 1.2)
	var sc := Gradient.new()           # 出生后迅速展开
	sc.set_color(0, Color(1, 1, 1, 0.0))
	sc.set_color(1, Color(1, 1, 1, 0.0))
	sc.add_point(0.25, Color(1, 1, 1, 0.35))
	sc.add_point(1.0, Color(1, 1, 1, 1.0))
	p.scale_curve = _grad_tex(sc)
	var alpha := Gradient.new()        # 快速淡出
	alpha.set_color(0, Color(1, 1, 1, 0.0))
	alpha.set_color(1, Color(1, 1, 1, 0.0))
	alpha.add_point(0.1, Color(1, 1, 1, 1.0))
	alpha.add_point(0.7, Color(1, 1, 1, 0.7))
	p.alpha_curve = _grad_tex(alpha)
	var init := Gradient.new()         # 暗蓝灰，无白色
	init.set_color(0, Color(0.45, 0.5, 0.6, 1.0))
	init.set_color(1, Color(0.62, 0.68, 0.78, 1.0))
	p.color_initial_ramp = _grad_tex(init)
	p.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	p.emission_box_extents = Vector3(5.0, 0.25, 5.0)   # 玩家周围约 10m，贴地
	_splash.process_material = p
	_splash.amount = 600
	_splash.lifetime = 0.15            # 0.08~0.20s
	_splash.randomness = 0.4
	_splash.preprocess = 0.0
	_splash.emitting = true
	_splash.amount_ratio = 0.0
	_splash.local_coords = false
	_splash.transform_align = GPUParticles3D.TRANSFORM_ALIGN_Z_BILLBOARD
	var quad := QuadMesh.new()
	quad.size = Vector2(0.04, 0.04)
	_splash.draw_pass_1 = quad
	_splash_mat = _streak_material(Color(0.55, 0.6, 0.7, 1.0), 0.1)   # 柔边圆点，非实心方块
	_splash.material_override = _splash_mat
	_splash.visibility_aabb = AABB(Vector3(-7, -2, -7), Vector3(14, 4, 14))
	add_child(_splash)


# ---------- 远景雨幕：复用现有雾系统，只做轻微参数渐变 ----------
func _build_haze() -> void:
	var hz := Node.new()
	hz.name = "Storm_Haze_Controller"
	hz.set_script(load("res://scripts/rain_haze.gd"))
	hz.setup(_env)
	add_child(hz)
	_haze = hz
