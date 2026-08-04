class_name Player
extends CharacterBody3D
## 第一人称玩家：移动、奔跑、视角、脚步声、手电、交互。

const WALK_SPEED := 3.6
const SPRINT_SPEED := 6.0
const ACCEL := 11.0
const GRAVITY := 13.0

const AudioSynthScript := preload("res://scripts/audio_synth.gd")

var input_enabled := false
var ui = null
var head: Node3D
var camera: Camera3D
var flashlight: SpotLight3D
var ray: RayCast3D
var _mouse_sens := 0.0022
var _pitch := 0.0
var _bob_phase := 0.0
var _bob_amp := 0.0
var _t := 0.0
var _step_alt := false
var _flash_on := true
var _flash_timer := 0.0
var _light_registry: Array = []

var _step_road: AudioStreamPlayer3D
var _step_grass: AudioStreamPlayer3D
var _flash_click: AudioStreamPlayer2D
var _flash_target: Vector3


func _ready() -> void:
	# 身体
	var col := CollisionShape3D.new()
	var shape := CapsuleShape3D.new()
	shape.radius = 0.38
	shape.height = 1.75
	col.shape = shape
	col.position = Vector3(0, 0.88, 0)
	add_child(col)

	# 头部（相机所在）
	head = Node3D.new()
	head.position = Vector3(0, 1.62, 0)
	add_child(head)
	camera = Camera3D.new()
	camera.fov = 70.0
	camera.near = 0.05
	camera.far = 600.0
	camera.current = true
	head.add_child(camera)

	# 手电
	flashlight = SpotLight3D.new()
	flashlight.light_color = Color(1.0, 0.91, 0.76)
	flashlight.light_energy = 2.4
	flashlight.spot_range = 17.0
	flashlight.spot_angle = 32.0
	flashlight.spot_angle_attenuation = 1.1
	flashlight.shadow_enabled = true
	flashlight.position = Vector3(0.16, -0.13, 0.1)
	head.add_child(flashlight)
	_flash_target = flashlight.rotation

	# 交互射线（挂在头部，随视角转动）
	ray = RayCast3D.new()
	ray.target_position = Vector3(0, 0, -3.2)
	ray.collision_mask = 3
	ray.exclude_parent = true
	head.add_child(ray)
	ray.enabled = true

	# 脚步声音（3D 定位在脚底）
	_step_road = AudioStreamPlayer3D.new()
	_step_road.bus = "Effects"
	_step_road.stream = AudioSynthScript.footstep_road()
	_step_road.max_distance = 18.0
	_step_road.unit_size = 3.5
	_step_road.position = Vector3(0, 0.1, 0)
	add_child(_step_road)
	_step_grass = AudioStreamPlayer3D.new()
	_step_grass.bus = "Effects"
	_step_grass.stream = AudioSynthScript.footstep_grass()
	_step_grass.max_distance = 18.0
	_step_grass.unit_size = 3.5
	_step_grass.position = Vector3(0, 0.1, 0)
	add_child(_step_grass)

	# 手电开关声
	_flash_click = AudioStreamPlayer2D.new()
	_flash_click.bus = "Effects"
	_flash_click.stream = AudioSynthScript.click()
	_flash_click.volume_db = -18.0
	add_child(_flash_click)


func setup_registry(lights: Array) -> void:
	_light_registry = lights


func _unhandled_input(event: InputEvent) -> void:
	if not input_enabled:
		return
	if event is InputEventMouseMotion and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		rotate_y(-event.relative.x * _mouse_sens)
		_pitch = clampf(_pitch - event.relative.y * _mouse_sens, deg_to_rad(-85.0), deg_to_rad(85.0))
		head.rotation.x = _pitch


func _physics_process(delta: float) -> void:
	_t += delta
	if not input_enabled:
		velocity = Vector3.ZERO
		_clear_outline()   # UI 打开（如纸条阅读）时隐藏轮廓
		return

	# ---- 移动 ----
	var dir := Vector3.ZERO
	if Input.is_key_pressed(KEY_W) or Input.is_key_pressed(KEY_UP):
		dir.z -= 1.0
	if Input.is_key_pressed(KEY_S) or Input.is_key_pressed(KEY_DOWN):
		dir.z += 1.0
	if Input.is_key_pressed(KEY_A) or Input.is_key_pressed(KEY_LEFT):
		dir.x -= 1.0
	if Input.is_key_pressed(KEY_D) or Input.is_key_pressed(KEY_RIGHT):
		dir.x += 1.0
	dir = dir.normalized()
	var sprinting := Input.is_key_pressed(KEY_SHIFT)
	var speed := SPRINT_SPEED if sprinting else WALK_SPEED
	var target := (transform.basis * Vector3(dir.x, 0, dir.z)) * speed
	velocity.x = move_toward(velocity.x, target.x, ACCEL * delta)
	velocity.z = move_toward(velocity.z, target.z, ACCEL * delta)
	if not is_on_floor():
		velocity.y -= GRAVITY * delta
	else:
		velocity.y = -2.0
	move_and_slide()

	# ---- 手电（延迟跟随 + 细微抖动，模拟手持）----
	_flash_timer += delta
	var lag_target := Vector3(0, 0, 0)
	flashlight.rotation = _flash_target.lerp(lag_target, 1.0 - exp(-delta * 9.0))
	flashlight.rotation = Vector3(
		_flash_target.x * 0.9 + sin(_t * 1.7) * 0.004 + randf_range(-0.001, 0.001),
		_flash_target.y * 0.9 + sin(_t * 2.3) * 0.003,
		_flash_target.z * 0.9)

	# ---- 头部晃动 ----
	var horiz := Vector2(velocity.x, velocity.z).length()
	var moving := horiz > 0.4
	_bob_amp = lerpf(_bob_amp, 0.035 if sprinting else 0.022, 1.0 - exp(-delta * 6.0))
	if moving:
		_bob_phase += delta * (10.0 if sprinting else 7.0)
		var bob := sin(_bob_phase) * _bob_amp
		head.position.y = 1.62 + bob
		head.rotation.z = sin(_bob_phase * 0.5) * _bob_amp * 0.8
		# 脚步声：每跨半圈响一次
		var step_cycle := _bob_phase / (PI * 2.0)
		if absf(fmod(step_cycle, 0.5)) < 0.03 and _step_timer_ok():
			_play_step()
	else:
		head.position.y = lerpf(head.position.y, 1.62, 1.0 - exp(-delta * 8.0))
		head.rotation.z *= 1.0 - exp(-delta * 8.0)

	# ---- 奔跑视野 ----
	camera.fov = lerpf(camera.fov, 78.0 if sprinting and moving else 70.0, 1.0 - exp(-delta * 6.0))

	# ---- 灯光阴影优化：只给最近的 2 盏 + 坏灯开阴影 ----
	if _light_registry.size() > 0:
		_update_shadow_lights()

	# ---- 交互 ----
	_check_interact()

var _last_step_at := 0.0
var _prompt_shown := ""

func _step_timer_ok() -> bool:
	var now := _t
	if now - _last_step_at > 0.24:
		_last_step_at = now
		return true
	return false


func _unhandled_key_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo:
		match event.keycode:
			KEY_F:
				_flash_on = not _flash_on
				flashlight.light_energy = 2.4 if _flash_on else 0.0
				_flash_click.pitch_scale = randf_range(0.85, 1.15)
				_flash_click.play()
			KEY_E:
				_do_interact()


func _play_step() -> void:
	_step_alt = not _step_alt
	var p := _step_grass if _on_grass() else _step_road
	p.pitch_scale = randf_range(0.9, 1.12)
	p.volume_db = -16.0 if _on_grass() else -14.0
	p.play()


func _on_grass() -> bool:
	return absf(global_position.x) > 1.9


var _outlined_target: Node = null   # 当前显示黄线轮廓的可拾取物（射线命中时）

func _clear_outline() -> void:
	if _outlined_target != null:
		if _outlined_target.has_method("set_outlined"):
			_outlined_target.set_outlined(false)
		_outlined_target = null

func _check_interact() -> void:
	if ui == null:
		return
	var target = ray.get_collider()
	var text := ""
	if target != null and target is Node and target.is_in_group("interactable"):
		text = target.get_prompt() if target.has_method("get_prompt") else tr("INTERACT_FALLBACK")
		# 黄线轮廓：仅命中可拾取物时显示（移开视线/超距立即隐藏）
		if _outlined_target != target:
			_clear_outline()
			if target.has_method("set_outlined") and text != "":
				target.set_outlined(true)
				_outlined_target = target
	else:
		_clear_outline()
	if text != _prompt_shown:
		_prompt_shown = text
		ui.set_prompt(text)


func _do_interact() -> void:
	var target = ray.get_collider()
	if target != null and target is Node and target.is_in_group("interactable") and target.has_method("interact"):
		target.interact()


func _update_shadow_lights() -> void:
	var nearest: Array = []
	for l in _light_registry:
		if l == null or not is_instance_valid(l):
			continue
		var d: float = (l.global_position - global_position).length_squared()
		nearest.append([d, l])
	nearest.sort_custom(func(a, b): return a[0] < b[0])
	for i in nearest.size():
		var l: Light3D = nearest[i][1]
		var is_broken: bool = l.get_meta("always_shadow", false)
		l.shadow_enabled = is_broken or i < 2
