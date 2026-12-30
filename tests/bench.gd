extends Node
## 畫質負擔比較：不限速畫 60 格，印出每格毫秒。用軟體繪圖也能看出相對差距
func _ready() -> void:
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	var m: Main = Main.new()
	add_child(m)
	for i: int in 5: await get_tree().process_frame
	Game.new_game()
	for e: Dictionary in Story.data["events"]: Game.st["flags"]["ev_" + String(e["id"])] = 1
	for id: String in ["town", "field", "swamp"]:
		RenderingServer.render_loop_enabled = false
		m.go(id, "gate" if id != "swamp" else "camp", true)
		for i: int in 60: await get_tree().process_frame
		RenderingServer.render_loop_enabled = true
		for q: String in ["high", "mid", "low"]:
			Settings.values["quality"] = q
			Settings._apply()
			for i: int in 4: await get_tree().process_frame
			var t: int = Time.get_ticks_msec()
			for i: int in 12: await get_tree().process_frame
			print("%s %s %d ms　三角形 %d　繪製 %d" % [id, q, (Time.get_ticks_msec() - t) / 12, RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME), RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME)])
	get_tree().quit()
