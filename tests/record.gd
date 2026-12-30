extends "res://tests/full_run.gd"
## 錄製教學影片用。每次錄一段：
## xvfb-run godot --path . --fixed-fps 30 --write-movie out.avi res://tests/record.tscn -- <段落>
## 會印出 MARK，方便剪輯與對字幕。

func mark(n: String) -> void:
	print("MARK %s %d" % [n, Engine.get_process_frames()])


## 只在需要的片段繪圖，其餘跳過以節省時間；剪輯時只取 ON 到 OFF 之間
func roll(on: bool, n: String = "") -> void:
	RenderingServer.render_loop_enabled = on
	mark("%s %s" % ["ON" if on else "OFF", n])


func _ready() -> void:
	Settings.values["forge_taught"] = 9      # 測試直接操作，不看教學
	var seg: String = OS.get_cmdline_user_args()[0]
	seed(5)
	Game.rng.seed = 5
	Game.save_dir = "user://rec_" + seg
	Settings.values["music"] = 0.6
	Settings.values["text_scale"] = 1.0
	Settings.values["quality"] = "high"
	Settings._apply()
	RenderingServer.render_loop_enabled = false
	m = load("res://core/main.tscn").instantiate()
	add_child(m)
	await wait(0.5)
	if seg != "title":
		m.title.visible = false
		m.hud.fade.color.a = 1.0
		prepare()
	await call("seg_" + seg)
	mark("end")
	get_tree().quit()


func prepare() -> void:
	Game.new_game()
	for e: Dictionary in Story.data["events"]:
		Game.st["flags"]["ev_" + String(e["id"])] = 1
	for f: String in ["ev_nobody", "ev_hero_sword", "ev_summon"]:   # 讓目標文字停在前半段
		Game.st["flags"].erase(f)
	Game.st["flags"]["forged_any"] = 1
	Game.st["flags"]["sold_any"] = 1
	Game.st["minutes"] = 560.0


func give(recipe: String, hero: bool = false) -> Dictionary:
	var w: Dictionary = Game.add_weapon(recipe, {"carbon": 0.7, "purity": 0.95, "hrc": 55.2, "tough": 53.0, "sharp": 90.0, "quality": 93.0, "grade": "S", "price": 268}, "核心鋼錠" if hero else "鋼錠")
	Game.st["equipped"] = w["uid"]
	return w


func enter(id: String, spawn: String) -> void:
	m.go(id, spawn, true)
	await frame()
	while m.stage == null or m.stage.id != id: await frame()
	mark("start")
	roll(true, id)
	while m.busy: await frame()


func walk(points: Array, run: bool = false) -> void:
	if run: Input.action_press("run")
	for q: Vector2 in points:
		var t: float = 0.0
		while t < 5.0:
			var d: Vector3 = m.stage.player.flat_to(Vector3(q.x, 0, q.y))
			if d.length() < 0.22: break
			steer(d.normalized())
			t += 1.0 / 30.0
			await frame()
	steer(Vector3.ZERO)
	Input.action_release("run")


func press_e() -> void:
	for on: bool in [true, false]:
		var e: InputEventAction = InputEventAction.new()
		e.action = "interact"
		e.pressed = on
		Input.parse_input_event(e)
		await frame()
		await frame()


func choose(text: String, look: float = 0.8) -> void:
	await wait(0.3)
	for b: Node in m.menu.list.get_children():
		if b is Button and (b as Button).text.begins_with(text) and not (b as Button).disabled:
			(b as Button).grab_focus()
			await wait(look)
			(b as Button).pressed.emit()
			return
	push_error("沒有選項 " + text)


func seg_title() -> void:
	roll(true, "title")
	await wait(4.5)
	roll(false)


func seg_forge() -> void:
	Game.st["ingots"] = [{"carbon": 0.7, "purity": 0.88, "name": "祖父留下的鋼錠"}]
	await enter("shop", "door")
	await wait(1.2)
	await walk([Vector2(0.8, -0.4), Vector2(1.75, -1.35)])
	await wait(0.4)
	mark("anvil")
	await press_e()
	await choose("祖父留下的鋼錠", 1.2)
	await choose("長劍", 1.8)
	while m.forge == null: await frame()
	var f: Node = m.forge
	var s: ForgeSession = f.s
	roll(false)
	await wait(0.3)
	roll(true, "heat")
	var n: int = 0
	var h0: int = Engine.get_process_frames()
	while s.step == ForgeSession.Step.FORGE:
		while s.temp < 1090.0:
			if s.furnace > 1260.0: Input.action_release("forge_main")
			elif s.furnace < 1220.0: Input.action_press("forge_main")
			await frame()
			if n == 0 and Engine.get_process_frames() == h0 + 135: roll(false)
			if n == 0 and s.temp > 985.0 and not RenderingServer.render_loop_enabled: roll(true, "hot")
		Input.action_release("forge_main")
		await wait(0.2)
		f._toggle()
		n += 1
		mark("strike%d" % n)
		await frame()
		while s.step == ForgeSession.Step.FORGE and s.temp > 880.0:
			if n == 2 and s.progress > 78.0 and not RenderingServer.render_loop_enabled: roll(true, "shape")
			var at: float = (s.last_beat + 1) * 0.9 + (0.1 if s.scores.size() in [3, 9] else 0.0)
			while s.beat_clock < at - 0.017: await frame()
			f._strike()
			await frame()
		if s.step == ForgeSession.Step.FORGE:
			f._toggle()
			mark("reheat%d" % n)
			await wait(0.5)
			roll(false)
	mark("shaped")
	await wait(1.6)
	mark("normalize")
	await wait(1.0)
	f._normalize_once()
	await wait(2.6)
	roll(false)
	await wait(0.8)
	f.begin_quench()
	var tests: int = 0
	while s.temp < 786.0:
		if s.furnace > 1000.0: Input.action_release("forge_main")
		elif s.furnace < 940.0: Input.action_press("forge_main")
		if tests == 0 and s.temp > 668.0 and not RenderingServer.render_loop_enabled: roll(true, "quench")
		if tests == 0 and s.temp > 690.0 or tests == 1 and s.temp > 768.0:
			tests += 1
			f._magnet()
			mark("magnet%d" % tests)
		await frame()
	Input.action_release("forge_main")
	mark("dip")
	f._quench()
	while s.step == ForgeSession.Step.QUENCH: await frame()
	while f.busy: await frame()
	mark("temper")
	await wait(0.8)
	while s.temper_now < 262.0 - s.temper_rate * s.temper_rate / 180.0:
		Input.action_press("forge_main")
		await frame()
	Input.action_release("forge_main")
	await wait(1.3)
	f._on_action("temper_done")
	mark("grind")
	var g0: int = Engine.get_process_frames()
	while s.step == ForgeSession.Step.GRIND:
		var e: float = s.grind_angle + s.grind_vel * 0.15 - 20.0
		if e > 1.0: Input.action_press("move_left")
		else: Input.action_release("move_left")
		if e < -1.0: Input.action_press("move_right")
		else: Input.action_release("move_right")
		if Engine.get_process_frames() == g0 + 190: roll(false)
		await frame()
	Input.action_release("move_left")
	Input.action_release("move_right")
	await wait(0.9)
	roll(true, "result")
	await wait(5.5)
	roll(false)


func seg_shop() -> void:
	var w: Dictionary = give("dagger")
	var s: Dictionary = give("sword")
	Game.toggle_display(w["uid"])
	Game.st["display"] = []
	await enter("shop", "door")
	await walk([Vector2(1.0, 2.6), Vector2(5.6, 2.2)])
	mark("shelf")
	await press_e()
	await choose("匕首", 1.0)
	await wait(0.8)
	m.menu.close()
	await walk([Vector2(3.5, 2.1)])
	mark("counter")
	await press_e()
	await choose("開店", 1.0)
	await wait(2.6)
	roll(false)
	Game.st["display"] = []
	Game.give_order("kai", Game.next_order("kai"))
	await enter("town", "shop")
	mark("town")
	await walk([Vector2(1, -2.3), Vector2(11.6, -2.0)], true)
	mark("kai")
	await press_e()
	await wait(1.0)
	await choose("交貨", 1.4)
	await choose("長劍", 1.8)
	while not m.hud.dialog.visible: await frame()
	mark("deliver")
	await wait(2.2)
	m.hud.press_advance()
	await wait(2.0)
	roll(false)


func seg_field() -> void:
	give("sword")
	Game.st["orders"] = {}
	await enter("field", "gate")
	roll(false)
	for e: Enemy in m.stage.enemies:
		if e.id == "wolf" and e.index != 7 or e.id == "slime" and e.index != 1: e.position = Vector3(26, 0, -18)
	var sp: Player = m.stage.player
	sp.position = Vector3(-17.5, 0, -8.6)
	m.stage._cam(1.0)
	await wait(2.5)
	roll(true, "mine")
	await walk([Vector2(-14.0, -9.3)])
	mark("mine")
	await wait(0.4)
	await press_e()
	await wait(1.6)
	mark("slime")
	await fight(4.5)
	roll(false)
	for e: Enemy in m.stage.enemies:
		if is_instance_valid(e) and not e.dead and e.id == "wolf" and e.index == 7:
			e.position = m.stage.resolve(sp.position + Vector3(7, 0, 1), 0.6)
			e.home = e.position
			e.wake()
	await fight(0.6)
	roll(true, "wolf")
	await fight(5.0)
	roll(false)


func seg_golem() -> void:
	Game.st["flags"]["golem_open"] = 1
	Game.st["day"] = 6
	give("sword")
	await enter("golem", "door")
	m.stage.boss.hp = 455.0
	await fight(5.5)
	roll(false)
	await fight(2.0)
	m.stage.boss.hp = minf(m.stage.boss.hp, 90.0)
	roll(true, "kill")
	await fight(9.0)
	await wait(2.4)
	roll(false)


func trip(id: String, comp: String, at: Vector2, hour: float, secs: float) -> void:
	Game.st["minutes"] = hour
	Game.st["companion"] = comp
	Game.st["max_hp"] = 145.0
	Game.st["hp"] = 145.0
	await enter(id, "")
	roll(false)
	m.stage.player.position = m.stage.resolve(Vector3(at.x, 0, at.y), 0.4)
	m.stage.companion.position = m.stage.resolve(m.stage.player.position + Vector3(-1.4, 0, 0.8), 0.4)
	m.stage.companion.skill_cd = 1.6
	m.stage._cam(1.0)
	await fight(1.0)
	roll(true, id)
	await fight(secs)
	roll(false)


func seg_trip() -> void:
	give("sword", true)
	Game.st["flags"]["departed"] = 1
	Game.st["party"] = ["kai", "baro", "mila"]
	await trip("swamp", "ada", Vector2(-4, 4), 600, 2.6)
	await trip("snow", "baro", Vector2(-3, -6), 700, 2.6)
	await trip("waste", "noa", Vector2(4, -1), 1090, 2.6)
	await trip("king", "kai", Vector2(0, 4), 1100, 4.2)


## 手機操作與畫質切換。執行時要設 FORGE_TOUCH=2
func seg_phone() -> void:
	give("sword")
	Game.st["orders"] = {}
	Settings.values["quality"] = "high"
	Settings.touch = true
	Settings._apply()
	await enter("field", "gate")
	roll(false)
	for e: Enemy in m.stage.enemies:
		if e.id == "wolf" or e.id == "slime" and e.index != 1: e.position = Vector3(26, 0, -18)
	var sp: Player = m.stage.player
	sp.position = Vector3(-20.0, 0, -2.0)
	m.stage._cam(1.0)
	await wait(2.5)
	for e: Enemy in m.stage.enemies:
		if e.id == "slime" and e.index == 1:
			e.position = m.stage.resolve(Vector3(-14.5, 0, -4.5), 0.6)
			e.home = e.position
	await wait(0.2)
	roll(true, "stick")
	var o: Vector2 = Vector2(175, 555)
	await finger(o, 0, true)
	for i: int in 45:
		await slide(o + Vector2(105, -50) * minf(1.0, i / 10.0), 0)
	await finger(o, 0, false)
	await wait(0.2)
	var v: Vector2 = m.pad.pad.size
	for i: int in 4:
		await finger(v - Vector2(140, 135), 1, true)
		await wait(0.12)
		await finger(v - Vector2(140, 135), 1, false)
		await wait(0.38)
	await finger(v - Vector2(282, 226), 1, true)
	await wait(0.12)
	await finger(v - Vector2(282, 226), 1, false)
	await wait(1.0)
	mark("menu")
	m.settings_menu()
	await wait(1.6)
	mark("low")
	Settings.put("quality", "low")
	m.settings_menu()
	await wait(1.3)
	m.menu.on_close = Callable()
	m.menu.close()
	await wait(2.4)
	roll(false)


func finger(at: Vector2, i: int, down: bool) -> void:
	var e: InputEventScreenTouch = InputEventScreenTouch.new()
	e.position = get_viewport().get_screen_transform() * at
	e.index = i
	e.pressed = down
	Input.parse_input_event(e)
	await frame()


func slide(at: Vector2, i: int) -> void:
	var e: InputEventScreenDrag = InputEventScreenDrag.new()
	e.position = get_viewport().get_screen_transform() * at
	e.index = i
	Input.parse_input_event(e)
	await frame()
