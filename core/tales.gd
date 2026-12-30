class_name Tales
extends Node
## 1.3 版的故事流程：約會與告白、瑪琳的藥、品評會、結局選擇與紀錄。台詞在 romance.json、endings.json、story.json。

var m: Main


# ---- 約會與告白 ----
## 下一次約會，沒有時是空字典。已經有戀人時，其他人不會再告白
func next_date(id: String) -> Dictionary:
	var n: int = int(Game.st["flags"].get("dates_" + id, 0))
	var list: Array = Story.love[id]["dates"]
	if n >= list.size() or Game.st["love"] == id:
		return {}
	var d: Dictionary = list[n]
	if d.has("confess") and String(Game.st["love"]) != "":
		return {}
	return d


func date_rows(id: String, pos: Vector3) -> Array:
	var d: Dictionary = next_date(id)
	if d.is_empty() or Game.affinity(id) < int(d["aff"]):
		return []
	var ready: bool = Game.minutes() >= 1020 and int(Game.st["flags"].get("date_day", 0)) != int(Game.st["day"])
	return [{"text": "一起出門走走", "right": "1 小時" if ready else "傍晚 5 點後", "off": not ready, "desc": "兩個人的時間。%s" % ("對方好像有話想說。" if d.has("confess") else ""), "cb": func() -> void:
		m.menu.on_close = Callable()
		m.menu.close()
		date(id, pos)}]


func date(id: String, pos: Vector3) -> void:
	var d: Dictionary = next_date(id)
	Game.st["flags"]["date_day"] = int(Game.st["day"])
	m.busy = true
	await m.hud.fade_to(1.0, 0.35)
	await m.hud.fade_to(0.35, 0.35)      # 稍暗的畫面，像是別的時間
	m.stage.focus = pos
	await m._lines(d["lines"])
	if d.has("confess"):
		m.hud.show_line("", "%s在等妳的回答。" % Story.PEOPLE[id]["name"])
		if await m.hud.choose(["我也喜歡你。" if Story.PEOPLE[id].get("male", false) else "我也喜歡妳。", "想再當一陣子朋友。"]) == 0:
			await m._lines(d["yes"])
			Game.st["love"] = id
			Game.st["flags"]["dates_" + id] = int(Game.st["flags"].get("dates_" + id, 0)) + 1
			Game.add_affinity(id, 10)
			Plus.bump("love")
			Game.message.emit("和%s成為戀人了" % Story.PEOPLE[id]["name"])
		else:      # 之後還可以再聽一次
			await m._lines(d["no"])
	else:
		m.hud.show_line("", "要說什麼？")
		var i: int = await m.hud.choose(d["ask"])
		var good: bool = d["good"].any(func(x: Variant) -> bool: return int(x) == i)
		await m._lines(d["yes" if good else "no"])
		Game.st["flags"]["dates_" + id] = int(Game.st["flags"].get("dates_" + id, 0)) + 1
		Game.add_affinity(id, 8 if good else 3)
		Game.message.emit("%s的好感度 +%d" % [Story.PEOPLE[id]["name"], 8 if good else 3])
	m.hud.close_dialog()
	m.stage.focus = Vector3.INF
	await m.hud.fade_to(0.0, 0.3)
	m.busy = false
	for i: int in 2:
		Game.spend("travel")
	m.check_story()


## 營地：和戀人、或好感夠高的同行者獨處
func camp_row() -> Dictionary:
	var who: String = ""
	for c: String in [Game.st["companion"], Game.st["companion2"]]:
		if c != "" and Story.love.has(c):
			var d: Dictionary = next_date(c)
			if Game.st["love"] == c or (not d.is_empty() and Game.affinity(c) >= int(d["aff"])):
				who = c
				break
	if who == "":
		return {"text": "一起守夜", "off": true, "desc": "和好感度夠高的常客同行時，可以兩個人守夜。"}
	return {"text": "一起守夜", "right": Story.PEOPLE[who]["name"], "desc": "其他人都睡了，只剩兩個人和營火。", "cb": func() -> void:
		m.menu.on_close = Callable()
		m.menu.close()
		if Game.st["love"] == who:
			m.talk_lines(Story.love[who]["camp"])
		else:
			date(who, m.stage.player.position)}


# ---- 瑪琳的藥 ----
func medicine(pos: Vector3) -> void:
	await m.talk_lines(Story.data["talk"]["mother_sick"], pos)
	var give: Callable = func(cost: Callable) -> void:
		cost.call()
		Game.set_flag("med_done")
		Audio.play("heal")
		m.menu.on_close = Callable()
		m.menu.close()
		m.check_story()
	m.menu.open("瑪琳的藥", "夜晶 %d　持有 %d G" % [Game.count("night_crystal"), int(Game.st["gold"])], [
		{"text": "用夜晶磨藥粉", "right": "夜晶 1", "off": Game.count("night_crystal") < 1, "desc": "晚上八點以後，野外的魔物身上會有夜晶。", "cb": func() -> void: give.call(func() -> void: Game.add_item("night_crystal", -1))},
		{"text": "買醫生的成藥", "right": "180 G", "off": int(Game.st["gold"]) < 180, "desc": "醫生手上的最後一份。", "cb": func() -> void: give.call(func() -> void: Game.add_gold(-180))}], "再想想", m.check_story)


# ---- 品評會 ----
func contest() -> void:
	var list: Array = Story.contest_list()
	m.hud.show_line("", "要送哪一把去品評？（結束後會還給妳）")
	var w: Dictionary = list[await m.hud.choose(list.map(func(x: Dictionary) -> String: return "%s　品質 %.0f　韌性 %.0f" % [Game.weapon_name(x), x["quality"], x["toughness"]]))]
	var q: float = float(w["quality"])
	var rank: String = "3" if q >= 88.0 and float(w["toughness"]) >= 45.0 else ("2" if q >= 70.0 else "1")
	await m._lines(Story.data["contest"][rank])
	var gold: int = {"3": 500, "2": 280, "1": 100}[rank]
	Game.add_gold(gold)
	Plus.add_fame({"3": 40, "2": 25, "1": 12}[rank])
	if rank == "3":
		Plus.bump("champion")
	Game.message.emit("品評會獎金 %d G，店的名聲上升" % gold)


# ---- 結局 ----
func pick_ending() -> void:
	var open: Array = Story.endings.filter(func(e: Dictionary) -> bool: return Story.ending_open(e["id"]))
	m.hud.show_line("莉恩", "……")
	var e: Dictionary = open[await m.hud.choose(open.map(func(x: Dictionary) -> String: return x["option"]))]
	await play(e)


func play(e: Dictionary) -> void:
	await m._lines(["莉恩|" + String(e["option"])] + e["lines"])
	Game.st["flags"]["end_" + String(e["id"])] = int(Game.st["day"])
	Game.st["last_ending"] = e["id"]
	if not e["id"] in Game.st["endings"]:
		Game.st["endings"].append(e["id"])


func epilogue() -> void:
	await m._lines(Story.ending(Game.st.get("last_ending", "temper"))["epilogue"])
	if String(Game.st["love"]) != "":
		await m._lines(Story.love[Game.st["love"]]["ending"])
	Game.feat.emit("結局　" + String(Story.ending(Game.st.get("last_ending", "temper"))["name"]), "boss")


func endings_menu() -> void:
	var rows: Array = []
	for e: Dictionary in Story.endings:
		var got: bool = e["id"] in Game.st["endings"]
		var can: bool = Story.ending_open(e["id"])
		rows.append({"text": e["name"] if got else "？？？", "right": "已看過" if got else ("可以回想" if can else "條件不足"), "off": not got and not can, "desc": String(e["hint"]) + ("\n\n再看一次。" if got else "\n\n想像那時候做了另一個選擇。"), "cb": func() -> void:
			m.menu.on_close = Callable()
			m.menu.close()
			m.busy = true
			await m.hud.fade_to(0.45, 0.4)
			await play(e)
			await m._lines(["|……"] + e["epilogue"])
			m.hud.close_dialog()
			Game.feat.emit("結局　" + String(e["name"]), "boss")
			await m.hud.fade_to(0.0, 0.4)
			m.busy = false
			m.check_story()})
	m.menu.open("結局紀錄", "看過 %d／%d" % [(Game.st["endings"] as Array).size(), Story.endings.size()], rows, "返回", m.desk_menu)
