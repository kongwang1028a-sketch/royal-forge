extends Node
## 1.1 版新功能測試：規則＋實際流程。godot --headless --fixed-fps 60 --path . res://tests/test_plus.tscn
var failed: int = 0
var passed: int = 0
var m: Main
var watch: float = 0.0


func check(ok: bool, what: String) -> void:
	if ok: passed += 1
	else:
		failed += 1
		printerr("  失敗：", what)


func frames(n: int) -> void:
	for i: int in n: await get_tree().process_frame


func give(recipe: String, q: float = 85.0, tough: float = 60.0) -> Dictionary:
	return Game.add_weapon(recipe, {"carbon": 0.7, "purity": 0.9, "hrc": 57.0, "tough": tough, "sharp": 85.0, "quality": q, "grade": ForgeMath.grade_of(q), "price": 150})


func calm() -> void:
	for i: int in 2000:
		if m.hud.dialog.visible: m.hud.press_advance()
		elif not m.busy and m.stage: return
		await get_tree().process_frame
	check(false, "流程卡住")


func enter(id: String, spawn: String) -> void:
	m.go(id, spawn, true)
	await frames(5)
	await calm()


func hold(a: String, on: bool) -> void:
	var e: InputEventAction = InputEventAction.new()
	e.action = a
	e.pressed = on
	Input.parse_input_event(e)


func _ready() -> void:
	Game.save_dir = "user://test_plus"
	DirAccess.make_dir_recursive_absolute(Game.save_dir)
	for f: String in DirAccess.get_files_at(Game.save_dir):
		DirAccess.remove_absolute(Game.save_dir + "/" + f)
	seed(5)
	Game.rng.seed = 5
	rules()
	m = Main.new()
	add_child(m)
	await frames(5)
	Game.new_game()
	for e: Dictionary in Story.data["events"]: Game.st["flags"]["ev_" + String(e["id"])] = 1
	await skills()
	await counter()
	await elites()
	await service()
	await trial()
	await parts()
	await pair()
	await tales()
	await switches()
	print("通過 %d 項，失敗 %d 項" % [passed, failed])
	get_tree().quit(1 if failed else 0)


func rules() -> void:
	Game.new_game()
	check(Game.st.has("fame") and int(Game.st["fame"]) == 0, "新存檔有名聲")
	# 舊存檔備份與相容
	var old: Dictionary = Game.st.duplicate(true)
	for k: String in Plus.fresh(): old.erase(k)
	old["gold"] = 777
	old["saved_at"] = "2026-12-30 08:00:00"
	var f: FileAccess = FileAccess.open(Game.save_dir + "/slot_1.json", FileAccess.WRITE)
	f.store_string(JSON.stringify(old))
	f.close()
	Game.backup_old()
	check(int(Game.read_save("before_1").get("gold", 0)) == 777, "更新前自動備份")
	check(Game.load_from("slot_1") and int(Game.st["gold"]) == 777 and Game.st.has("bounties"), "舊存檔可以讀")
	# 鑲嵌
	Game.new_game()
	var w: Dictionary = give("sword")
	check(not Plus.infuse(w, "moss"), "素材不夠不能鑲")
	Game.add_item("moss", 4)
	var p0: int = int(w["price"])
	check(Plus.infuse(w, "moss") and Game.count("moss") == 0 and int(w["price"]) > p0, "鑲嵌毒苔")
	var p1: int = int(w["price"])
	Game.add_item("shell", 3)
	Game.st["gold"] = 500
	check(Plus.infuse(w, "shell") and int(w["price"]) == p1, "換鑲不重複加價")
	check(Game.weapon_stats(w).contains("岩殼"), "武器說明顯示鑲嵌")
	for id: String in Plus.data["infuse"]: check(Game.items.has(id), "鑲嵌素材存在 " + id)
	# 來客
	for i: int in 60:
		var g: Dictionary = Plus.guest()
		for r: String in g["want"][1]: check(Game.weapons.has(r), "來客武器種類")
		check(Plus.want_text(g["want"]).length() > 5, "來客需求文字")
	check(Plus.match_of(w, ["", ["sword"], "tough", 50]) == 3 and Plus.match_of(w, ["", ["axe"], "tough", 99]) == 0, "配對判斷")
	var mk: Array = Plus.market()
	check(mk[0] != mk[1] and mk == Plus.market(), "每日行情固定")
	Game.st["fame"] = 29
	Plus.add_fame(5)
	check(Plus.level() == 1, "名聲升級")
	# 懸賞：各種類都能接、能交
	for d: int in 40:
		Game.st["day"] = d + 1
		Plus.refresh_offers()
		check((Game.st["offers"] as Array).size() == 3, "每天三張懸賞")
		Game.st["bounties"] = []
		while not (Game.st["offers"] as Array).is_empty(): Plus.take_bounty(0)
		for b: Dictionary in (Game.st["bounties"] as Array).duplicate():
			match String(b["kind"]):
				"kill":
					check(not Plus.bounty_ready(b), "剛接下時未完成")
					for i: int in int(b["n"]): Game.add_kill(b["id"])
				"item": Game.add_item(b["id"], int(b["n"]))
				"elite": Plus.bump("elite")
				"weapon": give(b["id"])
			var g0: int = int(Game.st["gold"])
			check(Plus.claim_bounty(b) and int(Game.st["gold"]) == g0 + int(b["gold"]), "回報懸賞 " + Plus.bounty_text(b))
	# 存檔來回
	Game.save_to("slot_2")
	check(Game.load_from("slot_2") and Plus.level() >= 1, "新資料存讀檔")
	Plus.refresh_offers()
	# 成就
	Plus.check_feats()
	check(Game.st["feats"].has("infuse1") and Game.st["feats"].has("bounty15"), "成就判定")
	# 二周目
	Game.set_flag("ending")
	var n: int = (Game.st["weapons"] as Array).size()
	Plus.new_cycle()
	check(int(Game.st["cycle"]) == 1 and int(Game.st["day"]) == 1 and (Game.st["weapons"] as Array).size() == n and not Game.has("ending"), "二周目保留武器")
	var e: Enemy = Enemy.create("slime", false)
	check(e.max_hp > 75.0 and e.power > 1.2, "二周目敵人變強")
	e.free()
	# 菁英每天固定
	Game.st["cycle"] = 0
	var hits: int = 0
	for d: int in 100:
		Game.st["day"] = d + 3
		hits += int(int(Plus.elite_pick("field", 11, false)[0]) >= 0)
	check(hits > 40 and hits < 80, "菁英出現率 %d%%" % hits)
	Game.st["day"] = 1
	check(int(Plus.elite_pick("field", 11, true)[0]) == -1, "前兩天沒有菁英")


func target(id: String = "rock") -> Enemy:
	for x: Enemy in m.stage.enemies:
		x.position = Vector3(26, 0, 18)
	var e: Enemy = null
	for x: Enemy in m.stage.enemies:
		if x.id == id: e = x
	e.position = Vector3(0, 0, 8)
	e.max_hp = 5000.0
	e.hp = 5000.0
	e.wake()
	return e


func skills() -> void:
	for r: String in Game.weapons:
		var w: Dictionary = give(r)
		Game.st["equipped"] = w["uid"]
		await enter("field", "gate")
		var e: Enemy = target()
		var p: Player = m.stage.player
		p.position = m.stage.resolve(e.position + Vector3(2.4 if r != "spear" else 3.5, 0, 0), 0.4)
		p.mercy = 99.0
		var hp0: float = e.hp
		var n0: int = int(Game.st["stats"].get("skill", 0))
		hold("heavy", true)
		await frames(2)
		check(p.state == "attack", r + " 開始重擊")
		await frames(80)
		check(p.full and p.state == "attack", r + " 按住會蓄滿")
		hold("heavy", false)
		var seen: bool = false
		for i: int in 90:
			await get_tree().process_frame
			seen = seen or p.state == "skill"
		check(seen and p.state == "free" and int(Game.st["stats"]["skill"]) == n0 + 1, r + " 放開使出武器技")
		print("  武器技 %s 傷害 %.0f（普通重擊 %.0f）" % [r, hp0 - e.hp, Game.attack_of(w) * 1.8])
		check(hp0 - e.hp > Game.attack_of(w) * 2.0, r + " 武器技傷害")
		check(absf(p.h.rotation.y) < 0.01, r + " 收招後姿勢回正")
		# 點一下仍是普通重擊
		hold("heavy", true)
		await frames(2)
		hold("heavy", false)
		await frames(110)
		check(int(Game.st["stats"]["skill"]) == n0 + 1 and p.state == "free", r + " 短按仍是重擊")


func counter() -> void:
	await enter("field", "gate")
	var e: Enemy = target("slime")
	var p: Player = m.stage.player
	p.position = e.position + Vector3(1.4, 0, 0)
	p.press("roll")
	await frames(6)
	check(p.state == "roll", "翻滾中")
	p.take(10.0, e.position)
	check(p.see_t > 0.0 and m.stage.slow > 0.0 and p.hp == p.max_hp, "看破")
	var t0: float = e.time
	await frames(6)
	check(e.time - t0 < 0.06, "看破時敵人變慢")
	await frames(60)
	e.interrupt()
	p.see_t = 0.0
	p.position = e.position + Vector3(1.4, 0, 0)
	p.snap_face(Vector3(-1, 0, 0))
	var h: float = e.hp
	m.stage.player_hit(3.0, 360.0, 1.0, false)
	check(absf((h - e.hp) / Game.attack_of(Game.equipped()) - 2.2) < 0.01, "處決 2.2 倍")
	h = e.hp
	m.stage.player_hit(3.0, 360.0, 1.0, false)
	check(absf((h - e.hp) / Game.attack_of(Game.equipped()) - 1.25) < 0.01, "處決只有第一擊")
	# 中毒會持續扣血，也能致死並掉落
	var w: Dictionary = Game.equipped()
	w["infuse"] = "moss"
	m.stage.player_hit(3.0, 360.0, 1.0, false)
	h = e.hp
	p.position = Vector3(-20, 0, -15)
	await frames(100)
	check(e.hp < h, "中毒扣血")
	e.hp = 1.0
	e.burn(5.0, 3.0, Color.RED)
	await frames(60)
	check(not is_instance_valid(e) or e.dead, "中毒致死")
	w.erase("infuse")


func elites() -> void:
	var tried: bool = false
	for d: int in range(3, 30):
		Game.st["day"] = d
		if int(Plus.elite_pick("field", 11, false)[0]) < 0: continue
		Game.st["slain"] = {}
		Game.st["minutes"] = 600.0
		await enter("field", "gate")
		var found: Array = m.stage.enemies.filter(func(x: Enemy) -> bool: return x.elite != "")
		check(found.size() == 1, "場上一隻菁英")
		var e: Enemy = found[0]
		check(e.max_hp > float(Game.enemies[e.id]["hp"]) * 1.9 and float(Game.enemies[e.id]["speed"]) != float(e.data["speed"]), "菁英較強且不改到共用資料")
		var g: int = int(Game.st["gold"])
		e.take(99999.0, Vector3.ZERO, true)
		check(int(Game.st["gold"]) > g, "菁英賞金")
		tried = true
		if d > 8: break
	check(tried, "測到菁英")


func service() -> void:
	Game.st["display"] = []
	for i: int in 2: Game.st["display"].append(give("sword")["uid"])
	Game.st["display"].append(give("dagger")["uid"])
	Game.st["display"].append(give("axe")["uid"])
	Game.st["fame"] = 95
	Game.st["minutes"] = 600.0
	await enter("shop", "door")
	var g: int = int(Game.st["gold"])
	m.counter_menu()
	await frames(2)
	m.plus.serve()
	var guard: int = 0
	while m.busy and guard < 9000:
		guard += 1
		if m.hud.d_choices.get_child_count() > 0:
			for b: Node in m.hud.d_choices.get_children(): check((b as Button).get_minimum_size().x < 1130.0, "選項寬度 " + (b as Button).text)
			(m.hud.d_choices.get_child(0) as Button).pressed.emit()
			await frames(3)
		elif m.hud.dialog.visible: m.hud.press_advance()
		await get_tree().process_frame
	check(guard < 9000 and int(Game.st["gold"]) > g, "招呼客人賣出 %d G" % (int(Game.st["gold"]) - g))
	check(Game.minutes() == 720 and not m.stage.people.has("guest") and m.stage.focus == Vector3.INF, "接待後恢復正常")


func trial() -> void:
	Game.st["flags"]["beat_golem"] = 1
	Game.st["day"] = 5
	var w: Dictionary = give("sword")
	w["sharpness"] = 170.0
	Game.st["equipped"] = w["uid"]
	await enter("town", "church")
	Game.st["hp"] = 61.0
	m.stage.player.hp = 61.0
	m.plus.trial_menu()
	(m.menu.list.get_child(0) as Button).pressed.emit()
	await frames(60)
	await calm()
	check(m.stage.id == "trial" and m.stage.trial != null, "進入試煉")
	var min0: int = Game.minutes()
	var dur: int = int(w["durability"])
	var it: int = Game.st["items"].hash()
	for i: int in 30000:
		await get_tree().process_frame
		if m.stage.id != "trial": break
		var t: Trial = m.stage.trial
		if m.menu.is_open:
			if t.wave == 6: break
			(m.menu.list.get_child(t.wave % 3) as Button).pressed.emit()
			continue
		m.stage.player.mercy = 9.0
		for e: Enemy in m.stage.enemies:
			if is_instance_valid(e) and not e.dead and i % 40 == 0:
				e.take(99999.0, m.stage.player.position, true)
				break
	check(m.stage.id == "trial" and m.stage.trial.wave == 6 and int(Game.st["trial_best"]) == 6, "撐過六波（含頭目）")
	check(Game.minutes() == min0 and int(w["durability"]) == dur and Game.st["items"].hash() == it and not Game.st["slain"].has("trial_0"), "試煉不耗時間、耐久與掉落")
	var total: int = 0
	for k: String in m.stage.trial.boons: total += int(m.stage.trial.boons[k])
	check(total == 5, "祝福累積 %d" % total)
	var g: int = int(Game.st["gold"])
	var best: int = int(m.plus.before["best"])
	m.menu.on_close = Callable()
	m.menu.close()
	m.stage.trial.choosing = false
	await frames(120)
	m.stage.player.mercy = 0.0
	m.stage.player.take(99999.0, Vector3.ZERO)
	await frames(400)
	await calm()
	check(m.stage.id == "town" and int(Game.st["gold"]) >= g + 6 * 12 + (6 - best) * 30, "倒下後醒來並領賞")
	check((Game.st["drop"] as Dictionary).is_empty() and int(Game.st["hp"]) == 61, "倒下沒有損失")
	# 結局後旅行
	Game.set_flag("ending")
	Game.set_flag("departed")
	for id: String in ["swamp", "snow", "waste", "castle"]:
		await enter(id, "gate")
		m.camp_menu()
		check(m.menu.list.get_children().any(func(b: Node) -> bool: return b is Button and (b as Button).text == "回王都"), id + " 能回王都")
		m.menu.on_close = Callable()
		m.menu.close()


func parts() -> void:
	for id: String in ["golem", "treant", "beast", "blackknight", "king"]:
		Game.st["flags"].erase("beat_" + id)
		await enter(id, String(Game.load_json("stages")[id]["spawns"].keys()[0]))
		var b: Enemy = m.stage.boss
		check(b != null and b.limbs.size() >= 2, id + " 有部位")
		b.wake()
		await calm()
		var before: int = 0
		for v: Variant in (Game.st["items"] as Dictionary).values(): before += int(v)
		for i: int in b.limbs.size():
			b._break(i)
			check(b.limbs[i]["broken"], "%s 部位 %d 打斷" % [id, i])
			await frames(4)
		var after: int = 0
		for v: Variant in (Game.st["items"] as Dictionary).values(): after += int(v)
		check(after > before, id + " 打斷會掉素材")
		check(not b._attacks().is_empty(), id + " 打斷後還有招式")
		m.stage.player.mercy = 99.0
		b.state = "chase"
		await frames(240)
		check(is_instance_valid(b) and not b.dead, id + " 打斷後仍正常行動")
	Settings.values["f_parts"] = false
	await enter("golem", String(Game.load_json("stages")["golem"]["spawns"].keys()[0]))
	check(m.stage.boss.limbs.is_empty(), "關閉後沒有部位")
	Settings.values["f_parts"] = true


func pair() -> void:
	Game.st["flags"].erase("ending")
	Game.set_flag("departed")
	Game.st["party"] = ["kai", "ada", "baro"]
	Game.st["companion"] = "kai"
	Game.st["companion2"] = ""
	await enter("treant", String(Game.load_json("stages")["treant"]["spawns"].keys()[0]))
	var one: float = m.stage.boss.max_hp
	check(m.stage.mates.size() == 1, "一位同伴")
	Game.st["companion2"] = "baro"
	m.stage_refresh()
	check(m.stage.mates.size() == 2, "旅途中加入的同伴馬上出現")
	await enter("treant", String(Game.load_json("stages")["treant"]["spawns"].keys()[0]))
	check(m.stage.mates.size() == 2 and is_equal_approx(m.stage.boss.max_hp, one * 1.4), "兩位同伴，頭目更耐打")
	await enter("swamp", "camp")
	m.party_menu()
	(m.menu.list.get_child(1) as Button).pressed.emit()      # 艾妲：換掉較早加入的凱爾
	await frames(2)
	check(Game.st["companion"] == "baro" and Game.st["companion2"] == "ada", "換夥伴")
	m.menu.on_close = Callable()
	m.menu.close()
	m.party_changed = false


## 自動按完對話；有選項時選第 n 個
func drive(n: int) -> void:
	await frames(3)
	for i: int in 4000:
		if m.hud.d_choices.get_child_count() > 0:
			(m.hud.d_choices.get_child(mini(n, m.hud.d_choices.get_child_count() - 1)) as Button).pressed.emit()
			await frames(2)
		elif m.hud.dialog.visible: m.hud.press_advance()
		elif not m.busy and not m.hud.dialog.visible: return
		await get_tree().process_frame
	check(false, "對話卡住")


func tales() -> void:
	Game.st["flags"].erase("ending")
	Game.st["love"] = ""
	Game.st["endings"] = []
	for id: String in Story.love:
		check(int(Story.love[id]["age"]) >= 20, id + " 成年")
		Game.st["affinity"][id] = 70
	await enter("town", "church")
	Game.st["minutes"] = 700.0
	check(m.tales.date_rows("kai", Vector3.ZERO)[0]["off"], "白天不能約會")
	Game.st["minutes"] = 1050.0
	check(not m.tales.date_rows("kai", Vector3.ZERO)[0]["off"], "傍晚可以約會")
	m.tales.date("kai", m.stage.player.position)
	await drive(0)
	check(int(Game.st["flags"]["dates_kai"]) == 1, "第一次約會")
	check(m.tales.date_rows("kai", Vector3.ZERO)[0]["off"], "一天一次")
	m.tales.date("kai", m.stage.player.position)
	await drive(1)
	check(Game.st["love"] == "" and int(Game.st["flags"]["dates_kai"]) == 1, "婉拒告白，之後還能再聽")
	m.tales.date("kai", m.stage.player.position)
	await drive(0)
	check(Game.st["love"] == "kai", "成為戀人")
	check(Game.best_companions() == ["kai"], "戀人一定同行")
	check(not m.tales.next_date("ada").has("confess"), "其他人仍可以出門")
	Game.st["flags"]["dates_ada"] = 1
	check(m.tales.next_date("ada").is_empty(), "其他人不會再告白")
	# 瑪琳的藥
	Game.st["flags"].erase("med_done")
	Game.st["gold"] = 500
	await enter("shop", "door")
	m.tales.medicine(Vector3.ZERO)
	for i: int in 2000:
		if m.menu.is_open: break
		if m.hud.dialog.visible: m.hud.press_advance()
		await get_tree().process_frame
	(m.menu.list.get_child(1) as Button).pressed.emit()
	await calm()
	check(Game.has("med_done") and int(Game.st["gold"]) in [320, 350, 380], "買藥 %d" % Game.st["gold"])
	# 品評會
	var gold: int = int(Game.st["gold"])
	var fame: int = int(Game.st["fame"])
	var count: int = (Game.st["weapons"] as Array).size()
	give("sword", 95.0, 60.0)
	m.busy = true
	m.tales.contest()
	for i: int in 30:      # 等到選項出現
		await get_tree().process_frame
	(m.hud.d_choices.get_child(0) as Button).pressed.emit()
	for i: int in 3000:
		if int(Game.st["fame"]) > fame: break
		if m.hud.dialog.visible: m.hud.press_advance()
		await get_tree().process_frame
	m.hud.close_dialog()
	m.busy = false
	check(int(Game.st["fame"]) >= fame + 40 and int(Game.st["gold"]) >= gold + 500, "品評會第一名 %d %d" % [int(Game.st["fame"]) - fame, int(Game.st["gold"]) - gold])
	check((Game.st["weapons"] as Array).size() == count + 1, "作品會還回來")
	# 結局
	Game.st["flags"]["sia_quality"] = 0.0
	check(not Story.ending_open("seal") and Story.ending_open("snap"), "隱藏結局要準備")
	Game.st["flags"]["sia_quality"] = 80.0
	Game.st["sold"] = 5
	Game.st["sold_quality"] = 450.0
	check(Story.ending_open("seal"), "條件足夠時開放（名聲 %.0f）" % Game.reputation())
	for i: int in 4:
		m.busy = true
		m.tales.pick_ending()
		await frames(4)
		(m.hud.d_choices.get_child(i) as Button).pressed.emit()
		for k: int in 6000:
			if (Game.st["endings"] as Array).size() > i: break
			if m.hud.dialog.visible: m.hud.press_advance()
			await get_tree().process_frame
		m.hud.close_dialog()
		m.busy = false
	check((Game.st["endings"] as Array).size() == 4 and Plus.value("endings") == 4, "四種結局都能看")
	var text: String = JSON.stringify(Game.st)
	check(text.length() > 100, "存檔可寫出")
	# 每個事件都能觸發，台詞說話者格式正確
	for e: Dictionary in Story.data["events"]:
		for l: String in e.get("lines", []): check("|" in l, "%s 台詞格式" % e["id"])
	Plus.new_cycle()
	check(Game.st["love"] == "" and (Game.st["endings"] as Array).size() == 4, "二周目保留結局紀錄、重新開始感情")
	for e: Dictionary in Story.data["events"]: Game.st["flags"]["ev_" + String(e["id"])] = 1


func switches() -> void:
	var keep: Dictionary = Settings.values.duplicate()
	for f: Array in Plus.FEATURES: Settings.values["f_" + f[0]] = false
	m.plus.features_menu(func() -> void: pass)
	check(m.menu.list.get_child_count() == Plus.FEATURES.size() + Plus.LOOKS.size() + 4, "功能開關選單")
	m.menu.on_close = Callable()
	m.menu.close()
	await enter("town", "church")
	check(m.stage.items.filter(func(x: Dictionary) -> bool: return x["t"] == "board").is_empty(), "關閉後沒有懸賞板")
	m.church_menu()
	check(m.menu.list.get_child_count() == 4, "關閉後教堂只有存檔")
	Game.st["minutes"] = 600.0
	await enter("field", "gate")
	check(m.stage.enemies.all(func(x: Enemy) -> bool: return x.elite == ""), "關閉後沒有菁英")
	var p: Player = m.stage.player
	hold("heavy", true)
	await frames(75)
	check(p.state == "free" or p.hit_done, "關閉後按住仍是普通重擊")
	hold("heavy", false)
	await frames(5)
	check(not m.hud.map.visible, "關閉後沒有小地圖")
	Settings.values = keep
