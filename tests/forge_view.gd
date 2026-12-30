extends Node
## 鍛造室檢視：-- 輸出檔前綴
func _ready() -> void:
	Settings.values["quality"] = "low" if OS.has_environment("LOW") else "high"
	Settings._apply()
	var w: ForgeWorld = ForgeWorld.new()
	add_child(w)
	for id: String in ["furnace", "anvil"]:
		w.spot = id
		w.steel.visible = true
		w.set_shape("sword", 0.7)
		w.paint_heat(1050.0)
		w.steel.position = ForgeWorld.SPOTS[id]["steel"]
		for i: int in 60: w.animate(0.05, 0.7, false, id == "grind")
		RenderingServer.render_loop_enabled = true
		for i: int in 5: await get_tree().process_frame
		await RenderingServer.frame_post_draw
		get_viewport().get_texture().get_image().save_png("%s_%s.png" % [OS.get_cmdline_user_args()[0], id])
		print(id, " 繪製 ", RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME))
	get_tree().quit()
