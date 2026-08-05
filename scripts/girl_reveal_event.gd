class_name GirlRevealEvent
extends Node3D
## 最终阶段：走到红灯笼户门口 → 提示 [E] 敲门（HouseDoorInteractArea）→
## 三次敲门声 → 约 0.8~1.2s → 房屋灯光亮起 → 女儿出现在窗前（GirlSilhouette），
## 播放最终三句台词（dialogue_line1/2/3_stream，同一名女孩的声音，逐句播放+字幕）：
## "爸爸……" / "那些花，开得可红了。" / "你不是一直想见我吗？"
##
## - 一局一次：knock() 置位后不再触发（重复敲门/暂停恢复均不重复）；
## - 唯一人工交互是敲门（条件：院门已开、未敲过门、玩家在院内、距门
##   1.2~2.0m、无纸条界面）；射线命中真门任意位置都解析到这里：
##   HouseDoorInteractArea（紧贴门面 0.06m，覆盖整扇门）与
##   RealHouseDoorCollision（真门面板同尺寸碰撞）转发同一个 knock()；
## - 灯光亮起（仅红灯笼户，其他房屋保持停电黑暗）：所有窗户锁定为稳定亮光 +
##   门口闪灯停止闪烁 + 红灯笼复明（world.light_lantern_house）；
## - 剪影：程序生成的女孩剪影贴图（儿童身高体态 + 及肩发轮廓），无清晰面孔、
##   不发光、不挥手、不靠近玻璃、台词期间基本静止；
## - 台词为三句独立音频（final_girl_line1/2/3.ogg，由原拼接音频按静音中点
##   切片而来，语音内容零改动；每段自带句首静音/句末淡出，接续播放即保持
##   原句间停顿时序）：每句流程=显示字幕 → 播放 → await AudioStreamPlayer3D.finished
##   （真实播放完成信号）→ 字幕保留约 0.15s → 淡出 → 下一句。
##   三句全部结束后 final_dialogue_finished=true → 停顿约 0.8s → 结局。
##   某句资源缺失时输出明确警告，显示字幕并按该句配置后备时长等待
##   （1.2 / 2.5 / 2.5s，句间停顿 1.5 / 1.0s），不提前结束、不卡死结局；
## - 真门是 GLB 单网格内建的闭合木门（wood surface 的门板，与窗框同面），
##   不是独立网格（情况 B）——无法单独旋转，开门动画需先在 Blender 中把
##   门板拆成独立对象。本轮无开门动画：最后一句台词真实播放完
##   （final_dialogue_finished）→ 停顿约 0.8s → 直接淡黑 + 环境音淡出 →
##   制作名单（不旋转任何门节点）。
signal girl_revealed      # 女儿剪影显现时发出（仅一次）
signal dialogue_finished  # 最终台词播放完成（或资源缺失跳过）时发出——验证用

const TextureGenScript := preload("res://scripts/texture_gen.gd")
const AudioSynthScript := preload("res://scripts/audio_synth.gd")
const WindowGlowScript := preload("res://scripts/window_glow.gd")
const LightFlickerScript := preload("res://scripts/light_flicker.gd")

## 最终三句台词资源（每句独立，逐句播放+字幕；默认使用内置生成音频，可在编辑器拖入替换）
@export var dialogue_line1_stream: AudioStream
@export var dialogue_line2_stream: AudioStream
@export var dialogue_line3_stream: AudioStream
const DEFAULT_LINE1 := "res://assets/sounds/final_girl_line1.ogg"
const DEFAULT_LINE2 := "res://assets/sounds/final_girl_line2.ogg"
const DEFAULT_LINE3 := "res://assets/sounds/final_girl_line3.ogg"

const KNOCK_LIGHT_DELAY_MIN := 0.8  # 敲门声结束到灯光亮起的延迟下限（规范 0.8~1.2s）
const KNOCK_LIGHT_DELAY_MAX := 1.2  # 上限
const REVEAL_DELAY_MIN := 0.7      # 灯光亮起到剪影出现的延迟下限
const REVEAL_DELAY_MAX := 1.0      # 上限
const FADE_IN_DURATION := 0.6      # 剪影淡入时长
const DIALOGUE_START_DELAY := 0.5  # 剪影淡入完成后到开口的间隔
const POST_DIALOGUE_DELAY := 0.8   # 台词真实播放完成到自动开门的停顿（规范约 0.8s）
## 三句字幕翻译键（zh 严格不改词/不合并/无前缀；en 见 CSV——字幕随语言，
## 语音始终为中文录音）
const DIALOGUE_TEXTS := ["DIALOGUE_DAD", "DIALOGUE_FLOWERS_RED", "DIALOGUE_WANTED_TO_SEE_ME"]
## 某句语音资源缺失时的后备时长（明确配置，非猜测）：
## "爸爸……"约 1.2s；后两句各约 2.5s（规范 2.3~3.0 内）
const LINE_FALLBACK_SECS := [1.2, 2.5, 2.5]
const FALLBACK_GAP_1 := 1.5        # 后备句间停顿①（规范区间 1.2~1.8 中值）
const FALLBACK_GAP_2 := 1.0        # 后备句间停顿②（规范区间 0.8~1.2 中值）
const SUBTITLE_HOLD := 0.15        # 语音结束后字幕保留时长（规范 0.1~0.25s）
const LIGHT_ON_ENERGY := 1.7       # 敲门后窗户锁定亮度（平时 0.85~1.4 呼吸/闪烁）
const QUAD_SIZE := Vector2(0.7, 1.1)   # 剪影面片尺寸（头+肩+上身，下身被窗台遮挡）
const WINDOW_FRAME_BOTTOM := 0.95  # 窗户下沿（GLB wood surface 实测：玻璃 1.15~2.45，窗台梁 0.95~1.15）
const SILL_GAP := 0.03             # 剪影底边距窗框下沿的空隙（规范 0.01~0.05m）

## 敲门交互条件（与 courtyard_gate.gd 的院墙中线一致）
const GATE_X := 2.75               # 院墙中线（红灯笼户院墙门）
const PROMPT_MIN_DIST := 1.2       # 距交互区下限（约 1.3~2.0m，给一点余量）
const PROMPT_MAX_DIST := 2.0       # 距交互区上限

var main: Node
var _controller: Node
var _player: Node3D
var _house: Node3D
var _window: Node3D
var _door: Node3D
var _interact_area: Node3D
var _silhouette: Node3D
var _dialogue_player: AudioStreamPlayer3D
var _knock_player: AudioStreamPlayer3D
var _subtitle: Node               # 统一字幕系统（main.subtitle_system）

## 最终阶段状态（实例字段，新局自动重置；无全局状态文件）
var girl_reveal_triggered := false  # 兼容旧字段（== door_knocked）
var door_knocked := false           # 已敲门（一局一次防重复）
var ending_started := false         # 敲门后进入最终阶段
var house_lit := false              # 房屋灯光已亮起（敲门声结束后约 0.8~1.2s）
var girl_revealed_state := false    # 剪影已显现（signal girl_revealed 占名，状态见此处）
var final_dialogue_finished := false  # 最后一句台词播放完成（或缺失资源后备等待结束）


func setup(m: Node) -> void:
	main = m
	_controller = m.get("vase_throw")
	_player = m.get("player") as Node3D
	_subtitle = m.get("subtitle_system")
	# 未显式配置时使用内置生成音频（可被 @export 覆盖；缺某句则走该句后备）
	if dialogue_line1_stream == null:
		dialogue_line1_stream = load(DEFAULT_LINE1)
	if dialogue_line2_stream == null:
		dialogue_line2_stream = load(DEFAULT_LINE2)
	if dialogue_line3_stream == null:
		dialogue_line3_stream = load(DEFAULT_LINE3)
	var world: Node = m.get("world")
	if world != null:
		_window = world.get("special_window")
		_house = world.get("special_house")
		_door = world.get("special_door")
		_interact_area = world.get("special_door_interact_area")
	_arm_interact_area()
	# 院门打开时再确认一次敲门接线（防任何早于门的执行路径）
	if _controller != null:
		_controller.courtyard_gate_opened_signal.connect(_on_gate_opened_rearm)


## 院门完全打开 → 补挂敲门交互区（幂等）。
## 注意：不再复明红灯笼户灯光——全巷断电后整村保持黑暗，直到玩家敲门
## （_lights_on）才仅点亮红灯笼户（任务顺序：断电→黑村→谜题→敲门→单户亮）。
func _on_gate_opened_rearm() -> void:
	_arm_interact_area()


## 敲门交互区挂上事件回调（幂等；交互区与真门碰撞均已由建房时创建）。
## 交互区（HouseDoorInteractArea）与真门碰撞（RealHouseDoorCollision）都转发
## 到同一个剧情控制器——射线命中真门任意可见位置都解析为同一个敲门交互。
func _arm_interact_area() -> void:
	if _interact_area == null and main != null and main.get("world") != null:
		var world: Node = main.get("world")
		_interact_area = world.get("special_door_interact_area")
		if _interact_area == null:
			_door = world.get("special_door")
			if _door != null:
				_interact_area = _door.find_child("HouseDoorInteractArea", true, false)
	if _interact_area == null:
		push_warning("[GirlReveal] 未找到 HouseDoorInteractArea，敲门互动未激活")
		return
	_interact_area.set("owner_event", self)
	if _door != null:
		for c in _door.find_children("*", "StaticBody3D", true, false):
			if c.name == "RealHouseDoorCollision":
				c.set("owner_event", self)
	print("[GirlReveal] 门口敲门互动就绪：%s（门=%s）" % [_interact_area.name, _door.name if _door != null else "?"])


## 敲门提示（HouseDoorInteractArea 转发）：全部条件同时满足才显示
func get_door_prompt() -> String:
	if _interact_area == null or _controller == null or _player == null:
		return ""
	if door_knocked or ending_started:
		return ""
	if not bool(_controller.get("courtyard_gate_opened")):
		return ""   # 院门未开：不得隔墙触发
	if bool(_controller.get("letter_ui_open")):
		return ""   # 纸条界面打开时不给交互
	if _player.global_position.x <= GATE_X + 0.2:
		return ""   # 玩家不在院内
	# 水平距离（交互区中心在洞口 y=1.95 高处，垂直差不应计入"距门 1.3~2.0m"）
	var d: float = Vector2(_player.global_position.x - _interact_area.global_position.x,
		_player.global_position.z - _interact_area.global_position.z).length()
	if d > PROMPT_MAX_DIST or d < PROMPT_MIN_DIST:
		return ""   # 距离约 1.3~2.0m
	return tr("INTERACT_KNOCK_DOOR")


## 敲门：三次敲门声 → 约 0.8~1.2s → 房屋灯光亮起 → 稍候剪影出现 + 最终台词。
## 置位 door_knocked/ending_started 后提示自动消失、禁止再次交互。
## E 只敲门永不"开门"（真门是 GLB 内建网格，非独立对象——无开门动画）。
func knock() -> void:
	if door_knocked or ending_started:
		return
	door_knocked = true
	ending_started = true
	girl_reveal_triggered = true
	_play_knock()          # 三次敲门声
	await get_tree().create_timer(randf_range(KNOCK_LIGHT_DELAY_MIN, KNOCK_LIGHT_DELAY_MAX)).timeout
	_lights_on()           # 敲门声结束后灯光亮起
	house_lit = true
	await get_tree().create_timer(randf_range(REVEAL_DELAY_MIN, REVEAL_DELAY_MAX)).timeout
	_reveal()


## 敲门声（三次"咚咚"，声源在真门洞口 HouseDoorInteractArea 位置）。
## 音量 0dB + unit_size 2 + max_distance 15：玩家距门 1.3~2.0m 时无衰减全音量；
## 播放时对道路雨击（高频雨声）做 1.5dB/1.6s 短暂压降，确保暴雨中清楚可闻，
## 结束后由 storm 自行恢复原雨声公式。
func _play_knock() -> void:
	if _knock_player == null:
		_knock_player = AudioStreamPlayer3D.new()
		_knock_player.name = "KnockAudioPlayer"
		_knock_player.bus = "Effects"
		_knock_player.stream = AudioSynthScript.door_knock_three()
		_knock_player.unit_size = 2.0
		_knock_player.max_distance = 15.0
		_knock_player.volume_db = 0.0
		add_child(_knock_player)
	var anchor: Node3D = _interact_area if _interact_area != null else _door
	if anchor != null:
		_knock_player.global_position = anchor.global_position
	# 敲门期间高频雨声降 1.5dB（约 1.6s 后自动恢复，风暴不断音）
	if main != null and main.get("storm") != null:
		var st: Node = main.get("storm")
		if st.has_method("duck_rain_road"):
			st.duck_rain_road(1.5, 1.6)
	_knock_player.play()


## 房屋灯光亮起：只点亮挂红灯笼的房屋——所有窗户锁定稳定亮光并解除断电黑窗
## （set_lit(true)）+ 门口灯泡停止闪烁 + 红灯笼复明（world.light_lantern_house，
## 只动该户节点列表）。其他房屋保持停电黑暗，路灯永不复活。
func _lights_on() -> void:
	if _house == null:
		return
	var lit_count := 0
	for c in _house.get_children():
		if c.get_script() == WindowGlowScript:
			c.set("steady_level", LIGHT_ON_ENERGY)   # 先锁定亮度……
			if c.has_method("set_lit"):
				c.set_lit(true)                      # ……再解除黑窗（避免一帧呼吸亮度）
			lit_count += 1
		elif c.get_script() == LightFlickerScript and bool(c.get("broken")):
			if c.has_method("revive"):
				c.revive()   # 若曾随路灯断电（_off 已置位）先复活，再转稳定
			c.set("broken", false)   # 门口闪灯变稳定
	if main != null and main.get("world") != null:
		var world: Node = main.get("world")
		if world.has_method("light_lantern_house"):
			world.light_lantern_house()   # 仅红灯笼复明（明确节点列表）
	print("[GirlReveal] 红灯笼户灯光亮起（%s：%d 扇窗锁定 %.1f + 门口灯泡稳定 + 红灯笼）" % [_house.name, lit_count, LIGHT_ON_ENERGY])


## 显影：剪影出现在红灯笼户一层闪灯窗，然后开口
func _reveal() -> void:
	if _window == null or _house == null:
		push_warning("[GirlReveal] 未找到特殊窗（special_window/special_house），剪影未生成（台词仍播放）")
	else:
		_build_silhouette()
		girl_revealed.emit()
		girl_revealed_state = true
		await get_tree().create_timer(FADE_IN_DURATION + DIALOGUE_START_DELAY).timeout
	_play_dialogue()


## 剪影：深色面片立在窗前（与窗户同朝向），程序生成女孩贴图，淡入一次。
## Y 定位（实测 GLB 窗洞）：玻璃下沿 1.15m、窗台梁 0.95~1.15m（wood surface 实测）。
## QuadMesh 原点在中心 → 中心 Y = 窗框下沿(0.95) + 空隙(0.03) + 贴图半高(0.55) = 1.53，
## 底边 0.98 距窗框下沿 3cm（规范 0.01~0.05m 内）；女孩脚底在窗台梁上被遮挡，
## 呈现"站在窗后"（头 1.55~1.92 完整在窗洞 1.15~2.45 内，不悬浮在窗中央）。
## X：窗面外侧 5cm（GLB 玻璃为不透明面片，放玻璃后方会完全不可见——保持现侧）。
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
	# 中心 Y = 窗框下沿 + 空隙 + 贴图半高（原点在中心，不是把原点放窗沿上）
	var window_y: float = _window.position.y   # 窗面中心 Y（生成器固定 1.8）
	var center_y: float = WINDOW_FRAME_BOTTOM + SILL_GAP + QUAD_SIZE.y * 0.5
	sil.position = _house.to_local(_window.global_position) + Vector3(-0.05, center_y - window_y, 0)
	_house.add_child(sil)
	_silhouette = sil
	create_tween().tween_property(mat, "albedo_color:a", 1.0, FADE_IN_DURATION).set_trans(Tween.TRANS_SINE)
	print("[GirlReveal] 女儿剪影出现：%s（窗前 %s，底边 y=%.2f）" % [sil.name, sil.global_position, sil.global_position.y - QUAD_SIZE.y * 0.5])


## 播放最终台词（世界空间，声源固定在窗前；音量显著大于环境——雨夜高潮句）。
## 三句各自：显示字幕 → 播放 → await AudioStreamPlayer3D.finished（真实播放完成
## 信号）→ 字幕保留约 0.15s → 淡出 → 下一句。句间停顿由每段音频自带的
## 句首静音（原拼接音频内嵌停顿切片保留）自然提供，不再另起 Timer 估算。
## 三句全部结束后置 final_dialogue_finished → 停顿约 0.8s → 自动开门。
## 某句资源缺失时输出明确警告，显示字幕并按该句配置后备时长等待——不提前跳过、
## 不卡死结局。
func _play_dialogue() -> void:
	var streams := [dialogue_line1_stream, dialogue_line2_stream, dialogue_line3_stream]
	for i in DIALOGUE_TEXTS.size():
		var key: String = DIALOGUE_TEXTS[i]
		var stream: AudioStream = streams[i]
		if stream == null:
			# 资源缺失：字幕 + 明确后备时长 + 警告（不得立即跳过字幕和台词阶段）
			push_warning("[GirlReveal] 第 %d 句台词资源缺失，按配置后备时长 %.1fs 等待" % [i + 1, LINE_FALLBACK_SECS[i]])
			_show_subtitle(key)
			await get_tree().create_timer(LINE_FALLBACK_SECS[i]).timeout
			await get_tree().create_timer(SUBTITLE_HOLD).timeout
			_hide_subtitle()
			if i == 0:
				await get_tree().create_timer(FALLBACK_GAP_1).timeout
			elif i == 1:
				await get_tree().create_timer(FALLBACK_GAP_2).timeout
			continue
		_show_subtitle(key)
		_play_line(stream, i + 1)
		await _dialogue_player.finished
		# 语音真实播放完成 → 字幕保留约 0.15s → 淡出（再进入下一句/结局链）
		await get_tree().create_timer(SUBTITLE_HOLD).timeout
		_hide_subtitle()
	_finish_dialogue()


## 播放单句（复用同一播放器；声源固定在窗前，不跟随玩家）
func _play_line(stream: AudioStream, line_no: int) -> void:
	if _dialogue_player == null:
		_dialogue_player = AudioStreamPlayer3D.new()
		_dialogue_player.name = "GirlVoicePlayer"
		_dialogue_player.unit_size = 9.0          # 9m 内全满（门口距窗约 3.8m：无衰减）
		_dialogue_player.max_distance = 30.0
		_dialogue_player.attenuation_model = AudioStreamPlayer3D.ATTENUATION_INVERSE_DISTANCE
		_dialogue_player.attenuation_filter_cutoff_hz = 4500.0   # 仅轻微柔化（不再闷）
		_dialogue_player.bus = "Dialogue"         # 对白总线（含同参数轻混响，保留室内传声感）；
												  # 主界面"对白音量"滑块只控制语音，不影响效果声
		_dialogue_player.volume_db = 8.0          # 台词显著可闻（雨夜高潮，不能太小）
		add_child(_dialogue_player)
	_dialogue_player.stream = stream
	if _window != null:
		_dialogue_player.global_position = _window.global_position + Vector3(0, 0.15, 0)
	elif main != null and main.get("player") != null:
		_dialogue_player.global_position = (main.get("player") as Node3D).global_position
	_dialogue_player.play()
	print("[GirlReveal] 第 %d 句播放：位置=%s 时长=%.2fs" % [line_no, _dialogue_player.global_position, stream.get_length()])


func _show_subtitle(key: String) -> void:
	if _subtitle != null and _subtitle.has_method("show_subtitle_key"):
		_subtitle.show_subtitle_key(key)


func _hide_subtitle() -> void:
	if _subtitle != null and _subtitle.has_method("hide_subtitle"):
		_subtitle.hide_subtitle()


## 台词完成统一链：置 final_dialogue_finished（绝不提前）→ 停顿约 0.8s →
## 直接进入结局（真门是 GLB 内建网格非独立对象——情况 B，无开门动画；
## 需先在 Blender 中把门板拆成独立对象才能做开门动画）。
func _finish_dialogue() -> void:
	if final_dialogue_finished:
		return
	final_dialogue_finished = true
	dialogue_finished.emit()
	await get_tree().create_timer(POST_DIALOGUE_DELAY).timeout
	_start_ending()


## 结局：锁定玩家输入 → UI 淡黑 + 环境音淡出 → 制作名单（仅最终结局触发）
func _start_ending() -> void:
	if main == null or main.ui == null:
		return
	if main.get("player") != null:
		(main.get("player") as Node3D).set("input_enabled", false)
	main.ui.start_ending()
