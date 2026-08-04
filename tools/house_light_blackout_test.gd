extends SceneTree
## 红灯笼户灯光断电/复明联动验证（headless）：
## A 开局整户灯光齐亮（窗户呼吸 + 红灯笼 + 门缝暖光 + 门口闪灯）/
## B 全巷断电（ambience._blackout_lights，等价玩家走到第二盏路灯）后整户全灭 /
## C 院门打开（courtyard_gate_opened_signal）后整户复明（窗户恢复呼吸）/
## D 断电→开门→敲门 全链：敲门后窗户锁定 1.7 + 门口闪灯稳定亮（revive 后再转稳定）/
## E 路灯保持熄灭（永不复活，红灯笼户复明不影响路灯）。
## 运行：godot --headless --path <project> --script res://tools/house_light_blackout_test.gd

const LightFlickerScript := preload("res://scripts/light_flicker.gd")

var main: Node
var world: Node
var house: Node3D
var area: Node3D
var flicker: Node = null

func _make_probe(dur: float = 0.8) -> AudioStreamWAV:
	var n := int(22050 * dur)
	var data := PackedByteArray()
	data.resize(n * 2)
	for i in n:
		var s := int(2000.0 * sin(TAU * 90.0 * i / 22050.0))
		data.encode_s16(i * 2, s)
	var w := AudioStreamWAV.new()
	w.format = AudioStreamWAV.FORMAT_16_BITS
	w.mix_rate = 22050
	w.stereo = false
	w.data = data
	return w

## 红灯笼户所有窗户的 steady_level 列表
func _window_steadies() -> Array:
	var out := []
	for c in house.get_children():
		if c.get("steady_level") != null:
			out.append(float(c.get("steady_level")))
	return out

## 门缝暖光 emission 倍数
func _door_glow() -> float:
	var gp: Node = world.special_door.get("_glow_plane")
	var m := gp.material_override as StandardMaterial3D
	return m.emission_energy_multiplier

func _initialize() -> void:
	main = (load("res://main.tscn") as PackedScene).instantiate()
	root.add_child(main)
	await create_timer(1.0, true).timeout
	main.ui._start_game()
	world = main.world
	house = world.special_house as Node3D
	area = world.special_door_interact_area as Node3D
	for c in house.get_children():
		if c.get_script() == LightFlickerScript:
			flicker = c
	main.storm.set("state", 2)   # 跳过雷暴自动启动，专注灯光链路
	var lm: StandardMaterial3D = world.special_lantern_mat
	var ll: OmniLight3D = world.special_lantern_light

	# ---- 测试 A：开局整户灯光齐亮 ----
	var ws := _window_steadies()
	var all_breathe := true
	for s in ws:
		if s != -1.0:
			all_breathe = false
	print("HOUSE A: 开局 窗户数=%d 全呼吸=%s 红灯笼emission=%.1f light=%.2f 门缝光=%.1f 闪灯off=%s" % [
		ws.size(), str(all_breathe), lm.emission_energy_multiplier, ll.light_energy, _door_glow(), str(flicker.get("_off"))])
	if ws.size() != 4 or not all_breathe or lm.emission_energy_multiplier < 1.5 or ll.light_energy < 0.5 or _door_glow() < 1.5 or bool(flicker.get("_off")):
		print("HOUSE FAIL A: 开局灯光状态异常")
		quit(1)
		return

	# ---- 测试 B：全巷断电 → 红灯笼户整户全灭（等黑灯动画 2.5s 完成）----
	main.ambience._blackout_lights()
	await create_timer(3.2, true).timeout
	ws = _window_steadies()
	var all_off := true
	for s in ws:
		if s != 0.0:
			all_off = false
	print("HOUSE B: 断电后 窗户全灭=%s 红灯笼emission=%.1f light=%.2f 门缝光=%.1f 闪灯off=%s" % [
		str(all_off), lm.emission_energy_multiplier, ll.light_energy, _door_glow(), str(flicker.get("_off"))])
	if not all_off or lm.emission_energy_multiplier > 0.01 or ll.light_energy > 0.01 or _door_glow() > 0.01 or not bool(flicker.get("_off")):
		print("HOUSE FAIL B: 断电后红灯笼户灯光未全灭")
		quit(1)
		return

	# ---- 测试 C：院门打开 → 整户复明（窗户恢复呼吸，闪灯复活）----
	main.vase_throw.set("courtyard_gate_opened", true)
	main.vase_throw.courtyard_gate_opened_signal.emit()
	await create_timer(0.3, true).timeout
	ws = _window_steadies()
	all_breathe = true
	for s in ws:
		if s != -1.0:
			all_breathe = false
	print("HOUSE C: 开门后 窗户恢复呼吸=%s 红灯笼emission=%.1f light=%.2f 门缝光=%.1f 闪灯off=%s energy=%.2f" % [
		str(all_breathe), lm.emission_energy_multiplier, ll.light_energy, _door_glow(), str(flicker.get("_off")), (flicker as OmniLight3D).light_energy])
	if not all_breathe or lm.emission_energy_multiplier < 1.5 or ll.light_energy < 0.5 or _door_glow() < 1.5 or bool(flicker.get("_off")) or (flicker as OmniLight3D).light_energy <= 0.01:
		print("HOUSE FAIL C: 开门后红灯笼户灯光未复明")
		quit(1)
		return

	# ---- 测试 D：断电→开门→敲门 全链（B/C 已断电并复明，此处直接敲门；
	# 不移动玩家——z 降到第二盏路灯会再次触发真实断电，覆盖掉锁定）----
	main.girl_reveal.final_girl_dialogue_stream = _make_probe(0.8)
	area.interact()   # 敲门
	# 灯光在敲门声结束后约 0.8~1.2s 亮起：等待 house_lit（最长 3s）再断言
	var t2 := 0.0
	while t2 < 3.0 and not bool(main.girl_reveal.get("house_lit")):
		await create_timer(0.05, true).timeout
		t2 += 0.05
	ws = _window_steadies()
	var locked := true
	for s in ws:
		if s != 1.7:
			locked = false
	print("HOUSE D: 敲门后 窗户锁定1.7=%s 闪灯broken=%s off=%s energy=%.2f（应稳定亮）" % [
		str(locked), str(flicker.get("broken")), str(flicker.get("_off")), (flicker as OmniLight3D).light_energy])
	if not locked or bool(flicker.get("broken")) or bool(flicker.get("_off")) or (flicker as OmniLight3D).light_energy <= 0.01:
		print("HOUSE FAIL D: 断电→开门→敲门后灯光未稳定亮起")
		quit(1)
		return

	# ---- 测试 E：路灯保持熄灭（红灯笼户复明不影响路灯）----
	var lamp_still_off := 0
	var lamp_total := 0
	for li in world.lights:
		if li.has_meta("lamp_index"):
			lamp_total += 1
			if bool(li.get("_off")):
				lamp_still_off += 1
	print("HOUSE E: 路灯熄灭数=%d/%d（应全灭，不复活）" % [lamp_still_off, lamp_total])
	if lamp_total < 5 or lamp_still_off != lamp_total:
		print("HOUSE FAIL E: 路灯被意外复活")
		quit(1)
		return

	print("HOUSE LIGHT TEST: ALL PASS")
	quit(0)
