extends SceneTree
## 全村停电/单户复明联动验证（headless）：
## A 开局全部房屋窗户齐亮（呼吸/闪烁，含红灯笼户 4 窗）/
## B 全巷断电（ambience._blackout_lights 等价玩家走到第二盏路灯）→ 全村窗户全灭
##   （所有房屋 steady=0，红灯笼户红灯笼/门口闪灯全灭，路灯熄灭）/
## C 院门打开 → 红灯笼户保持黑暗（敲门前的整村停电状态不变，不再复明）/
## D 敲门 → 仅红灯笼户亮起（窗户锁定 1.7 + 门口闪灯稳定 + 红灯笼复明），
##   其他房屋窗户保持黑暗 /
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

## 指定房屋所有窗户的 steady_level 列表
func _steadies(h: Node3D) -> Array:
	var out := []
	for c in h.get_children():
		if c.get("steady_level") != null:
			out.append(float(c.get("steady_level")))
	return out

## 全部房屋是否都满足断言（任一窗口 steady 不匹配即失败）
func _all_houses_steady(eq: float) -> bool:
	for h in world.houses:
		for s in _steadies(h as Node3D):
			if s != eq:
				return false
	return true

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

	# ---- 测试 A：开局全村窗户齐亮 ----
	var ws := _steadies(house)
	var all_breathe := true
	for s in ws:
		if s != -1.0:
			all_breathe = false
	var village_breathe := _all_houses_steady(-1.0)
	print("HOUSE A: 开局 红灯笼户窗户=%d 全呼吸=%s 全村窗户全呼吸=%s 红灯笼emission=%.1f light=%.2f 闪灯off=%s" % [
		ws.size(), str(all_breathe), str(village_breathe), lm.emission_energy_multiplier, ll.light_energy, str(flicker.get("_off"))])
	if ws.size() != 4 or not all_breathe or not village_breathe or lm.emission_energy_multiplier < 1.5 or ll.light_energy < 0.5 or bool(flicker.get("_off")):
		print("HOUSE FAIL A: 开局灯光状态异常")
		quit(1)
		return

	# ---- 测试 B：全巷断电 → 全村窗户全灭（等 2.5s 路灯动画 + 断电联动完成）----
	main.ambience._blackout_lights()
	await create_timer(4.0, true).timeout
	ws = _steadies(house)
	var all_off := true
	for s in ws:
		if s != 0.0:
			all_off = false
	var village_off := _all_houses_steady(0.0)
	print("HOUSE B: 断电后 红灯笼户窗户全灭=%s 全村窗户全灭=%s 红灯笼emission=%.1f light=%.2f 闪灯off=%s" % [
		str(all_off), str(village_off), lm.emission_energy_multiplier, ll.light_energy, str(flicker.get("_off"))])
	if not all_off or not village_off or lm.emission_energy_multiplier > 0.01 or ll.light_energy > 0.01 or not bool(flicker.get("_off")):
		print("HOUSE FAIL B: 断电后全村窗户/红灯笼户灯光未全灭")
		quit(1)
		return

	# ---- 测试 C：院门打开 → 红灯笼户保持黑暗（敲门前不提前复明）----
	main.vase_throw.set("courtyard_gate_opened", true)
	main.vase_throw.courtyard_gate_opened_signal.emit()
	await create_timer(0.5, true).timeout
	ws = _steadies(house)
	all_off = true
	for s in ws:
		if s != 0.0:
			all_off = false
	print("HOUSE C: 开门后 红灯笼户仍全灭=%s 红灯笼emission=%.1f light=%.2f（应保持黑暗）" % [
		str(all_off), lm.emission_energy_multiplier, ll.light_energy])
	if not all_off or lm.emission_energy_multiplier > 0.01 or ll.light_energy > 0.01:
		print("HOUSE FAIL C: 院门打开后红灯笼户被提前复明")
		quit(1)
		return

	# ---- 测试 D：敲门 → 仅红灯笼户亮起（其他房屋保持黑暗）----
	main.girl_reveal.dialogue_line1_stream = _make_probe(0.8)
	main.girl_reveal.dialogue_line2_stream = _make_probe(0.8)
	main.girl_reveal.dialogue_line3_stream = _make_probe(0.8)
	area.interact()   # 敲门
	# 灯光在敲门声结束后约 0.8~1.2s 亮起：等待 house_lit（最长 3s）再断言
	var t2 := 0.0
	while t2 < 3.0 and not bool(main.girl_reveal.get("house_lit")):
		await create_timer(0.05, true).timeout
		t2 += 0.05
	ws = _steadies(house)
	var locked := true
	for s in ws:
		if s != 1.7:
			locked = false
	var others_dark := true
	for h in world.houses:
		if h == house:
			continue
		for s in _steadies(h as Node3D):
			if s != 0.0:
				others_dark = false
	print("HOUSE D: 敲门后 红灯笼户窗户锁定1.7=%s 闪灯broken=%s off=%s energy=%.2f 红灯笼emission=%.1f light=%.2f 其他房屋保持黑暗=%s" % [
		str(locked), str(flicker.get("broken")), str(flicker.get("_off")), (flicker as OmniLight3D).light_energy, lm.emission_energy_multiplier, ll.light_energy, str(others_dark)])
	if not locked or bool(flicker.get("broken")) or bool(flicker.get("_off")) or (flicker as OmniLight3D).light_energy <= 0.01 \
			or lm.emission_energy_multiplier < 1.5 or ll.light_energy < 0.5 or not others_dark:
		print("HOUSE FAIL D: 敲门后灯光未按'仅红灯笼户'亮起")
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
