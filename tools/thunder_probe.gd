extends SceneTree
## 临时雷声探测（验证后删除）：触发雷暴后 35s 内统计雷声次数与可听性。

var main: Node
var storm: Node

func _initialize() -> void:
	main = (load("res://main.tscn") as PackedScene).instantiate()
	root.add_child(main)
	_run()

func _run() -> void:
	await create_timer(1.0, true).timeout
	main.ui._start_game()
	storm = main.storm
	main.player.global_position = Vector3(0, 0.1, 40.0)   # 触发断电 → 雷暴
	# 等 35s 游戏时间：首雷(~3s) + 闪电后雷(~10-24s) + 独立远雷(~16-28s)
	await create_timer(35.0, true).timeout
	var th: int = int(storm.stats["thunders"])
	var fl: int = int(storm.stats["flashes"])
	print("THUNDERS=%d flashes=%d" % [th, fl])
	var pl: Vector3 = main.player.global_position
	for p in storm.get("_thunder_players"):
		var d: float = p.global_position.distance_to(pl)
		# 有效听感电平 = volume_db + 逆距离衰减(unit=50)
		var eff: float = p.volume_db + 20.0 * log(maxf(d / 50.0, 0.001)) / log(10.0)
		print("  player playing=%s dist=%.0fm vol=%.1fdB eff=%.1fdB" % [p.playing, d, p.volume_db, eff])
	quit(0)
