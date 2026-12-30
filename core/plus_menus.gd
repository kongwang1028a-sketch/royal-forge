class_name PlusMenus
extends Node
## 1.1 版新增的選單與流程：鑲嵌、招呼客人、懸賞板、試煉、成就、二周目、功能開關。

var m: Main
var before: Dictionary = {}      # 進入試煉前的生命與藥水


# ---- 功能開關 ----
func features_menu(back: Callable) -> void:
	var rows: Array = []
	var all: bool = true
	for f: Array in Plus.FEATURES:
		all = all and Plus.on(f[0])
	for f: Array in [["1.2 版畫面"]] + Plus.LOOKS + [["1.1 版玩法"]] + Plus.FEATURES:
		if f.size() == 1:
			rows.append({"head": f[0]})
			continue
		rows.append({"text": f[1], "right": "開" if Plus.on(f[0]) else "關", "desc": String(f[2]) + "\n\n再按一次可以%s。" % ("關閉" if Plus.on(f[0]) else "開啟"), "cb": func() -> void:
			Settings.put("f_" + f[0], not Plus.on(f[0]))
			if m.stage:
				m.stage.apply_quality()
			features_menu(back)})
	rows.append({"text": "玩法全部關閉" if all else "玩法全部開啟", "right": "回到 1.0 的玩法" if all else "", "desc": "全部關閉後，玩法和 1.0 版相同。存檔不受影響，隨時可以再打開。", "cb": func() -> void:
		for f: Array in Plus.FEATURES:
			Settings.values["f_" + f[0]] = not all
		Settings.put("haze", Settings.values["haze"])
		features_menu(back)})
	m.menu.open("新功能", "每一項都可以單獨開關。", rows, "返回", back)


# ---- 鑲嵌 ----
func infuse_menu() -> void:
	var rows: Array = []
	for w: Dictionary in Game.st["weapons"]:
		var id: String = Plus.infuse_id(w)
		rows.append({"text": Game.weapon_name(w) + ("（裝備中）" if w["uid"] == Game.st["equipped"] else ""), "right": "" if id == "" else "【%s】" % Plus.data["infuse"][id]["name"], "desc": Game.weapon_stats(w), "cb": func() -> void: infuse_pick(w)})
	if rows.is_empty():
		rows.append({"text": "還沒有武器", "off": true})
	m.menu.open("鑲嵌魔物素材", "選一把武器。鑲過的武器估價 +15%。", rows, "返回", m.anvil_menu)


func infuse_pick(w: Dictionary) -> void:
	var rows: Array = []
	for id: String in Plus.data["infuse"]:
		var f: Dictionary = Plus.data["infuse"][id]
		var now: bool = Plus.infuse_id(w) == id
		rows.append({"text": "【%s】%s %d／%d" % [f["name"], Game.items[id]["name"], Game.count(id), int(f["n"])], "right": "已鑲上" if now else "%d G" % int(f["gold"]), "off": not Plus.can_infuse(w, id), "desc": String(f["desc"]) + "\n\n花 30 分鐘。" + ("\n會取代原本的【%s】。" % Plus.data["infuse"][Plus.infuse_id(w)]["name"] if Plus.infuse_id(w) != "" else ""), "cb": func() -> void:
			if Plus.infuse(w, id):
				Audio.play("quench", -8.0, 1.3)
				Audio.play("hit_perfect", -4.0)
				Game.message.emit("%s鑲上了【%s】" % [Game.weapon_name(w), f["name"]])
				m.stage_refresh()
				if m.menu.is_open:
					infuse_pick(w)})
	m.menu.open(Game.weapon_name(w), "素材來自各地的魔物。持有 %d G" % int(Game.st["gold"]), rows, "返回", infuse_menu)


# ---- 招呼客人 ----
func serve() -> void:
	if m.busy:
		return
	m.menu.on_close = Callable()
	m.menu.close()
	m.busy = true
	var st: Stage = m.stage
	var p: Player = st.player
	p.position = Vector3(3.3, 0, -0.2)
	p.snap_face(Vector3(0, 0, 1))
	p.h.mode = "idle"
	st.focus = Vector3(3.2, 0, 0.9)
	var seen: Array = []
	var earned: int = 0
	var sold: int = 0
	var fame0: int = int(Game.st["fame"])
	for i: int in Plus.guest_count():
		if (Game.st["display"] as Array).is_empty():
			break
		var g: Dictionary = Plus.guest(seen)
		seen.append(g["name"])
		var h: Humanoid = Humanoid.create(g["look"])
		h.position = Vector3(0.2, 0, 4.0)
		st.add_child(h)
		st.people["guest"] = h
		Audio.play("door", -8.0)
		await _walk(h, [Vector3(0.4, 0, 2.6), Vector3(3.2, 0, 2.15)])
		h.rotation.y = PI
		var got: int = await _deal(g)
		if got > 0:
			earned += got
			sold += 1
			st.refresh_shelf()
		m.hud.close_dialog()
		await _walk(h, [Vector3(0.4, 0, 2.9), Vector3(0.0, 0, 4.3)], 4.6)
		st.people.erase("guest")
		h.queue_free()
	st.focus = Vector3.INF
	p.position = st.resolve(Vector3(3.4, 0, 1.9), 0.38)
	m.hud.close_dialog()
	m.busy = false
	Game.message.emit("今天賣出 %d 把，收入 %d G，名聲 %+d" % [sold, earned, int(Game.st["fame"]) - fame0])
	Game.spend("shop")
	m.check_story()


func _walk(h: Humanoid, path: Array, speed: float = 3.4) -> void:
	for to: Vector3 in path:
		h.mode = "walk"
		while is_instance_valid(h) and h.position.distance_to(to) > 0.08:
			var d: Vector3 = to - h.position
			var dt: float = minf(get_process_delta_time(), 0.05)
			h.position += d.limit_length(speed * dt)
			h.rotation.y = lerp_angle(h.rotation.y, atan2(d.x, d.z), 1.0 - exp(-12.0 * dt))
			await get_tree().process_frame
	h.mode = "idle"


func _say(g: Dictionary, text: String) -> void:
	(m.stage.people["guest"] as Humanoid).mode = "talk"
	await m.hud.say(g["name"], text, g["look"])
	(m.stage.people["guest"] as Humanoid).mode = "idle"


## 一位客人的完整交易，回傳成交金額，沒成交是 0
func _deal(g: Dictionary) -> int:
	var want: Array = g["want"]
	await _say(g, want[0])
	var list: Array = (Game.st["display"] as Array).map(func(u: String) -> Dictionary: return Game.weapon(u))
	var opts: Array = list.map(func(w: Dictionary) -> String: return "%s　硬 %.0f　韌 %.0f　利 %.0f　估價 %d G" % [Game.weapon_name(w), w["hrc"], w["toughness"], w["sharpness"], Plus.fair_price(w, g)])
	m.hud.show_line("", "（想要的是：%s）　推薦哪一把？" % Plus.want_text(want))
	var i: int = await m.hud.choose(opts + ["今天沒有適合您的"])
	if i >= list.size():
		Plus.add_fame(1)
		await _say(g, "這樣啊。謝謝妳老實說，我下次再來。")
		return 0
	var w: Dictionary = list[i]
	var fit: int = Plus.match_of(w, want)
	var fair: int = Plus.fair_price(w, g)
	await _say(g, ["嗯……跟我想的完全不一樣。", "東西不錯，可是我想要的不是這種。", "樣子對了。就是還差一點點……", "就是這個！拿在手上就知道。"][fit])
	var price: Array = Plus.ASK.map(func(k: float) -> int: return roundi(fair * k))
	m.hud.show_line("", "%s，估價 %d G。要怎麼開價？" % [Game.weapon_name(w), fair])
	var ask: int = [1, 2, 0, -1][await m.hud.choose(["照估價：%d G" % price[1], "開高一點：%d G" % price[2], "算便宜些：%d G" % price[0], "還是不賣了"])]
	if ask < 0:
		await _say(g, "是嗎？那我再去別家看看。")
		return 0
	if Game.rng.randf() < Plus.deal_chance(fit, ask, w):
		return await _sold(g, w, price[ask], fit, ask)
	if ask == 2 and fit >= 2:      # 還價
		var mid: int = roundi(fair * 1.08)
		await _say(g, "%d G？太貴了。%d G 的話，我現在就付。" % [price[2], mid])
		if await m.hud.choose(["成交", "不能再低了"]) == 0:
			return await _sold(g, w, mid, fit, 1)
	await _say(g, ["抱歉，這個我用不上。", "我再想想。", "可惜，差一點點。", "真的很喜歡……可是我付不起。"][fit])
	return 0


func _sold(g: Dictionary, w: Dictionary, price: int, fit: int, ask: int) -> int:
	Audio.play("coin")
	var f: int = Plus.sell_to(w, price, fit, ask)
	await _say(g, ["……算了，將就著用吧。", "雖然不太一樣，不過先用用看。", "嗯，不錯。謝謝。", "我會跟朋友說，買武器要來西街。"][fit])
	Game.message.emit("賣出%s，%d G，名聲 %+d" % [Game.weapon_name(w), price, f])
	return price


# ---- 懸賞板 ----
func board_menu() -> void:
	Plus.refresh_offers()
	var rows: Array = []
	var active: Array = Game.st["bounties"]
	rows.append({"head": "進行中（最多三張）"})
	for b: Dictionary in active:
		var ok: bool = Plus.bounty_ready(b)
		rows.append({"text": Plus.bounty_text(b), "right": "回報　%d G" % int(b["gold"]) if ok else "%d／%d" % [clampi(Plus.bounty_have(b), 0, int(b["n"])), int(b["n"])], "desc": "賞金 %d G，名聲 +%d。%s" % [int(b["gold"]), int(b["fame"]), "\n\n已經完成，按下去領賞金。" + ("\n會交出品質最低的那一把。" if b["kind"] == "weapon" else "") if ok else "\n\n還沒完成。按下去可以放棄這張懸賞。"], "cb": func() -> void:
			if Plus.claim_bounty(b):
				Audio.play("coin")
				Game.message.emit("完成懸賞，得到 %d G" % int(b["gold"]))
				board_menu()
			else:
				m.menu.ask("放棄懸賞？", Plus.bounty_text(b), "放棄", func() -> void:
					(Game.st["bounties"] as Array).erase(b)
					board_menu())})
	if active.is_empty():
		rows.append({"text": "還沒有接下懸賞", "off": true})
	rows.append({"head": "今天的懸賞"})
	for i: int in (Game.st["offers"] as Array).size():
		var b: Dictionary = Game.st["offers"][i]
		rows.append({"text": Plus.bounty_text(b), "right": "%d G" % int(b["gold"]), "off": active.size() >= 3, "desc": "賞金 %d G，名聲 +%d。\n\n接下之後才開始計算。沒有期限，每天會換一批新的。" % [int(b["gold"]), int(b["fame"])], "cb": func() -> void:
			Plus.take_bounty(i)
			Audio.play("page")
			board_menu()})
	m.menu.open("懸賞板", "店的名聲：%s" % Plus.fame_text(), rows, "離開", m.check_story)


func bounties_menu() -> void:
	var rows: Array = []
	for b: Dictionary in Game.st["bounties"]:
		rows.append({"text": Plus.bounty_text(b), "right": "可回報" if Plus.bounty_ready(b) else "%d／%d" % [clampi(Plus.bounty_have(b), 0, int(b["n"])), int(b["n"])]})
	if rows.is_empty():
		rows.append({"text": "沒有進行中的懸賞", "off": true})
	m.menu.open("懸賞", "到王都圖書館前面的懸賞板接取與回報。", rows, "返回", m.pause_menu)


# ---- 成就 ----
func feats_menu(back: Callable) -> void:
	var rows: Array = []
	for f: Array in Plus.data["feats"]:
		var got: bool = Game.st["feats"].has(f[0])
		rows.append({"text": ("★ " if got else "　 ") + String(f[1]), "right": "第 %d 天" % int(Game.st["feats"][f[0]]) if got else "%d／%d" % [mini(Plus.value(f[3]), int(f[4])), int(f[4])], "desc": f[2]})
	m.menu.open("成就", "完成 %d／%d" % [(Game.st["feats"] as Dictionary).size(), rows.size()], rows, "返回", back)


# ---- 劍之試煉 ----
func trial_menu() -> void:
	m.menu.open("劍之試煉", "最高紀錄：第 %d 波" % int(Game.st["trial_best"]), [{"text": "閉上眼睛", "desc": "夢裡的競技場。敵人一波比一波強，每一波結束後可以選一個祝福。\n\n時間不會流逝，武器不會磨損，倒下也不會掉東西。\n醒來時依照波數得到賞金。\n\n目前武器：%s" % ("空手" if Game.equipped().is_empty() else Game.weapon_name(Game.equipped())), "cb": func() -> void:
		m.menu.on_close = Callable()
		m.menu.close()
		before = {"hp": Game.st["hp"], "potions": Game.st["potions"], "best": int(Game.st["trial_best"])}
		Game.st["hp"] = Game.st["max_hp"]
		Game.st["potions"] = int(Game.bal["player"]["potions"])
		await m.go("trial", "door")
		m.stage.trial.cleared.connect(blessing)}], "離開")


func blessing(wave: int) -> void:
	var t: Trial = m.stage.trial
	if m.stage.player.dead:
		return
	var rows: Array = []
	for k: String in t.picks:
		var b: Array = Plus.data["boons"][k]
		var n: int = int(t.boons.get(k, 0))
		rows.append({"text": b[0], "right": "" if n == 0 else "已有 %d" % n, "desc": b[1], "cb": func() -> void:
			m.menu.on_close = Callable()
			m.menu.close()
			t.bless(k)
			Audio.play("heal")})
	rows.append({"text": "醒來", "right": "%d G" % t.reward(before["best"]), "desc": "帶著賞金離開夢境。", "cb": func() -> void:
		m.menu.on_close = Callable()
		m.menu.close()
		trial_end()})
	m.menu.open("撐過第 %d 波" % wave, "選一個祝福，並回復 15% 生命。", rows, "", func() -> void: blessing.call_deferred(wave))


func trial_end() -> void:
	var t: Trial = m.stage.trial
	if t.over:
		return
	t.over = true
	var gold: int = t.reward(int(before["best"]))
	var done: int = t.wave if not t.fighting else maxi(0, t.wave - 1)
	Game.st["hp"] = before["hp"]
	Game.st["potions"] = before["potions"]
	await m.go("town", "church", true)
	Game.add_gold(gold)
	if done > int(before["best"]):
		Plus.add_fame((done - int(before["best"])) * 2)
	Game.message.emit("從夢中醒來。撐過 %d 波，得到 %d G" % [done, gold])


# ---- 結局之後 ----
func travel_rows() -> Array:
	if not (Game.has("ending") and Plus.on("trial")):
		return []
	var out: Array = []
	for a: Array in [["swamp", "毒霧沼澤"], ["snow", "凍風雪山"], ["waste", "焦土荒原"], ["castle", "魔王城"]]:
		out.append({"text": a[1], "right": "2 小時", "desc": "舊地重遊。可以收集素材、挑戰菁英魔物。營地能直接回王都。", "cb": func() -> void:
			m.menu.close()
			for i: int in 4:
				Game.spend("travel")
			m.go(a[0], "gate")})
	return out


func cycle_row() -> Dictionary:
	return {"text": "二周目", "right": "第 %d 輪" % (int(Game.st["cycle"]) + 1), "desc": "帶著現在的武器、店面升級、名聲和一半的錢，從第一天重新開始。\n\n魔物的生命 +60%、傷害 +30%，每一輪都會再加。\n\n建議先到教堂存檔。", "cb": func() -> void:
		m.menu.ask("開始二周目？", "故事會從頭開始。目前的進度請先到教堂存檔。", "重新開始", func() -> void:
			Plus.new_cycle()
			m.go("shop", "anvil", true))}
