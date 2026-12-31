class_name Bench
extends RefCounted
## 網址加 ?bench=1：自動巡過各場景，記錄每格時間。結果印在主控台，也放在 window.forgeBench


static func run(m: Main) -> void:
	var tree: SceneTree = m.get_tree()
	var out: Array = []
	Game.new_game()
	for e: Dictionary in Story.data["events"]: Game.st["flags"]["ev_" + String(e["id"])] = 1
	Game.st["flags"]["golem_open"] = 1
	Game.st["companion"] = "kai"
	Settings.values["forge_taught"] = 9
	for a: Array in [["shop", "door"], ["town", "gate"], ["field", "gate"], ["town", "gate"], ["swamp", "camp"], ["golem", ""]]:
		var t0: int = Time.get_ticks_msec()
		m.go(a[0], a[1] if a[1] != "" else String(Game.load_json("stages")[a[0]]["spawns"].keys()[0]), true)
		while m.stage == null or m.stage.id != a[0]: await tree.process_frame
		var frames: Array[float] = []
		var last: int = Time.get_ticks_usec()
		var first: float = 0.0
		var script: float = 0.0
		for i: int in 240:
			m.stage.player.mercy = 9.0
			if i % 40 == 20: Input.action_press("light")
			if i % 40 == 22: Input.action_release("light")
			if i % 60 == 5: Input.action_press("move_right" if i % 120 < 60 else "move_left")
			if i % 60 == 50:
				Input.action_release("move_right")
				Input.action_release("move_left")
			await tree.process_frame
			var now: int = Time.get_ticks_usec()
			var ms: float = (now - last) / 1000.0
			last = now
			if i < 3: first += ms
			else: frames.append(ms)
			if i >= 3 and ms > 150.0: print("SPIKE %s frame %d %.0f ms process %.0f player %s" % [a[0], i, ms, Performance.get_monitor(Performance.TIME_PROCESS) * 1000.0, m.stage.player.state])
			script = maxf(script, Performance.get_monitor(Performance.TIME_PROCESS) * 1000.0 if i > 150 else 0.0)
		var order: Array = frames.duplicate()
		order.sort()
		var sum: float = 0.0
		for x: float in frames: sum += x
		out.append({"at": a[0], "enter": Time.get_ticks_msec() - t0 - int(sum), "avg": snappedf(sum / frames.size(), 0.1), "p95": snappedf(order[int(order.size() * 0.95)], 0.1), "max": snappedf(order[-1], 0.1), "over50": frames.filter(func(x: float) -> bool: return x > 50.0).size(), "script": snappedf(script, 0.1), "draws": RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME), "tris": RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME)})
		print("BENCH ", JSON.stringify(out[-1]))
	if OS.has_feature("web"):
		JavaScriptBridge.eval("window.forgeBench=" + JSON.stringify(out), true)
