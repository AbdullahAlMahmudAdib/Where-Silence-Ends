class_name BuddhaApparition
extends Node3D
## 雷暴中的雾中佛影（一次性事件，绝不重复触发）。
##
## 佛像 = 临时远景轮廓代理 Buddha_Proxy_v002（非正式模型！仅用于验证
## 位置/尺度/雾中轮廓/闪电显现节奏；用户确认构图后单独替换正式模型）。
## v002 变更：佛影从左侧树林后（-140,0,10）移到玩家前方道路尽头远处
## （0,0,-120，道路 z=-110 终止后沿中轴延伸）；取消"望向左边树林"的触发
## 逻辑，改为玩家自然朝前看路即触发（点积阈值 0.30，佛影在正前方）。
##
## 状态机：NOT_ARMED → ARMED → REVEALED（只前进一次）
## - ARMED 条件：storm_active && 全巷断电完成 && 首道暴雨闪电已结束 && 暴雨稳定 && 玩家在道路区段
## - ARMED 后：玩家视线大致朝前（与"相机→佛影"方向点积 > 0.30）→ 0.2~0.8s 后执行一次受控双闪显现
## - 区内 30s 未朝前望 → 自动触发一次（保证可见）
##
## 佛像不碰撞、不投射阴影、不参与 GI、不发光、不移动、不追踪；
## 不强制旋转玩家相机、不抢控制权、不弹提示。

const AudioSynthScript := preload("res://scripts/audio_synth.gd")

enum State { NOT_ARMED, ARMED, REVEALED }

const BUDDHA_POS := Vector3(0.0, 0.0, -120.0)  # 前方道路尽头远处：道路 z=-110 终止后沿中轴继续延伸；玩家在道路区段 z 0~60 时距离 120~180m
const BUDDHA_HEIGHT := 58.0                    # 正式模型总高约 58m（35~70m 试验区间）
const BUDDHA_GLB := "res://assets/buddha/naga_enthroned_buddha.glb"
const BUDDHA_SCALE := 93.55                    # 原始 GLB 总高 0.62m → 58m
const BUDDHA_GROUND_OFFSET := 14.03            # glTF 底部 y=-0.15（×93.55）→ 放大后贴地偏移
const FADE_SECONDS := 5.0                      # 显影双闪结束后佛像慢速淡出时长
const LOOK_DOT_THRESHOLD := 0.30               # 视线点积阈值（佛影就在玩家正前方，看路即触发）
const FAILSAFE_SECONDS := 30.0                 # 玩家在道路区段内 30s 未朝前望 → 自动触发一次（保证可见）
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
var _buddha_mat: StandardMaterial3D   # 佛影共享灰材质（淡出时改 alpha）
var _fade_started := false            # 淡出只启动一次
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


# ---------- 佛像（正式模型：那伽即位佛，灰基色 + 法线细节）----------
func _build_buddha() -> void:
	buddha_root = Node3D.new()
	buddha_root.name = "BuddhaRoot"
	buddha_root.position = BUDDHA_POS
	add_child(buddha_root)

	var glb: PackedScene = load(BUDDHA_GLB)
	var mesh_root: Node3D = glb.instantiate()
	mesh_root.name = "BuddhaMesh"
	mesh_root.scale = Vector3.ONE * BUDDHA_SCALE       # 0.62m → 58m（与代理总高一致）
	mesh_root.position = Vector3(0.0, BUDDHA_GROUND_OFFSET, 0.0)  # 放大后底部贴地
	mesh_root.rotation = Vector3(0.0, PI, 0.0)         # glTF 正面朝 -Z → 面向玩家 +Z
	buddha_root.add_child(mesh_root)

	# 灰基色 + 保留法线细节：冷灰褐、高粗糙、无金属、无发光（普通黑暗中呈灰色巨影，
	# 闪电照亮时保留蛇鳞/衣褶的体面起伏）。复用 GLB 导入的法线贴图，弃用 baseColor/金属度。
	# transparency=ALPHA：显影双闪结束后整体慢速淡出（alpha 1→0）。
	var stone := StandardMaterial3D.new()
	stone.albedo_color = Color(0.36, 0.35, 0.33)
	stone.roughness = 1.0
	stone.metallic = 0.0
	stone.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_buddha_mat = stone
	for mi in mesh_root.find_children("*", "MeshInstance3D", true, false):
		if stone.normal_texture == null:
			var src: Material = mi.mesh.surface_get_material(0)
			if src is StandardMaterial3D:
				stone.normal_texture = src.normal_texture
		mi.material_override = stone
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mi.gi_mode = GeometryInstance3D.GI_MODE_DISABLED


# ---------- 道路区段（断电后玩家的自然活动区）----------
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
				print("[Buddha] ARMED —— 等待玩家视线朝前望向佛像")
		State.ARMED:
			_armed_t += delta
			if _looking_at_buddha() or _armed_t >= FAILSAFE_SECONDS:
				_flash_in = randf_range(0.2, 0.8)
				state = State.REVEALED
				if _armed_t >= FAILSAFE_SECONDS:
					print("[Buddha] REVEALED（30s 兜底，玩家未朝前望）—— 双闪 %.2fs 后执行" % _flash_in)
				else:
					print("[Buddha] REVEALED（玩家朝前望 dot=%.2f）—— 双闪 %.2fs 后执行" % [_last_dot, _flash_in])
		State.REVEALED:
			if _flash_in >= 0.0:
				_flash_in -= delta
				if _flash_in < 0.0:
					_flash_in = -1.0
					_do_reveal_flash()
			return


## ARMED 条件：风暴激活 + 首道暴雨闪电已结束 + 暴雨稳定 + 玩家在道路区段 + 尚未触发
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


## 相机前方向与"相机指向佛像"方向的点积 > 阈值（不强制转动相机；佛影在正前方，看路即触发）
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
## 双闪结束后：佛像在黑暗中慢慢淡出（FADE_SECONDS 秒），淡出完毕整体隐藏（一局一次）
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
	if not _fade_started:
		_fade_started = true
		var ft := create_tween()
		ft.tween_interval(0.5)   # 第二闪熄灭后稍停，让佛影在黑暗中被看清
		ft.tween_method(_set_fade, 1.0, 0.0, FADE_SECONDS)
		ft.tween_callback(func(): buddha_root.visible = false)


## 佛影整体淡出：共享灰材质 alpha 1→0（所有网格同一材质实例）
func _set_fade(v: float) -> void:
	if _buddha_mat != null:
		_buddha_mat.albedo_color.a = v


## 只临时提高月光能量与环境曝光（复用 storm 的 _flash 槽让雨层/雾层同步增亮）
func _set_flash(v: float) -> void:
	if _moon != null:
		_moon.light_energy = MOON_BASE + v * FLASH_MULT
	if _env != null:
		_env.tonemap_exposure = EXPOSURE_BASE + v * 0.2
	if _storm != null:
		_storm.set("_flash", v)
