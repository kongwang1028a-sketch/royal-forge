extends Node
## 遊戲流程：鐵砧選單 → 工坊 → 成品進背包 → 裝備、陳列、存讀檔
var bad: int = 0
var m: Node

func check(c: bool, t: String) -> void:
	print("  ", "合格 " if c else "不合格 ", t)
	if not c: bad += 1

func wait(n: int) -> void:
	for i: int in n: await get_tree().process_frame

func open_shop() -> void:
	m.anvil_menu()
	await wait(3)
	m.menu.close()
	await wait(3)
	m.start_workshop()
	for i: int in 200:
		if m.forge: break
		await get_tree().process_frame
	await wait(5)

func _ready() -> void:
	Settings.values["forge_taught"] = 9
	Game.new_game()
	m = load("res://core/main.tscn").instantiate()
	add_child(m)
	await wait(10)
	Game.new_game()
	for f: String in ["ev_intro", "ev_first", "forged_any"]: Game.set_flag(f)
	m.go("shop", "", true)
	await wait(60)
	for i: int in 300:
		if not m.busy and not m.hud.dialog.visible: break
		if m.hud.dialog.visible: m.hud.press_advance()
		await get_tree().process_frame
	var n: int = (Game.st["ingots"] as Array).size()
	await open_shop()
	check(m.forge is Workshop, "進入工坊")
	m.forge.done.emit(null, 0, -1, "")
	await wait(60)
	check((Game.st["ingots"] as Array).size() == n and m.forge == null and m.stage.is_inside_tree(), "沒動工就離開，鋼錠還在")
	for id: String in ["sword", "axe"]:
		await open_shop()
		var w: Workshop = m.forge
		w.recipe = id
		w.take()
		await wait(5)
		var b: Billet = w.s.b
		for i: int in 40:
			b.temp.fill(1050.0)
			w.s.hammer(randf() * b.length(), randf_range(-0.9, 0.9), 1.0, 0, i % 2 == 0)
		b.hard.fill(0.95)
		b.tmp.fill(270.0)
		b.temp.fill(25.0)
		b.gl.fill(1.0)
		w.go("bench")
		w._part("guard", 4)
		await wait(20)
		w.finish()
		await wait(20)
		w._on_action("finish_story")
		await wait(90)
		var got: Dictionary = (Game.st["weapons"] as Array)[-1]
		check(got["recipe"] == id and got.has("geo"), "成品有自己的外形：" + Game.weapon_name(got))
		Game.st["equipped"] = got["uid"]
		m.stage_refresh()
		await wait(5)
		var sh: Node3D = Kit.weapon(id, got)
		check(sh.find_children("*", "MeshInstance3D", true, false).size() >= 2, "手上的武器照外形重建")
		sh.free()
		check(Game.attack_of(got) > 0.0 and m.stage.player.w_cfg().has("reach"), "長相影響手感 %s" % str([got["reach_k"], got["attack_k"], got["speed_k"]]))
	check((Game.st["ingots"] as Array).size() == n - 2, "用掉兩塊鋼錠")
	var geo: String = Game.st["weapons"][-1]["geo"]
	var t: String = JSON.stringify(Game.st)
	var back: Dictionary = JSON.parse_string(t)
	check(back["weapons"][-1]["geo"] == geo and Billet.unpack("axe", geo) != null, "存檔後外形不變")
	Game.st["display"] = [Game.st["weapons"][-1]["uid"]]
	m.stage_refresh()
	await wait(10)
	check(Lore.book().size() >= 2, "打鐵時學到筆記 %d 則" % Lore.book().size())
	var e: Dictionary = Lore.entry(Lore.book().keys()[0])
	for right: bool in [false, true, true]:
		var gold: int = int(Game.st["gold"])
		Lore.quiz(m.menu, e, 1, Callable(), "返回")
		for b: Node in m.menu.list.get_children():
			if b is Button and ((b as Button).text == e["o"][0]) == right and (b as Button).text in e["o"]:
				(b as Button).pressed.emit()
				break
		await wait(2)
		print("    測驗 答對=", right, " 金幣變化 ", int(Game.st["gold"]) - gold)
	check(Lore.solved() == 1, "測驗只算一次")
	for x: Dictionary in Lore.data:
		Lore.book()[x["id"]] = 0
		Lore.page(m.menu, x, Callable(), "返回")
		Lore.quiz(m.menu, x, 2, Callable(), "返回")
	check(Lore.data.size() == 41, "41 則都能打開")
	Lore.menu(m.menu, Callable())
	await wait(2)
	m.menu.close()
	for id: String in ["pause_menu", "desk_menu"]:
		m.call(id)
		await wait(2)
		m.menu.close()
		await wait(5)
	print("不合格 ", bad)
	get_tree().quit()
