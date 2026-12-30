extends Node
## 用真正的鍵盤事件玩完一輪並截圖。執行：
## godot --path . --fixed-fps 60 res://tests/play_through.tscn -- <截圖資料夾>
var g: Node
var out: String = "/tmp/shots"


func key(k: Key, down: bool) -> void:
	var e: InputEventKey = InputEventKey.new()
	e.physical_keycode = k
	e.keycode = k
	e.pressed = down
	Input.parse_input_event(e)


func tap(k: Key) -> void:
	key(k, true)
	await get_tree().process_frame
	await get_tree().process_frame
	key(k, false)


func click(c: Control) -> void:
	var at: Vector2 = c.get_global_transform_with_canvas() * (c.size / 2.0)
	at = get_viewport().get_screen_transform() * at
	for d: bool in [true, false]:
		var e: InputEventMouseButton = InputEventMouseButton.new()
		e.button_index = MOUSE_BUTTON_LEFT
		e.position = at
		e.global_position = at
		e.pressed = d
		Input.parse_input_event(e)
		await get_tree().process_frame
		await get_tree().process_frame


func find(text: String) -> Button:
	for b: Node in g.ui.root.find_children("*", "Button", true, false):
		if (b as Button).text.begins_with(text) and (b as Button).is_visible_in_tree():
			return b
	push_error("找不到按鈕 " + text)
	return null


func shot(n: String) -> void:
	RenderingServer.render_loop_enabled = true
	for i: int in 5:
		await get_tree().process_frame
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png("%s/%s.png" % [out, n])
	RenderingServer.render_loop_enabled = false  # 平時不繪圖以節省時間，必須搭配 --fixed-fps 60


func wait(t: float) -> void:
	await get_tree().create_timer(t).timeout


func _ready() -> void:
	Settings.values["forge_taught"] = 9      # 測試直接操作，不看教學
	if OS.get_cmdline_user_args().size() > 0:
		out = OS.get_cmdline_user_args()[0]
	g = load("res://forge/forge_scene.tscn").instantiate()
	add_child(g)
	RenderingServer.render_loop_enabled = false
	await wait(1.0)
	await shot("0_title")
	await click(g.ui.root.find_child("Pick_sword", true, false))
	await wait(1.2)
	await shot("1_smelt")
	await click(find("封爐冶煉"))
	await wait(2.2)
	await click(find("開始鍛打"))
	await wait(0.3)
	var first: bool = true
	while g.s.step == ForgeSession.Step.FORGE:
		key(KEY_SPACE, true)
		while g.s.temp < 1090.0:
			if g.s.furnace > 1240.0: key(KEY_SPACE, false)
			elif g.s.furnace < 1200.0: key(KEY_SPACE, true)
			await get_tree().process_frame
		if first: await shot("2_heat")
		key(KEY_SPACE, false)
		await get_tree().process_frame
		await tap(KEY_E)
		while g.s.step == ForgeSession.Step.FORGE and g.s.temp > 880.0:
			var next: float = (g.s.last_beat + 1) * 0.9
			while g.s.beat_clock < next - 0.01: await get_tree().process_frame
			await tap(KEY_SPACE)
			if g.s.scores.size() in [4, 11]: await shot("3_strike_%d" % g.s.scores.size())
		if g.s.step == ForgeSession.Step.FORGE:
			await tap(KEY_E)
		first = false
	await wait(1.6)
	await shot("4_normalize")
	await tap(KEY_SPACE)
	await wait(3.0)
	await tap(KEY_E)
	key(KEY_SPACE, true)
	while g.s.temp < 785.0:
		if g.s.furnace > 1000.0: key(KEY_SPACE, false)
		elif g.s.furnace < 940.0: key(KEY_SPACE, true)
		await get_tree().process_frame
	key(KEY_SPACE, false)
	await tap(KEY_M)
	await shot("5_quench")
	await tap(KEY_E)
	await wait(0.95)
	await shot("5b_splash")
	await wait(3.0)
	key(KEY_SPACE, true)
	while g.s.temper_now < 253.0: await get_tree().process_frame
	key(KEY_SPACE, false)
	await wait(0.8)
	await shot("6_temper")
	await tap(KEY_E)
	await wait(1.8)
	var n: int = 0
	while g.s.step == ForgeSession.Step.GRIND:
		var e: float = g.s.grind_angle + g.s.grind_vel * 0.15 - 20.0
		key(KEY_A, e > 1.0)
		key(KEY_D, e < -1.0)
		await get_tree().process_frame
		n += 1
		if n == 25: await shot("7_grind")
	key(KEY_A, false)
	key(KEY_D, false)
	await wait(1.6)
	await shot("8_result")
	print("結果 ", g.s.result, " 診斷 ", ForgeReport.diagnose(g.s)["title"], " heats=", g.s.heats, " crack=", g.s.cracked)
	await click(find("用剩下的鋼錠"))
	await wait(1.0)
	print("第二把：step=", g.s.step, " 剩餘=", g.spare_ingots, " 進度=", g.s.progress, " 純度=", g.s.purity)
	await tap(KEY_ESCAPE)
	await wait(0.4)
	await shot("9_settings")
	await tap(KEY_ESCAPE)
	key(KEY_SPACE, true)
	Engine.time_scale = 5.0
	while g.s.step != ForgeSession.Step.SCRAP: await get_tree().process_frame
	Engine.time_scale = 1.0
	key(KEY_SPACE, false)
	await wait(0.5)
	await shot("10_scrap")
	print("燒毀測試通過")
	get_tree().quit()
