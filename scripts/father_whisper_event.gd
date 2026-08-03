class_name FatherWhisperEvent
extends Node
## 一次性左侧女孩童声"爸爸……"事件：佛影显影完全结束（buddha_reveal_finished 信号，
## T=0）后约 0.9~1.2s，从玩家左侧世界空间播放一次自然女孩童声。
##
## - 声音来自世界空间（触发瞬间计算一次固定位置），不跟随玩家、不做立体声左声道；
## - 一局一次：daughter_whisper_triggered 置位后不再触发（重复进入/望向佛像/暂停恢复均不重复）；
## - 最终女孩童声资源由 @export daughter_whisper_stream 提供；未配置时安全跳过并警告，
##   不以任何合成音冒充。
signal whisper_played   # 验证用：女孩童声实际开始播放时发出
signal whisper_finished # 女孩童声播放完成（或资源缺失跳过）时发出——供后续花瓶投掷事件监听

## 最终女孩童声"爸爸……"资源（约 0.6~1.1s；默认使用内置生成音频，可在编辑器拖入替换）
@export var daughter_whisper_stream: AudioStream
const DEFAULT_WHISPER_STREAM := "res://assets/sounds/daughter_whisper.ogg"

const WHISPER_DELAY_MIN := 0.9    # 佛影消失（T=0）到女孩童声的延迟下限
const WHISPER_DELAY_MAX := 1.2    # 延迟上限
const LEFT_DISTANCE := 6.0        # 玩家左侧 5~7m
const BACK_DISTANCE := 1.0        # 略微偏后 0.5~1.5m
const VOICE_HEIGHT := 1.3         # 声源高度 1.2~1.4m（像从矮砖墙/树丛后传来）

var main: Node
var _player: Node3D
var _storm: Node
var _whisper_player: AudioStreamPlayer3D
var daughter_whisper_triggered := false   # 一局一次防重复


func setup(m: Node) -> void:
	main = m
	_player = m.get("player") as Node3D
	_storm = m.get("storm")
	var buddha: Node = m.get("buddha")
	buddha.buddha_reveal_finished.connect(_on_reveal_finished)
	# 未显式配置时使用内置生成音频（可被 @export 覆盖）
	if daughter_whisper_stream == null:
		daughter_whisper_stream = load(DEFAULT_WHISPER_STREAM)


## 佛影消失信号：满足触发条件则置位并进入延时（不在此刻播放）
func _on_reveal_finished() -> void:
	if daughter_whisper_triggered:
		return
	if _storm == null or int(_storm.get("state")) != 2:
		return   # 风暴不在 active，不播
	daughter_whisper_triggered = true
	_play_whisper()


## 等待 0.9~1.2s 后播放一次（暂停时计时冻结，恢复后继续，不会重复触发）
func _play_whisper() -> void:
	await get_tree().create_timer(randf_range(WHISPER_DELAY_MIN, WHISPER_DELAY_MAX)).timeout
	if daughter_whisper_stream == null:
		push_warning("[FatherWhisper] 未配置女孩童声音频资源 daughter_whisper_stream，已安全跳过播放（事件已触发一次）")
		whisper_finished.emit()   # 无资源也继续事件链（花瓶投掷不依赖音频存在）
		return

	# 触发瞬间计算一次声源世界位置：基准为玩家位置（规格公式），方向取相机左右/前方
	var cam: Camera3D = _player.get("camera") as Camera3D
	var base := _player.global_position
	var left := Vector3.LEFT
	var fwd := Vector3.FORWARD
	if cam != null:
		left = -cam.global_transform.basis.x
		fwd = -cam.global_transform.basis.z
	var target := base + left * LEFT_DISTANCE - fwd * BACK_DISTANCE + Vector3.UP * VOICE_HEIGHT

	# 播放器只创建一次；声源固定在计算出的世界坐标
	# 音量链路（6m 处）：CLAMPED 衰减 6m 内 0dB 损失 + 播放器 +4dB + 音频 mean -22dB
	#   ≈ -18dB mean / 峰值 -0.4dB（无削波），比初版链路（-50dB）高约 32dB，雨中可闻。
	if _whisper_player == null:
		_whisper_player = AudioStreamPlayer3D.new()
		_whisper_player.name = "GirlVoicePlayer"
		_whisper_player.unit_size = 6.0          # 6m 内全满（CLAMPED 近距不放大，无爆音）
		_whisper_player.max_distance = 30.0
		_whisper_player.attenuation_model = AudioStreamPlayer3D.ATTENUATION_INVERSE_DISTANCE
		_whisper_player.attenuation_filter_cutoff_hz = 3500.0   # 墙后略闷
		_whisper_player.volume_db = 4.0
		_whisper_player.pitch_scale = 1.0
		add_child(_whisper_player)
	_whisper_player.stream = daughter_whisper_stream
	_whisper_player.global_position = target
	_whisper_player.play()
	whisper_played.emit()
	print("[FatherWhisper] 女孩童声播放：位置=%s（左 %.0fm、后 %.1fm、高 %.1fm）" % [target, LEFT_DISTANCE, BACK_DISTANCE, VOICE_HEIGHT])
	# 播放完成时发出 finished（连接一次；重放不重复连接）
	if not _whisper_player.finished.is_connected(_on_whisper_finished_impl):
		_whisper_player.finished.connect(_on_whisper_finished_impl)


func _on_whisper_finished_impl() -> void:
	whisper_finished.emit()
