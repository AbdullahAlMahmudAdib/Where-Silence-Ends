class_name GirlRevealEvent
extends Node3D
## 最终阶段：走到红灯笼户门口 → 提示 [E] 敲门 → 房屋灯光亮起 →
## 女儿出现在窗前（GirlSilhouette），播放最终三句台词（final_girl_dialogue_stream，
## 同一名女孩的声音）：
## "爸爸……" / "那些花，开得可红了。" / "你不是一直想见我吗？"
##
## - 一局一次：knock() 置位后不再触发（重复敲门/暂停恢复均不重复）；
## - 门口木门复用为敲门交互体（knock_mode：提示 "[E] 敲门"，不再推门）；
## - 灯光亮起：红灯笼户所有窗户锁定为稳定亮光 + 门口闪灯停止闪烁；
## - 剪影：程序生成的女孩剪影贴图（儿童身高体态 + 及肩发轮廓），无清晰面孔、
##   不发光、不挥手、不靠近玻璃、台词期间基本静止；
## - 台词资源由 @export final_girl_dialogue_stream 提供；未配置时安全跳过并警告，
##   不以任何合成音冒充。
signal girl_revealed      # 女儿剪影显现时发出（仅一次）
signal dialogue_finished  # 最终台词播放完成（或资源缺失跳过）时发出——验证用

const TextureGenScript := preload("res://scripts/texture_gen.gd")
const AudioSynthScript := preload("res://scripts/audio_synth.gd")
const WindowGlowScript := preload("res://scripts/window_glow.gd")
const LightFlickerScript := preload("res://scripts/light_flicker.gd")

## 最终三句台词资源（约 9.9s；默认使用内置生成音频，可在编辑器拖入替换）
@export var final_girl_dialogue_stream: AudioStream
const DEFAULT_DIALOGUE := "res://assets/sounds/final_girl_dialogue.ogg"

const REVEAL_DELAY_MIN := 0.7      # 灯光亮起到剪影出现的延迟下限
const REVEAL_DELAY_MAX := 1.0      # 上限
const FADE_IN_DURATION := 0.6      # 剪影淡入时长
const DIALOGUE_START_DELAY := 0.5  # 剪影淡入完成后到开口的间隔
const LIGHT_ON_ENERGY := 1.7       # 敲门后窗户锁定亮度（平时 0.85~1.4 呼吸/闪烁）
const QUAD_SIZE := Vector2(0.7, 1.1)   # 剪影面片尺寸（头+肩+上身，下身被窗台遮挡）

var main: Node
var _controller: Node
var _house: Node3D
var _window: Node3D
var _door: Node3D
var _silhouette: Node3D
var _dialogue_player: AudioStreamPlayer3D
var _knock_player: AudioStreamPlayer3D
var girl_reveal_triggered := false  # 已敲门（一局一次防重复）


func setup(m: Node) -> void:
	main = m
	_controller = m.get("vase_throw")
	if final_girl_dialogue_stream == null:
		final_girl_dialogue_stream = load(DEFAULT_DIALOGUE)
	var world: Node = m.get("world")
	if world != null:
		_window = world.get("special_window")
		_house = world.get("special_house")
		_arm_door(world.get("special_door"))
	# 院门打开时再确认一次敲门接线（防任何早于门的执行路径）
	if _controller != null:
		_controller.courtyard_gate_opened_signal.connect(_on_gate_opened_rearm)


## 院门完全打开 → 补挂敲门回调（幂等；knock_mode 已由建房时锁定）
func _on_gate_opened_rearm() -> void:
	_arm_door(_door if _door != null else (main.get("world").get("special_door") if main != null and main.get("world") != null else null))


## 门口木门挂上事件回调：敲门提示（院门开后才显示）+ interact 转发到 knock()
func _arm_door(door: Node) -> void:
	if door == null:
		push_warning("[GirlReveal] 未找到门口木门（special_door），敲门互动未激活")
		return
	_door = door
	door.set("knock_mode", true)          # 建房时已锁定；此处再确认
	door.set("prompt_override", "[E] 敲门")
	door.set("knock_callback", Callable(self, "knock"))
	door.set("knock_prompt_func", Callable(self, "get_knock_prompt"))
	print("[GirlReveal] 门口敲门互动就绪：门=%s" % door.name)


## 门口敲门提示：院门已打开且本局未敲过门才显示
func get_knock_prompt() -> String:
	if girl_reveal_triggered:
		return ""
	if _controller == null or not bool(_controller.get("courtyard_gate_opened")):
		return ""
	return "[E] 敲门"


## 敲门：敲门声 + 房屋灯光亮起 → 稍候剪影出现 + 最终台词
func knock() -> void:
	if girl_reveal_triggered:
		return
	girl_reveal_triggered = true
	_play_knock()
	_lights_on()
	await get_tree().create_timer(randf_range(REVEAL_DELAY_MIN, REVEAL_DELAY_MAX)).timeout
	_reveal()


## 敲门声（两声"咚咚"，声源在门口）
func _play_knock() -> void:
	if _knock_player == null:
		_knock_player = AudioStreamPlayer3D.new()
		_knock_player.name = "KnockSoundPlayer"
		_knock_player.bus = "Effects"
		_knock_player.stream = AudioSynthScript.door_knock()
		_knock_player.unit_size = 2.0
		_knock_player.max_distance = 20.0
		_knock_player.volume_db = -3.0
		add_child(_knock_player)
	if _door != null:
		_knock_player.global_position = _door.global_position
	_knock_player.play()


## 房屋灯光亮起：红灯笼户所有窗户锁定稳定亮光 + 门口灯泡停止闪烁
func _lights_on() -> void:
	if _house == null:
		return
	for c in _house.get_children():
		if c.get_script() == WindowGlowScript:
			c.set("steady_level", LIGHT_ON_ENERGY)
		elif c.get_script() == LightFlickerScript and bool(c.get("broken")):
			c.set("broken", false)   # 门口闪灯变稳定
	print("[GirlReveal] 房屋灯光亮起（窗户锁定 %.1f + 门口灯泡稳定）" % LIGHT_ON_ENERGY)


## 显影：剪影出现在红灯笼户一层闪灯窗，然后开口
func _reveal() -> void:
	if _window == null or _house == null:
		push_warning("[GirlReveal] 未找到特殊窗（special_window/special_house），剪影未生成（台词仍播放）")
	else:
		_build_silhouette()
		girl_revealed.emit()
		await get_tree().create_timer(FADE_IN_DURATION + DIALOGUE_START_DELAY).timeout
	_play_dialogue()


## 剪影：深色面片立在窗前（与窗户同朝向），程序生成女孩贴图，淡入一次
func _build_silhouette() -> void:
	var sil := MeshInstance3D.new()
	sil.name = "GirlSilhouette"
	var qm := QuadMesh.new()
	qm.size = QUAD_SIZE
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED   # 不发光：纯暗剪影
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.albedo_texture = TextureGenScript.girl_silhouette()
	mat.albedo_color = Color(1, 1, 1, 0)   # 从全透明淡入
	qm.material = mat
	sil.mesh = qm
	sil.rotation.y = -PI / 2.0   # 面向 -x（与窗户同向，朝路/朝院）
	# 窗前约 5cm（贴在窗面外侧），比窗面略靠外，呈现为窗前剪影；下身落到窗台下
	sil.position = _house.to_local(_window.global_position) + Vector3(-0.05, -0.1, 0)
	_house.add_child(sil)
	_silhouette = sil
	create_tween().tween_property(mat, "albedo_color:a", 1.0, FADE_IN_DURATION).set_trans(Tween.TRANS_SINE)
	print("[GirlReveal] 女儿剪影出现：%s（窗前 %s）" % [sil.name, sil.global_position])


## 播放最终台词（世界空间，声源固定在窗前；音量显著大于环境——雨夜高潮句）
func _play_dialogue() -> void:
	if final_girl_dialogue_stream == null:
		push_warning("[GirlReveal] 未配置 final_girl_dialogue_stream，已安全跳过播放（事件已触发一次）")
		dialogue_finished.emit()
		return
	if _dialogue_player == null:
		_dialogue_player = AudioStreamPlayer3D.new()
		_dialogue_player.name = "GirlVoicePlayer"
		_dialogue_player.unit_size = 9.0          # 9m 内全满（门口距窗约 3.8m：无衰减）
		_dialogue_player.max_distance = 30.0
		_dialogue_player.attenuation_model = AudioStreamPlayer3D.ATTENUATION_INVERSE_DISTANCE
		_dialogue_player.attenuation_filter_cutoff_hz = 4500.0   # 仅轻微柔化（不再闷）
		_dialogue_player.bus = "Effects"          # 轻混响（室内传声感）
		_dialogue_player.volume_db = 8.0          # 台词显著可闻（雨夜高潮，不能太小）
		add_child(_dialogue_player)
	_dialogue_player.stream = final_girl_dialogue_stream
	if _window != null:
		_dialogue_player.global_position = _window.global_position + Vector3(0, 0.15, 0)
	elif main != null and main.get("player") != null:
		_dialogue_player.global_position = (main.get("player") as Node3D).global_position
	_dialogue_player.play()
	print("[GirlReveal] 最终台词播放：位置=%s 时长=%.2fs" % [_dialogue_player.global_position, final_girl_dialogue_stream.get_length()])
	# 播放完成时发出（连接一次；重放不重复连接）
	if not _dialogue_player.finished.is_connected(_on_dialogue_finished):
		_dialogue_player.finished.connect(_on_dialogue_finished)


func _on_dialogue_finished() -> void:
	dialogue_finished.emit()
