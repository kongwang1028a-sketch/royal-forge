extends Node
## 劇情規則：哪個事件現在該發生、目標文字、NPC 出現在哪裡。台詞在 data/story.json。

var data: Dictionary = Game.load_json("story")
const PEOPLE: Dictionary = {
	"lien": {"name": "莉恩", "color": "#ffcf9a", "hair": "#8a3b22", "style": "tail", "top": "#d8c7a8", "bottom": "#4a3a34", "apron": "#6b4228"},
	"mother": {"name": "瑪琳", "color": "#f0c0b0", "hair": "#7a5040", "style": "bun", "top": "#9a6a78", "bottom": "#5a4650"},
	"kai": {"name": "凱爾", "color": "#8fb4f0", "hair": "#d8b868", "style": "short", "top": "#8d98ad", "bottom": "#39425c", "cape": "#2f4f9a"},
	"ada": {"name": "艾妲", "color": "#f0a05c", "hair": "#35251f", "style": "short", "top": "#6d7a42", "bottom": "#4f3d2c", "cape": "#7a4b28"},
	"noa": {"name": "諾亞", "color": "#a6dcae", "hair": "#c9d2d6", "style": "messy", "top": "#4f7a70", "bottom": "#37413f", "glasses": true},
	"sia": {"name": "希雅", "color": "#e8b4e0", "hair": "#e9d9a0", "style": "long", "top": "#6a4a7c", "bottom": "#4b3560", "cape": "#4b3560"},
	"baro": {"name": "巴洛", "color": "#d9a878", "hair": "#5b5551", "style": "bald", "top": "#6b3f35", "bottom": "#3a3230", "scale": 1.25},
	"mila": {"name": "米菈", "color": "#cfe4ff", "hair": "#dfe6f2", "style": "long", "top": "#e8e6dc", "bottom": "#b8b4c8"},
	"messenger": {"name": "信使", "color": "#e0c060", "hair": "#4a3a30", "style": "short", "top": "#a83a3a", "bottom": "#3a2a2a"},
	"guard": {"name": "衛兵", "color": "#b0b8c8", "hair": "#4a4038", "style": "short", "top": "#7c8496", "bottom": "#3a4050"},
	"baker": {"name": "麵包店老闆", "color": "#f0d0a0", "hair": "#6a4a3a", "style": "bun", "top": "#e8dcc4", "bottom": "#8a6a4a"},
	"kid": {"name": "小男孩", "color": "#c8e0a0", "hair": "#6a4028", "style": "messy", "top": "#c86a4a", "bottom": "#4a5a7a", "scale": 0.7},
}
const EXTRA_COLOR: Dictionary = {"魔王": "#d070e0", "黑鐵將軍": "#b0a0c0", "勇者甲": "#cccccc", "勇者乙": "#cccccc", "勇者丙": "#cccccc"}


func comp_name() -> String:
	var c: String = Game.st["companion"]
	return PEOPLE[c]["name"] if c != "" else "凱爾"


func speaker_color(n: String) -> Color:
	for id: String in PEOPLE:
		if PEOPLE[id]["name"] == n:
			return Color(PEOPLE[id]["color"])
	return Color(EXTRA_COLOR.get(n, "#ffffff"))


## 進入地點或旗標變化後呼叫，回傳第一個符合條件的事件
func pending(stage: String) -> Dictionary:
	for e: Dictionary in data["events"]:
		if e["at"] != stage or Game.has("ev_" + String(e["id"])):
			continue
		if int(Game.st["day"]) < int(e.get("day", 0)):
			continue
		if e.has("day_after") and (not Game.has(e["day_after"]) or int(Game.st["day"]) <= int(Game.st["flags"][e["day_after"]])):
			continue
		var ok: bool = true
		for f: String in e.get("need", []):
			ok = ok and Game.has(f)
		for f: String in e.get("not_", []):
			ok = ok and not Game.has(f)
		if ok:
			return e
	return {}


func fill(lines: Array) -> Array:
	var out: Array = []
	for l: String in lines:
		out.append(l.replace("{同伴}", comp_name()))
	return out


## 回傳 ["goto", stage, spawn]，或空陣列
func apply(cmds: Array) -> Array:
	var go: Array = []
	for c: Array in cmds:
		match String(c[0]):
			"flag":
				Game.set_flag(c[1])
				if c[1] == "chapter1":
					Game.st["orders"].erase("sia")
			"gold": Game.add_gold(int(c[1]))
			"item": Game.add_item(c[1], int(c[2]))
			"order": Game.give_order(c[1], c[2])
			"next_idx": Game.st["order_idx"][c[1]] = int(Game.st["order_idx"][c[1]]) + 1
			"core":
				for i: int in 2:
					Game.add_ingot(0.72, 0.98, "核心鋼錠")
			"party": Game.st["party"].append(c[1])
			"goto": go = c
	return go


func sia_lines() -> Array:
	var q: float = float(Game.st["flags"].get("sia_quality", 0.0))
	return data["sia"]["none" if not Game.has("order_sia") else ("good" if q >= 65.0 else "ok")]


func objective() -> String:
	if not Game.has("forged_any"): return "到鐵砧前，打出第一把武器"
	if Game.has("ending"): return "自由經營武器店"
	if Game.has("departed"):
		if not Game.has("beat_treant"): return "穿過毒霧沼澤，找到枯藤母樹（武器鋒利 70 以上）"
		if not Game.has("beat_beast"): return "翻越凍風雪山，面對雪山之主（武器韌性 50 以上）"
		if not Game.has("beat_blackknight"): return "橫越焦土荒原，擊敗黑鐵將軍（武器硬度 HRC 54 以上）"
		return "進入魔王城，救出希雅"
	if Game.has("ready"): return "準備好後，從王都城門出發"
	if Game.has("ev_nobody"): return "回店裡收拾行李"
	if Game.has("ev_hero_sword"): return "帶著劍到王都廣場"
	if Game.has("ev_summon"): return "用核心鋼錠打一把長劍"
	if Game.has("chapter1"): return "睡一覺，等待王宮的消息"
	if Game.has("beat_golem"): return "回武器店"
	if Game.has("golem_open"): return "前往野外北側的礦坑，打倒熔爐巨像（武器韌性 45 以上）"
	if (Game.st["orders"] as Dictionary).has("sia"): return "打一把 HRC 57 以上的匕首交給希雅；第 6 天會有新消息"
	if (Game.st["orders"] as Dictionary).has("kai") and not Game.has("order_kai"): return "打一把韌性 50 以上的長劍，交給城門附近的凱爾"
	if not Game.has("sold_any"): return "把武器放上陳列架，到櫃檯開店"
	return "經營武器店：採礦、鍛造、接訂單"


func npcs(stage: String) -> Array:
	var out: Array = []
	var home: bool = not Game.away()
	match stage:
		"shop":
			out.append(["mother", 4.3, -1.2])
			if ((Game.st["orders"] as Dictionary).has("sia") and not Game.has("chapter1")) or (Game.has("credits") and int(Game.st["day"]) % 2 == 0):
				out.append(["sia", -1.0, 2.4])
		"town":
			for id: String in Game.customers:
				if home and Game.minutes() < 1290:
					if id == "kai" and not Game.has("ev_kai") or id == "ada" and not Game.has("ev_ada") or id == "noa" and not Game.has("ev_noa"):
						continue
					var p: Array = Game.customers[id]["spot"]
					out.append([id, p[0], p[1]])
			out.append(["guard", 17.5, 2.6])
			if not Game.is_night():
				out.append(["baker", -6.5, -3.5])
				out.append(["kid", 1.5, 4.5])
	return out
