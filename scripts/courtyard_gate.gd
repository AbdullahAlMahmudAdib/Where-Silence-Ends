class_name CourtyardGate
extends StaticBody3D
## 红灯笼房屋院墙门：铰链在门洞南端（本地原点），门板 2.8m 向北覆盖门洞、
## 绕铰链向院内（+x）开启 90°；碰撞体挂在本体下随门旋转（任务要求碰撞同步）。
## 门锁（GateLock，interactable 组）在门板自由端外侧——玩家 ray 命中锁才可交互，
## 且必须位于院门外侧（x < GATE_X + 0.15）、距锁 ≤ INTERACT_RANGE。
## 状态（vase_throw_controller）：
##   courtyard_gate_unlock_started → courtyard_gate_unlocked → courtyard_gate_opened
## 开门完成发一次 courtyard_gate_opened_signal（供下一阶段房门敲门事件）。

const GateLockScript := preload("res://scripts/gate_lock.gd")
const AudioSynthScript := preload("res://scripts/audio_synth.gd")

const KEY_INSERT_SOUND := "res://assets/sounds/key_insert.wav"
const KEY_TURN_SOUND := "res://assets/sounds/key_turn_unlock.wav"
const LOCK_RATTLE_SOUND := "res://assets/sounds/gate_lock_rattle.wav"

const HINGE_OPEN_DEG := 90.0     # 开门角度（75~100°，向院内）
const OPEN_DURATION := 2.0       # 开门时长（1.6~2.4s，缓慢打开）
const GATE_X := 2.75             # 右墙中线 ROAD_HALF+1.1=2.75（院外 = x < GATE_X）
const INTERACT_RANGE := 2.2      # 玩家与锁的交互距离上限（任务约 1.5~2.0m）

var wood_mat: StandardMaterial3D
var lock: Node3D                 # GateLock（门锁交互体）

var _controller: Node
var _player: Node3D
var _insert_stream: AudioStream
var _turn_stream: AudioStream
var _rattle_stream: AudioStream
var _insert_player: AudioStreamPlayer3D
var _turn_player: AudioStreamPlayer3D
var _rattle_player: AudioStreamPlayer3D
var _hinge_player: AudioStreamPlayer3D
var _sounds_played: Array[String] = []   # 声音时序记录（验证用）


func _ready() -> void:
	_build_gate()


## 构建门体（视觉 + 碰撞 + 门锁），由 world_gen 创建时调用
func _build_gate() -> void:
	# 门板（铰链侧在本地原点，向 +z 覆盖门洞；x 偏内 0.04 贴墙中线）
	wood_mat = StandardMaterial3D.new()
	wood_mat.albedo_color = Color(0.25, 0.17, 0.12)
	wood_mat.roughness = 0.9
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = Vector3(0.06, 1.05, 2.8)
	bm.material = wood_mat
	mi.mesh = bm
	mi.position = Vector3(0.04, 0.525, 1.4)
	add_child(mi)

	# 横杆 + 竖杆（与院前木栅栏同风格，装饰在门板院内面）
	for yy in [0.35, 0.85]:
		var rail := MeshInstance3D.new()
		var rm := BoxMesh.new()
		rm.size = Vector3(0.07, 0.07, 2.8)
		rm.material = wood_mat
		rail.mesh = rm
		rail.position = Vector3(0.07, yy, 1.4)
		add_child(rail)
	for zz in [0.28, 0.84, 1.4, 1.96, 2.52]:
		var post := MeshInstance3D.new()
		var pm := BoxMesh.new()
		pm.size = Vector3(0.05, 1.0, 0.05)
		pm.material = wood_mat
		post.mesh = pm
		post.position = Vector3(0.07, 0.5, zz)
		add_child(post)

	# 门框柱（门洞两端，遮盖墙体端面）
	for zz in [0.0, 3.0]:
		var post := MeshInstance3D.new()
		var pm := BoxMesh.new()
		pm.size = Vector3(0.14, 1.08, 0.14)
		pm.material = wood_mat
		post.mesh = pm
		post.position = Vector3(0.0, 0.54, zz)
		add_child(post)

	# 门板碰撞（挂在本体下 → 随门旋转）
	var col := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = Vector3(0.06, 1.05, 2.8)
	col.shape = shape
	col.position = Vector3(0.04, 0.525, 1.4)
	add_child(col)

	# 门锁：门板自由端（北端）外侧。交互盒稍大（容差），视觉锁小
	lock = GateLockScript.new()
	lock.name = "CourtyardGateInteractArea"
	lock.owner_gate = self
	lock.position = Vector3(-0.03, 0.85, 2.75)
	add_child(lock)
	var lock_col := CollisionShape3D.new()
	var lock_shape := BoxShape3D.new()
	lock_shape.size = Vector3(0.15, 0.4, 0.3)
	lock_col.shape = lock_shape
	lock.add_child(lock_col)
	var lock_vis := MeshInstance3D.new()
	var lbm := BoxMesh.new()
	lbm.size = Vector3(0.1, 0.18, 0.07)
	var lmat := StandardMaterial3D.new()
	lmat.albedo_color = Color(0.6, 0.55, 0.42)
	lmat.roughness = 0.4
	lmat.metallic = 0.6
	lbm.material = lmat
	lock_vis.mesh = lbm
	lock_vis.position = Vector3(-0.055, 0, 0)
	lock.add_child(lock_vis)


## 雷暴湿润注册（与栅栏同风格）
func register_wet(list: Array) -> void:
	list.append([wood_mat, "fence", 0.9, wood_mat.albedo_color])


func setup(controller: Node, player: Node3D) -> void:
	_controller = controller
	_player = player
	if _insert_stream == null:
		_insert_stream = load(KEY_INSERT_SOUND)
	if _turn_stream == null:
		_turn_stream = load(KEY_TURN_SOUND)
	if _rattle_stream == null:
		_rattle_stream = load(LOCK_RATTLE_SOUND)
	_insert_player = _make_audio(_insert_stream, -4.0)
	_turn_player = _make_audio(_turn_stream, -4.0)
	_rattle_player = _make_audio(_rattle_stream, -8.0)
	_hinge_player = _make_audio(AudioSynthScript.door_creak_open(), -7.0)


func _make_audio(stream: AudioStream, db: float) -> AudioStreamPlayer3D:
	var p := AudioStreamPlayer3D.new()
	p.bus = "Effects"
	p.stream = stream
	p.unit_size = 2.0
	p.max_distance = 16.0
	p.volume_db = db
	add_child(p)
	return p


func _gate_state(name: String) -> bool:
	return bool(_controller.get(name)) if _controller != null else false


## 锁位提示（GateLock 转发）：未解锁且未开始解锁、门外侧、距锁 2.2m 内才显示
func get_prompt_for_lock() -> String:
	if _controller == null or _player == null or lock == null:
		return ""
	if _gate_state("courtyard_gate_unlocked") or _gate_state("courtyard_gate_unlock_started"):
		return ""
	if _player.global_position.x > GATE_X + 0.15:
		return ""   # 玩家在院内/隔墙——不得隔着围墙触发
	if _player.global_position.distance_to(lock.global_position) > INTERACT_RANGE:
		return ""
	if bool(_controller.get("has_courtyard_key")):
		return tr("INTERACT_UNLOCK_GATE")
	return tr("INTERACT_LOCK_INSPECT")


## 锁位交互（GateLock 转发）
func interact_lock() -> void:
	if _controller == null or _player == null:
		return
	if _gate_state("courtyard_gate_unlocked") or _gate_state("courtyard_gate_unlock_started"):
		return   # 已开/开锁中：拒绝重复交互
	if _player.global_position.x > GATE_X + 0.15:
		return
	if not bool(_controller.get("has_courtyard_key")):
		# 未拿钥匙：门锁晃动一声，门不打开
		_rattle_player.play()
		return
	# 拿钥匙：钥匙插入 → 转动弹开 → 开门 → 完成
	_controller.set("courtyard_gate_unlock_started", true)
	_sounds_played.append("insert")
	_insert_player.play()
	await get_tree().create_timer(randf_range(0.25, 0.45)).timeout
	_sounds_played.append("turn")
	_turn_player.play()
	_controller.set("courtyard_gate_unlocked", true)
	await get_tree().create_timer(randf_range(0.2, 0.4)).timeout
	_sounds_played.append("hinge")
	_hinge_player.play()
	var tw := create_tween()
	tw.tween_property(self, "rotation:y", deg_to_rad(HINGE_OPEN_DEG), OPEN_DURATION) \
		.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	await tw.finished
	_controller.set("courtyard_gate_opened", true)
	_sounds_played.append("opened")
	_controller.emit_signal("courtyard_gate_opened_signal")
