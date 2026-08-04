class_name Door
extends StaticBody3D
## 红灯笼户的木门（根节点即 HouseDoorRoot）：门框 + 门板 + 门缝暖光 + 碰撞
## 全部统一在根节点下。门板挂在门轴 HouseDoorPivot 上（铰链在门洞南端、
## 垂直中轴高度），雷暴阵风微开（nudge_open）与最终自动开门
## （open_house_door_automatically）都只旋转该门轴——门板作为一个整体运动。
##
## 本门不参与普通 E 键开门交互（不属于 interactable 组，无 interact()/get_prompt()）：
## 玩家对门的唯一交互是 HouseDoorInteractArea（world_gen 创建）→ 敲门 → 最终剧情。
## 房门真正打开只能由剧情控制器（GirlRevealEvent）在 final_dialogue_finished 后调用。

const AudioSynthScript := preload("res://scripts/audio_synth.gd")

var open := false               # 兼容旧字段（不再被玩家交互改动；测试断言仍为 false）
var nudged := false             # 已被阵风吹开过一个小缝（雷暴事件）；敲门剧情开始后由
                                # GirlRevealEvent 置 true 锁死（nudge_open 首行保护）
var house_door_opened := false  # 最终自动开门已完成（一局一次）
var _pivot: Node3D
var _interior_light: OmniLight3D
var _creak: AudioStreamPlayer3D
var _glow_plane: MeshInstance3D
var _animating := false
var _nudge_tween: Tween          # 阵风微开动画（close_nudged_gap 合门时中断）


## 构建门（由 world_gen 调用）
func build_door() -> void:
	name = "HouseDoorRoot"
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

	# 门板（挂在门轴 HouseDoorPivot 上，铰链在门洞南端，随门轴整体旋转）
	_pivot = Node3D.new()
	_pivot.name = "HouseDoorPivot"
	_pivot.position = Vector3(-0.55, 1.08, 0.0)
	add_child(_pivot)
	var door_mat := StandardMaterial3D.new()
	door_mat.albedo_color = Color(0.21, 0.15, 0.10)
	door_mat.roughness = 0.85
	var door_mesh := BoxMesh.new()
	door_mesh.size = Vector3(1.1, 2.1, 0.09)
	var door_mi := MeshInstance3D.new()
	door_mi.name = "DoorPanel"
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

	# 碰撞①：门框区（静态，不随门转——门后是实墙，开门后门洞仍由墙封住）
	var col := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = Vector3(1.4, 2.3, 0.3)
	col.shape = shape
	col.position = Vector3(0, 1.15, 0)
	add_child(col)

	# 碰撞②：门板碰撞（挂在门轴上，随整扇门同步旋转；与门板网格同尺寸同偏移）
	var panel_col := CollisionShape3D.new()
	panel_col.name = "DoorPanelCollider"
	var panel_shape := BoxShape3D.new()
	panel_shape.size = Vector3(1.1, 2.1, 0.2)
	panel_col.shape = panel_shape
	panel_col.position = Vector3(0.55, 0.0, 0.0)
	_pivot.add_child(panel_col)


## 断电/复明联动：门缝暖光开关（红灯笼户整体灯光的一部分）。
## on=true 恢复常态亮度 1.6；on=false 全灭（emission 归零）。
func set_interior_glow(on: bool) -> void:
	if _glow_plane == null:
		return
	var m := _glow_plane.material_override as StandardMaterial3D
	if m != null:
		m.emission_energy_multiplier = 1.6 if on else 0.0


## 雷暴中一阵强风把门吹开一个小缝（不打断玩家交互；nudged 只触发一次）。
## 敲门剧情开始后不再生效：GirlRevealEvent 会把 nudged 置 true 锁死，
## storm 侧也检查 door_knocked 不再调用。
func nudge_open() -> void:
	if nudged or _animating:
		return
	nudged = true
	if _creak != null:
		_creak.stream = AudioSynthScript.door_creak_open()
		_creak.volume_db = -16.0
		_creak.play()
	_nudge_tween = create_tween()
	_nudge_tween.tween_property(_pivot, "rotation:y", deg_to_rad(16.0), 1.8).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)


## 敲门剧情开始：若门曾被阵风吹开小缝（nudge 16°），合回 0°——
## 最终演出期间门必须完全关闭，直到台词真实播放完成才自动打开。
## 若吹开动画尚在进行则中断它，从当前角度平滑合回。
func close_nudged_gap() -> void:
	if not nudged:
		return
	if _nudge_tween != null and _nudge_tween.is_valid():
		_nudge_tween.kill()
	var tw := create_tween()
	tw.tween_property(_pivot, "rotation:y", 0.0, 0.8).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)


## 最终自动开门：仅由剧情控制器（GirlRevealEvent）在 final_dialogue_finished == true
## 后调用。旋转 HouseDoorPivot 35°（2.5s）——门板+门板碰撞作为一个整体运动；
## 不响应玩家 E、不循环、不重复（house_door_opened 一局一次）。
func open_house_door_automatically() -> void:
	if house_door_opened:
		return
	house_door_opened = true
	if _creak != null:
		_creak.stream = AudioSynthScript.door_creak_open()
		_creak.volume_db = -6.0
		_creak.play()
	var tw := create_tween()
	tw.tween_property(_pivot, "rotation:y", deg_to_rad(35.0), 2.5) \
		.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	await tw.finished
