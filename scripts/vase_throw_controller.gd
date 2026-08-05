class_name VaseThrowEvent
extends Node3D
## 一次性"左侧飞入并落地碎裂"事件：监听女孩童声播放完成（whisper_finished）→
## 等待 0.7~1.1s → 花瓶从玩家左侧树丛后飞入（确定性低抛物线）→ 落在前方道路
## → 撞击瞬间切换为已有的碎裂动画（播放一次）。一局一次，不依赖运行时物理。
## 为下一轮血事件预留 blood_reveal_started 状态接口（本轮不实现）。

const BloodPuddleScript := preload("res://scripts/blood_puddle.gd")
const LetterPaperScript := preload("res://scripts/letter_paper.gd")
const LetterUIScript := preload("res://scripts/letter_ui.gd")
const StickPickupScript := preload("res://scripts/stick_pickup.gd")
const StickHolderScript := preload("res://scripts/stick_holder.gd")
const TreeKeyEventScript := preload("res://scripts/tree_key_event.gd")
const KeyPickupScript := preload("res://scripts/key_pickup.gd")

const STICK_LAMP_INDEX := 5   # "从玩家出生点（z=88）往前数第四盏灯" = 76(1)/59(2)/42(3)/25(4) → i=5, z=25

const VASE_GLB := "res://assets/vase/vase_shatter_v001.glb"
const VASE_ANIM := "VaseAnim"     # 真实动画名（资产检查确认）
const VASE_SCALE := 1.7           # 花瓶+花整体放大（0.12m 瓶 → 0.2m、花 0.29 → 0.5m，3.5m 外可见）
const DEFAULT_WHOOSH := "res://assets/sounds/vase_whoosh.wav"
const DEFAULT_IMPACT := "res://assets/sounds/vase_impact.wav"

## 破风声 / 撞击碎裂声（默认使用内置合成音效，可在编辑器替换）
@export var whoosh_stream: AudioStream
@export var impact_stream: AudioStream
## 湿润落地声（血泊渗出用，极轻；无资源时安全跳过——不合成占位音）
@export var blood_wet_stream: AudioStream

const THROW_DELAY_MIN := 0.7      # 女孩童声结束后等待下限
const THROW_DELAY_MAX := 1.1      # 上限
const FLIGHT_DURATION := 0.65     # 飞行时长（0.55~0.75）
const ARC_HEIGHT := 1.1           # 抛物线高度（0.7~1.4）
const SPIN_TURNS := 1.6           # 飞行旋转圈数（1~2.5）
const ORIGIN_LEFT := 4.8          # 投掷原点：玩家左侧距离（4~7，贴近视野便于观察轨迹）
const ORIGIN_HEIGHT := 1.8        # 起始高度（1.4~2.2）
const IMPACT_FORWARD := 3.5       # 落点：玩家前方距离（3~4.5）
const ROAD_Y := 0.16              # 道路表面实际高度（BoxMesh y=0.08 + 半厚 0.08）

var main: Node
var _player: Node3D
var _throw_origin: Marker3D
var _impact_point: Marker3D
var _flight_root: Node3D
var _shatter_root: Node3D         # GLB 实例（含 Vase_Intact + 碎片 + 花束）
var _vase_intact: Node3D
var _ap: AnimationPlayer
var _whoosh: AudioStreamPlayer3D
var _impact_player: AudioStreamPlayer3D
var _impact_pos := Vector3.ZERO   # 撞击瞬间固定的落点（世界坐标）
var _flight_tween: Tween

var vase_throw_triggered := false # 一局一次
var vase_in_flight := false
var vase_shattered := false
var blood_reveal_started := false # 血泊渗出已启动（一局一次）
var blood_reveal_finished := false # 血泊全部阶段完成
var _blood_root: Node3D          # BloodPuddleRoot
var _blood_wet: AudioStreamPlayer3D

signal letter_read_first_time   # 纸条首次阅读（仅一次，为下一阶段预留接口）
signal stick_collected          # 木棍拾取（仅一次，用于后续激活第二盏灯敲树互动）
signal courtyard_key_collected  # 钥匙拾取（仅一次，为后续院门事件预留接口）
signal courtyard_gate_opened_signal  # 院门完全打开（仅一次，供下一阶段房门敲门事件使用）

var letter_available := false   # 血泊渗出后纸条可查看
var letter_read := false        # 已阅读过（可重复查看）
var letter_ui_open := false     # 阅读界面是否打开
var _letter_first_signal_sent := false
var _letter_paper: Node3D       # LetterInspectTarget（世界纸条）
var _letter_ui: Control         # 阅读界面（CanvasLayer 下）

var stick_available := false    # 首次读纸条后第四盏灯旁木棍可拾取
var has_stick := false          # 已拾取木棍（不可重复）
var _stick_pickup: Node3D       # StickPickup（世界木棍）
var _stick_holder: Node3D       # HeldItemRoot（第一人称持有）
var _stick_collected_sent := false
var _stick_sound: AudioStreamPlayer3D
var _stick_timer := 0.0         # 距离播报计时

var key_dropped := false        # 钥匙已落地
var key_collected := false      # 已拾取钥匙
var has_courtyard_key := false  # 持有院门钥匙
var _tree_key: Node3D           # TreeKeyEvent（敲树互动）
var _key_pickup: Node3D         # KeyPickup（世界钥匙）
var _key_pick_sound: AudioStreamPlayer3D

## 院门状态链：unlock_started（开始解锁）→ unlocked（锁已开）→ opened（门已完全打开）
var courtyard_gate_unlock_started := false
var courtyard_gate_unlocked := false
var courtyard_gate_opened := false
var _courtyard_gate: Node3D     # CourtyardGate（红灯笼户院墙门）
var _key_collected_sent := false
## 拾取木棍轻摩擦声（默认使用内置合成音效，可替换）
@export var stick_pickup_stream: AudioStream
const DEFAULT_STICK_SOUND := "res://assets/sounds/stick_pickup.wav"
## 钥匙拾取金属声（默认使用内置合成音效，可替换）
@export var key_pick_stream: AudioStream
const DEFAULT_KEY_PICK := "res://assets/sounds/key_pick.wav"


func setup(m: Node) -> void:
	main = m
	_player = m.get("player") as Node3D
	var whisper: Node = m.get("father_whisper")
	whisper.whisper_finished.connect(_on_whisper_finished)
	# 默认音效（可被 @export 覆盖）
	if whoosh_stream == null:
		whoosh_stream = load(DEFAULT_WHOOSH)
	if impact_stream == null:
		impact_stream = load(DEFAULT_IMPACT)
	if stick_pickup_stream == null:
		stick_pickup_stream = load(DEFAULT_STICK_SOUND)
	if key_pick_stream == null:
		key_pick_stream = load(DEFAULT_KEY_PICK)
	# 进入游戏即后台加载碎裂 GLB（触发时通常已就绪，避免投掷瞬间卡顿）
	ResourceLoader.load_threaded_request(VASE_GLB)
	_setup_courtyard_gate()


## 女孩童声播放完成 → 置位防重复 → 等待 0.7~1.1s → 投掷
func _on_whisper_finished() -> void:
	if vase_throw_triggered:
		return
	vase_throw_triggered = true
	await get_tree().create_timer(randf_range(THROW_DELAY_MIN, THROW_DELAY_MAX)).timeout
	await _start_throw()   # 协程：GLB 未就绪时等待加载完成再投掷


## 触发瞬间计算一次投掷原点与落点（此后固定，不随玩家移动）
func _compute_points() -> void:
	if _player == null:
		return
	var pl := _player.global_position
	# 落点：玩家前方 IMPACT_FORWARD 沿道路方向（-z），收敛到道路中轴，贴路面
	var impact := Vector3(clampf(pl.x, -1.2, 1.2), ROAD_Y, pl.z - IMPACT_FORWARD)
	# 投掷原点：玩家左侧（相机左方向）5.5m、高 1.8m、略偏后（树丛/黑暗之后）
	var left := Vector3.LEFT
	var cam: Camera3D = _player.get("camera") as Camera3D
	if cam != null:
		left = -cam.global_transform.basis.x
	var origin := pl + left * ORIGIN_LEFT + Vector3.UP * ORIGIN_HEIGHT + Vector3(0, 0, 0.8)
	_throw_origin.global_position = origin
	_impact_point.global_position = impact
	_impact_pos = impact


func _start_throw() -> void:
	if _player == null or vase_in_flight:
		return
	# GLB 可能仍在后台加载（慢盘/PCK 冷读）：等待就绪再投掷，事件链不跳过
	var waited := 0.0
	while ResourceLoader.load_threaded_get_status(VASE_GLB) == ResourceLoader.THREAD_LOAD_IN_PROGRESS:
		await get_tree().process_frame
		waited += 1.0
		if waited > 600.0:
			push_warning("[VaseThrow] GLB 加载超时，跳过投掷")
			return
	_ensure_assets()
	if _shatter_root == null:
		push_warning("[VaseThrow] GLB 资源不可用，跳过投掷")
		return
	_compute_points()
	vase_in_flight = true

	# 飞行起始：投掷原点，只显示完整花瓶，碎片隐藏
	_flight_root.global_position = _throw_origin.global_position
	_vase_intact.visible = true
	for c in _shatter_root.find_children("*", "MeshInstance3D", true, false):
		var mi := c as MeshInstance3D
		if mi != null and mi != _vase_intact:
			mi.visible = false

	# 破风声（跟随飞行）——音量适中（低于撞击声，高于环境）
	if whoosh_stream != null:
		if _whoosh == null:
			_whoosh = AudioStreamPlayer3D.new()
			_whoosh.name = "VaseWhooshPlayer"
			_whoosh.unit_size = 2.0
			_whoosh.max_distance = 20.0
			_whoosh.volume_db = -2.0
			add_child(_whoosh)
		_whoosh.stream = whoosh_stream
		_whoosh.global_position = _flight_root.global_position
		_whoosh.play()
	else:
		push_warning("[VaseThrow] 未配置 whoosh_stream（破风声），已跳过")

	# 确定性低抛物线：t 0→1，横向线性 + 弧形抬升 + 旋转
	var start := _throw_origin.global_position
	var end := _impact_pos
	_flight_tween = create_tween()
	_flight_tween.tween_method(_flight_step.bind(start, end), 0.0, 1.0, FLIGHT_DURATION)
	_flight_tween.tween_callback(_shatter_vase)


## 飞行单步：横向线性 + 弧形抬升 + 翻跟头旋转（碎片根不旋转，撞击无跳变）
func _flight_step(t: float, start: Vector3, end: Vector3) -> void:
	var horiz := start.lerp(end, t)
	var arc := Vector3.UP * (4.0 * ARC_HEIGHT * t * (1.0 - t))
	_flight_root.global_position = horiz + arc
	_vase_intact.rotation.x = SPIN_TURNS * TAU * t


## 撞击切换：隐藏完整瓶 → 碎裂资产定位落点 → 播放碎裂动画一次
func _shatter_vase() -> void:
	if vase_shattered:
		return
	vase_in_flight = false
	_flight_root.global_position = _impact_pos
	_vase_intact.visible = false
	# 显示碎片与花束
	for c in _shatter_root.find_children("*", "MeshInstance3D", true, false):
		var mi := c as MeshInstance3D
		if mi != null and mi != _vase_intact:
			mi.visible = true
	# 碎裂动画重置到起始帧并播放一次
	if _ap != null and _ap.has_animation(VASE_ANIM):
		_ap.play(VASE_ANIM)
		_ap.seek(0.0, true)
	# 撞击声（固定落点）——明显大于女孩童声（3.5m 处净 +8dB 相对音频电平）
	if impact_stream != null:
		if _impact_player == null:
			_impact_player = AudioStreamPlayer3D.new()
			_impact_player.name = "VaseImpactPlayer"
			_impact_player.unit_size = 2.0
			_impact_player.max_distance = 30.0
			_impact_player.volume_db = 8.0
			add_child(_impact_player)
		_impact_player.stream = impact_stream
		_impact_player.global_position = _impact_pos
		_impact_player.play()
	else:
		push_warning("[VaseThrow] 未配置 impact_stream（碎裂撞击声），已跳过")
	vase_shattered = true
	# 血泊：碎裂后由 BloodPuddleRoot 渗出（一局一次；不随碎片漂移）
	if not blood_reveal_started:
		blood_reveal_started = true
		if _blood_root != null:
			_blood_root.start_blood(_impact_pos)
			# 纸条：血泊开始渗出 → 纸条出现在花束旁（血泊边缘外）
			_spawn_letter()
			# 湿润落地声（极轻；无资源时跳过）
			if blood_wet_stream != null:
				if _blood_wet == null:
					_blood_wet = AudioStreamPlayer3D.new()
					_blood_wet.name = "BloodWetPlayer"
					_blood_wet.unit_size = 2.0
					_blood_wet.max_distance = 15.0
					_blood_wet.volume_db = -8.0
					add_child(_blood_wet)
				_blood_wet.stream = blood_wet_stream
				_blood_wet.global_position = _impact_pos
				_blood_wet.play()
	print("[VaseThrow] 撞击碎裂：落点=%s 动画=%s" % [_impact_pos, VASE_ANIM])


## 血泊完成回调（BloodPuddle 动画结束后）
func _on_blood_finished() -> void:
	blood_reveal_finished = true


## 生成纸条（LetterInspectTarget）：撞击点旁、花束边、血泊边缘外；位置固定
func _spawn_letter() -> void:
	if _letter_paper != null or _impact_pos == Vector3.ZERO:
		return
	# 纸条：位于撞击点 +x 侧（花束散落方向），血泊边缘外，贴路面
	var letter := LetterPaperScript.new()
	letter.name = "LetterInspectTarget"
	add_child(letter)   # 先入树再设世界位置（未入树时 global_position 无效）
	letter.global_position = Vector3(_impact_pos.x + 0.42, 0.17, _impact_pos.z + 0.28)
	letter.rotation.y = 0.6
	_letter_paper = letter
	letter.letter_paper_interacted.connect(_on_letter_interacted)
	# 阅读界面（CanvasLayer 下，UI 不渲染进 3D 空间）
	var layer := CanvasLayer.new()
	layer.name = "LetterUI"
	add_child(layer)
	var ui := LetterUIScript.new()
	ui.name = "LetterReadUI"
	layer.add_child(ui)
	ui.setup(self, _player)
	_letter_ui = ui
	ui.letter_read_first_time.connect(_on_letter_first_read)
	# 血泊开始渗出后纸条可查看
	letter.letter_available = true
	letter_available = true
	print("[Letter] 纸条出现：位置=%s（花束旁、血泊外）" % letter.global_position)


## 玩家按 E 交互纸条 → 打开阅读界面（一局一次界面，可重复阅读）
func _on_letter_interacted() -> void:
	if _letter_ui == null or letter_ui_open:
		return
	_letter_ui.open()


## 首次阅读（仅一次）→ 激活第四盏灯旁木棍
func _on_letter_first_read() -> void:
	if _letter_first_signal_sent:
		return
	_letter_first_signal_sent = true
	letter_read_first_time.emit()
	stick_available = true
	_spawn_stick()
	print("[Letter] 纸条首次阅读完成 → 木棍可拾取")


## 实时播报：木棍存在且未拾取时，每 0.5s 在终端打印玩家与木棍的距离和方位（帮助定位）
func _process(delta: float) -> void:
	if _stick_pickup == null or not _stick_pickup.visible or _player == null:
		return
	_stick_timer += delta
	if _stick_timer < 0.5:
		return
	_stick_timer = 0.0
	var rel: Vector3 = _stick_pickup.global_position - _player.global_position
	var fwd: Vector3 = -_player.global_transform.basis.z
	var ahead := "前方" if rel.dot(fwd) > 0.0 else "后方"
	var side := "左" if rel.cross(fwd).y > 0.0 else "右"
	print("[Stick] 木棍距离 %.1fm（%s%s）— 第四盏灯在 z=25 附近，木棍在灯光亮斑下" % [rel.length(), ahead, side])


## 生成木棍（StickPickup）：第四盏路灯（lamp_index==5，z=25）灯杆旁路肩
func _spawn_stick() -> void:
	if _stick_pickup != null:
		return
	var lamp_pos := Vector3.ZERO
	var found := false
	if main != null and main.has_method("get") and main.get("world") != null:
		var world: Node = main.get("world")
		for l in world.get("lights"):
			if int(l.get_meta("lamp_index", -1)) == STICK_LAMP_INDEX:
				lamp_pos = (l as Node3D).global_position
				found = true
				break
	if not found:
		push_warning("[Stick] 未找到第四盏路灯（lamp_index=5），木棍未生成")
		return
	var stick := StickPickupScript.new()
	stick.name = "StickPickup"
	add_child(stick)
	# 灯杆旁路肩（泥土地）：杆在 side*LAMP_X=3.05（i=3 右侧）→ 木棍 x≈3.5、z 略偏后
	var pole_x := (1.0 if STICK_LAMP_INDEX % 2 == 1 else -1.0) * 3.05
	# 光池亮斑中心附近（灯光照亮，玩家走近/手电扫过即发现；距灯杆约 1.2m 在规格内）
	# y=0.19：路面实际高 0.16，圆柱躺下后底贴路面（不埋入不悬浮）
	stick.global_position = Vector3(pole_x - 1.2, 0.19, lamp_pos.z - 0.2)
	stick.rotation.y = 0.4
	stick.setup(self)
	stick.stick_available = true   # 首次阅读后才可拾取（get_prompt 同时受 letter_read 约束）
	_stick_pickup = stick
	stick.stick_picked_up.connect(_on_stick_picked)
	print("[Stick] 木棍出现：第四盏灯（z=%.0f）旁 %s" % [lamp_pos.z, stick.global_position])


## 拾取木棍：置位状态、隐藏世界木棍、显示持有模型、发信号（仅一次）
func _on_stick_picked() -> void:
	if has_stick:
		return
	has_stick = true
	if _stick_pickup != null:
		_stick_pickup.queue_free()   # 移除世界木棍（含碰撞体，不留隐形碰撞）
		_stick_pickup = null
	# 第一人称持有（创建一次；setup 内部已挂到相机下）
	if _stick_holder == null and _player != null:
		var cam: Camera3D = _player.get("camera") as Camera3D
		if cam != null:
			_stick_holder = StickHolderScript.new()
			_stick_holder.setup(_player, cam)
	if _stick_holder != null:
		_stick_holder.show_stick(true)
	# 轻木摩擦声（无资源时跳过）
	if stick_pickup_stream != null:
		if _stick_sound == null:
			_stick_sound = AudioStreamPlayer3D.new()
			_stick_sound.name = "StickPickupSound"
			_stick_sound.unit_size = 2.0
			_stick_sound.max_distance = 12.0
			_stick_sound.volume_db = -6.0
			add_child(_stick_sound)
		_stick_sound.stream = stick_pickup_stream
		_stick_sound.global_position = global_position
		_stick_sound.play()
	# stick_collected 仅一次 → 激活第二盏灯敲树互动
	if not _stick_collected_sent:
		_stick_collected_sent = true
		stick_collected.emit()
		_setup_tree_key()
	print("[Stick] 拾取完成：has_stick=true，持有模型已显示")


## 院墙门：world_gen 已在红灯笼户正对处建好门洞与门体，这里接上玩家与状态
func _setup_courtyard_gate() -> void:
	if _courtyard_gate != null:
		return
	if main == null or main.get("world") == null:
		return
	var gate: Node3D = main.get("world").get("courtyard_gate")
	if gate == null:
		push_warning("[Gate] 未找到院门（world.courtyard_gate），跳过")
		return
	gate.setup(self, _player)
	_courtyard_gate = gate
	print("[Gate] 院门就绪：%s 锁位=%s" % [gate.name, gate.get("lock").global_position])


## 敲树掉钥匙：选第二盏灯（出生点往前数第 2 盏 = lamp_index 3、z=59）最近的树，
## 建叶丛交互区与隐藏钥匙
func _setup_tree_key() -> void:
	if _tree_key != null:
		return
	if main == null or main.get("world") == null:
		return
	var tke := TreeKeyEventScript.new()
	tke.name = "TreeKeyEvent"
	add_child(tke)
	tke.setup(self, _player)
	if not tke.pick_tree(main.get("world")):
		push_warning("[TreeKey] 未找到第二盏灯或合适树，敲树互动未激活")
		return
	tke.build_interact_point()
	# 钥匙：初始藏于叶丛（隐藏不可交互），敲树后掉落
	var key := KeyPickupScript.new()
	key.name = "KeyPickup"
	key.visible = false
	add_child(key)
	key.global_position = tke.get("_interact_point").global_position + Vector3(0, 0.05, 0)
	tke.set("_key", key)
	_key_pickup = key   # 拾取后销毁世界钥匙（此前未赋值，拾取后钥匙残留在原地）
	_tree_key = tke
	key.key_picked_up.connect(_on_key_picked)
	key_pick_stream_check()
	print("[TreeKey] 敲树互动就绪：第二盏灯（z=59）附近树=%s" % tke.get("_tree").name)


func key_pick_stream_check() -> void:
	if key_pick_stream == null:
		key_pick_stream = load("res://assets/sounds/key_pick.wav")


## 钥匙拾取：置位状态、隐藏钥匙、金属声、发信号（仅一次）
func _on_key_picked() -> void:
	if has_courtyard_key:
		return
	has_courtyard_key = true
	key_collected = true
	if _key_pickup != null:
		_key_pickup.queue_free()
		_key_pickup = null
	if key_pick_stream != null:
		if _key_pick_sound == null:
			_key_pick_sound = AudioStreamPlayer3D.new()
			_key_pick_sound.name = "KeyPickSound"
			_key_pick_sound.unit_size = 2.0
			_key_pick_sound.max_distance = 15.0
			_key_pick_sound.volume_db = -6.0
			add_child(_key_pick_sound)
		_key_pick_sound.stream = key_pick_stream
		_key_pick_sound.global_position = global_position
		_key_pick_sound.play()
	if not _key_collected_sent:
		_key_collected_sent = true
		courtyard_key_collected.emit()
	print("[TreeKey] 钥匙拾取完成：has_courtyard_key=true")


## 实例化碎裂 GLB（仅一次）并搭建节点结构
func _ensure_assets() -> void:
	if _shatter_root != null:
		return
	if ResourceLoader.load_threaded_get_status(VASE_GLB) == ResourceLoader.THREAD_LOAD_IN_PROGRESS:
		return
	var ps: PackedScene = ResourceLoader.load_threaded_get(VASE_GLB)
	if ps == null:
		return

	# 节点结构：VaseThrowEvent / VaseThrowOrigin / VaseImpactPoint / VaseFlightRoot(VaseShatterRoot)
	_throw_origin = Marker3D.new()
	_throw_origin.name = "VaseThrowOrigin"
	add_child(_throw_origin)
	_impact_point = Marker3D.new()
	_impact_point.name = "VaseImpactPoint"
	add_child(_impact_point)
	_flight_root = Node3D.new()
	_flight_root.name = "VaseFlightRoot"
	add_child(_flight_root)

	_shatter_root = ps.instantiate()
	_shatter_root.name = "VaseShatterRoot"
	_shatter_root.scale = Vector3.ONE * VASE_SCALE   # 放大（0.12m 瓶 → 0.2m，花 → 0.5m）
	_flight_root.add_child(_shatter_root)

	# 血泊节点（独立子树，初始隐藏，对齐撞击点）
	_blood_root = BloodPuddleScript.new()
	_blood_root.name = "BloodPuddleRoot"
	add_child(_blood_root)
	_blood_root.blood_finished.connect(_on_blood_finished)
	# 完整花瓶（GLB 内静态节点）+ 动画播放器
	_vase_intact = _shatter_root.find_child("Vase_Intact", true, false) as Node3D
	for c in _shatter_root.find_children("*", "AnimationPlayer", true, false):
		_ap = c as AnimationPlayer
		break
	# 初始：全部隐藏（飞行前不可见）
	for c in _shatter_root.find_children("*", "MeshInstance3D", true, false):
		var mi := c as MeshInstance3D
		if mi != null:
			mi.visible = false
	print("[VaseThrow] 碎裂 GLB 实例化完成：瓶=%s 动画=%s" % [_vase_intact.name if _vase_intact else "?", _ap.get_animation_list() if _ap else "?"])
