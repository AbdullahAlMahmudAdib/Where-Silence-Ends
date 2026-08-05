extends SceneTree
## 加载流程计时（headless）：复现"开始游戏"的同步加载链
##   load(main.tscn) → instantiate() → add_child（触发 _ready 全部同步工作）
## 并统计各阶段毫秒数。配合 LOAD_PROFILE=1 使用（world_gen/main 内临时计时）。
## 运行：LOAD_PROFILE=1 godot --headless --path <project> --script res://tools/load_timing.gd

func _now() -> int:
	return Time.get_ticks_usec()


func _ms(t0: int) -> float:
	return (_now() - t0) / 1000.0


func _initialize() -> void:
	# 冷启动路径已按真实"开始游戏"相同顺序执行
	var t0 := _now()
	var packed: PackedScene = load("res://main.tscn")
	var t1 := _now()
	var main: Node = packed.instantiate()
	var t2 := _now()
	root.add_child(main)   # 同步执行 _ready（含 world.build() 全量）
	var t3 := _now()
	# 补一帧让 _ready 尾部 call_deferred/首帧逻辑安定
	await create_timer(0.05, true).timeout
	var t4 := _now()
	print("LOAD TIMING: load(res://main.tscn)=%.1fms instantiate=%.1fms _ready+add_child=%.1fms 首帧安定=%.1fms 总计=%.1fms" \
		% [(t1 - t0) / 1000.0, (t2 - t1) / 1000.0, (t3 - t2) / 1000.0, (t4 - t3) / 1000.0, (t4 - t0) / 1000.0])
	quit(0)
