class_name Lore
extends RefCounted
## 鍛造筆記：做到某件事時學到一則物理、化學、材料小知識。存在 Game.st["lore"]：{id: 0 已發現、1 答對測驗}

static var data: Array = JSON.parse_string(FileAccess.get_file_as_string("res://data/lore.json"))
static var loose: Dictionary = {}      # 練習模式沒有存檔，只記在這次遊玩


static func book() -> Dictionary:
	if Game.st.is_empty() or not Game.st.has("weapons"):
		return loose
	if not Game.st.has("lore"): Game.st["lore"] = {}
	return Game.st["lore"]


static func entry(id: String) -> Dictionary:
	for e: Dictionary in data:
		if e["id"] == id: return e
	return {}


## 第一次發現才會回傳內容
static func find(id: String) -> Dictionary:
	if not Plus.on("lore") or book().has(id): return {}
	var e: Dictionary = entry(id)
	if not e.is_empty(): book()[id] = 0
	return e


## 工坊以外的地方：用一般訊息通知
static func tell(id: String) -> void:
	var e: Dictionary = find(id)
	if not e.is_empty(): Game.message.emit("筆記「%s」：%s" % [e["title"], e["short"]])


static func solved() -> int:
	var n: int = 0
	for k: String in book(): n += int(book()[k])
	return n


static func menu(m: ListMenu, after: Callable, close_text: String = "返回") -> void:
	var rows: Array = []
	for cat: String in ["物理", "化學", "材料", "生活"]:
		rows.append({"head": cat})
		for e: Dictionary in data:
			if e["cat"] != cat: continue
			if not book().has(e["id"]):
				rows.append({"text": "？？？", "off": true, "desc": "還沒發現。\n\n線索：%s。" % e["hint"]})
				continue
			var ok: bool = int(book()[e["id"]]) == 1
			rows.append({"text": e["title"], "right": "★ 已答對" if ok else "可以測驗", "desc": String(e["body"]) + ("" if ok else "\n\n點一下就能回答一題小測驗。"), "cb": func() -> void: quiz(m, e, after, close_text)})
	m.open("鍛造筆記", "發現 %d／%d 則　答對 %d 題" % [book().size(), data.size(), solved()], rows, close_text, after)


static func quiz(m: ListMenu, e: Dictionary, after: Callable, close_text: String) -> void:
	var back: Callable = func() -> void: menu(m, after, close_text)
	var rows: Array = []
	var o: Array = (e["o"] as Array).duplicate()
	o.shuffle()
	for a: String in o:
		rows.append({"text": a, "cb": func() -> void:
			var right: bool = a == e["o"][0]
			var gain: String = ""
			if right and int(book()[e["id"]]) == 0:
				book()[e["id"]] = 1
				if Game.st.has("gold") and is_same(book(), Game.st.get("lore")):
					Game.st["gold"] = int(Game.st["gold"]) + 10
					gain = "　獲得 10 G"
			Audio.play("coin" if right else "click", 0.0, 1.0 if right else 0.6)
			m.open("答對了！" + gain if right else "可惜，不是這個", ("" if right else "正確答案是「%s」。" % e["o"][0]) , [{"text": "看說明", "desc": e["body"], "cb": back}], "", back)})
	m.open(e["title"], e["q"], rows, "先不回答", back)
