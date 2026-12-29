extends Node
## 經營、訂單、死亡、存檔、劇情資料的規則測試。執行：godot --headless --path . res://tests/test_game.tscn

var failed: int = 0
var passed: int = 0


func check(ok: bool, what: String) -> void:
	if ok: passed += 1
	else:
		failed += 1
		printerr("  失敗：", what)


func fake(recipe: String, q: float = 85.0, tough: float = 52.0, hrc: float = 55.0, sharp: float = 80.0) -> Dictionary:
	return Game.add_weapon(recipe, {"carbon": 0.7, "purity": 0.9, "hrc": hrc, "tough": tough, "sharp": sharp, "quality": q, "grade": ForgeMath.grade_of(q), "price": 150})


func _ready() -> void:
	Game.save_dir = "user://test_saves"
	for f: String in DirAccess.get_files_at(Game.save_dir):
		DirAccess.remove_absolute(Game.save_dir + "/" + f)
	time_and_body()
	economy()
	orders()
	death()
	saves()
	data_ok()
	print("通過 %d 項，失敗 %d 項" % [passed, failed])
	get_tree().quit(1 if failed else 0)


func time_and_body() -> void:
	Game.new_game()
	Game.spend("forge")
	check(Game.minutes() == 540 and float(Game.st["fatigue"]) == 30.0 and float(Game.st["food"]) == 65.0, "鍛造消耗")
	Game.st["food"] = 20.0
	check(is_equal_approx(Game.max_stamina(), 70.0), "飢餓降低體力上限")
	Game.st["food"] = 0.0
	check(is_equal_approx(Game.max_stamina(), 50.0), "飽足歸零體力減半")
	Game.st["fatigue"] = 100.0
	check(Game.too_tired(), "疲勞 100")
	var hit: Array = [false]
	Game.collapsed.connect(func() -> void: hit[0] = true, CONNECT_ONE_SHOT)
	Game.pass_time(2000)
	check(hit[0], "24:00 昏倒")
	Game.end_day(true)
	check(Game.minutes() == 480 and float(Game.st["fatigue"]) == 40.0 and int(Game.st["day"]) == 2, "昏倒後 08:00 醒來")


func economy() -> void:
	Game.new_game()
	Game.end_day(false)
	check(int(Game.st["gold"]) == 120, "每日支出 80")
	var broke: Array = [0]
	Game.bankrupt.connect(func() -> void: broke[0] += 1)
	for i: int in 4:
		Game.end_day(false)
	check(broke[0] >= 1 and int(Game.st["debt_days"]) >= 3, "連續欠款三天破產")
	check(Game.load_before_debt() and int(Game.st["day"]) >= 1, "破產可退回三天前")
	Game.new_game()
	check(Game.start_smelt("iron_ore", 5, 0.55) and not Game.smelt_ready(), "冶煉要過夜")
	Game.end_day(false)
	check(Game.smelt_ready(), "隔天可取")
	Game.collect_smelt()
	check((Game.st["ingots"] as Array).size() == 4, "一爐兩塊")
	var w: Dictionary = fake("sword")
	var w2: Dictionary = fake("dagger")
	check(Game.st["equipped"] == w["uid"] and not Game.toggle_display(w["uid"]) and Game.toggle_display(w2["uid"]), "裝備中的不能陳列")
	for i: int in 200:
		Game.wear(1)
	check(int(w["durability"]) == 0 and Game.attack_of(w) < 12.0, "耐久歸零攻擊減半")
	check(Game.repair(w["uid"]) and int(w["durability"]) == 164, "維修")
	# 新手自己採礦七天
	Game.new_game()
	for d: int in 7:
		Game.st["uid"] = 0
		var g: Dictionary = fake("sword", 55.0)
		g["price"] = 123
		Game._sold(g, 123)
		Game.add_gold(-10)
		Game.end_day(false)
	check(int(Game.st["gold"]) > 300, "新手七天後金錢 %d" % int(Game.st["gold"]))


func orders() -> void:
	Game.new_game()
	var o: Dictionary = Game.next_order("kai")
	Game.give_order("kai", o)
	var r: Dictionary = Game.deliver("kai", fake("sword", 85, 52)["uid"])
	check(r["all"] and Game.affinity("kai") == 22, "符合且 A 級 +12")
	check(Game.next_order("kai").is_empty(), "隔天才有新訂單")
	Game.end_day(false)
	Game.give_order("kai", Game.next_order("kai"))
	check(Game.st["orders"]["kai"]["weapon"] == "spear", "訂單會輪替")
	for i: int in 5:
		Game.st["gold"] = 500
		Game.end_day(false)
	check(Game.affinity("kai") == 19 and not (Game.st["orders"] as Dictionary).has("kai"), "逾期 −3")
	Game.st["affinity"] = {"kai": 20, "ada": 10, "noa": 10}
	check("".join(Game.best_companions()) == "kai", "都低於 25 由凱爾同行")
	Game.st["affinity"] = {"kai": 40, "ada": 40, "noa": 10}
	check(Game.best_companions().size() == 2, "同分讓玩家選")
	# 每張訂單都要有做得到的配方
	for id: String in Game.customers:
		for ord: Dictionary in Game.customers[id]["orders"]:
			var ok: bool = false
			for c: float in [0.5, 0.55, 0.6, 0.65, 0.7, 0.75, 0.8, 0.85, 0.9]:
				for t: float in range(150, 340, 5):
					var f: Dictionary = ForgeMath.finish(Game.weapons[ord["weapon"]], c, 0.92, 88, 85, 100, ForgeMath.critical_temp(c) + 45, "oil", t)
					f["toughness"] = f["tough"]
					f["sharpness"] = f["sharp"]
					ok = ok or Game.check_req(f, ord["req"]) == (ord["req"] as Dictionary).size() and float(f["fit"]) > 0.85
			check(ok, "%s 的 %s 訂單做得到 %s" % [id, ord["weapon"], ord["req"]])


func death() -> void:
	Game.new_game()
	Game.st["gold"] = 101
	Game.add_item("golem_core", 1)
	Game.die("field", Vector2(3, 4))
	check(int(Game.st["gold"]) == 51 and Game.count("iron_ore") == 0 and Game.count("golem_core") == 1, "掉落素材與一半金錢，任務道具保留")
	check(Game.minutes() == 720, "時間前進六小時")
	Game.recover_drop()
	check(int(Game.st["gold"]) == 101 and Game.count("iron_ore") == 8, "全部撿回")
	Game.add_item("hide", 2)
	Game.die("field", Vector2.ZERO)
	Game.die("field", Vector2.ONE)
	check(not (Game.st["drop"]["items"] as Dictionary).has("hide"), "二次死亡，舊掉落物消失")


func saves() -> void:
	Game.new_game()
	fake("sword")
	Game.start_smelt("iron_ore", 5, 0.55)
	Game.set_flag("ev_kai")
	Game.give_order("kai", Game.next_order("kai"))
	Game.die("field", Vector2(1, 2))
	var before: String = JSON.stringify(JSON.parse_string(JSON.stringify(Game.st)), "", true)
	check(Game.save_to("slot_1") and Game.save_to("slot_1"), "存檔")
	Game.new_game()
	check(Game.load_from("slot_1"), "讀檔")
	var after: Dictionary = Game.st.duplicate(true)
	after.erase("saved_at")
	check(JSON.stringify(JSON.parse_string(JSON.stringify(after)), "", true) == before, "讀檔後狀態一致")
	var f: FileAccess = FileAccess.open(Game.save_dir + "/slot_1.json", FileAccess.WRITE)
	f.store_string("{壞掉")
	f.close()
	check(Game.load_from("slot_1"), "壞檔改讀備份")


func data_ok() -> void:
	var stages: Dictionary = Game.load_json("stages")
	for id: String in stages:
		for it: Dictionary in stages[id]["interact"]:
			if it["t"] in ["exit", "bossgate"]:
				check(stages.has(it["to"]) and (it["t"] == "bossgate" or stages[it["to"]]["spawns"].has(it["spawn"])), "%s 的出口" % id)
		for e: Array in stages[id].get("enemies", []):
			check(Game.enemies.has(e[0]), "敵人 " + String(e[0]))
	var names: Array = []
	for p: String in Story.PEOPLE:
		names.append(Story.PEOPLE[p]["name"])
	for e: Dictionary in Story.data["events"]:
		check(stages.has(e["at"]), "事件地點 " + String(e["id"]))
		for l: String in e["lines"]:
			var w: String = l.substr(0, l.find("|"))
			check(l.contains("|") and (w == "" or w in names or w == "{同伴}" or Story.EXTRA_COLOR.has(w)), "台詞格式：" + l)
	for id: String in Game.enemies:
		for d: Array in Game.enemies[id]["drops"]:
			check(Game.items.has(d[0]), "掉落物 " + String(d[0]))
		check(float(Game.enemies[id]["attacks"][0]["dmg"]) * 1.5 < 100.0, "單發不秒殺")
