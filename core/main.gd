class_name Main
extends Node
## 主流程：標題、切換地點、互動、選單、劇情演出、鍛造進出。規則都在 Game 與 Story。

var stage: Stage
var hud: Hud
var menu: ListMenu
var forge: Node3D
var title: CanvasLayer
var busy: bool = false          # 劇情或轉場中
var rebinding: String = ""
var speed_text: float = 1.0
var pad: TouchPad
var slow_t: float = 0.0
var slow_told: bool = false
var plus: PlusMenus
var tales: Tales
var feat_t: float = 0.0
var party_changed: bool = false


func _ready() -> void:
	hud = Hud.new()
	menu = ListMenu.new()
	add_child(hud)
	add_child(menu)
	pad = TouchPad.new()
	add_child(pad)
	plus = PlusMenus.new()
	plus.m = self
	add_child(plus)
	tales = Tales.new()
	tales.m = self
	add_child(tales)
	Game.collapsed.connect(_on_collapse, CONNECT_DEFERRED)
	Game.bankrupt.connect(_on_bankrupt, CONNECT_DEFERRED)
	Game.order_completed.connect(func(_a: String, _b: Dictionary, _c: Dictionary) -> void: Audio.play("coin"))
	if get_tree().current_scene == self and DisplayServer.get_name() != "headless":
		await Warmup.run(self)
	show_title()
	if OS.has_feature("web"):
		for i: int in 3: await get_tree().process_frame
		JavaScriptBridge.eval("window.forgeReady&&window.forgeReady()", true)
		if str(JavaScriptBridge.eval("new URLSearchParams(location.search).get('bench')||''", true)) == "1":
			Bench.run(self)


# ---- 標題 ----
func show_title() -> void:
	_clear()
	hud.root.visible = false
	Audio.music("town")
	Game.new_game()
	Game.st["minutes"] = 1140.0
	stage = Stage.create("town", "center")
	add_child(stage)
	stage.player.visible = false
	title = CanvasLayer.new()
	title.layer = 4
	add_child(title)
	var bg: ColorRect = ColorRect.new()
	bg.color = Color(0.04, 0.02, 0.05, 0.42)
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	bg.theme = UiKit.theme()
	title.add_child(bg)
	var v: VBoxContainer = VBoxContainer.new()
	v.add_theme_constant_override("separation", 14)
	UiKit.dock(bg, v, Control.SIZE_SHRINK_BEGIN, Control.SIZE_SHRINK_CENTER, [130, 0, 0, 0])
	v.add_child(UiKit.label("王都鍛造師", 96 if Settings.touch else 112, UiKit.INK, UiKit.serif(), true))
	v.add_child(UiKit.label("祖父留下一間武器店，和一座還溫著的爐子。", 29, UiKit.INK, null, true))
	var latest: String = Game.latest_save()
	var rows: Array = [["新遊戲", _new_game]]
	if latest != "":
		rows.push_front(["繼續", func() -> void: _load(latest)])
		rows.append(["讀取存檔", load_menu])
	rows.append(["鍛造練習", practice])
	rows.append(["設定", settings_menu])
	rows.append(["新功能", func() -> void: plus.features_menu(_focus_title)])
	var grid: GridContainer = GridContainer.new()      # 手機螢幕矮，改成兩欄
	grid.columns = 2 if Settings.touch else 1
	grid.add_theme_constant_override("h_separation", 14)
	grid.add_theme_constant_override("v_separation", 14)
	v.add_child(grid)
	for i: int in rows.size():
		var b: Button = Button.new()
		b.text = rows[i][0]
		b.custom_minimum_size = Vector2(340, 72 if Settings.touch else 58)
		b.pressed.connect(func() -> void:
			Audio.play("click")
			(rows[i][1] as Callable).call())
		grid.add_child(b)
		if i == 0:
			b.grab_focus.call_deferred()
	v.add_child(UiKit.label("本遊戲簡化了鍛造過程，請勿據此實際操作。", 20, UiKit.MUTED, null, true))


## 關閉選單後，把焦點還給標題按鈕，鍵盤和手把才能繼續操作
func _focus_title() -> void:
	if title:
		var b: Array[Node] = title.find_children("*", "Button", true, false)
		if not b.is_empty():
			(b[0] as Button).grab_focus.call_deferred()


func _clear() -> void:
	if stage:
		stage.queue_free()
		stage = null
	if forge:
		forge.queue_free()
		forge = null
	if title:
		title.queue_free()
		title = null
	menu.on_close = Callable()
	menu.close()
	hud.close_dialog()
	busy = false


func _new_game() -> void:
	Game.new_game()
	await go("shop", "anvil", true)


func _load(slot: String) -> void:
	if Game.load_from(slot):
		await go(Game.st["stage"], Game.st["spawn"], true)
	else:
		menu.open("無法讀取", "這份存檔已經損壞，也沒有可用的備份。", [])


func practice() -> void:
	_clear()
	hud.root.visible = false
	Audio.music("")
	forge = load("res://forge/workshop.tscn" if Plus.on("free") else "res://forge/forge_scene.tscn").instantiate()
	forge.back_to_menu.connect(func() -> void:
		_silence_forge()
		show_title())
	add_child(forge)


func _silence_forge() -> void:
	for n: String in Audio.LOOPS:
		(Audio._loops[n] as AudioStreamPlayer).stop()


# ---- 地點 ----
func go(id: String, spawn: String, quick: bool = false) -> void:
	busy = true
	if not quick:
		Audio.play("door", -6.0)
	await hud.fade_to(1.0, 0.25)
	if title:
		title.queue_free()
		title = null
	if stage:
		stage.queue_free()
		await get_tree().process_frame
	hud.root.visible = true
	Game.st["stage"] = id
	Game.st["spawn"] = spawn
	stage = Stage.create(id, spawn)
	stage.interact.connect(interact)
	stage.player_dead.connect(_on_dead)
	stage.boss_down.connect(_on_boss_down)
	stage.mini_down.connect(func() -> void:
		await get_tree().create_timer(1.6).timeout
		check_story())
	add_child(stage)
	var track: String = stage.data["music"]
	if track in ["boss", "king"] and stage.boss == null:
		track = "wild"
	Audio.music(track)
	hud.refresh(stage)
	hud.show_place(stage.data["name"])
	await hud.fade_to(0.0, 0.3)
	busy = false
	var k: String = {"snow": "boil", "swamp": "methane", "waste": "rust", "lake": "reflect"}.get(id, "")
	if k != "": Lore.tell(k)
	if not stage.safe and not (Game.st["stats"] as Dictionary).has("hint"):      # 第一次出城時提示新動作
		Plus.bump("hint")
		if Plus.on("skill"):
			Game.message.emit("按住重擊，發亮後放開，可以使出武器技")
		if Plus.on("counter"):
			Game.message.emit("快被打中時才翻滾，可以「看破」對手")
	await check_story()


func check_story() -> void:
	if busy or stage == null or menu.is_open or stage.player.dead:
		return
	var e: Dictionary = Story.pending(Game.st["stage"])
	if e.is_empty():
		return
	await play_event(e)
	await check_story()


func play_event(e: Dictionary) -> void:
	busy = true
	var id: String = e["id"]
	var p: Player = stage.player
	p.h.mode = "idle"
	Game.st["flags"]["ev_" + id] = int(Game.st["day"])
	var temp: Array[String] = []
	var k: int = 0
	for who: String in e.get("show", []):
		if not stage.people.has(who) and not stage.mates.any(func(c: Companion) -> bool: return c.id == who):
			var side: float = [1.7, -1.7, 0.0][k % 3]
			var h: Humanoid = stage.add_person(who, p.position + Vector3(side, 0, -1.2 if k < 2 else -2.0), false)
			h.rotation.y = atan2(p.position.x - h.position.x, p.position.z - h.position.z)
			temp.append(who)
			k += 1
	for c: Companion in stage.mates:
		c.h.mode = "idle"
	stage.focus = p.position + Vector3(0, 0, -0.8)
	if id.ends_with("_pre") and stage.boss and is_instance_valid(stage.boss):
		stage.focus = stage.boss.position + Vector3(0, 0, 3.0)
	await _lines(e["lines"])
	if e.has("contest"):
		await tales.contest()
	if e.has("ending_pick"):
		await tales.pick_ending()
	if e.has("pick_companion"):
		var best: Array[String] = Game.best_companions()
		var who: String = best[0]
		if best.size() > 1:
			await hud.say("", "敲門聲響起。會是誰呢？")
			var names: Array = best.map(func(x: String) -> String: return Story.PEOPLE[x]["name"])
			who = best[await hud.choose(names)]
		Game.st["companion"] = who
		Game.st["party"] = [who]
		var c: Humanoid = stage.add_person(who, p.position + Vector3(1.6, 0, -1.0), false)
		c.rotation.y = -PI / 3.0
		temp.append(who)
	if e.has("comp_lines"):
		var c2: String = (Game.st["party"] as Array)[0] if not (Game.st["party"] as Array).is_empty() else "kai"
		if e.has("epilogue") and not stage.people.has(c2):
			stage.add_person(c2, p.position + Vector3(-1.7, 0, -1.2), false)
			temp.append(c2)
		await _lines(e["comp_lines"][c2])
	if e.has("epilogue"):
		await tales.epilogue()
	if e.has("epilogue"):
		var rep: float = Game.reputation()
		await _lines(["|這間店至今賣出了 %d 把武器，平均品質 %.0f。%s" % [Game.st["sold"], rep, "王都的人提到好刀，就會說「去西街」。" if rep >= 80.0 else ("街坊都說，老鐵匠的孫女出師了。" if rep >= 60.0 else "雖然偶爾還是有客人回來抱怨，但他們總是會再來。")]])
	if e.has("sia_scene"):
		await _lines(Story.sia_lines())
	if e.has("after"):
		await _lines(e["after"])
	hud.close_dialog()
	stage.focus = Vector3.INF
	for who: String in temp:
		stage.remove_person(who)
	Game.st["flags"].erase("ev_" + id)
	Game.set_flag("ev_" + id)
	var dest: Array = Story.apply(e.get("do", []))
	busy = false
	if id in ["attack", "epilogue"]:
		Game.autosave()
	if not dest.is_empty():
		await go(dest[1], dest[2])
	elif id in ["treant_post", "beast_post", "knight_post"]:
		Audio.music("wild")
	stage_refresh()


func stage_refresh() -> void:
	if stage:
		stage.player.refresh_weapon()
		if not busy:
			stage.sync_mates()
		if not busy:
			stage.sync_people()


func _lines(lines: Array) -> void:
	for l: String in Story.fill(lines):
		if Settings.touch:
			l = l.replace("到鐵砧前按 E，", "走到鐵砧前，點右下角的按鈕，").replace("左鍵輕攻擊，右鍵重攻擊，空白鍵翻滾，Q 喝藥，Tab 鎖定。", "右下角是攻擊、重擊、翻滾、藥水和鎖定。搖桿推到底會奔跑。")
		var i: int = l.find("|")
		var who: String = l.substr(0, i)
		for pid: String in stage.people:
			(stage.people[pid] as Humanoid).mode = "talk" if Story.PEOPLE[pid]["name"] == who else "idle"
		stage.player.h.mode = "talk" if who == "莉恩" else "idle"
		stage.player.h.calm = who == "莉恩" and Story.heavy(l.substr(i + 1))
		await hud.say(who, l.substr(i + 1))


func talk_lines(lines: Array, at: Vector3 = Vector3.INF) -> void:
	busy = true
	stage.focus = at if at != Vector3.INF else stage.player.position
	await _lines(lines)
	stage.player.h.calm = false
	hud.close_dialog()
	stage.focus = Vector3.INF
	busy = false


# ---- 每幀與輸入 ----
func _process(dt: float) -> void:
	_watch_speed(dt)
	dt = minf(dt, 0.05)
	pad.refresh(stage != null and stage.is_inside_tree() and not title and not busy and not menu.is_open and not hud.dialog.visible and not stage.player.dead, stage, prompt_text(stage.near_item()) if stage and not title and not busy else "")
	if stage == null or not stage.is_inside_tree():
		return
	if title:
		stage.present(dt)
		stage.cam.position = Vector3(-4.0 + sin(Time.get_ticks_msec() / 9000.0) * 1.2, 5.2, 12.5)
		stage.cam.look_at(Vector3(-4.5, 2.2, -6))
		return
	Game.st["play_seconds"] = float(Game.st["play_seconds"]) + dt
	feat_t -= dt
	if feat_t <= 0.0 and not busy:
		feat_t = 1.0
		Plus.check_feats()
	stage.player.held = Input.is_action_pressed("heavy") and not menu.is_open
	var paused: bool = busy or menu.is_open
	if not paused:
		var m: Vector2 = Input.get_vector("move_left", "move_right", "move_up", "move_down")
		stage.update(dt, Vector3(m.x, 0, m.y), Input.is_action_pressed("run"))
		if not stage.player.dead and stage.trial == null:
			Game.tick_outside(dt)
		var it: Dictionary = stage.near_item()
		hud.set_prompt(prompt_text(it))
	else:
		hud.set_prompt("")
		if not menu.is_open:
			stage.settle(dt)
		stage.player.h.animate(dt)
		for c: Companion in stage.mates:
			c.h.animate(dt)
	stage.present(dt)
	hud.refresh(stage)
	if not stage.safe and stage.player.lock == null and stage.boss and is_instance_valid(stage.boss) and stage.boss.state != "idle" and Input.is_action_just_pressed("lock"):
		stage.player.lock = stage.boss


## 高畫質跑不順時提醒一次
func _watch_speed(dt: float) -> void:
	if Settings.low or slow_told or title or busy or dt <= 0.0 or DisplayServer.get_name() == "headless":
		return
	slow_t = maxf(0.0, slow_t + (dt if dt > 1.0 / 38.0 else -dt * 2.0))
	if slow_t > 4.0 and Settings.values["quality"] == "auto":      # 自動：直接降一級
		slow_t = 0.0
		Settings.put("auto_drop", int(Settings.values["auto_drop"]) + 1)
		Game.message.emit("為了更順暢，畫質已自動調成「%s」" % Settings.level_name())
	elif slow_t > 6.0:
		slow_told = true
		Game.message.emit("畫面不順嗎？可以到選單的「設定」把畫質改成「低」")


func prompt_text(it: Dictionary) -> String:
	if it.is_empty():
		return ""
	if it["t"] == "smelter":
		if Game.smelt_ready(): return "取出鋼錠"
		if not (Game.st["smelting"] as Dictionary).is_empty(): return "冶煉中，明天早上可以取出"
	return it["text"]


## 改鍵要搶在按鈕之前收到按鍵，所以用 _input
func _input(e: InputEvent) -> void:
	if e is InputEventScreenTouch and e.pressed and hud.dialog.visible and not menu.is_open and not forge:
		hud.press_advance()
	if rebinding != "":
		if e is InputEventKey and e.pressed:
			var ks: Dictionary = (Settings.values["keys"] as Dictionary).duplicate()
			if e.physical_keycode != KEY_ESCAPE:
				ks[rebinding] = int(e.physical_keycode)
			rebinding = ""
			Settings.put("keys", ks)
			Controls.setup()
			keys_menu()
			get_viewport().set_input_as_handled()


func _unhandled_input(e: InputEvent) -> void:
	if rebinding != "" or forge or e.is_echo():
		return
	if menu.is_open:
		if e.is_action_pressed("menu") or e.is_action_pressed("ui_cancel"):
			get_viewport().set_input_as_handled()
			menu.close()
		return
	if title or stage == null:
		return
	if hud.dialog.visible:
		if e.is_action_pressed("interact") or e.is_action_pressed("light") or e.is_action_pressed("roll") or e.is_action_pressed("ui_accept"):
			hud.press_advance()
		return
	if busy or stage.player.dead:
		return
	if e.is_action_pressed("menu"):
		pause_menu()
	elif e.is_action_pressed("interact"):
		var it: Dictionary = stage.near_item()
		if not it.is_empty():
			interact(it)
	elif e.is_action_pressed("lock"):
		stage.player.lock = null if stage.player.lock else stage.nearest_enemy(stage.player.position, 13.0)
	else:
		for a: String in ["light", "heavy", "roll", "potion"]:
			if e.is_action_pressed(a):
				stage.player.press(a)


# ---- 互動 ----
func interact(it: Dictionary) -> void:
	match String(it["t"]):
		"exit":
			if it.has("flag") and not Game.has(it["flag"]):
				await talk_lines(["|" + String(it["locked"])])
				return
			if it.has("cost"):
				Game.spend(it["cost"])
			go(it["to"], it["spawn"])
		"bossgate":
			if it.has("flag") and not Game.has(it["flag"]):
				await talk_lines(["|" + String(it["locked"])])
			elif Game.has("beat_" + String(it["to"])):
				go(it["to"], "door")
			else:
				menu.ask(String(it["text"]), "強大的氣息從裡面傳來。\n目前武器：%s" % ("空手" if Game.equipped().is_empty() else Game.weapon_name(Game.equipped()) + "　" + Game.weapon_stats(Game.equipped()).replace("\n", "　")), "進去", func() -> void: go(it["to"], "door"))
		"sign": await talk_lines(["|" + String(it["say"])])
		"npc": await talk_to(it["id"], it["pos"])
		"mine": mine(it)
		"drop":
			var d: Dictionary = Game.recover_drop()
			it["off"] = true
			(it["node"] as Node3D).queue_free()
			Audio.play("heal")
			Game.message.emit("撿回了掉落的物品與 %d G" % int(d["gold"]))
		"bed": menu.ask("睡覺", "結束第 %d 天，睡到明天早上六點。會自動存檔。" % Game.st["day"], "睡覺", sleep)
		"anvil": anvil_menu()
		"smelter": smelter_menu()
		"shelf": shelf_menu()
		"counter": counter_menu()
		"stove": cook_menu()
		"desk": desk_menu()
		"church": church_menu()
		"restaurant": restaurant()
		"merchant": merchant_menu()
		"gate": gate_menu()
		"campfire": campfire_menu()
		"camp": camp_menu()
		"board": plus.board_menu()
		"wake": menu.ask("醒來？", "離開試煉，回到教堂。", "醒來", plus.trial_end)


func mine(it: Dictionary) -> void:
	if Game.too_tired():
		Game.message.emit("太累了，舉不起工具")
		return
	Game.spend("mine")
	Game.st["mined"]["%s_%d" % [Game.st["stage"], int(it["i"])]] = true
	var bonus: int = 1 if stage.player.recipe == "pickaxe" else 0
	var got: String = "鐵礦石 ×%d" % (2 + bonus)
	Game.add_item("iron_ore", 2 + bonus)
	if int(it["i"]) % 3 == 2:
		Game.add_item("rich_ore", 1 + bonus)
		got += "、磁鐵礦 ×%d" % (1 + bonus)
	if randf() < 0.6:
		Game.add_item("charcoal", 2)
		got += "、木炭 ×2"
	Audio.play("mine")
	stage.player.h.swing += 1
	stage.mined(it)
	Game.message.emit("挖到　" + got)


func talk_to(id: String, pos: Vector3) -> void:
	if not Game.customers.has(id):
		if id == "mother" and Game.has("ev_fever") and not Game.has("med_done"):
			tales.medicine(pos)
			return
		if id == "sia" and (Game.st["orders"] as Dictionary).has("sia"):
			deliver_menu("sia")
			return
		var l: Array = Story.data["talk"][id]
		await talk_lines([l[randi() % l.size()]], pos)
		return
	var c: Dictionary = Game.customers[id]
	var n: String = c["name"]
	var aff: int = Game.affinity(id)
	if aff >= 25 and not Game.has("intel_" + id):
		Game.set_flag("intel_" + id)
		await talk_lines(["%s|%s" % [n, c["intel"]], "|（情報已經記進圖鑑。）"], pos)
	if aff >= 50 and not Game.has("quest_" + id):
		Game.set_flag("quest_" + id)
		await talk_lines(["%s|%s" % [n, c["quest"]["ask"]]], pos)
	elif Game.has("quest_" + id) and not Game.has("quest_done_" + id) and Game.count(c["quest"]["item"]) >= int(c["quest"]["count"]):
		Game.add_item(c["quest"]["item"], -int(c["quest"]["count"]))
		Game.set_flag("quest_done_" + id)
		Game.add_affinity(id, int(Game.bal["affinity"]["quest"]))
		await talk_lines(["%s|%s" % [n, c["quest"]["done"]]], pos)
	if aff >= 75 and not Game.has("gift_" + id):
		Game.set_flag("gift_" + id)
		var g: Dictionary = c["gift"]
		await talk_lines(g["lines"], pos)
		if g.has("ingot"):
			for i: int in int(g["count"]):
				Game.add_ingot(g["ingot"][0], g["ingot"][1], g["ingot"][2])
		for i: String in g.get("items", {}):
			Game.add_item(i, int(g["items"][i]))
	npc_menu(id, pos)


func npc_menu(id: String, pos: Vector3) -> void:
	var c: Dictionary = Game.customers[id]
	var rows: Array = []
	if (Game.st["orders"] as Dictionary).has(id):
		rows.append({"text": "交貨", "cb": func() -> void: deliver_menu(id), "desc": order_text(id)})
	else:
		var o: Dictionary = Game.next_order(id)
		rows.append({"text": "詢問訂單", "off": o.is_empty(), "desc": "明天再來問問看。" if o.is_empty() else "看看對方需要什麼武器。", "cb": func() -> void:
			menu.close()
			await talk_lines(["%s|%s" % [c["name"], o["say"]]], pos)
			menu.open("接下訂單？", "%s要一把%s，%d 天內交貨。" % [c["name"], Game.weapons[o["weapon"]]["name"], int(o["days"])], [{"text": "接下", "desc": req_desc(o), "cb": func() -> void:
				Game.give_order(id, o)
				menu.close()}], "下次再說")})
	rows.append({"text": "聊天", "desc": "好感度 +1，每天一次。", "cb": func() -> void:
		menu.close()
		var pool: Array = []
		for t: String in c["chats"]:
			if Game.affinity(id) >= int(t):
				pool += c["chats"][t]
		if Game.st["love"] == id:
			pool = Story.love[id]["love_chats"]
		if not (Game.st["chatted"] as Dictionary).has(id):
			Game.st["chatted"][id] = true
			Game.add_affinity(id, int(Game.bal["affinity"]["chat"]))
		await talk_lines(["%s|%s" % [c["name"], pool[randi() % pool.size()]]], pos)
		check_story()})
	rows += tales.date_rows(id, pos)
	menu.open(c["name"], "%s・%d 歲　好感度 %d%s" % [c["title"], int(Story.love[id]["age"]), Game.affinity(id), "　♥" if Game.st["love"] == id else ""], rows, "離開", check_story)


func req_desc(o: Dictionary) -> String:
	return "「%s」\n\n判斷：%s" % [o["say"], Game.req_text(o["req"]) if Game.has("sold_any") else "打造後再看看是否合適"]


func order_text(id: String) -> String:
	var o: Dictionary = Game.st["orders"][id]
	return "%s\n\n武器：%s\n期限：%s" % [req_desc(o), Game.weapons[o["weapon"]]["name"], "不限" if int(o["due"]) == 0 else "第 %d 天結束前" % int(o["due"])]


func deliver_menu(id: String) -> void:
	var o: Dictionary = Game.st["orders"][id]
	var n: String = Story.PEOPLE[id]["name"]
	var rows: Array = []
	for w: Dictionary in Game.st["weapons"]:
		if w["recipe"] == o["weapon"] and not w.has("hero"):
			var met: int = Game.check_req(w, o["req"])
			rows.append({"text": Game.weapon_name(w) + ("（裝備中）" if w["uid"] == Game.st["equipped"] else ""), "right": "符合" if met == (o["req"] as Dictionary).size() else ("部分符合" if met > 0 else "不符合"), "desc": Game.weapon_stats(w) + "\n\n" + order_text(id), "cb": func() -> void:
				menu.on_close = Callable()
				menu.close()
				var r: Dictionary = Game.deliver(id, w["uid"])
				var line: String = "就是這個。謝謝妳。" if r["all"] else ("嗯……跟我說的不太一樣，不過先用用看。" if int(r["met"]) > 0 else "抱歉，這個我用不上。")
				if id == "sia":
					line = "……好重。我會好好用它的。真的，謝謝妳。" if r["all"] else "沒關係，這是妳打的，我就會用。"
				stage_refresh()
				await talk_lines(["%s|%s" % [n, line], "|收到 %d G%s" % [r["price"], "" if id == "sia" else "，好感度 %+d" % int(r["gain"])]])
				check_story()})
	if rows.is_empty():
		rows.append({"text": "沒有可以交的%s" % Game.weapons[o["weapon"]]["name"], "off": true})
	menu.open("交貨給%s" % n, "「%s」" % o["say"], rows, "之後再交", check_story)


# ---- 店裡 ----
func sleep() -> void:
	busy = true
	await hud.fade_to(1.0, 0.6)
	var out: Array[String] = Game.end_day(false)
	stage.player.hp = float(Game.st["max_hp"])
	busy = false
	await go(Game.st["stage"], "bed" if Game.st["stage"] == "shop" else "camp", true)
	for l: String in out:
		Game.message.emit(l)


func anvil_menu() -> void:
	var rows: Array = [{"head": "選擇鋼錠"}]
	var ing: Array = Game.st["ingots"]
	if Plus.on("free") and not ing.is_empty():
		rows = [{"head": "鍛造"}, {"text": "走進工坊，打一把武器", "right": "鋼錠 %d 塊" % ing.size(), "off": Game.too_tired() or Game.minutes() > 1200,
			"desc": "自己挑鋼、加熱、敲打、淬火、回火、研磨、裝握把。順序自由，敲哪裡、磨哪裡都會留在成品上。", "cb": func() -> void:
				menu.on_close = Callable()
				menu.close()
				start_workshop()}]
	for i: int in ing.size():
		if Plus.on("free"): break
		var g: Dictionary = ing[i]
		rows.append({"text": "%s" % g["name"], "right": "碳 %.2f%%　純度 %d" % [g["carbon"], roundi(float(g["purity"]) * 100)], "off": Game.too_tired() or Game.minutes() > 1200,
			"desc": "含碳量 0.5–0.7% 適合斧頭、十字鎬、長槍；0.6–0.8% 適合長劍；0.75–0.95% 適合匕首。", "cb": func() -> void: recipe_menu(i)})
	if ing.is_empty():
		rows.append({"text": "沒有鋼錠", "off": true})
	rows.append({"head": "維修（30 分鐘）"})
	for w: Dictionary in Game.st["weapons"]:
		if int(w["durability"]) < Game.durability_max(w):
			rows.append({"text": Game.weapon_name(w), "right": "耐久 %d　%d G" % [w["durability"], Game.repair_cost(w)], "off": int(Game.st["gold"]) < Game.repair_cost(w), "desc": Game.weapon_stats(w), "cb": func() -> void:
				Game.repair(w["uid"])
				Audio.play("hit_good")
				if menu.is_open:
					anvil_menu()})
	if Plus.on("infuse"):
		rows.append({"head": "強化"})
		rows.append({"text": "鑲嵌魔物素材", "off": (Game.st["weapons"] as Array).is_empty(), "desc": "把毒苔、狼牙、餘燼石這類素材鑲進武器，得到特殊效果。", "cb": plus.infuse_menu})
	var info: String = "鍛造一把武器要 3 小時，疲勞 +30。"
	if Game.too_tired(): info = "太累了，不能再鍛造。先吃點東西、睡一覺吧。"
	elif Game.minutes() > 1200: info = "太晚了，今天來不及打完一把。"
	elif float(Game.st["fatigue"]) >= 80.0: info = "很累了，敲打的完美判定會變嚴格。"
	menu.open("鐵砧", info, rows, "離開", check_story)


func recipe_menu(i: int) -> void:
	var g: Dictionary = Game.st["ingots"][i]
	var rows: Array = []
	for id: String in Game.weapons:
		if g["name"] == "核心鋼錠" and id != "sword":
			continue
		var w: Dictionary = Game.weapons[id]
		rows.append({"text": w["name"], "right": "基礎價 %d G" % int(w["price"]), "desc": "%s\n\n目標硬度 HRC %d–%d\n韌性至少 %d\n適合含碳量 %s\n回火顏色：%s" % [w["wish"], w["hrc_min"], w["hrc_max"], w["min_tough"], w["carbon_hint"], w["temper_hint"]], "cb": func() -> void:
			menu.on_close = Callable()
			menu.close()
			start_forge(i, id)})
	menu.open("打什麼武器？", "%s　含碳量 %.2f%%　純度 %d" % [g["name"], g["carbon"], roundi(float(g["purity"]) * 100)], rows, "返回", anvil_menu)


func start_forge(i: int, recipe: String) -> void:
	if busy or i >= (Game.st["ingots"] as Array).size():
		return
	busy = true
	var g: Dictionary = Game.st["ingots"][i]
	(Game.st["ingots"] as Array).remove_at(i)
	await hud.fade_to(1.0, 0.3)
	remove_child(stage)
	hud.root.visible = false
	Audio.music("")
	forge = load("res://forge/forge_scene.tscn").instantiate()
	var up: Array = Game.st["upgrades"]
	forge.ctx = {"recipe": recipe, "carbon": g["carbon"], "purity": g["purity"], "thermo": "thermo" in up, "bellows": "bellows" in up, "anvil": "anvil" in up, "tired": float(Game.st["fatigue"]) >= 80.0}
	forge.done.connect(func(s: ForgeSession, extra: int) -> void: end_forge(recipe, g, s, extra))
	add_child(forge)


func start_workshop() -> void:
	if busy: return
	busy = true
	await hud.fade_to(1.0, 0.3)
	remove_child(stage)
	hud.root.visible = false
	Audio.music("")
	forge = load("res://forge/workshop.tscn").instantiate()
	var up: Array = Game.st["upgrades"]
	forge.ctx = {"ingots": (Game.st["ingots"] as Array).duplicate(true), "thermo": "thermo" in up, "bellows": "bellows" in up, "anvil": "anvil" in up, "tired": float(Game.st["fatigue"]) >= 80.0}
	forge.done.connect(func(s: CraftSession, extra: int, i: int, recipe: String) -> void:
		if i < 0:      # 沒有動工就離開，不花時間和鋼錠
			_leave_workshop()
			return
		var g: Dictionary = Game.st["ingots"][i]
		(Game.st["ingots"] as Array).remove_at(i)
		end_forge(recipe, g, s, extra))
	add_child(forge)


func _leave_workshop() -> void:
	forge.queue_free()
	forge = null
	_silence_forge()
	add_child(stage)
	stage.cam.current = true
	Audio.music(stage.data["music"])
	hud.root.visible = true
	await hud.fade_to(0.0, 0.3)
	busy = false


func end_forge(recipe: String, g: Dictionary, s: ForgeSession, extra: int) -> void:
	forge.queue_free()
	forge = null
	_silence_forge()
	add_child(stage)
	stage.cam.current = true
	Audio.music(stage.data["music"])
	hud.root.visible = true
	if s:
		var r: Dictionary = s.result.duplicate()
		r["carbon"] = s.carbon
		r["purity"] = s.purity
		var w: Dictionary = Game.add_weapon(recipe, r, g["name"])
		Game.message.emit("完成了%s" % Game.weapon_name(w))
		if Game.has("ev_notebook") and (Game.GRADE_VALUE[w["grade"]] >= 4 or int(Game.st["day"]) >= 13):      # 打不出 A 級也不會卡住
			Game.set_flag("note_done")
	elif g["name"] == "核心鋼錠" and not Game.has("hero_sword"):
		Game.add_ingot(0.72, 0.98, "核心鋼錠")
		Game.message.emit("諾亞又切下了一塊核心。再試一次吧。")
	stage_refresh()
	await hud.fade_to(0.0, 0.3)
	busy = false
	Game.spend("forge", extra)
	check_story()


func smelter_menu() -> void:
	if Game.smelt_ready():
		var s: Dictionary = Game.collect_smelt()
		Audio.play("hit_good")
		Lore.tell("slag")
		Game.message.emit("取出 %d 塊%s：含碳量 %.2f%%，純度 %d" % [s["n"], s["name"], s["carbon"], roundi(float(s["purity"]) * 100)])
		return
	if not (Game.st["smelting"] as Dictionary).is_empty():
		Game.message.emit("爐子還在燒，明天早上再來")
		return
	Lore.tell("reduce")
	smelt_setup("iron_ore" if Game.count("iron_ore") >= 4 or Game.count("rich_ore") < 4 else "rich_ore", 5, 0.55)


func smelt_setup(ore: String, coal: int, air: float) -> void:
	var r: Dictionary = ForgeMath.smelt(4, coal, air, 0.98 if ore == "rich_ore" else 0.9)
	var known: bool = int(Game.st["day"]) > 1
	var ok: bool = Game.count(ore) >= 4 and Game.count("charcoal") >= coal and not Game.too_tired()
	var d: String = "木炭多、風小，含碳量就高：硬但脆。\n木炭少、風大，含碳量就低：軟。\n風量離 0.55 越遠，雜質越多。"
	menu.open("冶煉爐", "預估含碳量 %.2f%%　純度 %d" % [r["carbon"], roundi(float(r["purity"]) * 100)] if known else "把礦石煉成鋼，要放著過一夜。", [
		{"text": "礦石：%s ×4" % Game.items[ore]["name"], "right": "持有 %d" % Game.count(ore), "desc": "按一下切換礦石種類。\n\n" + String(Game.items[ore]["desc"]), "cb": func() -> void: smelt_setup("rich_ore" if ore == "iron_ore" else "iron_ore", coal, air)},
		{"text": "木炭：%d 份　（增加）" % coal, "right": "持有 %d" % Game.count("charcoal"), "off": coal >= 8, "desc": d, "cb": func() -> void: smelt_setup(ore, coal + 1, air)},
		{"text": "木炭：%d 份　（減少）" % coal, "off": coal <= 2, "desc": d, "cb": func() -> void: smelt_setup(ore, coal - 1, air)},
		{"text": "風量：%.2f　（調大）" % air, "off": air >= 1.0, "desc": d, "cb": func() -> void: smelt_setup(ore, coal, minf(1.0, air + 0.05))},
		{"text": "風量：%.2f　（調小）" % air, "off": air <= 0.0, "desc": d, "cb": func() -> void: smelt_setup(ore, coal, maxf(0.0, air - 0.05))},
		{"text": "封爐冶煉", "right": "1 小時", "off": not ok, "desc": "得到 2 塊鋼錠。隔天早上才能取出。" if ok else "材料不夠，或是太累了。", "cb": func() -> void:
			menu.close()
			Game.start_smelt(ore, coal, air)
			Audio.play("quench", -10.0, 0.6)
			Game.message.emit("爐火點起來了，明天早上就能取出")}], "離開")


func shelf_menu() -> void:
	var rows: Array = []
	for w: Dictionary in Game.st["weapons"]:
		var on: bool = w["uid"] in Game.st["display"]
		rows.append({"text": Game.weapon_name(w), "right": "陳列中" if on else ("裝備中" if w["uid"] == Game.st["equipped"] else ""), "off": w["uid"] == Game.st["equipped"] or w.has("hero"), "desc": Game.weapon_stats(w), "cb": func() -> void:
			if not Game.toggle_display(w["uid"]):
				Game.message.emit("陳列架滿了")
			stage.refresh_shelf()
			shelf_menu()})
	menu.open("陳列架", "陳列 %d／%d　開店時，路人會用估價的八折買走。" % [(Game.st["display"] as Array).size(), Game.display_slots()], rows, "離開", check_story)


func counter_menu() -> void:
	var n: int = (Game.st["display"] as Array).size()
	var serve: Array = [{"text": "招呼客人", "right": "%d 位" % Plus.guest_count(), "off": n == 0 or Game.minutes() > 1260, "desc": "聽客人想要什麼，從陳列架挑一把推薦，再決定價錢。\n\n推薦得準就能照估價賣出，店的名聲也會上升。\n\n%s" % Plus.market_text(), "cb": plus.serve}] if Plus.on("shop") else []
	menu.open("櫃檯", ("店的名聲：%s\n" % Plus.fame_text() if Plus.on("shop") else "") + "接待一輪客人要 2 小時。", serve + [{"text": "開店" if serve.is_empty() else "開店（讓客人自己挑）", "right": "陳列 %d 把" % n, "off": n == 0 or Game.minutes() > 1260, "desc": "先到右邊的陳列架放上武器。品質越高，越容易賣掉。" + ("" if serve.is_empty() else "\n\n馬上結束，但只能賣估價的八折，也不會增加名聲。"), "cb": func() -> void:
		menu.close()
		for l: String in Game.open_shop():
			Game.message.emit(l)
		Audio.play("coin")
		stage.refresh_shelf()
		check_story()}, {"text": "查看訂單", "cb": orders_menu}], "離開")


func orders_menu() -> void:
	var rows: Array = []
	for id: String in Game.st["orders"]:
		var o: Dictionary = Game.st["orders"][id]
		rows.append({"text": "%s：%s" % [Story.PEOPLE[id]["name"], Game.weapons[o["weapon"]]["name"]], "right": "不限期" if int(o["due"]) == 0 else "第 %d 天" % int(o["due"]), "desc": order_text(id)})
	if rows.is_empty():
		rows.append({"text": "目前沒有訂單", "off": true, "desc": "到城裡和常客聊聊。"})
	menu.open("訂單簿", "", rows)


func cook_menu() -> void:
	var ok: bool = Game.count("raw_meat") >= 1 and Game.count("vegetable") >= 1
	menu.open("爐灶", "生肉 %d　蔬菜 %d" % [Game.count("raw_meat"), Game.count("vegetable")], [{"text": "燉一鍋肉湯", "right": "40 分鐘", "off": not ok, "desc": "生肉 1、蔬菜 1。\n飽足 +50，今天的體力上限 +10。", "cb": func() -> void:
		menu.close()
		Game.add_item("raw_meat", -1)
		Game.add_item("vegetable", -1)
		Game.eat(float(Game.bal["food"]["cook"]))
		Game.st["meal_bonus"] = int(Game.bal["food"]["cook_bonus"])
		Audio.play("heal")
		Game.message.emit("好香。飽足 +50，體力上限 +10")
		Lore.tell("gelatin")
		Game.spend("cook")}], "離開")


func lore_row(back: Callable) -> Array:
	return [{"text": "鍛造筆記", "right": "%d／%d" % [Lore.book().size(), Lore.data.size()], "desc": "打鐵和旅行途中學到的物理、化學小知識。\n\n每一則都有公式與數字，還有基本題和進階題，第一次答對得到 10 G 和 20 G。", "cb": func() -> void: Lore.menu(menu, back)}] if Plus.on("lore") else []


func desk_menu() -> void:
	menu.open("祖父的書桌", "", [
		{"text": "圖鑑與筆記", "cb": codex_menu, "desc": "鍛造知識、魔物弱點、常客情報。"}]
		+ lore_row(desk_menu) + [
		{"text": "店面升級", "cb": upgrade_menu, "desc": "買新的設備。"},
		{"text": "訂單簿", "cb": orders_menu},
		{"text": "作品紀錄", "cb": history_menu}]
		+ ([{"text": "成就", "cb": func() -> void: plus.feats_menu(desk_menu)}] if Plus.on("feats") else [])
		+ ([{"text": "結局紀錄", "right": "%d／%d" % [(Game.st["endings"] as Array).size(), Story.endings.size()], "cb": tales.endings_menu}] if not (Game.st["endings"] as Array).is_empty() else [])
		+ ([plus.cycle_row()] if Game.has("ending") and Plus.on("trial") else []), "離開")


func upgrade_menu() -> void:
	var rows: Array = []
	for id: String in Game.upgrades:
		var u: Dictionary = Game.upgrades[id]
		var own: bool = id in Game.st["upgrades"]
		rows.append({"text": u["name"], "right": "已購買" if own else "%d G" % int(u["price"]), "off": own or int(Game.st["gold"]) < int(u["price"]), "desc": u["desc"], "cb": func() -> void:
			Game.buy_upgrade(id)
			Audio.play("coin")
			upgrade_menu()})
	menu.open("店面升級", "持有 %d G" % int(Game.st["gold"]), rows, "返回", desk_menu)


func history_menu() -> void:
	var rows: Array = []
	for h: Dictionary in (Game.st["history"] as Array).slice(-30):
		rows.push_front({"text": "%s %s" % [Game.weapons[h["recipe"]]["name"], h["grade"]], "right": "第 %d 天　%.1f" % [int(h["day"]), h["quality"]]})
	menu.open("作品紀錄", "賣出 %d 把，平均品質 %.1f" % [int(Game.st["sold"]), Game.reputation()], rows, "返回", desk_menu)


const NOTES: Array = [["碳", "鐵裡的碳決定性格。太少，軟；太多，脆。0.3% 以下的鐵，怎麼淬火都不夠硬。"], ["火色", "暗紅約 700°C，亮橘約 1000°C，淡黃約 1200°C。鐵越熱，散熱越快，因為熱輻射和絕對溫度的四次方成正比。"], ["正火", "加熱後放在空氣中慢慢冷，讓敲打留下的應力消失，淬火時比較不會裂。"], ["淬火", "約 750°C 以上，鐵的結構會改變，把碳溶進去。這時急冷，碳來不及跑出來，鋼就變得非常硬。"], ["磁鐵", "鐵熱到約 770°C 會失去磁性。低碳鋼這時還沒到淬火溫度，要再熱一點。"], ["回火", "淬過火的鋼太脆。低溫再加熱，用一點硬度換回韌性。表面的顏色是氧化膜的厚度，溫度越高膜越厚：黃、褐、紫、藍。"], ["低溫脆性", "鋼冷到某個溫度以下，會從韌的變成脆的。雪山上斷掉的劍，不一定是劍不好。"], ["提醒", "本遊戲簡化了鍛造過程，請勿據此實際操作。"]]

func codex_menu() -> void:
	var rows: Array = [{"head": "鍛造筆記"}]
	for n: Array in NOTES:
		rows.append({"text": n[0], "desc": n[1]})
	rows.append({"head": "魔物"})
	for id: String in Game.enemies:
		var k: int = int(Game.st["kills"].get(id, 0))
		var e: Dictionary = Game.enemies[id]
		if k > 0:
			rows.append({"text": e["name"], "right": "打倒 %d" % k, "desc": String(e["weak"]) if k >= 2 or e.has("boss") else "再打倒一隻，就能看出弱點。"})
	rows.append({"head": "情報"})
	for id: String in Game.customers:
		if Game.has("intel_" + id):
			rows.append({"text": Game.customers[id]["name"], "desc": Game.customers[id]["intel"]})
	menu.open("圖鑑與筆記", "", rows, "返回", func() -> void: if Game.st["stage"] == "shop": desk_menu() else: pause_menu())


# ---- 城裡 ----
func church_menu() -> void:
	Game.st["checkpoint"] = {"stage": "town", "spawn": "church"}
	var rows: Array = slot_rows(true)
	if Plus.on("trial") and Game.has("beat_golem"):
		rows.append({"text": "劍之試煉", "right": "最高第 %d 波" % int(Game.st["trial_best"]), "desc": "在長椅上打個盹。夢裡有一座插滿劍的競技場。", "cb": plus.trial_menu})
	menu.open("教堂", "倒下時會在最近的存檔點醒來。", rows, "離開")


func slot_rows(saving: bool) -> Array:
	var rows: Array = []
	for slot: String in ["slot_1", "slot_2", "slot_3"] + ([] if saving else ["before_1", "camp", "auto_0", "auto_1", "auto_2", "auto_3"]):
		var d: Dictionary = Game.read_save(slot)
		var n: String = {"slot": "存檔 " + slot.right(1), "camp": "營火", "auto": "自動存檔", "before": "更新到 1.1 之前"}[slot.split("_")[0]]
		if d.is_empty() and not saving:
			continue
		rows.append({"text": n, "right": "空的" if d.is_empty() else "第 %d 天　%d G" % [int(d["day"]), int(d["gold"])], "desc": "" if d.is_empty() else "%s\n%s" % [Game.load_json("stages")[d["stage"]]["name"], String(d["saved_at"])], "cb": func() -> void:
			if saving:
				Game.message.emit("已存檔" if Game.save_to(slot) else "存檔失敗，請確認磁碟空間")
				church_menu() if Game.st["stage"] == "town" else menu.close()
			else:
				menu.close()
				_load(slot)})
	return rows


func load_menu() -> void:
	menu.open("讀取存檔", "", slot_rows(false), "返回", _focus_title)


func restaurant() -> void:
	var price: int = int(Game.bal["food"]["restaurant_price"])
	menu.open("餐廳", "", [{"text": "今日套餐", "right": "%d G" % price, "off": int(Game.st["gold"]) < price, "desc": "飽足 +60，花 45 分鐘。也許能聽到什麼消息。", "cb": func() -> void:
		menu.close()
		Game.add_gold(-price)
		Game.eat(float(Game.bal["food"]["restaurant"]))
		var r: Array = Story.data["rumors"]
		await talk_lines(["|熱湯、麵包、一大塊燉肉。飽足 +60。", "|" + String(r[randi() % r.size()])])
		Game.spend("eat")
		check_story()}], "離開")


func merchant_menu() -> void:
	var rows: Array = [{"head": "購買"}]
	var g: int = int(Game.st["gold"])
	for id: String in Game.items:
		if Game.items[id].has("buy"):
			var n: int = 4 if id in ["iron_ore", "charcoal"] else 1
			var c: int = int(Game.items[id]["buy"]) * n
			rows.append({"text": "%s ×%d" % [Game.items[id]["name"], n], "right": "%d G　持有 %d" % [c, Game.count(id)], "off": g < c, "desc": Game.items[id]["desc"], "cb": func() -> void:
				Game.buy(id, n)
				Audio.play("coin")
				merchant_menu()})
	var ig: Dictionary = Game.bal["ingot_shop"]
	rows.append({"text": "現成鋼錠", "right": "%d G" % int(ig["price"]), "off": g < int(ig["price"]), "desc": "含碳量 0.60%，純度 75。貴，而且雜質多，但是不用等。", "cb": func() -> void:
		Game.add_gold(-int(ig["price"]))
		Game.add_ingot(ig["carbon"], ig["purity"], "現成鋼錠")
		Audio.play("coin")
		merchant_menu()})
	rows.append({"head": "賣出（全部）"})
	for id: String in Game.st["items"]:
		var it: Dictionary = Game.items[id]
		if not it.has("key"):
			rows.append({"text": "%s ×%d" % [it["name"], Game.count(id)], "right": "%d G" % (int(it["sell"]) * Game.count(id)), "desc": it["desc"], "cb": func() -> void:
				Game.sell(id, 999)
				Audio.play("coin")
				merchant_menu()})
	if Game.away():
		for w: Dictionary in Game.st["weapons"]:
			if not w.has("hero") and w["uid"] != Game.st["equipped"]:
				rows.append({"text": Game.weapon_name(w), "right": "%d G" % roundi(float(w["price"]) * 0.8), "desc": Game.weapon_stats(w), "cb": func() -> void:
					Game._sold(w, roundi(float(w["price"]) * 0.8))
					merchant_menu()})
	menu.open("行商" if Game.away() else "雜貨商人", "持有 %d G" % g, rows, "離開", camp_menu if Game.away() else check_story)


func gate_menu() -> void:
	var rows: Array = [{"text": "王都近郊", "right": "30 分鐘", "desc": "採礦、打獵。晚上八點以後魔物會變強，掉落也會變多。", "cb": func() -> void:
		menu.close()
		Game.spend("travel")
		go("field", "gate")}]
	if Game.has("ready") and not Game.has("ending"):
		rows.append({"text": "出發討伐魔王", "desc": "離開王都往北走。打倒魔王以前不會回來，請先備好鋼錠、食材，並修好武器。旅途中有營地可以鍛造、冶煉與買賣。", "cb": func() -> void:
			menu.close()
			Game.autosave()
			go("swamp", "gate")})
	if Game.has("lake_open") and not Game.away():
		rows.insert(1, {"text": "鏡湖", "right": "30 分鐘", "desc": "西邊的湖。魔物比近郊強，磁鐵礦也比較多。" + ("" if Game.has("lake_clear") else "\n\n有一隻不該在這裡的魔物。"), "cb": func() -> void:
			menu.close()
			Game.spend("travel")
			go("lake", "gate")})
	rows += plus.travel_rows()
	menu.open("城門", "現在 %s" % Game.clock_text(), rows, "離開")


# ---- 野外 ----
func campfire_menu() -> void:
	Game.st["checkpoint"] = {"stage": Game.st["stage"], "spawn": "camp"}
	menu.open("營火", "已設為復活點。生肉 %d" % Game.count("raw_meat"), [
		{"text": "烤肉", "right": "15 分鐘", "off": Game.count("raw_meat") < 1, "desc": "生肉 1。飽足 +25。", "cb": func() -> void:
			Game.add_item("raw_meat", -1)
			Game.eat(float(Game.bal["food"]["grill"]))
			Game.spend("grill")
			Audio.play("heal")
			campfire_menu()},
		{"text": "存檔", "cb": func() -> void:
			menu.close()
			Game.message.emit("已存檔" if _camp_save() else "存檔失敗")}], "離開")


func _camp_save() -> bool:
	Game.st["spawn"] = "camp" if stage.data["spawns"].has("camp") else "gate"
	return Game.save_to("camp")


func camp_menu() -> void:
	var sp: String = "camp" if stage.data["spawns"].has("camp") else "gate"
	Game.st["checkpoint"] = {"stage": Game.st["stage"], "spawn": sp}
	var rows: Array = [
		{"text": "睡到早上", "desc": "恢復生命、疲勞與藥水，並自動存檔。魔物會重新出現。", "cb": func() -> void:
			menu.on_close = Callable()
			menu.close()
			sleep()},
		{"text": "聊聊天", "desc": "和%s說說話。" % Story.mate_names(), "cb": func() -> void:
			menu.on_close = Callable()
			menu.close()
			var who: String = Game.st["companion"]
			if String(Game.st["companion2"]) != "" and randf() < 0.5:
				who = Game.st["companion2"]
			var c: Dictionary = Story.data["camp"].get(who, {})
			var l: Array = c.get("*", c.get(Game.st["stage"], ["{同伴}|爐子熄掉以前，這裡也有人圍著火聊天吧。"]))
			await talk_lines([l[randi() % l.size()]] if c.has("*") else l)},
		{"text": "鍛造與維修", "desc": "攜帶式鍛造爐，和店裡一樣能打造武器。", "cb": anvil_menu},
		{"text": "冶煉", "cb": func() -> void:
			menu.on_close = Callable()
			menu.close()
			smelter_menu(), "right": "可取出" if Game.smelt_ready() else ""},
		{"text": "烤肉", "right": "生肉 %d" % Game.count("raw_meat"), "off": Game.count("raw_meat") < 1, "desc": "飽足 +25。", "cb": func() -> void:
			Game.add_item("raw_meat", -1)
			Game.eat(float(Game.bal["food"]["grill"]))
			Game.spend("grill")
			camp_menu()},
		{"text": "下廚", "off": Game.count("raw_meat") < 1 or Game.count("vegetable") < 1, "cb": cook_menu, "desc": "生肉 1、蔬菜 1。"},
		{"text": "行商", "cb": merchant_menu, "desc": "旅行商人也在營地休息。"},
		{"text": "更換同行夥伴", "off": (Game.st["party"] as Array).size() < 2, "cb": party_menu, "desc": "最多兩位夥伴一起戰鬥。"},
		{"text": "存檔", "cb": func() -> void:
			Game.message.emit("已存檔" if _camp_save() else "存檔失敗")
			camp_menu()}]
	rows.insert(2, tales.camp_row())
	if Game.has("ending"):
		rows.push_front({"text": "回王都", "right": "2 小時", "cb": func() -> void:
			menu.on_close = Callable()
			menu.close()
			for i: int in 4:
				Game.spend("travel")
			go("town", "gate")})
	menu.open("營地", "已設為復活點。　%s" % Game.clock_text(), rows, "離開", check_story)


func party_menu() -> void:
	var rows: Array = []
	for id: String in Game.st["party"]:
		rows.append({"text": Story.PEOPLE[id]["name"], "right": "同行中" if id in [Game.st["companion"], Game.st["companion2"]] else "", "desc": {"baro": "挑釁：吸引敵人注意並重擊", "mila": "祈禱：治療你並讓敵人變慢"}.get(id, Game.customers.get(id, {}).get("skill", "")), "cb": func() -> void:
			if id == Game.st["companion2"]:
				Game.st["companion2"] = ""
			elif id == Game.st["companion"]:
				if String(Game.st["companion2"]) != "":      # 至少留一位
					Game.st["companion"] = Game.st["companion2"]
					Game.st["companion2"] = ""
			elif String(Game.st["companion2"]) == "":
				Game.st["companion2"] = id
			else:      # 已經兩位，換掉比較早加入的
				Game.st["companion"] = Game.st["companion2"]
				Game.st["companion2"] = id
			party_changed = true
			party_menu()})
	menu.open("同行夥伴", "選兩位一起戰鬥，其他人會留在營地。", rows, "決定", func() -> void:
		if party_changed:
			party_changed = false
			go(Game.st["stage"], "camp", true)
		else:
			camp_menu())


# ---- 死亡、昏倒、破產、打倒王 ----
func _on_dead(pos: Vector3) -> void:
	busy = true
	if stage.trial:
		await get_tree().create_timer(0.8).timeout
		plus.trial_end()
		return
	hud.show_place("妳倒下了")
	await get_tree().create_timer(1.4).timeout
	var sid: String = Game.st["stage"]
	var p: Vector2 = Vector2(pos.x, pos.z)
	if stage.data.has("parent"):
		sid = stage.data["parent"]
		var a: Array = Game.load_json("stages")[sid]["spawns"]["north"]
		p = Vector2(a[0], a[1])
	Game.die(sid, p)
	var c: Dictionary = Game.st["checkpoint"]
	if Game.away() and c["stage"] == "town":
		c = {"stage": "swamp", "spawn": "camp"}
	await go(c["stage"], c["spawn"], true)
	Game.message.emit("素材和一半的錢留在倒下的地方。回去就能撿回來。")


func _on_collapse() -> void:
	if stage == null or title:
		return
	if busy or menu.is_open:
		menu.on_close = Callable()
		menu.close()
	busy = true
	hud.close_dialog()
	await hud.fade_to(1.0, 0.8)
	var out: Array[String] = Game.end_day(true)
	var dest: Array = ["shop", "bed"]
	if Game.away():
		var sid: String = stage.data.get("parent", Game.st["stage"])
		dest = [sid, "camp" if Game.load_json("stages")[sid]["spawns"].has("camp") else "gate"]
	await go(dest[0], dest[1], true)
	Game.message.emit("撐不住，昏過去了。醒來時已經早上八點")
	for l: String in out:
		Game.message.emit(l)


func _on_bankrupt() -> void:
	busy = true
	hud.root.visible = true
	await hud.fade_to(0.6, 0.5)
	await hud.say("瑪琳", "……房東來過了。店，保不住了。")
	await hud.say("", "（連續三天欠款。回到三天前，再試一次。）")
	hud.close_dialog()
	if Game.load_before_debt():
		Game.st["gold"] = maxi(int(Game.st["gold"]), 60)
	busy = false
	await go("shop", "bed", true)


func _on_boss_down(id: String) -> void:
	busy = true
	Audio.music("")
	await get_tree().create_timer(2.4).timeout
	busy = false
	Game.message.emit("打倒了%s" % Game.enemies[id]["name"])
	Game.message.emit("生命上限提升到 %d" % int(Game.st["max_hp"]))
	await check_story()


# ---- 暫停選單 ----
func pause_menu() -> void:
	menu.open("選單", "%s　第 %d 天 %s　%d G" % [stage.data["name"], int(Game.st["day"]), Game.clock_text(), int(Game.st["gold"])], [
		{"text": "武器", "cb": weapons_menu, "desc": "裝備武器，查看數值。"},
		{"text": "物品", "cb": items_menu},
		{"text": "訂單簿", "cb": orders_menu},
		{"text": "圖鑑與筆記", "cb": codex_menu},
		{"text": "人物", "cb": people_menu, "desc": "常客的好感度與請託。"}]
		+ lore_row(pause_menu)
		+ ([{"text": "懸賞", "cb": plus.bounties_menu, "desc": "進行中的懸賞。"}] if Plus.on("bounty") else [])
		+ ([{"text": "成就", "cb": func() -> void: plus.feats_menu(pause_menu)}] if Plus.on("feats") else []) + [
		{"text": "操作說明", "cb": help_menu},
		{"text": "設定", "cb": settings_menu},
		{"text": "回到標題", "desc": "沒有存檔的進度會遺失。", "cb": func() -> void: menu.ask("回到標題？", "上次存檔之後的進度會遺失。", "回到標題", show_title)}], "繼續遊戲", check_story)


func weapons_menu() -> void:
	var rows: Array = []
	for w: Dictionary in Game.st["weapons"]:
		rows.append({"text": Game.weapon_name(w), "right": "裝備中" if w["uid"] == Game.st["equipped"] else ("陳列中" if w["uid"] in Game.st["display"] else ""), "off": w["uid"] in Game.st["display"], "desc": Game.weapon_stats(w) + "\n\n鋼材：%s　第 %d 天打造" % [w["steel"], int(w["forged_day"])], "cb": func() -> void:
			Game.st["equipped"] = "" if Game.st["equipped"] == w["uid"] else w["uid"]
			stage_refresh()
			weapons_menu()})
	if rows.is_empty():
		rows.append({"text": "還沒有武器", "off": true})
	menu.open("武器", "", rows, "返回", pause_menu)


func items_menu() -> void:
	var rows: Array = []
	for id: String in Game.st["items"]:
		rows.append({"text": Game.items[id]["name"], "right": "×%d" % Game.count(id), "desc": Game.items[id]["desc"]})
	for g: Dictionary in Game.st["ingots"]:
		rows.append({"text": g["name"], "right": "碳 %.2f%%　純度 %d" % [g["carbon"], roundi(float(g["purity"]) * 100)]})
	menu.open("物品", "", rows, "返回", pause_menu)


func people_menu() -> void:
	var rows: Array = []
	for id: String in Game.customers:
		var c: Dictionary = Game.customers[id]
		var d: String = "%s・%d 歲%s" % [c["title"], int(Story.love[id]["age"]), "\n戀人" if Game.st["love"] == id else ""]
		if Game.has("quest_" + id):
			d += "\n\n請託：" + ("完成了" if Game.has("quest_done_" + id) else "%s %d／%d" % [Game.items[c["quest"]["item"]]["name"], Game.count(c["quest"]["item"]), int(c["quest"]["count"])])
		rows.append({"text": c["name"], "right": "好感度 %d" % Game.affinity(id), "desc": d + "\n\n25：提供情報\n35：可以一起出門\n50：個人請託，訂單加價兩成\n75：特別的禮物"})
	menu.open("人物", "", rows, "返回", pause_menu)


func help_menu() -> void:
	if Settings.touch:
		menu.open("操作說明", "左手拖動搖桿移動，右手按按鈕。", [
			{"text": "移動", "right": "左半邊拖動"}, {"text": "奔跑", "right": "搖桿推到底"}, {"text": "攻擊／重擊／翻滾", "right": "右下按鈕"}, {"text": "武器技", "right": "按住重擊，發亮後放開"}, {"text": "看破", "right": "快被打中時才翻滾"},
			{"text": "喝藥／鎖定敵人", "right": "右側小按鈕"}, {"text": "互動", "right": "靠近時出現的橘色按鈕"}, {"text": "對話", "right": "點畫面任何地方"}], "返回", pause_menu)
		return
	var rows: Array = []
	for a: String in ["light", "heavy", "roll", "potion", "lock", "run", "interact", "menu"]:
		rows.append({"text": Controls.NAMES[a], "right": Controls.key_name(a) + {"light": "／滑鼠左鍵", "heavy": "／滑鼠右鍵"}.get(a, "")})
	rows.append({"text": "武器技", "right": "按住重攻擊，發亮後放開"})
	rows.append({"text": "看破", "right": "快被打中時才翻滾"})
	menu.open("操作說明", "WASD 或左搖桿移動。手把：RB 輕攻擊、Y 重攻擊、B 翻滾、A 互動、X 喝藥。", rows, "返回", pause_menu)


func settings_menu() -> void:
	var v: Dictionary = Settings.values
	var rows: Array = []
	rows.append({"text": "畫質", "right": Settings.level_name() + ("（自動）" if v["quality"] == "auto" else ""), "desc": "高：全部效果，適合有獨立顯卡的電腦。\n中：保留陰影和描邊，關掉柔邊、光暈、水面反射與景深，適合內建顯示。\n低：關掉陰影與描邊，最順也最省電。\n自動：依裝置選擇，變慢時會自己降一級。" + ("\n\n目前用內建顯示晶片在跑。電腦有獨立顯卡的話，可到 Windows「設定 → 系統 → 顯示器 → 圖形」把瀏覽器設成高效能。" if Settings.weak and not Settings.mobile else ""), "cb": func() -> void:
		Settings.next_quality()
		settings_menu()})
	for a: Array in [["half_damage", "受到的傷害減半"], ["wide_timing", "放寬敲打與研磨判定"], ["color_label", "用文字標示鋼的顏色"], ["haze", "霧氣與光束"], ["near", "鏡頭拉近"], ["shake", "畫面震動"], ["vibrate", "手機震動"]]:
		rows.append({"text": a[1], "right": "開" if v[a[0]] else "關", "cb": func() -> void:
			Settings.put(a[0], not v[a[0]])
			settings_menu()})
	rows.append({"text": "新功能", "right": "開關", "desc": "看說明，或把不喜歡的功能關掉。", "cb": func() -> void: plus.features_menu(settings_menu)})
	for a: Array in [["volume", "音量"], ["music", "音樂"]]:
		rows.append({"text": a[1], "right": "%d%%" % roundi(float(v[a[0]]) * 100), "desc": "按一下調整。", "cb": func() -> void:
			Settings.put(a[0], 0.0 if float(v[a[0]]) >= 0.99 else snappedf(float(v[a[0]]) + 0.2, 0.2))
			Audio.music_volume()
			settings_menu()})
	rows.append({"text": "介面大小", "right": "%d%%" % roundi(float(v["text_scale"]) * 100), "cb": func() -> void:
		Settings.put("text_scale", 1.0 if float(v["text_scale"]) >= 1.14 else float(v["text_scale"]) + 0.05)
		settings_menu()})
	if not Settings.touch:
		rows.append({"text": "更改按鍵", "cb": keys_menu})
	menu.open("設定", "", rows, "返回", _focus_title if title else pause_menu)


func keys_menu() -> void:
	var rows: Array = []
	for a: String in Controls.NAMES:
		rows.append({"text": Controls.NAMES[a], "right": Controls.key_name(a), "desc": "按一下，再按想要的按鍵。Esc 取消。", "cb": func() -> void:
			rebinding = a
			menu.info.visible = true
			menu.info.text = "請按下「%s」要用的按鍵……" % Controls.NAMES[a]})
	rows.append({"text": "全部恢復預設", "cb": func() -> void:
		Settings.put("keys", {})
		Controls.setup()
		keys_menu()})
	menu.open("更改按鍵", "", rows, "返回", settings_menu)
