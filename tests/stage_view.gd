extends Node
## 佈景檢視：-- <輸出資料夾> 地點:x:z[:分鐘] ...
func _ready() -> void:
	var a: PackedStringArray = OS.get_cmdline_user_args()
	Game.new_game()
	Settings.values["quality"] = "low" if OS.has_environment("LOW") else "high"
	Settings._apply()
	for t: String in a.slice(1):
		var q: PackedStringArray = t.split(":")
		Game.st["minutes"] = float(q[3]) if q.size() > 3 else 660.0
		var t0: int = Time.get_ticks_msec()
		var s: Stage = Stage.create(q[0], "")
		add_child(s)
		s.player.position = s.resolve(Vector3(float(q[1]), 0, float(q[2])), 0.4)
		s._cam(1.0)
		var ms: int = Time.get_ticks_msec() - t0
		if OS.has_environment("FOCUS"):      # 對話鏡頭與景深
			s.focus = s.player.position + Vector3(0.4, 0, 0)
			for i: int in 12: s.present(0.2)
		s.present(0.01)
		RenderingServer.render_loop_enabled = true
		for i: int in 4: await get_tree().process_frame
		await RenderingServer.frame_post_draw
		print("%s 建立 %d ms，三角形 %d，繪製 %d 次" % [t, ms, RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME), RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME)])
		get_viewport().get_texture().get_image().save_png("%s/%s.png" % [a[0], t.replace(":", "_")])
		RenderingServer.render_loop_enabled = false      # 需搭配 --fixed-fps 60
		s.free()
	get_tree().quit()
