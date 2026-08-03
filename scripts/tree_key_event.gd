class_name TreeKeyEvent
extends Node3D
## 第二盏灯旁"敲树掉钥匙"互动：持棍玩家对准指定低枝叶丛按 E →
## 木棍挥动 → 目标树局部摇晃 → 少量落叶 → 钥匙从叶丛掉落 → 可拾取。
## 树通过 metadata 稳定标识（PuzzleKeyTree），其他树不能触发。

signal key_landed          # 钥匙落地（供拾取系统激活）
signal tree_hit_started    # 敲打开始（验证用）

const LeafSwishPointScript := preload("res://scripts/leaf_swish_point.gd")

const TREE_HIT_SOUND := "res://assets/sounds/tree_swish.wav"
const KEY_DROP_SOUND := "res://assets/sounds/key_drop.wav"
const KEY_PICK_SOUND := "res://assets/sounds/key_pick.wav"

var _controller: Node
var _player: Node3D
var _tree: Node3D          # 指定树（PuzzleKeyTree）
var _interact_point: StaticBody3D
var _key: Node3D           # 钥匙（KeyPickup）
var _leaves: Array = []    # 落叶节点

var tree_hit := false
var key_drop_started := false
var key_dropped := false
var _timer := 0.0   # 距离播报计时

@export var tree_swish_stream: AudioStream
@export var key_drop_stream: AudioStream
@export var key_pick_stream: AudioStream


func setup(controller: Node, player: Node3D) -> void:
	_controller = controller
	_player = player
	if tree_swish_stream == null:
		tree_swish_stream = load(TREE_HIT_SOUND)
	if key_drop_stream == null:
		key_drop_stream = load(KEY_DROP_SOUND)
	if key_pick_stream == null:
		key_pick_stream = load(KEY_PICK_SOUND)


## 选择第二盏灯（出生点往前数第 2 盏 = lamp_index 3、z=59）最近的左侧行道树并标识
func pick_tree(world: Node) -> bool:
	var lamp_z := 0.0
	var found_lamp := false
	for l in world.get("lights"):
		if int(l.get_meta("lamp_index", -1)) == 3:
			lamp_z = (l as Node3D).global_position.z
			found_lamp = true
			break
	if not found_lamp:
		return false
	var best: Node3D = null
	var best_d := 9999.0
	for t in world.get("trees"):
		var tx: float = t.global_position.x
		if tx > -3.0 or tx < -5.4:
			continue   # 只选靠墙的左侧行道树（x -5.05~-5.4，树冠能伸到墙边、低枝玩家可见可敲）
		var d: float = absf(t.global_position.z - lamp_z)
		if d < best_d:
			best_d = d
			best = t
	if best == null:
		return false
	_tree = best
	_tree.set_meta("puzzle_key_tree", true)   # 稳定标识：仅此树可触发
	print("[TreeKey] 指定树：位置=%s（距第二盏灯 z=%.0f 最近）" % [_tree.global_position, lamp_z])
	return true


## 实时播报：树存在且未敲打时，每 0.5s 在终端打印玩家与指定树的距离和方位（帮助定位）
func _process(delta: float) -> void:
	if _tree == null or tree_hit or _player == null:
		return
	_timer += delta
	if _timer < 0.5:
		return
	_timer = 0.0
	var rel: Vector3 = _tree.global_position - _player.global_position
	var fwd: Vector3 = -_player.global_transform.basis.z
	var ahead := "前方" if rel.dot(fwd) > 0.0 else "后方"
	var side := "左" if rel.cross(fwd).y > 0.0 else "右"
	print("[TreeKey] 敲树距离 %.1fm（%s%s）— 树在第二盏灯（z=59）附近，低枝叶丛在墙内 2.2m 高处" % [rel.length(), ahead, side])


## 建立叶丛交互区（墙内低枝处：玩家站墙边可命中，不被墙挡射线）
func build_interact_point() -> void:
	if _tree == null:
		return
	_interact_point = LeafSwishPointScript.new()   # 带脚本：get_prompt/interact 在命中节点上
	_interact_point.name = "LeafSwishPoint"
	_interact_point.owner_event = self
	var col := CollisionShape3D.new()
	var shape := SphereShape3D.new()
	shape.radius = 0.35
	col.shape = shape
	_interact_point.add_child(col)
	add_child(_interact_point)   # 先入树再设世界位置
	# 位置：树向路面方向（树冠边缘、墙内），高 2.2m（低枝叶丛）——
	# clamp 到 x≥-2.5（墙在 -2.75，墙内 0.25m）保证玩家射线不被墙挡住
	_interact_point.global_position = Vector3(maxf(_tree.global_position.x + 3.0, -2.5), 2.2, _tree.global_position.z)
	_interact_point.add_to_group("interactable")


func get_prompt() -> String:
	if _controller == null or _interact_point == null:
		return ""
	if not bool(_controller.get("has_stick")) or tree_hit:
		return ""
	return "[E] 敲打树叶"


func interact() -> void:
	if _controller == null or _interact_point == null:
		return
	if not bool(_controller.get("has_stick")) or tree_hit:
		return
	tree_hit = true
	tree_hit_started.emit()
	_swing_stick()
	_shake_tree()
	_drop_leaves()
	_play_swish()
	# 0.45~0.7s 后钥匙从叶丛掉下
	key_drop_started = true
	var timer := get_tree().create_timer(randf_range(0.45, 0.7))
	timer.timeout.connect(_drop_key)


## 第一人称木棍快速挥动一次（0.4s）
func _swing_stick() -> void:
	var holder: Node3D = _controller.get("_stick_holder") as Node3D
	if holder == null:
		return
	var tw := create_tween()
	tw.tween_property(holder.get_node("HeldStick"), "rotation:x", deg_to_rad(-75.0), 0.18)
	tw.tween_property(holder.get_node("HeldStick"), "rotation:x", deg_to_rad(-12.0), 0.22)


## 目标树局部摇晃（1.5s 衰减摆动；不触碰全局风系统）
func _shake_tree() -> void:
	if _tree == null:
		return
	var tw := create_tween()
	tw.tween_method(func(v: float) -> void:
		_tree.rotation.y = sin(v * TAU * 2.2) * 0.028 * (1.0 - v)
	, 0.0, 1.0, 1.5)
	tw.tween_callback(func() -> void:
		_tree.rotation.y = 0.0)


## 少量落叶（10 片）：从叶丛抛出、旋转、落地消失
func _drop_leaves() -> void:
	if _tree == null:
		return
	var origin := _interact_point.global_position
	var rng := RandomNumberGenerator.new()
	rng.seed = 31
	for i in 10:
		var leaf := MeshInstance3D.new()
		var pm := PlaneMesh.new()
		pm.size = Vector2(0.09, 0.055)
		leaf.mesh = pm
		var mat := StandardMaterial3D.new()
		mat.albedo_color = Color(0.24, 0.42, 0.16, 0.95)
		mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		mat.cull_mode = BaseMaterial3D.CULL_DISABLED
		leaf.material_override = mat
		add_child(leaf)
		leaf.global_position = origin + Vector3(rng.randf_range(-0.4, 0.4), 0.0, rng.randf_range(-0.4, 0.4))
		var fall := create_tween()
		var target := Vector3(origin.x + rng.randf_range(-1.2, 1.2), 0.16, origin.z + rng.randf_range(-1.0, 1.0))
		fall.tween_method(func(v: float) -> void:
			leaf.global_position = origin.lerp(target, v)
		, 0.0, 1.0, 0.9)
		fall.parallel().tween_property(leaf, "rotation", Vector3(rng.randf_range(-3, 3), rng.randf_range(-3, 3), rng.randf_range(-3, 3)), 0.9)
		fall.tween_callback(leaf.queue_free)
		_leaves.append(leaf)


## 钥匙从叶丛掉落（确定性 Tween 抛物线 + 落地小弹）
func _drop_key() -> void:
	if _key == null or _tree == null:
		return
	var start := _interact_point.global_position
	var end := Vector3(_tree.global_position.x + 2.6, 0.16, _tree.global_position.z + 0.4)
	_key.global_position = start
	_key.visible = true
	# 抛物线 + 两次小弹
	var tw := create_tween()
	tw.tween_method(func(v: float) -> void:
		var horiz := start.lerp(end, v)
		var arc := Vector3(0, 1.8 * 4.0 * v * (1.0 - v), 0)
		_key.global_position = horiz + arc
		_key.rotation.z = v * 2.4
	, 0.0, 1.0, 0.55)
	tw.tween_property(_key, "global_position:y", 0.35, 0.12).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	tw.tween_property(_key, "global_position:y", 0.16, 0.1)
	tw.tween_property(_key, "global_position:y", 0.24, 0.1).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	tw.tween_property(_key, "global_position:y", 0.16, 0.09)
	tw.tween_callback(_on_key_landed)
	_play_drop_sound()


## 钥匙落稳：激活拾取
func _on_key_landed() -> void:
	key_dropped = true
	if _key != null:
		_key.activate_pickup()
	key_landed.emit()
	print("[TreeKey] 钥匙落地：%s" % (_key.global_position if _key else "?"))


func _play_swish() -> void:
	if tree_swish_stream != null:
		var p := AudioStreamPlayer3D.new()
		p.stream = tree_swish_stream
		p.unit_size = 2.0
		p.max_distance = 20.0
		p.volume_db = -8.0
		add_child(p)   # 先入树再设世界位置
		p.global_position = _interact_point.global_position
		p.play()


func _play_drop_sound() -> void:
	if key_drop_stream != null and _key != null:
		var p := AudioStreamPlayer3D.new()
		p.stream = key_drop_stream
		p.unit_size = 2.0
		p.max_distance = 18.0
		p.volume_db = -5.0
		add_child(p)   # 先入树再设世界位置
		p.global_position = _key.global_position
		p.play()
