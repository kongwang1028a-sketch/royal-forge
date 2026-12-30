extends Node
## 新手測試：只照著教學提示操作，應該能打出一把不錯的武器。-- [截圖資料夾]。需 --fixed-fps 60
var out: String = ""
var f: Node3D
var shots: Dictionary = {}


func snap(n: String) -> void:
	if out == "" or shots.has(n):
		return
	shots[n] = true
	RenderingServer.render_loop_enabled = true
	for i: int in 3: await get_tree().process_frame
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png("%s/%02d_%s.png" % [out, shots.size(), n])
	RenderingServer.render_loop_enabled = false


func _ready() -> void:
	if OS.get_cmdline_user_args().size() > 0:
		out = OS.get_cmdline_user_args()[0]
		RenderingServer.render_loop_enabled = false      # 需搭配 --fixed-fps 60
	var bad: int = 0
	for id: String in ["dagger", "sword", "axe"]:
		Settings.values["forge_taught"] = 0
		f = load("res://forge/forge_scene.tscn").instantiate()
		f.ctx = {"recipe": id, "carbon": {"dagger": 0.85, "sword": 0.7, "axe": 0.6}[id], "purity": 0.8, "thermo": false, "bellows": false, "anvil": false, "tired": false}
		add_child(f)
		await get_tree().process_frame
		var cards: int = 0
		var struck: int = -1
		var t: int = 0
		while f.s.step != ForgeSession.Step.DONE and f.s.step != ForgeSession.Step.SCRAP and t < 60 * 240:
			t += 1
			var c: ForgeCoach = f.coach
			if c.holding():
				Input.action_release("forge_main")
				if id == "dagger": await snap("card_" + str(cards))
				cards += 1
				c.close_card()
				await get_tree().process_frame
				continue
			if id == "dagger" and c.tip_box.visible and t % 25 == 0: await snap("tip_" + c.phase(f.s, f.busy) + "_" + c.target)
			if c.target == "hold": Input.action_press("forge_main")
			else: Input.action_release("forge_main")
			if c.target == "strike":
				var k: int = roundi(f.s.beat_clock / 0.9)
				if k > f.s.last_beat and k > 0 and absf(f.s.beat_clock - k * 0.9 - 0.05) < 0.02: f._strike()
			elif c.target in ["toggle", "normalize", "to_quench", "magnet", "quench", "temper_done"]:
				var b: Button = f.ui.find_button(c.target)
				if b == null:
					printerr("找不到按鈕 ", c.target)
					bad += 1
				else: b.pressed.emit()
			if f.s.step == ForgeSession.Step.GRIND:
				var e: float = f.s.grind_angle + f.s.grind_vel * 0.15 - 20.0
				Input.action_release("move_left"); Input.action_release("move_right")
				if absf(e) > 1.5: Input.action_press("move_left" if e > 0 else "move_right")
			await get_tree().process_frame
		Input.action_release("move_left"); Input.action_release("move_right"); Input.action_release("forge_main")
		await get_tree().create_timer(1.5).timeout
		if id == "dagger": await snap("result")
		var good: bool = f.s.step == ForgeSession.Step.DONE and cards == 7 and f.s.result["grade"] in ["S", "A"]
		print(id, "　說明 ", cards, " 張　", t / 60, " 秒　", f.s.result.get("grade", "報廢"), " ", f.s.result.get("quality", 0), "" if good else "　失敗")
		bad += 0 if good else 1
		f.queue_free()
		await get_tree().process_frame
	print("教學測試", "通過" if bad == 0 else "失敗")
	get_tree().quit(bad)
