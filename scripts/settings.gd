extends Node
## 设置单例（autoload "Settings"）：主界面与游戏场景共用同一份持久化设置。
##
## - 负责 Audio Bus 的创建（Ambient/Effects/UI/Dialogue）与总线效果，
##   保证主界面（启动场景）播放菜单环境声时总线已存在；
## - 设置存于 user://settings.cfg（不写入项目资源目录），损坏时安全回退默认值，
##   不因读取失败阻止启动；
## - 音量字段为线性 0.0~1.0（0 = 静音），应用时转 dB（linear_to_db，
##   下限 -80dB，不把线性值当 dB 直接使用）；
## - 修改后立即生效并保存（主界面与游戏共用同一份文件，无多配置冲突）。
##
## 现有 Audio Bus 名称沿用项目实际名称：Ambient（环境）、Effects（效果）、UI；
## 新增 Dialogue 总线承载人物对白（女孩童声/最终三句），与效果声分离，
## 使"对白音量"滑块只控制语音、不影响敲门/脚步/雷雨等效果与环境的局部平衡。

const CONFIG_PATH := "user://settings.cfg"
const CFG_SECTION := "settings"
const CFG_LOCALE_SECTION := "localization"

const BUS_AMBIENT := "Ambient"
const BUS_EFFECTS := "Effects"
const BUS_DIALOGUE := "Dialogue"
const BUS_MUSIC := "Music"   # 主界面背景音乐专用总线（由 Master 总控，无独立滑块）

const DEFAULT_MASTER := 1.0      # 0dB：与现有项目实际平衡一致
const DEFAULT_AMBIENCE := 1.0
const DEFAULT_DIALOGUE := 1.0
const DEFAULT_EFFECTS := 1.0     # Effects 总线（暂停菜单 SFX 滑块；主菜单无独立滑块）
const DEFAULT_SUBTITLES := true  # 字幕默认开启
const DEFAULT_FULLSCREEN := false  # 窗口模式（project.godot 未强制全屏）

## Language: only zh_CN / en allowed (unknown falls back to en).
## Phase 6: English is the release default; zh_CN strings render English too.
const LOCALES := ["zh_CN", "en"]
const DEFAULT_LOCALE := "en"

## 本地化 CSV 的 .translation 资源（由 localization/game_text.csv 导入生成）
const TRANSLATION_DIR := "res://localization/"
const TRANSLATION_BASENAME := "game_text"

signal language_changed(locale: String)   # 语言切换信号：已加载界面监听后立即刷新文字

var master_volume := DEFAULT_MASTER
var ambience_volume := DEFAULT_AMBIENCE
var dialogue_volume := DEFAULT_DIALOGUE
var effects_volume := DEFAULT_EFFECTS
var subtitles_enabled := DEFAULT_SUBTITLES
var fullscreen := DEFAULT_FULLSCREEN
var locale := DEFAULT_LOCALE

## 配置读取失败/损坏时的默认值回退（每次字段读取前重新赋值）
func reset_to_defaults() -> void:
	master_volume = DEFAULT_MASTER
	ambience_volume = DEFAULT_AMBIENCE
	dialogue_volume = DEFAULT_DIALOGUE
	effects_volume = DEFAULT_EFFECTS
	subtitles_enabled = DEFAULT_SUBTITLES
	fullscreen = DEFAULT_FULLSCREEN
	locale = DEFAULT_LOCALE


func _ready() -> void:
	ensure_buses()
	load_translations()
	load_settings()
	apply_audio()
	apply_display()
	apply_locale()   # 主界面构建前应用语言：不出现启动瞬间中文闪烁


# ---------- Audio Bus ----------

## 创建/补齐全部总线（幂等：已存在则跳过，不清空效果）。
## Ambient 挂 800Hz 低通（远处雨幕），Effects 挂轻混响（原 main.gd 配置）——
## Dialogue 总线复制同一混响参数，保留最终三句的"室内传声感"，
## 且与效果声共用同一份音色处理。
func ensure_buses() -> void:
	for n in [BUS_AMBIENT, BUS_EFFECTS, "UI", BUS_DIALOGUE, BUS_MUSIC]:
		if AudioServer.get_bus_index(n) == -1:
			AudioServer.add_bus()
			AudioServer.set_bus_name(AudioServer.bus_count - 1, n)

	var amb_idx := AudioServer.get_bus_index(BUS_AMBIENT)
	if AudioServer.get_bus_effect_count(amb_idx) == 0:
		var lp := AudioEffectLowPassFilter.new()
		lp.cutoff_hz = 800.0
		AudioServer.add_bus_effect(amb_idx, lp)

	for bus_name in [BUS_EFFECTS, BUS_DIALOGUE]:
		var idx := AudioServer.get_bus_index(bus_name)
		if AudioServer.get_bus_effect_count(idx) == 0:
			var rev := AudioEffectReverb.new()
			rev.room_size = 0.32
			rev.damping = 0.55
			rev.wet = 0.14
			rev.dry = 1.0
			AudioServer.add_bus_effect(idx, rev)

	var ui_idx := AudioServer.get_bus_index("UI")
	AudioServer.set_bus_send(ui_idx, "Master")
	# 音乐总线显式 send 到 Master：由 Master Volume 总控（与 UI 同模式，
	# 避免 Godot 新增总线 send 为空时的隐式路径）
	var music_idx := AudioServer.get_bus_index(BUS_MUSIC)
	AudioServer.set_bus_send(music_idx, "Master")


## 把线性音量字段应用到对应总线（0 → 静音 -80dB，不把线性值当 dB 用）
func apply_audio() -> void:
	_set_bus(BUS_AMBIENT, ambience_volume)
	_set_bus(BUS_DIALOGUE, dialogue_volume)
	_set_bus(BUS_EFFECTS, effects_volume)
	_set_bus("Master", master_volume)


func _set_bus(bus_name: String, linear: float) -> void:
	var idx := AudioServer.get_bus_index(bus_name)
	if idx >= 0:
		AudioServer.set_bus_volume_db(idx, linear_to_db(maxf(linear, 0.0001)))


# ---------- 显示 ----------

func apply_display() -> void:
	if fullscreen:
		DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_FULLSCREEN)
	else:
		DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_WINDOWED)


# ---------- 本地化 ----------

## 加载 CSV 导入生成的 .translation 资源并注册到 TranslationServer。
## 主界面构建前调用（autoload _ready），保证 tr() 从第一帧起就是已保存语言。
func load_translations() -> void:
	for loc in LOCALES:
		var res := load(TRANSLATION_DIR + TRANSLATION_BASENAME + "." + loc + ".translation")
		if res is Translation:
			TranslationServer.add_translation(res)
		else:
			push_warning("[Settings] 翻译资源缺失：%s%s.%s.translation" % [TRANSLATION_DIR, TRANSLATION_BASENAME, loc])


## 应用语言并发出刷新信号（校验允许值，未知值回退 zh_CN）
func apply_locale() -> void:
	var target := locale
	if not LOCALES.has(target):
		target = DEFAULT_LOCALE
		locale = target
	TranslationServer.set_locale(target)
	language_changed.emit(target)


## 语言设置：校验 → 保存 → 立即应用（不要求重启）。
## 注意：-s 测试模式下 autoload 的 _ready 延后到第一帧，此时保存的字段随后
## 会被 _ready 的 load_settings 覆盖——因此这里不做"值相同就跳过"的早退，
## 每次调用都保存并应用，保证持久化状态与请求一致。
func set_locale(v: String) -> void:
	if not LOCALES.has(v):
		v = DEFAULT_LOCALE
	locale = v
	save_settings()
	apply_locale()


# ---------- 持久化 ----------

## 读取 user://settings.cfg；文件不存在或损坏时回退默认值，绝不阻止启动。
func load_settings() -> void:
	reset_to_defaults()
	var cfg := ConfigFile.new()
	var err := cfg.load(CONFIG_PATH)
	if err != OK:
		if err != ERR_FILE_NOT_FOUND:
			push_warning("[Settings] 配置文件损坏（err=%d），使用默认设置" % err)
		# First run (no config file): English is the release default language.
		locale = "en"
		return
	master_volume = clampf(float(cfg.get_value(CFG_SECTION, "master_volume", DEFAULT_MASTER)), 0.0, 1.0)
	ambience_volume = clampf(float(cfg.get_value(CFG_SECTION, "ambience_volume", DEFAULT_AMBIENCE)), 0.0, 1.0)
	dialogue_volume = clampf(float(cfg.get_value(CFG_SECTION, "dialogue_volume", DEFAULT_DIALOGUE)), 0.0, 1.0)
	effects_volume = clampf(float(cfg.get_value(CFG_SECTION, "effects_volume", DEFAULT_EFFECTS)), 0.0, 1.0)
	subtitles_enabled = bool(cfg.get_value(CFG_SECTION, "subtitles_enabled", DEFAULT_SUBTITLES))
	fullscreen = bool(cfg.get_value(CFG_SECTION, "fullscreen", DEFAULT_FULLSCREEN))
	var loc: String = str(cfg.get_value(CFG_LOCALE_SECTION, "locale", DEFAULT_LOCALE))
	locale = loc if LOCALES.has(loc) else DEFAULT_LOCALE   # unknown/corrupt -> en


func save_settings() -> void:
	var cfg := ConfigFile.new()
	cfg.set_value(CFG_SECTION, "master_volume", master_volume)
	cfg.set_value(CFG_SECTION, "ambience_volume", ambience_volume)
	cfg.set_value(CFG_SECTION, "dialogue_volume", dialogue_volume)
	cfg.set_value(CFG_SECTION, "effects_volume", effects_volume)
	cfg.set_value(CFG_SECTION, "subtitles_enabled", subtitles_enabled)
	cfg.set_value(CFG_SECTION, "fullscreen", fullscreen)
	cfg.set_value(CFG_LOCALE_SECTION, "locale", locale)
	var err := cfg.save(CONFIG_PATH)
	if err != OK:
		push_warning("[Settings] 保存设置失败（err=%d）：%s" % [err, CONFIG_PATH])


# ---------- 供主界面调用的便捷修改接口（改 → 生效 → 保存） ----------

func set_master_volume(v: float) -> void:
	master_volume = clampf(v, 0.0, 1.0)
	_set_bus("Master", master_volume)
	save_settings()


func set_ambience_volume(v: float) -> void:
	ambience_volume = clampf(v, 0.0, 1.0)
	_set_bus(BUS_AMBIENT, ambience_volume)
	save_settings()


func set_dialogue_volume(v: float) -> void:
	dialogue_volume = clampf(v, 0.0, 1.0)
	_set_bus(BUS_DIALOGUE, dialogue_volume)
	save_settings()


func set_effects_volume(v: float) -> void:
	effects_volume = clampf(v, 0.0, 1.0)
	_set_bus(BUS_EFFECTS, effects_volume)
	save_settings()


func set_subtitles_enabled(v: bool) -> void:
	subtitles_enabled = v
	save_settings()


func set_fullscreen(v: bool) -> void:
	fullscreen = v
	apply_display()
	save_settings()
