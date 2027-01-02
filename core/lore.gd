class_name Lore
extends RefCounted
## 鍛造筆記：做到某件事時學到一則物理、化學、材料小知識。存在 Game.st["lore"]：{id: 位元旗標，1 答對基本題、2 答對進階題}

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
	for k: String in book(): n += (int(book()[k]) & 1) + ((int(book()[k]) >> 1) & 1)
	return n


static func menu(m: ListMenu, after: Callable, close_text: String = "返回", extra: Array = []) -> void:
	var rows: Array = extra.duplicate()
	for cat: String in ["物理", "化學", "材料", "生活"]:
		rows.append({"head": cat})
		for e: Dictionary in data:
			if e["cat"] != cat: continue
			if not book().has(e["id"]):
				rows.append({"text": "？？？", "off": true, "desc": "還沒發現。\n\n線索：%s。" % e["hint"]})
				continue
			var v: int = int(book()[e["id"]])
			rows.append({"text": e["title"], "right": ("★" if v & 1 else "☆") + ("★" if v & 2 else "☆"), "desc": String(e["body"]) + "\n\n點一下打開：公式與數字、兩題測驗。", "cb": func() -> void:
				m.last_index = 0
				page(m, e, after, close_text, extra)})
	m.open("鍛造筆記", "發現 %d／%d 則　答對 %d／%d 題　（☆ 還沒答對，★ 已答對）" % [book().size(), data.size(), solved(), data.size() * 2], rows, close_text, after)


## 一則筆記：說明、公式與數字、兩題測驗
static func page(m: ListMenu, e: Dictionary, after: Callable, close_text: String, extra: Array = []) -> void:
	var v: int = int(book()[e["id"]])
	var back: Callable = func() -> void: menu(m, after, close_text, extra)
	m.open(e["title"], e["short"], [
		{"text": "公式與數字", "desc": e["deep"]},
		{"text": "基本說明", "desc": e["body"]},
		{"text": "基本題", "right": "★ 已答對" if v & 1 else "10 G", "desc": e["q"], "cb": func() -> void: quiz(m, e, 1, after, close_text, extra)},
		{"text": "進階題", "right": "★ 已答對" if v & 2 else "20 G", "desc": e["q2"], "cb": func() -> void: quiz(m, e, 2, after, close_text, extra)}], "回到目錄", back)


static func quiz(m: ListMenu, e: Dictionary, level: int, after: Callable, close_text: String, extra: Array = []) -> void:
	var back: Callable = func() -> void: page(m, e, after, close_text, extra)
	var all: Array = e["o"] if level == 1 else e["o2"]
	var rows: Array = []
	var o: Array = all.duplicate()
	o.shuffle()
	for a: String in o:
		rows.append({"text": a, "cb": func() -> void:
			var right: bool = a == all[0]
			var gain: String = ""
			if right and not int(book()[e["id"]]) & level:
				book()[e["id"]] = int(book()[e["id"]]) | level
				if Game.st.has("gold") and is_same(book(), Game.st.get("lore")):
					Game.st["gold"] = int(Game.st["gold"]) + 10 * level
					gain = "　獲得 %d G" % (10 * level)
			Audio.play("coin" if right else "click", 0.0, 1.0 if right else 0.6)
			m.open("答對了！" + gain if right else "可惜，不是這個", "" if right else "正確答案是「%s」。" % all[0], [{"text": "看說明", "desc": e["body"] if level == 1 else e["deep"], "cb": back}], "", back)})
	m.open("基本題" if level == 1 else "進階題", e["q"] if level == 1 else e["q2"], rows, "先不回答", back)
