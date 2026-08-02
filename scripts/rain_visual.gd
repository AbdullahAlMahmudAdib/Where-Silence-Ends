class_name RainVisualV2
extends Node3D
## 雨滴视觉层 v2（替换旧雨系统的可见表现，独立于雷暴逻辑）：
## Rain_Mid 中景主雨 / Rain_Near 近景高速雨 / Rain_Splash 地面飞溅 / Storm_Haze_Controller 暴雨空气层。
## - 所有发射器 local_coords=false：雨滴留在世界空间，玩家移动不会带走旧雨滴。
## - 发射器跟随玩家，但只在玩家周围一小块区域发射（不做 220m 全场雨）。
## - 雨线：极窄 quad，长度/宽度/明暗随机，出生与死亡快速透明渐变，蓝灰低亮度非纯白。
## - 方向由现有阵风统一驱动（平滑渐变，无跳变、无来回摆动）。
## - 雨势用 amount_ratio 渐入（0.3~0.6s），不修改 amount（避免重启粒子系统）。
## 只处理视觉，不碰音频/湿润/路灯/断电逻辑。

const WIND_H := Vector3(-0.4472, 0.0, -0.8944)   # 与 storm.gd RAIN_WIND_H 一致：风从东北来，雨吹向西南

var _player: Node3D
var _env: Environment
var _rain_level := 0.0
var _gust := 0.0
var _gust_smooth := 0.0

var _mid: GPUParticles3D
var _near: GPUParticles3D
var _splash: GPUParticles3D
var _haze: Node


func setup(storm: Node) -> void:
	_player = storm.get("_player") as Node3D
	_env = storm.get("_env")


func _ready() -> void:
	_build_mid()
	_build_near()
	_build_splash()
	_build_haze()


## 4.7 的曲线/渐变属性都是 GradientTexture1D 封装
func _grad_tex(g: Gradient) -> GradientTexture1D:
	var gt := GradientTexture1D.new()
	gt.gradient = g
	gt.width = 64
	return gt


## 阵风信号（由 storm 每帧传入，与音频/叶片共用同一个 gust_level）
func set_gust(g: float) -> void:
	_gust = g


## 雨势 0..1（由 storm 的 _rain_level tween 驱动 → amount_ratio 渐入）
func set_rain_level(v: float) -> void:
	_rain_level = v


func _process(delta: float) -> void:
	if _player == null:
		return
	# 阵风平滑（与 wind.gd 的时间常数一致，方向不会跳变）
	_gust_smooth = lerpf(_gust_smooth, _gust, 1.0 - exp(-delta * 1.2))

	var pl: Vector3 = _player.global_position

	# 发射器跟随玩家；粒子本身是世界坐标（local_coords=false），旧雨滴留在原地
	_mid.global_position = pl + Vector3(0, 9.0, 0)
	_near.global_position = pl + Vector3(0, 6.5, 0)
	_splash.global_position = pl + Vector3(0, 0.12, 0)

	# 雨向：固定风向 + 阵风加大水平分量（3~7 m/s 水平风速范围），所有层同向但各有 spread
	var hscale := 0.12 + _gust_smooth * 0.16
	var dir := Vector3(WIND_H.x * hscale, -1.0, WIND_H.z * hscale).normalized()
	var pm: ParticleProcessMaterial = _mid.process_material
	if absf(pm.direction.angle_to(dir)) > 0.001:
		pm.direction = dir
		(_near.process_material as ParticleProcessMaterial).direction = dir

	# 密度：阵风短暂提高 10~25%，平滑恢复；近景雨在阵风时增多
	var boost := 1.0 + 0.22 * _gust_smooth
	_mid.amount_ratio = _rain_level * boost
	_near.amount_ratio = _rain_level * clampf(0.35 + _gust_smooth * 1.3, 0.0, 1.0)
	_splash.amount_ratio = _rain_level

	# 暴雨空气层（复用现有雾，只做轻微渐变）
	_haze.set_target(_rain_level * (0.55 + 0.45 * _gust_smooth))


# ---------- 中景雨：主要雨层 ----------
func _build_mid() -> void:
	_mid = GPUParticles3D.new()
	_mid.name = "Rain_Mid"
	var p := ParticleProcessMaterial.new()
	p.direction = Vector3(0, -1, 0)
	p.spread = 3.0                     # 每根雨线角度微差，不完全平行
	p.initial_velocity_min = 20.0      # 向下 20~28 m/s
	p.initial_velocity_max = 28.0
	p.gravity = Vector3(0, -2.0, 0)
	p.lifetime_randomness = 0.35       # 寿命随机 → 透明度与间距都不规则
	p.use_scale_3d = true
	p.scale_3d_min = Vector3(0.7, 0.5, 1.0)   # 宽 0.007~0.014m，长 0.25~0.65m（随机）
	p.scale_3d_max = Vector3(1.4, 1.3, 1.0)
	var alpha := Gradient.new()        # 出生/死亡快速透明渐变
	alpha.set_color(0, Color(1, 1, 1, 0.0))
	alpha.set_color(1, Color(1, 1, 1, 0.0))
	alpha.add_point(0.08, Color(1, 1, 1, 1.0))
	alpha.add_point(0.55, Color(1, 1, 1, 0.55))
	alpha.add_point(0.92, Color(1, 1, 1, 1.0))
	p.alpha_curve = _grad_tex(alpha)
	var init := Gradient.new()         # 每根雨线出生时随机明暗（非纯白）
	init.set_color(0, Color(0.5, 0.55, 0.65, 1.0))
	init.set_color(1, Color(0.72, 0.76, 0.85, 1.0))
	p.color_initial_ramp = _grad_tex(init)
	p.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	p.emission_box_extents = Vector3(13.0, 7.5, 15.0)   # 26×15×30m，只覆盖玩家周围
	_mid.process_material = p
	_mid.amount = 2200                 # 1800~2600 区间内
	_mid.lifetime = 0.9
	_mid.randomness = 0.35             # 发射时刻随机 → 无固定间距
	_mid.preprocess = 0.0              # 不从"填满的雨盒"开始，随 amount_ratio 渐入
	_mid.emitting = true
	_mid.amount_ratio = 0.0
	_mid.local_coords = false          # 世界空间雨
	_mid.transform_align = GPUParticles3D.TRANSFORM_ALIGN_Z_BILLBOARD_Y_TO_VELOCITY
	var quad := QuadMesh.new()
	quad.size = Vector2(0.01, 0.5)     # 极窄长条
	_mid.draw_pass_1 = quad
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.albedo_color = Color(0.62, 0.67, 0.76, 0.16)   # 蓝灰低亮度；闪电时不发白
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	_mid.material_override = mat
	_mid.visibility_aabb = AABB(Vector3(-20, -40, -22), Vector3(40, 52, 44))
	add_child(_mid)


# ---------- 近景雨：少量高速掠过的雨丝 ----------
func _build_near() -> void:
	_near = GPUParticles3D.new()
	_near.name = "Rain_Near"
	var p := ParticleProcessMaterial.new()
	p.direction = Vector3(0, -1, 0)
	p.spread = 4.0
	p.initial_velocity_min = 22.0      # 22~32 m/s，比中景更快
	p.initial_velocity_max = 32.0
	p.gravity = Vector3(0, -2.0, 0)
	p.lifetime_randomness = 0.3
	p.use_scale_3d = true
	p.scale_3d_min = Vector3(1.0, 0.9, 1.0)    # 宽 0.012~0.016m（中景 1.2~1.6 倍），长 0.45~1.0m
	p.scale_3d_max = Vector3(1.6, 2.0, 1.0)
	var alpha := Gradient.new()
	alpha.set_color(0, Color(1, 1, 1, 0.0))
	alpha.set_color(1, Color(1, 1, 1, 0.0))
	alpha.add_point(0.1, Color(1, 1, 1, 1.0))
	alpha.add_point(0.9, Color(1, 1, 1, 1.0))
	p.alpha_curve = _grad_tex(alpha)
	var init := Gradient.new()
	init.set_color(0, Color(0.45, 0.5, 0.6, 1.0))
	init.set_color(1, Color(0.68, 0.72, 0.82, 1.0))
	p.color_initial_ramp = _grad_tex(init)
	p.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	p.emission_box_extents = Vector3(4.0, 3.5, 4.0)   # 8×7×8m；盒底离地 3m → 摄像机前 0.5m 内绝不生成
	_near.process_material = p
	_near.amount = 180                 # 120~250 区间内：少而快
	_near.lifetime = 0.55
	_near.randomness = 0.4
	_near.preprocess = 0.0
	_near.emitting = true
	_near.amount_ratio = 0.0
	_near.local_coords = false
	_near.transform_align = GPUParticles3D.TRANSFORM_ALIGN_Z_BILLBOARD_Y_TO_VELOCITY
	var quad := QuadMesh.new()
	quad.size = Vector2(0.012, 0.5)
	_near.draw_pass_1 = quad
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.albedo_color = Color(0.66, 0.71, 0.8, 0.07)   # 很淡，不会遮挡画面
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	_near.material_override = mat
	_near.visibility_aabb = AABB(Vector3(-10, -30, -10), Vector3(20, 40, 20))
	add_child(_near)


# ---------- 地面飞溅：玩家周围 10m 内的细小水花 ----------
func _build_splash() -> void:
	_splash = GPUParticles3D.new()
	_splash.name = "Rain_Splash"
	var p := ParticleProcessMaterial.new()
	p.direction = Vector3(0, 1, 0)     # 短竖向反弹 + 小散射
	p.spread = 28.0
	p.initial_velocity_min = 0.5       # 弹不高、不成烟花
	p.initial_velocity_max = 1.8
	p.gravity = Vector3(0, -9.8, 0)
	p.lifetime_randomness = 0.5
	p.use_scale_3d = true
	p.scale_3d_min = Vector3(0.4, 0.4, 0.4)   # 0.02~0.09m 小水花
	p.scale_3d_max = Vector3(1.0, 1.0, 1.0)
	var alpha := Gradient.new()
	alpha.set_color(0, Color(1, 1, 1, 0.0))
	alpha.set_color(1, Color(1, 1, 1, 0.0))
	alpha.add_point(0.15, Color(1, 1, 1, 1.0))
	p.alpha_curve = _grad_tex(alpha)
	var init := Gradient.new()
	init.set_color(0, Color(0.55, 0.6, 0.7, 1.0))
	init.set_color(1, Color(0.75, 0.8, 0.9, 1.0))
	p.color_initial_ramp = _grad_tex(init)
	p.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	p.emission_box_extents = Vector3(5.0, 0.25, 5.0)   # 玩家周围约 10m
	_splash.process_material = p
	_splash.amount = 500
	_splash.lifetime = 0.18            # 0.10~0.25s 生命周期
	_splash.randomness = 0.4
	_splash.preprocess = 0.0
	_splash.emitting = true
	_splash.amount_ratio = 0.0
	_splash.local_coords = false
	_splash.transform_align = GPUParticles3D.TRANSFORM_ALIGN_Z_BILLBOARD
	var quad := QuadMesh.new()
	quad.size = Vector2(0.06, 0.06)
	_splash.draw_pass_1 = quad
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.albedo_color = Color(0.72, 0.78, 0.88, 0.14)   # 无明亮白片
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	_splash.material_override = mat
	_splash.visibility_aabb = AABB(Vector3(-7, -2, -7), Vector3(14, 4, 14))
	add_child(_splash)


# ---------- 暴雨空气层：复用现有雾系统，只做轻微参数渐变 ----------
func _build_haze() -> void:
	var hz := Node.new()
	hz.name = "Storm_Haze_Controller"
	hz.set_script(load("res://scripts/rain_haze.gd"))
	hz.setup(_env)
	add_child(hz)
	_haze = hz
