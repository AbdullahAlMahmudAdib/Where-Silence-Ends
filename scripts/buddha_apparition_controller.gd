class_name BuddhaApparition
extends Node3D
## 雷暴中的雾中佛影（一次性事件，绝不重复触发）。
##
## 佛像 = 临时远景轮廓代理 Buddha_Proxy_v001（非正式模型！仅用于验证
## 位置/尺度/雾中轮廓/闪电显现节奏；用户确认构图后单独替换正式模型）。
##
## 状态机：NOT_ARMED → ARMED → REVEALED（只前进一次）
## - ARMED 条件：storm_active && 全巷断电完成 && 首道暴雨闪电已结束 && 暴雨稳定 && 玩家进入观察区
## - ARMED 后：玩家视线大致望向佛像（点积 > 0.45）→ 0.2~0.8s 后执行一次受控双闪显现
##
## 佛像不碰撞、不投射阴影、不参与 GI、不发光、不移动、不追踪；
## 不强制旋转玩家相机、不抢控制权、不弹提示。

const AudioSynthScript := preload("res://scripts/audio_synth.gd")

enum State { NOT_ARMED, ARMED, REVEALED }

const BUDDHA_POS := Vector3(-140.0, 0.0, 10.0)   # 左侧树林之后（左林最深约 x=-118，故取 -140）
const BUDDHA_HEIGHT := 55.0                     # 代理总高目标约 55m（30~60m 区间）
const LOOK_DOT_THRESHOLD := 0.25                # 视线点积阈值（自然左瞥即触发；原 0.45 太隐蔽）
const FAILSAFE_SECONDS := 30.0                  # 玩家在观察区内 30s 未望佛像 → 自动触发一次（保证可见）
const MOON_BASE := 0.45                         # 与 main.gd 月光一致
const EXPOSURE_BASE := 0.9
const FLASH_MULT := 8.0

var main: Node
var _player: Node3D
var _storm: Node
var _moon: DirectionalLight3D
var _env: Environment

var state: int = State.NOT_ARMED
var _player_inside := false
var _flash_in := -1.0
var _last_dot := -1.0
var _armed_t := 0.0   # ARMED 后经过的秒数（30s 兜底触发用）
var _resonance: AudioStreamPlayer3D
var buddha_root: Node3D
var stats := {"flashes": 0}   # 验证用：佛影闪电次数（应始终为 0 或 1）


func setup(m: Node) -> void:
	main = m
	_player = m.get("player") as Node3D
	_storm = m.get("storm")
	_moon = m.get("moon_light")
	_env = m.get("environment")


func _ready() -> void:
	_build_buddha()
	_build_area()
	_build_resonance()


func state_name() -> String:
	return ["NOT_ARMED", "ARMED", "REVEALED"][state]


# ---------- 佛像代理（Buddha_Proxy_v001，临时）----------
func _build_buddha() -> void:
	buddha_root = Node3D.new()
	buddha_root.name = "BuddhaRoot"
	buddha_root.position = BUDDHA_POS
	add_child(buddha_root)

	var mesh_root := Node3D.new()
	mesh_root.name = "BuddhaMesh"
	# 整体加高 1.22 倍（总高约 47.5→58m），保证佛头明确高出 26~40m 树线
	mesh_root.scale = Vector3(1.0, 1.22, 1.0)
	buddha_root.add_child(mesh_root)

	# 旧石质/风化岩质感：冷灰褐、高粗糙、低金属、无发光
	var stone := StandardMaterial3D.new()
	stone.albedo_color = Color(0.36, 0.35, 0.33)
	stone.roughness = 1.0
	stone.metallic = 0.0

	# 盘坐底座与下半身（主要被树林和雾遮挡）
	var legs := CylinderMesh.new()
	legs.top_radius = 10.0
	legs.bottom_radius = 13.0
	legs.height = 10.0
	legs.radial_segments = 16
	_part(mesh_root, stone, legs, Vector3(0, 5.0, 0))
	# 上半身坐姿（自下而上收窄）
	var torso := CylinderMesh.new()
	torso.top_radius = 4.5
	torso.bottom_radius = 9.5
	torso.height = 20.0
	torso.radial_segments = 16
	_part(mesh_root, stone, torso, Vector3(0, 21.0, 0))
	# 肩部（宽阔）
	var sh := SphereMesh.new()
	sh.radius = 8.0
	sh.height = 16.0
	sh.radial_segments = 20
	sh.rings = 10
	_part(mesh_root, stone, sh, Vector3(0, 32.0, 0), Vector3.ZERO, Vector3(1.7, 0.6, 1.0))
	# 双手（膝上合拢的模糊轮廓）
	var hand := SphereMesh.new()
	hand.radius = 2.2
	hand.height = 4.0
	hand.radial_segments = 20
	hand.rings = 10
	_part(mesh_root, stone, hand, Vector3(0, 22.0, 2.5), Vector3.ZERO, Vector3(1.4, 0.7, 0.8))
	# 两侧上臂
	var arm := BoxMesh.new()
	arm.size = Vector3(1.6, 8.0, 2.2)
	_part(mesh_root, stone, arm, Vector3(-7.5, 26.0, 0), Vector3(0, 0, 0.35))
	_part(mesh_root, stone, arm, Vector3(7.5, 26.0, 0), Vector3(0, 0, -0.35))
	# 佛头
	var head := SphereMesh.new()
	head.radius = 3.8
	head.height = 7.2
	head.radial_segments = 20
	head.rings = 10
	_part(mesh_root, stone, head, Vector3(0, 40.5, 0))
	# 发髻
	var knot := SphereMesh.new()
	knot.radius = 1.6
	knot.height = 3.0
	knot.radial_segments = 16
	knot.rings = 8
	_part(mesh_root, stone, knot, Vector3(0, 46.0, 0))


## 创建一块代理部件：无碰撞、无实时阴影、无 GI、无发光
func _part(parent: Node3D, mat: Material, mesh: Mesh, pos: Vector3, rot: Vector3 = Vector3.ZERO, scale: Vector3 = Vector3.ONE) -> void:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = mat
	mi.position = pos
	mi.rotation = rot
	mi.scale = scale
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
	parent.add_child(mi)


# ---------- 观察区域 ----------
func _build_area() -> void:
	var area := Area3D.new()
	area.name = "BuddhaRevealArea"
	var col := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(40.0, 10.0, 60.0)   # 覆盖道路 z 0~60、x ±20（断电后玩家的自然活动区）
	col.shape = box
	area.add_child(col)
	area.position = Vector3(0, 2.0, 30.0)
	area.body_entered.connect(func(b: Node3D) -> void:
		if b == _player:
			_player_inside = true)
	add_child(area)


# ---------- 极轻的低频空间共鸣（可辨认度极低，不盖雷雨）----------
func _build_resonance() -> void:
	_resonance = AudioStreamPlayer3D.new()
	_resonance.bus = "Effects"
	_resonance.stream = AudioSynthScript.buddha_resonance()
	_resonance.volume_db = -32.0
	_resonance.max_distance = 500.0
	_resonance.unit_size = 40.0
	_resonance.position = BUDDHA_POS
	add_child(_resonance)


# ---------- 状态机 ----------
func _process(delta: float) -> void:
	match state:
		State.NOT_ARMED:
			if _can_arm():
				state = State.ARMED
				print("[Buddha] ARMED —— 等待玩家视线望向佛像")
		State.ARMED:
			_armed_t += delta
			if _looking_at_buddha() or _armed_t >= FAILSAFE_SECONDS:
				_flash_in = randf_range(0.2, 0.8)
				state = State.REVEALED
				if _armed_t >= FAILSAFE_SECONDS:
					print("[Buddha] REVEALED（30s 兜底，玩家未望向佛像）—— 双闪 %.2fs 后执行" % _flash_in)
				else:
					print("[Buddha] REVEALED（玩家望向佛像 dot=%.2f）—— 双闪 %.2fs 后执行" % [_last_dot, _flash_in])
		State.REVEALED:
			if _flash_in >= 0.0:
				_flash_in -= delta
				if _flash_in < 0.0:
					_flash_in = -1.0
					_do_reveal_flash()
			return


## ARMED 条件：风暴激活 + 首道暴雨闪电已结束 + 暴雨稳定 + 玩家在观察区 + 尚未触发
func _can_arm() -> bool:
	if _storm == null:
		return false
	if int(_storm.get("state")) != 2:
		return false
	var first_at: float = _storm.get("first_flash_at")
	if first_at < 0.0:
		return false
	if float(_storm.get("_t")) < first_at + 0.6:
		return false   # 首道双闪（约 0.36s）尚未完全结束
	if float(_storm.get("_rain_level")) < 0.9:
		return false
	if not _player_inside:
		return false
	return true


## 相机前方向与“相机指向佛像”方向的点积 > 阈值（不强制转动相机）
func _looking_at_buddha() -> bool:
	if _player == null:
		return false
	var cam: Camera3D = _player.get("camera") as Camera3D
	if cam == null or buddha_root == null:
		return false
	var fwd: Vector3 = -cam.global_transform.basis.z
	var to_b: Vector3 = (buddha_root.global_position - cam.global_position).normalized()
	_last_dot = fwd.dot(to_b)
	return _last_dot > LOOK_DOT_THRESHOLD


## 佛影受控双闪：第一闪 0.08s 中等 → 变暗 0.10s → 第二闪 0.20s 更强 → 恢复黑暗
func _do_reveal_flash() -> void:
	stats["flashes"] = int(stats["flashes"]) + 1
	if _resonance != null:
		_resonance.play()
	var tw := create_tween()
	tw.tween_callback(func(): _set_flash(0.8))
	tw.tween_interval(0.08)
	tw.tween_callback(func(): _set_flash(0.0))
	tw.tween_interval(0.10)
	tw.tween_callback(func(): _set_flash(1.3))
	tw.tween_interval(0.20)
	tw.tween_callback(func(): _set_flash(0.0))


## 只临时提高月光能量与环境曝光（复用 storm 的 _flash 槽让雨层/雾层同步增亮）
func _set_flash(v: float) -> void:
	if _moon != null:
		_moon.light_energy = MOON_BASE + v * FLASH_MULT
	if _env != null:
		_env.tonemap_exposure = EXPOSURE_BASE + v * 0.2
	if _storm != null:
		_storm.set("_flash", v)
