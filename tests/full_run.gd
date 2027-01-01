extends Node
## 自動玩家：從新遊戲玩到結局。透過真正的按鍵、選單與互動點操作。
## godot --headless --fixed-fps 60 --path . res://tests/full_run.tscn [-- 截圖資料夾]
## 有截圖資料夾時改用 xvfb-run 執行（不加 --headless）。

var m: Main
var out: String = ""
var deaths: int = 0
var shots_done: Dictionary = {}
var t0: float = 0.0
var skill: float = 0.93       # 閃避成功率


func log_(s: String) -> void:
	print("%4ds [第%d天 %s %dG 命%d 疲%d 飽%d] %s" % [Time.get_ticks_msec() / 1000, int(Game.st["day"]), Game.clock_text(), int(Game.st["gold"]), int(Game.st["hp"]), int(Game.st["fatigue"]), int(Game.st["food"]), s])


func frame() -> void:
	await get_tree().process_frame


func wait(t: float) -> void:
	await get_tree().create_timer(t).timeout


func shot(n: String) -> void:
	if out == "" or shots_done.has(n):
		return
	shots_done[n] = true
	RenderingServer.render_loop_enabled = true
	for i: int in 4:
		await frame()
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png("%s/%s.png" % [out, n])
	RenderingServer.render_loop_enabled = false  # 平時不繪圖以節省時間，必須搭配 --fixed-fps 60


## 等到可以操作：自動按完對話、選第一個選項
func ready_() -> void:
	var guard: int = 0
	while true:
		guard += 1
		assert(guard < 60000)
		if m.hud.dialog.visible:
			if m.hud.d_choices.get_child_count() > 0:
				(m.hud.d_choices.get_child(0) as Button).pressed.emit()
				await frame()
			else:
				if m.hud.d_text.visible_ratio >= 1.0 and randf() < 0.3:
					await shot("對話_" + String(Game.st["stage"]))
				m.hud.press_advance()
		elif not m.busy and m.stage and m.stage.is_inside_tree() and m.forge == null and not m.stage.player.dead:
			for i: int in 3:
				await frame()
			if not m.busy and not m.hud.dialog.visible:
				return
		await frame()


func travel(id: String, spawn: String) -> void:
	m.go(id, spawn)
	await frame()
	while Game.st["stage"] != id or m.stage == null or m.stage.id != id: await frame()
	await ready_()


func item(t: String, extra: String = "") -> Dictionary:
	for it: Dictionary in m.stage.items:
		if it["t"] == t and (extra == "" or it.get("to", it.get("id", "")) == extra) and not it.get("off", false):
			return it
	return {}


## 走到互動點旁邊並按互動
func use(t: String, extra: String = "") -> void:
	await ready_()
	var it: Dictionary = item(t, extra)
	if it.is_empty():
		push_error("找不到互動點 %s %s（%s）" % [t, extra, Game.st["stage"]])
		return
	var ok: bool = false
	for a: int in 16:   # 站得到的位置才算數，藉此檢查互動點沒有被擋住
		var p: Vector3 = m.stage.resolve(it["pos"] + Vector3(cos(a * TAU / 16.0), 0, sin(a * TAU / 16.0)) * 1.0, 0.38)
		m.stage.player.position = p
		if m.stage.near_item() == it:
			ok = true
			break
	if not ok:
		push_error("互動點站不到：%s %s（%s）" % [t, extra, Game.st["stage"]])
	Input.action_press("interact")
	var e: InputEventAction = InputEventAction.new()
	e.action = "interact"
	e.pressed = true
	Input.parse_input_event(e)
	await frame()
	await frame()
	Input.action_release("interact")
	e = InputEventAction.new()
	e.action = "interact"
	Input.parse_input_event(e)
	await frame()


func pick(text: String) -> bool:
	await frame()
	for b: Node in m.menu.list.get_children():
		if b is Button and (b as Button).text.begins_with(text) and not (b as Button).disabled:
			(b as Button).pressed.emit()
			await frame()
			return true
	return false


func close() -> void:
	for i: int in 5:
		if m.menu.is_open:
			m.menu.close()
			await frame()
	await ready_()


# ---- 鍛造 ----
func craft(recipe: String, want: float, target_hrc: float) -> Dictionary:
	await ready_()
	var best: int = -1
	for i: int in (Game.st["ingots"] as Array).size():
		var g: Dictionary = Game.st["ingots"][i]
		if (g["name"] == "核心鋼錠") != (want < 0.0):
			continue
		if best < 0 or absf(float(g["carbon"]) - absf(want)) < absf(float(Game.st["ingots"][best]["carbon"]) - absf(want)):
			best = i
	if best < 0:
		return {}
	var n: int = (Game.st["weapons"] as Array).size()
	await use("anvil" if m.stage.id == "shop" else "camp")
	if m.stage.id != "shop":
		await pick("鍛造與維修")
	await shot("鐵砧選單")
	m.recipe_menu(best)
	await frame()
	await pick(Game.weapons[recipe]["name"])
	while m.forge == null:
		await frame()
	await frame()
	var f: Node = m.forge
	var s: ForgeSession = f.s
	await wait(0.6)
	while s.step == ForgeSession.Step.FORGE:
		while s.temp < 1090.0:
			if s.furnace > 1240.0: Input.action_release("forge_main")
			else: Input.action_press("forge_main")
			await frame()
		Input.action_release("forge_main")
		f._toggle()
		await frame()
		while s.step == ForgeSession.Step.FORGE and s.temp > 880.0:
			var at: float = (s.last_beat + 1) * 0.9 + randfn(0.0, 0.05)
			while s.beat_clock < at: await frame()
			f._strike()
			if recipe != "sword" and s.scores.size() == 8: await shot("鍛造_" + recipe)
		if s.step == ForgeSession.Step.FORGE: f._toggle()
	await wait(1.4)
	f._normalize_once()
	await wait(3.0)
	f.begin_quench()
	while s.temp < ForgeMath.critical_temp(s.carbon) + 42.0:
		if s.furnace > 1000.0: Input.action_release("forge_main")
		elif s.furnace < 940.0: Input.action_press("forge_main")
		await frame()
	Input.action_release("forge_main")
	f._quench()
	while s.step == ForgeSession.Step.QUENCH: await frame()
	while s.step == ForgeSession.Step.TEMPER and f.busy: await frame()
	if s.step == ForgeSession.Step.TEMPER:
		var full: float = 15.0 + 0.95 * (minf(66, 16 + 60 * sqrt(s.carbon)) - 15.0)
		var tt: float = 150.0 + maxf(0.0, full - target_hrc) / (0.95 * 0.068)
		while s.temper_now < tt - s.temper_rate * s.temper_rate / 180.0:
			Input.action_press("forge_main")
			await frame()
		Input.action_release("forge_main")
		await wait(0.7)
		f._on_action("temper_done")
		while s.step == ForgeSession.Step.GRIND:
			var e: float = s.grind_angle + s.grind_vel * 0.15 - 20.0
			if e > 1.0: Input.action_press("move_left")
			else: Input.action_release("move_left")
			if e < -1.0: Input.action_press("move_right")
			else: Input.action_release("move_right")
			await frame()
		Input.action_release("move_left")
		Input.action_release("move_right")
	await wait(1.2)
	await shot("成品_" + recipe)
	f._on_action("finish_story")
	await ready_()
	if (Game.st["weapons"] as Array).size() > n:
		var w: Dictionary = (Game.st["weapons"] as Array)[-1]
		log_("打出%s：硬%.1f 韌%.1f 利%.1f 品質%.1f" % [Game.weapon_name(w), w["hrc"], w["toughness"], w["sharpness"], w["quality"]])
		return w
	log_("鍛造失敗，報廢")
	return {}


func equip(w: Dictionary) -> void:
	Game.st["equipped"] = w["uid"]
	(Game.st["display"] as Array).erase(w["uid"])
	m.stage_refresh()


# ---- 戰鬥 ----
func steer(d: Vector3) -> void:
	for a: Array in [["move_left", -d.x], ["move_right", d.x], ["move_up", -d.z], ["move_down", d.z]]:
		if float(a[1]) > 0.05: Input.action_press(a[0], minf(1.0, a[1]))
		else: Input.action_release(a[0])


## 打到指定目標全倒，或自己倒下為止。回傳是否存活
func fight(limit: float, only_awake: bool = false) -> bool:
	var st: Stage = m.stage
	var p: Player = st.player
	var time: float = 0.0
	var dodge: Dictionary = {}
	var side: float = 1.0
	var hp0: float = p.hp
	while time < limit:
		if not is_instance_valid(st) or m.stage != st:
			return true
		if p.hp < hp0 - 1.0 and OS.has_environment("HITS"):
			var who: Array = st.enemies.filter(func(x: Enemy) -> bool: return is_instance_valid(x) and x.state in ["active", "rec", "wind"]).map(func(x: Enemy) -> String: return "%s:%s@%.1f" % [x.id, x.state, x.flat_to(p.position).length()])
			print("   -%d %s 玩家=%s 體力%d" % [hp0 - p.hp, who, p.state, p.stamina])
		hp0 = p.hp
		if not is_instance_valid(st) or m.stage != st:
			break
		time += 1.0 / 60.0
		if p.dead:
			break
		if m.busy or m.hud.dialog.visible:
			steer(Vector3.ZERO)
			await ready_()
			continue
		var e: Enemy = st.nearest_enemy(p.position, 60.0, only_awake)
		if e == null:
			break
		if p.hp < p.max_hp * 0.45 and int(Game.st["potions"]) > 0 and e.state != "wind" and e.state != "active":
			p.press("potion")
		# 閃避：任何正在前搖、快要命中的敵人
		var threat: bool = false
		for x: Enemy in st.enemies:
			if is_instance_valid(x) and x.state == "wind" and x.time > float(x.atk["wind"]) / 60.0 - 0.13:
				var key: String = "%d_%f" % [x.get_instance_id(), snappedf(st.get_tree().get_frame() / 60.0, 1.2)]
				if not dodge.has(key):
					dodge[key] = randf() < skill
				var near: float = x.flat_to(p.position).length()
				if dodge[key] and near < maxf(float(x.atk["size"]), float(x.atk["range"]) if float(x.atk["range"]) < 50 else 5.0) + x.radius + 1.0:
					threat = true
		for sh: Dictionary in st.shots:
			if not sh["f"]:
				var n: Vector3 = (sh["n"] as Node3D).position
				if Vector2(n.x - p.position.x, n.z - p.position.z).length() < 1.7 and randf() < 0.3 * skill:
					threat = true
		var d: Vector3 = p.flat_to(e.position)
		var gap: float = d.length() - e.radius
		var reach: float = float(p.w_cfg()["reach"]) - 0.25
		if threat and p.stamina > 0.0:
			side = -side if randf() < 0.3 else side
			steer(d.normalized().rotated(Vector3.UP, side * 1.9))
			await frame()
			p.press("roll")
		elif gap > reach:
			steer(d.normalized())
		else:
			steer(Vector3.ZERO)
			if p.stamina > 45.0 and p.state == "free" and e.state != "wind":
				p.press("heavy" if e.boss and e.phase2 and e.state in ["rec", "stagger"] else "light")
			elif p.stamina > 30.0 and p.state == "attack" and e.state in ["rec", "stagger", "chase"]:
				p.press("light")
			elif e.state == "wind":
				steer(-d.normalized() * 0.5)
		if e.state == "wind" and e.time > float(e.atk["wind"]) / 60.0 * 0.62 and e.flat_to(p.position).length() < 7.0 and time > 4.0:
			await shot("戰鬥_" + st.id)
		await frame()
	steer(Vector3.ZERO)
	if p.dead:
		deaths += 1
		log_("倒下（%s，敵人剩 %s）" % [st.id, "無" if st.boss == null or not is_instance_valid(st.boss) else str(int(st.boss.hp))])
		while m.stage == st:
			await frame()
		await ready_()
		return false
	return true


func boss_run(gate_stage: String, arena: String) -> void:
	for tries: int in 12:
		await ready_()
		if Game.st["stage"] != gate_stage:
			await travel(gate_stage, "north")
			await ready_()
		await use("bossgate", arena)
		await pick("進去")
		while Game.st["stage"] != arena:
			await frame()
		await ready_()
		var w: Dictionary = Game.equipped()
		log_("挑戰%s，裝備%s 耐久%d" % [Game.enemies[arena]["name"], Game.weapon_name(w), int(w["durability"])])
		var a: float = Time.get_ticks_msec()
		var f0: int = Engine.get_process_frames()
		if await fight(420.0):
			await wait(3.0)
			await ready_()
			if Game.has("beat_" + arena):
				log_("打倒%s，用時 %.0f 秒，耐久剩 %d" % [Game.enemies[arena]["name"], (Engine.get_process_frames() - f0) / 60.0, int(w["durability"])])
				return
		for x: Dictionary in Game.st["weapons"]:
			if int(x["durability"]) < 40 and int(Game.st["gold"]) >= Game.repair_cost(x):
				Game.repair(x["uid"])
	push_error("打不過 " + arena)
	get_tree().quit(1)


func mine_all() -> void:
	for it: Dictionary in m.stage.items.duplicate():
		if it["t"] == "mine" and not it.get("off", false) and not Game.too_tired():
			await fight(25.0, true)
			if m.stage.player.dead or not is_instance_valid(it.get("node")):
				return
			await ready_()
			m.stage.player.position = m.stage.resolve(it["pos"] + Vector3(0, 0, 1.4), 0.38)
			await frame()
			m.interact(it)
			await frame()


func sleep_() -> void:
	await use("bed" if m.stage.id == "shop" else "camp")
	await pick("睡覺" if m.stage.id == "shop" else "睡到早上")
	await wait(1.2)
	await ready_()


func smelt(coal: int) -> void:
	await use("smelter")
	if m.menu.is_open:
		if Game.count("charcoal") >= coal:
			m.smelt_setup("rich_ore" if Game.count("rich_ore") >= 4 else "iron_ore", coal, 0.55)
			await frame()
			await shot("冶煉選單")
			await pick("封爐冶煉")
		await close()


func shop_day() -> void:
	for w: Dictionary in Game.st["weapons"]:
		if w["uid"] != Game.st["equipped"] and not w["uid"] in Game.st["display"] and not w.has("hero") and not w.has("keep"):
			Game.toggle_display(w["uid"])
	if (Game.st["display"] as Array).size() > 0:
		await use("counter")
		await pick("開店")
		await close()


func town_visit() -> void:
	await use("exit", "town")
	while Game.st["stage"] != "town": await frame()
	await ready_()
	await shot("王都")
	for id: String in ["kai", "ada", "noa"]:
		if item("npc", id).is_empty():
			continue
		await use("npc", id)
		for i: int in 200:
			if m.menu.is_open: break
			if m.hud.dialog.visible: m.hud.press_advance()
			await frame()
		if await pick("交貨"):
			var ok: bool = false
			for b: Node in m.menu.list.get_children():
				if b is Button and b.get_child_count() > 0 and (b.get_child(0) as Label).text == "符合" and not (b as Button).text.contains("裝備中"):
					(b as Button).pressed.emit()
					ok = true
					break
			if ok:
				await ready_()
				log_("交貨給%s，好感 %d" % [id, Game.affinity(id)])
		elif await pick("詢問訂單"):
			while not m.menu.is_open:
				if m.hud.dialog.visible: m.hud.press_advance()
				await frame()
			await pick("接下")
		await close()
		if not item("npc", id).is_empty():
			await use("npc", id)
			for i: int in 200:
				if m.menu.is_open: break
				if m.hud.dialog.visible: m.hud.press_advance()
				await frame()
			await pick("聊天")
			await close()
	await use("merchant")
	await shot("商人")
	for id: String in ["slime_gel", "wolf_fang", "hide", "shell", "night_crystal"]:
		if Game.count(id) > 5: Game.sell(id, Game.count(id) - 5)
	while Game.count("charcoal") < 10 and int(Game.st["gold"]) > 130: Game.buy("charcoal", 4)
	while Game.count("vegetable") < 2 and int(Game.st["gold"]) > 120: Game.buy("vegetable")
	await close()
	if float(Game.st["food"]) < 45.0 and int(Game.st["gold"]) > 60:
		await use("restaurant")
		await pick("今日套餐")
		await ready_()


const HRC: Dictionary = {"sword": 54.6, "dagger": 59.0, "spear": 53.0, "axe": 51.0, "pickaxe": 51.0}
const CARB: Dictionary = {"sword": 0.7, "dagger": 0.85, "spear": 0.65, "axe": 0.6, "pickaxe": 0.6}


## 依照訂單決定今天打什麼
func work_day() -> void:
	await ready_()
	if Game.st["stage"] != "shop":
		await travel("shop", "door")
		await ready_()
	if Game.smelt_ready():
		await use("smelter")
	if Game.count("iron_ore") >= 4:
		await smelt(5 if int(Game.st["day"]) % 2 == 0 else 6)
	for k: int in 2:
		if (Game.st["ingots"] as Array).is_empty() or Game.minutes() > 1150 or float(Game.st["fatigue"]) > 70.0:
			break
		var want: String = ""
		for id: String in Game.st["orders"]:
			var o: Dictionary = Game.st["orders"][id]
			var have: bool = false
			for w: Dictionary in Game.st["weapons"]:
				have = have or w["recipe"] == o["weapon"] and Game.check_req(w, o["req"]) == (o["req"] as Dictionary).size() and w["uid"] != Game.st["equipped"]
			if not have:
				want = o["weapon"]
				break
		if want == "":
			want = ["sword", "dagger"][k]
		var hrc: float = HRC[want]
		await craft(want, CARB[want], hrc)
	await ready_()
	if Game.has("ev_fever") and not Game.has("med_done"):
		await use("npc", "mother")
		for i: int in 400:
			if m.menu.is_open: break
			if m.hud.dialog.visible: m.hud.press_advance()
			await frame()
		await shot("買藥")
		if await pick("用夜晶") or await pick("買醫生"):
			await ready_()
			log_("瑪琳吃了藥")
		else:
			await close()
	if (Game.st["orders"] as Dictionary).has("sia") and not Game.has("chapter1"):
		for w: Dictionary in Game.st["weapons"]:
			if w["recipe"] == "dagger" and float(w["hrc"]) >= 57.0:
				await use("npc", "sia")
				await pick("匕首")
				await ready_()
				break
	for id: String in Game.st["orders"]:
		for w: Dictionary in Game.st["weapons"]:
			if w["recipe"] == Game.st["orders"][id]["weapon"]:
				w["keep"] = true
	await shop_day()


## 傍晚約會：從王都門口找人
func date_night() -> void:
	await ready_()
	if Game.st["stage"] != "town":
		await travel("town", "gate")
		await ready_()
	var id: String = "kai" if item("npc", "ada").is_empty() else "ada"
	if item("npc", id).is_empty() or Game.minutes() < 1020:
		return
	await use("npc", id)
	for i: int in 400:
		if m.menu.is_open: break
		if m.hud.dialog.visible: m.hud.press_advance()
		await frame()
	if await pick("一起出門走走"):
		await ready_()
		log_("和%s約會，好感 %d，戀人「%s」" % [id, Game.affinity(id), Game.st["love"]])
	else:
		await close()


func lake_trip() -> void:
	await ready_()
	if Game.st["stage"] != "town":
		await travel("town", "gate")
		await ready_()
	await use("gate")
	await pick("鏡湖")
	while Game.st["stage"] != "lake": await frame()
	await ready_()
	await shot("鏡湖")
	var ok: bool = await fight(150.0)
	await wait(2.5)
	await ready_()
	log_("鏡湖：%s 魔物清除=%s" % ["存活" if ok else "倒下", Game.has("lake_clear")])


func field_trip(hunt: float) -> void:
	await ready_()
	if Game.st["stage"] != "town":
		await travel("town", "gate")
		await ready_()
	await use("gate")
	await pick("王都近郊")
	while Game.st["stage"] != "field": await frame()
	await ready_()
	await shot("野外")
	if not item("drop").is_empty():
		await use("drop")
		log_("撿回掉落物")
	await mine_all()
	if Game.st["stage"] == "field" and not await fight(hunt):
		return
	log_("野外結束 礦%d 炭%d 肉%d" % [Game.count("iron_ore"), Game.count("charcoal"), Game.count("raw_meat")])


func region(id: String, arena: String, w: Dictionary) -> void:
	await ready_()
	log_("進入 " + id)
	equip(w)
	await shot("區域_" + id)
	for i: int in 3:
		if await fight(150.0): break
		equip(w)
	await mine_all()
	await ready_()
	if Game.st["stage"] != id:
		await travel(id, "camp")
		await ready_()
	await use("camp")
	await shot("營地")
	await pick("聊聊天")
	await ready_()
	for x: Dictionary in Game.st["weapons"]:
		if int(x["durability"]) < Game.durability_max(x) and int(Game.st["gold"]) >= Game.repair_cost(x): Game.repair(x["uid"])
	while Game.count("raw_meat") > 0 and float(Game.st["food"]) < 70.0:
		await use("camp")
		await pick("烤肉")
		await close()
	await sleep_()
	await boss_run(id, arena)


func _ready() -> void:
	Settings.values["f_free"] = false      # 這個測試走舊的步驟式鍛造；自由工坊由 workshop_view 與 shop_flow 測
	Settings.values["forge_taught"] = 9      # 測試直接操作，不看教學
	if OS.get_cmdline_user_args().size() > 0:
		out = OS.get_cmdline_user_args()[0]
	var sd: int = int(OS.get_environment("SEED")) if OS.has_environment("SEED") else 11
	seed(sd)
	Game.rng.seed = sd
	if OS.has_environment("SKILL"):
		skill = float(OS.get_environment("SKILL"))
	Game.save_dir = "user://bot_saves"
	m = load("res://core/main.tscn").instantiate()
	add_child(m)
	if out != "":
		RenderingServer.render_loop_enabled = false
	await wait(0.6)
	await shot("標題")
	m._new_game()
	await wait(1.0)
	await ready_()
	await shot("武器店")
	log_("開場結束")
	await craft("dagger", 0.78, 59.0)
	var sw: Dictionary = await craft("sword", 0.68, 54.6)
	equip(sw)
	sw["keep"] = true
	await shop_day()
	await smelt(6)
	await town_visit()
	await sleep_or_home()
	while not Game.has("golem_open"):
		var d: int = int(Game.st["day"])
		await work_day()
		await town_visit()
		if Game.minutes() < 1080 and float(Game.st["fatigue"]) < 75.0:
			if Game.has("lake_open") and not Game.has("lake_clear"): await lake_trip()
			else: await field_trip(60.0)
		await date_night()
		await sleep_or_home()
		log_("—— 一天結束，事件 %s" % [Game.st["flags"].keys().filter(func(k: String) -> bool: return k.begins_with("ev_"))])
		if int(Game.st["day"]) > 26:
			push_error("劇情卡住")
			get_tree().quit(1)
			return
	if float(Game.equipped()["toughness"]) < 45.0:
		push_error("裝備韌性不足")
	await travel("field", "north")
	await boss_run("field", "golem")
	await travel("shop", "door")
	await ready_()
	assert(Game.has("chapter1"))
	log_("第一章結束，死亡 %d 次" % deaths)
	await sleep_or_home()
	assert(Game.has("ev_summon"))
	while not Game.has("hero_sword"):
		await craft("sword", -0.72, 55.0)
		if Game.minutes() > 1000: await sleep_or_home()
	await ready_()
	await travel("town", "shop")
	await ready_()
	assert(Game.has("ev_nobody"))
	await travel("shop", "door")
	await ready_()
	assert(Game.has("ready"))
	log_("同行者：%s（好感 %s）" % [Game.st["companion"], Game.st["affinity"]])
	Game.repair(Game.equipped()["uid"])
	await sleep_or_home()
	await travel("town", "gate")
	await use("gate")
	await pick("出發討伐魔王")
	while Game.st["stage"] != "swamp": await frame()
	await ready_()
	assert(Game.has("departed") and m.stage.companion != null)
	var hero: Dictionary = {}
	for w: Dictionary in Game.st["weapons"]:
		if w.has("hero"): hero = w
	await region("swamp", "treant", hero)
	assert(Game.has("snow_open"))
	await travel("swamp", "north")
	await use("exit", "snow")
	while Game.st["stage"] != "snow": await frame()
	await ready_()
	await use("camp")
	await pick("更換同行夥伴")
	await shot("夥伴")
	await pick("巴洛")
	await shot("兩位夥伴")
	await pick("決定")
	await wait(1.0)
	await region("snow", "beast", hero)
	await travel("snow", "north")
	await use("exit", "waste")
	while Game.st["stage"] != "waste": await frame()
	log_("同行：%s、%s" % [Game.st["companion"], Game.st["companion2"]])
	Game.st["companion"] = "mila"
	await region("waste", "blackknight", hero)
	await travel("waste", "north")
	await use("exit", "castle")
	while Game.st["stage"] != "castle": await frame()
	await ready_()
	await shot("魔王城")
	await fight(200.0)
	await ready_()
	if Game.st["stage"] != "castle": await travel("castle", "gate")
	await use("camp")
	await close()
	Game.repair(hero["uid"])
	await sleep_()
	await boss_run("castle", "king")
	await ready_()
	for i: int in 200:
		if Game.has("credits"): break
		await ready_()
		await wait(0.2)
	assert(Game.has("credits") and Game.st["stage"] == "shop")
	await shot("結局後")
	assert(not (Game.st["endings"] as Array).is_empty())
	log_("結局 %s，戀人「%s」" % [Game.st["endings"], Game.st["love"]])
	log_("全劇通關。倒下 %d 次，遊戲內 %.0f 分鐘" % [deaths, float(Game.st["play_seconds"]) / 60.0])
	await sleep_or_home()
	log_("結局後可以繼續經營")
	get_tree().quit(0)


func sleep_or_home() -> void:
	await ready_()
	if Game.st["stage"] != "shop":
		await travel("shop", "door")
		await ready_()
	if Game.count("raw_meat") > 0 and Game.count("vegetable") > 0 and float(Game.st["food"]) < 60.0:
		await use("stove")
		await pick("燉一鍋肉湯")
		await close()
	await use("bed")
	await pick("睡覺")
	await wait(1.2)
	await ready_()
