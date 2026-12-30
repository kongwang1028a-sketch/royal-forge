extends Node
## 新功能畫面檢視：-- 輸出資料夾。需 --fixed-fps 60
var m: Main
var out: String

func shot(n: String) -> void:
	RenderingServer.render_loop_enabled = true

	for i: int in 3: await get_tree().process_frame
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png("%s/%s.png" % [out, n])
	RenderingServer.render_loop_enabled = false      # 需搭配 --fixed-fps 60

func frames(n: int) -> void:
	for i: int in n: await get_tree().process_frame

func enter(id: String, spawn: String) -> void:
	m.go(id, spawn, true)
	for i: int in 200:
		await get_tree().process_frame
		if m.hud.dialog.visible: m.hud.press_advance()

func give(recipe: String, q: float) -> Dictionary:
	return Game.add_weapon(recipe, {"carbon": 0.7, "purity": 0.9, "hrc": 57.0, "tough": 55.0, "sharp": 82.0, "quality": q, "grade": ForgeMath.grade_of(q), "price": 150})

func hold(on: bool) -> void:
	var e: InputEventAction = InputEventAction.new()
	e.action = "heavy"
	e.pressed = on
	Input.parse_input_event(e)

func _ready() -> void:
	out = OS.get_cmdline_user_args()[0]
	if not Settings.touch:
		Settings.values["quality"] = "high"
		Settings._apply()
	m = Main.new()
	add_child(m)
	RenderingServer.render_loop_enabled = false
	await frames(20); await shot("01標題")
	Game.new_game()
	for e: Dictionary in Story.data["events"]: Game.st["flags"]["ev_" + String(e["id"])] = 1
	Game.st["day"] = 6
	Game.st["minutes"] = 640.0
	Game.st["flags"]["beat_golem"] = 1
	Game.st["flags"]["forged_any"] = 1
	Game.st["flags"]["sold_any"] = 1
	Game.st["fame"] = 40
	for k: String in ["moss", "wolf_fang", "ember_stone", "slime_gel"]: Game.st["items"][k] = 5
	for k: String in ["sword", "dagger", "axe"]: Game.st["display"].append(give(k, 88.0)["uid"])
	var arms: Dictionary = {}
	for k: String in Game.weapons: arms[k] = give(k, 93.0)
	Game.st["equipped"] = arms["sword"]["uid"]
	arms["sword"]["infuse"] = "ember_stone"
	arms["dagger"]["infuse"] = "moss"
	arms["axe"]["infuse"] = "ice_crystal"
	await enter("town", "center")
	m.stage.player.position = Vector3(9.4, 0, -4.0); await frames(30); await shot("02懸賞板與小地圖")
	m.plus.board_menu(); await frames(4); await shot("03懸賞選單"); m.menu.close()
	await enter("shop", "door")
	m.counter_menu(); await frames(4); await shot("04櫃檯")
	m.plus.serve()
	var got: Dictionary = {}
	for i: int in 3000:
		await get_tree().process_frame
		if not m.busy: break
		if m.hud.d_choices.get_child_count() > 0:
			if not got.has(m.hud.d_choices.get_child_count()):
				got[m.hud.d_choices.get_child_count()] = true
				await frames(40); await shot("05選項%d" % m.hud.d_choices.get_child_count())
			(m.hud.d_choices.get_child(0) as Button).pressed.emit()
			await frames(3)
		elif m.hud.dialog.visible:
			if not got.has(m.hud.d_name.text) and got.size() < 4:
				got[m.hud.d_name.text] = true

				RenderingServer.render_loop_enabled = true      # 頭像需要真的繪製
				m.hud._face(m.hud.d_name.text, m.stage.people["guest"]._d if m.stage.people.has("guest") else {})
				await frames(40); await shot("06客人_" + m.hud.d_name.text)
			m.hud.press_advance()
	m.plus.infuse_pick(arms["spear"]); await frames(4); await shot("07鑲嵌"); m.menu.on_close = Callable(); m.menu.close()
	m.plus.feats_menu(Callable()); await frames(4); await shot("08成就"); m.menu.on_close = Callable(); m.menu.close()
	m.plus.features_menu(Callable()); await frames(4); await shot("09功能開關"); m.menu.on_close = Callable(); m.menu.close()
	for r: String in Game.weapons:
		Game.st["equipped"] = arms[r]["uid"]
		Game.st["slain"] = {}
		await enter("field", "gate")
		var e: Enemy = null
		for x: Enemy in m.stage.enemies:
			if x.id == "slime": e = x
			x.position = Vector3(26, 0, 18)
		e.position = Vector3(0, 0, 8)
		e.max_hp = 900.0; e.hp = 900.0
		var p: Player = m.stage.player
		p.position = Vector3(2.6 if r != "dagger" else 3.2, 0, 8.6)
		p.mercy = 99.0
		m.stage._cam(1.0)

		hold(true)
		await frames(75)
		if r == "sword": await shot("10蓄滿")
		hold(false)
		for i: int in 60:
			await get_tree().process_frame
			if p.state == "skill" and p.time > {"sword": 0.17, "dagger": 0.16, "spear": 0.15, "axe": 0.24, "pickaxe": 0.12}[r]: break
		await shot("11技_" + r)
	# 看破
	var s: Enemy = m.stage.enemies.filter(func(x: Enemy) -> bool: return x.id == "slime")[0]
	await frames(60)
	m.stage.player.mercy = 0.0
	m.stage.player._go("roll"); m.stage.player.time = 0.09

	m.stage.player.take(5, s.position); await frames(3); await shot("12看破")
	await frames(60); s.interrupt(); await frames(4)
	m.stage.player_hit(9.0, 360.0, 1.0, true); await frames(3); await shot("13處決")
	# 菁英
	for d: int in range(3, 20):
		Game.st["day"] = d
		if int(Plus.elite_pick("field", 11, false)[0]) >= 4: break
	Game.st["slain"] = {}
	await enter("field", "gate")
	for x: Enemy in m.stage.enemies:
		if x.elite != "":
			m.stage.player.position = m.stage.resolve(x.position + Vector3(2.8, 0, 2.6), 0.4)
			m.stage.player.mercy = 99.0
	await frames(90); await shot("14菁英")
	m.plus.before = {"hp": 100, "potions": 3, "best": 0}
	await enter("trial", "door")
	m.stage.trial.cleared.connect(m.plus.blessing)
	await frames(60); await shot("15試煉")
	for x: Enemy in m.stage.enemies: x.take(99999, Vector3.ZERO, true)
	await frames(100); await shot("16祝福")
	get_tree().quit()
