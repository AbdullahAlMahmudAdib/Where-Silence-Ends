class_name BuddhaApparition
extends Node3D
signal buddha_reveal_finished   # 佛影第二闪完全结束、重新被黑暗与雨雾吞没时发出（T=0，供后续事件监听）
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
const BUDDHA_HEIGHT := 80.0                    # 正式模型总高 80m（原 58m → 70m → 80m，用户逐步要求放大）
const SPAWN_TRIGGER_Z := 59.0                  # 玩家沿路走到第二个路灯（z≤59）才生成佛影（开局不加载 121MB 高模，防卡）
const BUDDHA_GLB := "res://assets/buddha/naga_enthroned_buddha.glb"
const BUDDHA_SCALE := BUDDHA_HEIGHT / 0.62     # 原始 GLB 总高 0.62m → 70m（≈112.90）
const BUDDHA_GROUND_OFFSET := 0.15 * BUDDHA_SCALE  # glTF 底部 y=-0.15（×scale）→ 放大后贴地偏移（≈16.94）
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
var _exiting := false             # 退出标志：场景卸载/程序退出时停止轮询与生成
var _player_inside := false
var _flash_in := -1.0
var _last_dot := -1.0
var _armed_t := 0.0   # ARMED 后经过的秒数（30s 兜底触发用）
var _resonance: AudioStreamPlayer3D
var buddha_root: Node3D
var _buddha_mat: StandardMaterial3D   # 佛影共享灰材质（淡出时改 alpha）
var _fade_started := false            # 淡出只启动一次
var _spawn_queue: Array = []          # 待渐进加入的网格部件 [MeshInstance3D, 相对变换]
var _spawn_mesh_root: Node3D          # 渐进加入的目标容器（BuddhaMesh）
var stats := {"flashes": 0}   # 验证用：佛影闪电次数（应始终为 0 或 1）


func setup(m: Node) -> void:
	main = m
	_player = m.get("player") as Node3D
	_storm = m.get("storm")
	_moon = m.get("moon_light")
	_env = m.get("environment")


func _ready() -> void:
	# 进入游戏即后台加载 121MB 高模（load_threaded_request 不阻塞主线程），
	# 玩家走到第二个路灯（z≤59）时资源通常已就绪，避免生成瞬间同步读盘卡顿。
	# 注意：Godot 的 load_threaded_request 无取消 API，退出时若仍在加载只能由引擎
	# 中止（退出期引擎级告警无法在脚本层消除）；本节点在 _exit_tree 中负责清理
	# 自己产生的悬挂引用（未入树网格队列等）。
	ResourceLoader.load_threaded_request(BUDDHA_GLB)


## 场景卸载/程序退出：停止轮询并释放本节点产生的、不随场景树自动释放的对象
## （_spawn_queue 中未入树的 MeshInstance3D 是退出期 ObjectDB 告警的来源）。
func _exit_tree() -> void:
	_exiting = true
	for item in _spawn_queue:
		var mi: Node = item[0]
		if mi != null and is_instance_valid(mi):
			mi.free()   # 未入树：必须手动释放，否则引擎退出时报 instance leaked
	_spawn_queue.clear()
	_spawn_mesh_root = null
	_buddha_mat = null
	buddha_root = null   # 在树中的子节点由场景树随本节点释放
	_resonance = null
	_player = null
	_storm = null
	_moon = null
	_env = null
	main = null


## 延迟生成检测：玩家沿路走到 z≤SPAWN_TRIGGER_Z 时构建佛像/观察区/共鸣（一局一次）
func _try_spawn() -> void:
	if _player == null or buddha_root != null:
		return
	if _player.global_position.z > SPAWN_TRIGGER_Z:
		return
	# 后台加载可能尚未完成：等加载完毕再实例化（避免生成瞬间同步读盘卡顿）
	if ResourceLoader.load_threaded_get_status(BUDDHA_GLB) == ResourceLoader.THREAD_LOAD_IN_PROGRESS:
		return
	print("[Buddha] 到达第二个路灯（z≤%.0f）→ 生成佛影" % SPAWN_TRIGGER_Z)
	_build_buddha()
	# 玩家此刻可能已在观察区（z 0~60）内：Area 的 body_entered 不会补触发，手动置位
	if _player.global_position.z > 0.0 and _player.global_position.z < 60.0:
		_player_inside = true


func state_name() -> String:
	return ["NOT_ARMED", "ARMED", "REVEALED"][state]


# ---------- 佛像（正式模型：那伽即位佛，灰基色 + 法线细节）----------
func _build_buddha() -> void:
	if buddha_root != null:
		return
	buddha_root = Node3D.new()
	buddha_root.name = "BuddhaRoot"
	buddha_root.position = BUDDHA_POS
	add_child(buddha_root)

	var glb: PackedScene = ResourceLoader.load_threaded_get(BUDDHA_GLB)
	var mesh_root: Node3D = glb.instantiate()
	mesh_root.name = "BuddhaMesh"
	mesh_root.scale = Vector3.ONE * BUDDHA_SCALE       # 0.62m → 58m（与代理总高一致）
	mesh_root.position = Vector3(0.0, BUDDHA_GROUND_OFFSET, 0.0)  # 放大后底部贴地
	mesh_root.rotation = Vector3(0.0, PI, 0.0)         # glTF 正面朝 -Z → 面向玩家 +Z
	buddha_root.add_child(mesh_root)
	_spawn_mesh_root = mesh_root

	# 灰基色 + 保留法线细节：冷灰褐、高粗糙、无金属、无发光（普通黑暗中呈灰色巨影，
	# 闪电照亮时保留蛇鳞/衣褶的体面起伏）。复用 GLB 导入的法线贴图，弃用 baseColor/金属度。
	# transparency=ALPHA：显影双闪结束后整体慢速淡出（alpha 1→0）。
	var stone := StandardMaterial3D.new()
	stone.albedo_color = Color(0.36, 0.35, 0.33)
	stone.roughness = 1.0
	stone.metallic = 0.0
	stone.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_buddha_mat = stone

	# 渐进加入：先收集全部网格部件并从渲染树摘除（不立即上传 GPU），记录相对
	# mesh_root 的变换（含 GLB 组节点偏移），由 _step_spawn 每帧加入 1 个，
	# 把 67 万顶点的上传开销分摊到帧间，避免生成瞬间卡顿。
	_spawn_queue.clear()
	for mi in mesh_root.find_children("*", "MeshInstance3D", true, false):
		if stone.normal_texture == null:
			var src: Material = mi.mesh.surface_get_material(0)
			if src is StandardMaterial3D:
				stone.normal_texture = src.normal_texture
		var t: Transform3D = mi.transform
		var p: Node = mi.get_parent()
		while p != null and p != mesh_root:
			t = (p as Node3D).transform * t
			p = p.get_parent()
		mi.get_parent().remove_child(mi)
		_spawn_queue.append([mi, t])
	print("[Buddha] 场景实例化完成，渐进加入 %d 个部件（每帧 1 个，分摊 GPU 上传）" % _spawn_queue.size())
	_build_area()
	_build_resonance()


## 渐进加入：每帧从队列加入 1 个网格部件（灰材质/无阴影/无 GI），帧间分摊上传开销
func _step_spawn() -> void:
	if _spawn_queue.is_empty():
		return
	var mesh_root: Node3D = _spawn_mesh_root
	if mesh_root == null:
		return
	var item: Array = _spawn_queue.pop_front()
	var mi: MeshInstance3D = item[0]
	mi.transform = item[1]
	mi.material_override = _buddha_mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
	mesh_root.add_child(mi)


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
	if _exiting:
		return   # 退出后不再轮询/生成（_exit_tree 已清理悬挂引用）
	_step_spawn()   # 渐进加入网格部件（每帧 1 个）
	if state == State.NOT_ARMED and buddha_root == null:
		_try_spawn()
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
	tw.tween_callback(func(): buddha_reveal_finished.emit())   # T=0：佛影重新被黑暗吞没
	if not _fade_started:
		_fade_started = true
		var ft := create_tween()
		ft.tween_interval(0.5)   # 第二闪熄灭后稍停，让佛影在黑暗中被看清
		ft.tween_method(_set_fade, 1.0, 0.0, FADE_SECONDS)
		ft.tween_callback(_remove_buddha)


## 佛影整体淡出：共享灰材质 alpha 1→0（所有网格同一材质实例）
func _set_fade(v: float) -> void:
	if _buddha_mat != null:
		_buddha_mat.albedo_color.a = v


## 淡出完毕：直接删除佛影（释放 121MB 高模资源），一局一次；状态保持 REVEALED 不再触发
func _remove_buddha() -> void:
	if buddha_root != null:
		buddha_root.queue_free()
		buddha_root = null
	_buddha_mat = null
	_spawn_queue.clear()
	_spawn_mesh_root = null
	if _resonance != null:
		_resonance.queue_free()
		_resonance = null
	print("[Buddha] 佛影完全隐去，已删除（释放高模资源）")


## 只临时提高月光能量与环境曝光（复用 storm 的 _flash 槽让雨层/雾层同步增亮）
func _set_flash(v: float) -> void:
	if _moon != null:
		_moon.light_energy = MOON_BASE + v * FLASH_MULT
	if _env != null:
		_env.tonemap_exposure = EXPOSURE_BASE + v * 0.2
	if _storm != null:
		_storm.set("_flash", v)
