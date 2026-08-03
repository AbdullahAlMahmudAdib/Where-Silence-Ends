class_name Door
extends StaticBody3D
## 可开合的木门：吱呀作响、门缝透出暖光。
## 挂在门框根节点上，由 world_gen 构建。

const AudioSynthScript := preload("res://scripts/audio_synth.gd")

var open := false
var nudged := false  # 已被阵风吹开过一个小缝（雷暴事件）
var prompt_text := "推开吱呀作响的木门"
var knock_mode := false       # 最终阶段：门口改为"敲门"（不再推门）
var prompt_override := ""     # knock_mode 时的提示文字（默认 "[E] 敲门"）
var knock_callback: Callable  # knock_mode 时 interact 转发到最终阶段事件
var knock_prompt_func: Callable  # 可选：动态敲门提示（如院门未开时不显示）；未设置用 prompt_override
var _pivot: Node3D
var _interior_light: OmniLight3D
var _creak: AudioStreamPlayer3D
var _glow_plane: MeshInstance3D
var _animating := false


func _ready() -> void:
	add_to_group("interactable")


## 构建门（由 world_gen 调用）
func build_door() -> void:
	# 门框
	var frame_mat := StandardMaterial3D.new()
	frame_mat.albedo_color = Color(0.16, 0.11, 0.08)
	frame_mat.roughness = 0.9
	var frame_mesh := BoxMesh.new()
	frame_mesh.size = Vector3(1.4, 2.3, 0.14)
	var frame := MeshInstance3D.new()
	frame.mesh = frame_mesh
	frame.material_override = frame_mat
	add_child(frame)

	# 门板（挂在可旋转的枢轴上）
	_pivot = Node3D.new()
	_pivot.position = Vector3(-0.55, 1.08, 0.0)
	add_child(_pivot)
	var door_mat := StandardMaterial3D.new()
	door_mat.albedo_color = Color(0.21, 0.15, 0.10)
	door_mat.roughness = 0.85
	var door_mesh := BoxMesh.new()
	door_mesh.size = Vector3(1.1, 2.1, 0.09)
	var door_mi := MeshInstance3D.new()
	door_mi.mesh = door_mesh
	door_mi.material_override = door_mat
	door_mi.position = Vector3(0.55, 0.0, 0.0)
	_pivot.add_child(door_mi)

	# 门缝透出的暖光（门打开后可见）
	_glow_plane = MeshInstance3D.new()
	var glow_mat := StandardMaterial3D.new()
	glow_mat.albedo_color = Color(0.1, 0.07, 0.04)
	glow_mat.emission_enabled = true
	glow_mat.emission = Color(1.0, 0.68, 0.32)
	glow_mat.emission_energy_multiplier = 1.6
	var glow_mesh := PlaneMesh.new()
	glow_mesh.orientation = PlaneMesh.FACE_Z   # 竖直面（默认 FACE_Y 水平）
	glow_mesh.size = Vector2(1.0, 2.0)
	_glow_plane.mesh = glow_mesh
	_glow_plane.material_override = glow_mat
	_glow_plane.position = Vector3(0.0, 1.08, -0.02)
	_glow_plane.rotation_degrees = Vector3(0, 180, 0)
	add_child(_glow_plane)

	_interior_light = OmniLight3D.new()
	_interior_light.light_color = Color(1.0, 0.72, 0.4)
	_interior_light.light_energy = 0.0
	_interior_light.omni_range = 5.0
	_interior_light.omni_attenuation = 1.0
	_interior_light.position = Vector3(0, 1.5, -1.4)
	add_child(_interior_light)

	# 门轴声
	_creak = AudioStreamPlayer3D.new()
	_creak.bus = "Effects"
	_creak.stream = AudioSynthScript.door_creak_open()
	_creak.max_distance = 14.0
	_creak.unit_size = 4.0
	add_child(_creak)

	# 碰撞（一整块门区域可交互）
	var col := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = Vector3(1.4, 2.3, 0.5)
	col.shape = shape
	col.position = Vector3(0, 1.15, 0)
	add_child(col)


func get_prompt() -> String:
	if knock_mode:
		if knock_prompt_func.is_valid():
			return knock_prompt_func.call()
		return prompt_override if not prompt_override.is_empty() else "[E] 敲门"
	return prompt_text


## 雷暴中一阵强风把门吹开一个小缝（不打断玩家交互；nudged 只触发一次）
func nudge_open() -> void:
	if nudged or _animating:
		return
	nudged = true
	if _creak != null:
		_creak.stream = AudioSynthScript.door_creak_open()
		_creak.volume_db = -16.0
		_creak.play()
	var tw := create_tween()
	tw.tween_property(_pivot, "rotation:y", deg_to_rad(16.0), 1.8).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)


func interact() -> void:
	if knock_mode:
		if knock_callback.is_valid():
			knock_callback.call()
		return
	if _animating:
		return
	_animating = true
	open = not open
	prompt_text = "关上木门" if open else "推开吱呀作响的木门"
	if _creak != null:
		if open:
			_creak.stream = AudioSynthScript.door_creak_open()
		else:
			_creak.stream = AudioSynthScript.door_creak_close()
		_creak.play()
	var tw := create_tween()
	if open:
		tw.tween_property(_pivot, "rotation:y", deg_to_rad(105.0), 1.1).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
		tw.parallel().tween_property(_interior_light, "light_energy", 0.55, 0.6)
		tw.parallel().tween_property(_glow_plane.material_override, "emission_energy_multiplier", 2.2, 0.6)
	else:
		tw.tween_property(_pivot, "rotation:y", 0.0, 1.0).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
		tw.parallel().tween_property(_interior_light, "light_energy", 0.0, 0.5)
	tw.tween_callback(func(): _animating = false)
