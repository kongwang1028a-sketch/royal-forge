extends Node
## 鍛造室檢視：-- 輸出資料夾。LOW=1 低畫質、OLD=1 關掉 1.2 版畫面。需 --fixed-fps 60
func _ready() -> void:
	Settings.values["forge_taught"] = 9      # 測試直接操作，不看教學
	Settings.values["quality"] = "low" if OS.has_environment("LOW") else "high"
	if OS.has_environment("OLD"):
		for k: String in ["f_pbr", "f_dof"]: Settings.values[k] = false
	Settings._apply()
	RenderingServer.render_loop_enabled = false      # 需搭配 --fixed-fps 60
	for a: Array in [["furnace", "sword", 0.3, 950.0], ["anvil", "sword", 0.7, 1050.0], ["anvil", "axe", 0.8, 25.0], ["quench", "sword", 1.0, 25.0], ["temper", "sword", 1.0, 0.0], ["grind", "dagger", 1.0, 25.0], ["show", "sword", 1.0, -1.0], ["show", "axe", 1.0, -1.0]]:
		var w: ForgeWorld = ForgeWorld.new()
		add_child(w)
		w.spot = a[0]
		w.steel.visible = true
		w.set_shape(a[1], a[2])
		if a[3] > 0.0: w.paint_heat(a[3])
		elif a[3] == 0.0: w.paint_temper(290.0)
		else:
			w.assemble(a[1], true)
			if w.has_method("polish"): w.call("polish")
			else:
				w.steel_mat.metallic = 0.4; w.steel_mat.roughness = 0.3
				w.steel_mat.albedo_color = Color("#c9ced6"); w.steel_mat.emission_energy_multiplier = 0.12
			w.steel.rotation_degrees = Vector3(58, 0, 6)
		w.steel.position = ForgeWorld.SPOTS[a[0]]["steel"]
		for i: int in 60: w.animate(0.05, 0.7, false, a[0] == "grind")
		for i: int in 20: await get_tree().process_frame
		RenderingServer.render_loop_enabled = true
		for i: int in 4: await get_tree().process_frame
		await RenderingServer.frame_post_draw
		get_viewport().get_texture().get_image().save_png("%s/%s_%s_%d.png" % [OS.get_cmdline_user_args()[0], a[0], a[1], int(a[3])])
		RenderingServer.render_loop_enabled = false
		w.free()
	get_tree().quit()
