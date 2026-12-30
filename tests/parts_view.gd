extends Node
## 頭目部位檢視：-- 輸出資料夾。需 --fixed-fps 60
func _ready() -> void:
	var out: String = OS.get_cmdline_user_args()[0]
	if not Settings.touch: Settings.values["quality"] = "high"
	Settings._apply()
	RenderingServer.render_loop_enabled = false      # 需搭配 --fixed-fps 60
	var m: Main = Main.new()
	add_child(m)
	for i: int in 5: await get_tree().process_frame
	Game.new_game()
	for e: Dictionary in Story.data["events"]: Game.st["flags"]["ev_" + String(e["id"])] = 1
	Game.st["equipped"] = Game.add_weapon("sword", {"carbon": 0.7, "purity": 0.9, "hrc": 57.0, "tough": 60.0, "sharp": 90.0, "quality": 93.0, "grade": "S", "price": 150})["uid"]
	for id: String in ["golem", "treant", "beast", "blackknight", "king"]:
		m.go(id, Game.load_json("stages")[id]["spawns"].keys()[0], true)
		for i: int in 60: await get_tree().process_frame
		var b: Enemy = m.stage.boss
		m.stage.player.mercy = 99.0
		b.wake()
		m.stage.reveal = 0.0
		for step: int in 2:
			b.position = Vector3(0, 0, -2)
			b.yaw = 0.35 if step == 0 else 2.6
			b.rotation.y = b.yaw
			b._go("stagger")
			m.stage.player.position = b.position + Vector3(sin(b.yaw + 0.9), 0, cos(b.yaw + 0.9)) * (b.radius + 1.2) if step == 0 else b.position + Vector3(0.8, 0, b.radius + 1.6)
			for i: int in 40:
				b.time = 0.0
				await get_tree().process_frame
			if step == 1:
				for i: int in b.limbs.size():
					if not b.limbs[i]["broken"] and i != 1: b._break(i)
				for i: int in 22:
					b.time = 0.0
					await get_tree().process_frame
			RenderingServer.render_loop_enabled = true
			for i: int in 3: await get_tree().process_frame
			await RenderingServer.frame_post_draw
			get_viewport().get_texture().get_image().save_png("%s/%s_%d.png" % [out, id, step])
			RenderingServer.render_loop_enabled = false
	get_tree().quit()
