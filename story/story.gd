extends Node
## 劇情規則：哪個事件現在該發生、目標文字、NPC 出現在哪裡。台詞在 data/story.json。

var data: Dictionary = Game.load_json("story")
var love: Dictionary = Game.load_json("romance")
var endings: Array = JSON.parse_string(FileAccess.get_file_as_string("res://data/endings.json"))
const PEOPLE: Dictionary = {
	"lien": {"model": "lien", "name": "莉恩", "color": "#ffcf9a", "hair": "#c4472a", "style": "tail", "eye": "#3f9a6a", "top": "#f3e7cf", "bottom": "#5a4238", "skirt": "#7c4536", "outfit": "smith", "apron": "#8f5530", "trim": "#e0562f", "glove": "#6a4228", "boot": "#5a3826", "hat": "goggles", "ribbon": "#f2b23e"},
	"mother": {"model": "mother", "name": "瑪琳", "color": "#f0c0b0", "hair": "#8a5238", "style": "bun", "eye": "#6a8a4a", "top": "#a8657a", "bottom": "#7a4a5e", "outfit": "dress", "trim": "#e2c08a", "shawl": "#d9a3a8"},
	"kai": {"model": "kai", "name": "凱爾", "color": "#8fb4f0", "hair": "#e6c062", "style": "short", "eye": "#3f78c8", "male": true, "top": "#3c4f86", "bottom": "#2f3a58", "outfit": "knight", "armor": true, "metal": "#b9c4d6", "trim": "#e0bb5c", "cape": "#2f56a8", "glove": "#59647a", "boot": "#59647a"},
	"ada": {"model": "ada", "name": "艾妲", "color": "#f0a05c", "hair": "#4a2c22", "style": "braid", "eye": "#d08a2a", "skin": "#e0ab84", "top": "#74863f", "sleeve": "#8f9a55", "bottom": "#5d4632", "outfit": "hunter", "trim": "#c8563a", "glove": "#6a4630", "boot": "#6a4630", "hat": "bandana"},
	"noa": {"model": "noa", "name": "諾亞", "color": "#a6dcae", "hair": "#cfd8dc", "style": "messy", "eye": "#3aa08a", "male": true, "top": "#3f7a6c", "bottom": "#4a4238", "outfit": "coat", "trim": "#d8a94a", "hat": "glasses", "boot": "#5a4030"},
	"sia": {"model": "sia", "name": "希雅", "color": "#e8b4e0", "hair": "#f0dc98", "style": "long", "eye": "#7a5ad0", "top": "#8a5ca8", "bottom": "#6a4488", "outfit": "noble", "trim": "#f0cd6e", "hat": "tiara", "boot": "#f0e0f0"},
	"baro": {"model": "baro", "name": "巴洛", "color": "#d9a878", "hair": "#6e5a4c", "style": "bald", "beard": true, "scar": true, "eye": "#6a5038", "male": true, "skin": "#d9a27a", "wide": 1.35, "top": "#7a3f34", "bottom": "#4a3a34", "outfit": "fighter", "trim": "#8d6f50", "boot": "#4a3020", "scale": 1.18},
	"mila": {"model": "mila", "name": "米菈", "color": "#cfe4ff", "hair": "#b8d4ee", "style": "long", "hair_len": 0.42, "eye": "#5a8ad8", "top": "#f7f4ee", "bottom": "#d8d4e4", "outfit": "robe", "trim": "#dcb95e", "sash": "#5f86c4", "hat": "veil"},
	"glen": {"model": "glen", "name": "葛倫", "color": "#c8b0d8", "hair": "#2c2630", "style": "short", "eye": "#8a5ab0", "male": true, "top": "#3a3048", "bottom": "#26222e", "outfit": "noble", "trim": "#c8a050", "boot": "#1e1a22"},
	"messenger": {"model": "messenger", "name": "信使", "color": "#e0c060", "hair": "#5a3c2a", "style": "short", "eye": "#6a4a2a", "male": true, "top": "#b03c3a", "bottom": "#e8dcc4", "outfit": "messenger", "trim": "#e8c25a", "hat": "feather"},
	"guard": {"model": "guard", "name": "衛兵", "color": "#b0b8c8", "hair": "#5a4636", "style": "short", "eye": "#4a6a8a", "male": true, "top": "#6a7288", "bottom": "#3f4658", "outfit": "guard", "armor": true, "metal": "#9aa4b4", "trim": "#b08a4a", "cape": "#8a3a34", "cape_len": 0.45, "hat": "kettle", "boot": "#4a4038"},
	"baker": {"model": "baker", "name": "麵包店老闆", "color": "#f0d0a0", "hair": "#a8683c", "style": "bun", "eye": "#7a5a2a", "top": "#f0b878", "bottom": "#a8704a", "outfit": "baker", "trim": "#c8563a", "hat": "chef"},
	"kid": {"model": "kid", "name": "小男孩", "color": "#c8e0a0", "hair": "#8a5230", "style": "messy", "eye": "#5a8a3a", "male": true, "top": "#e8c45a", "bottom": "#4a6a9a", "outfit": "kid", "trim": "#4a6a9a", "scale": 0.72},
}
const EXTRA_COLOR: Dictionary = {"魔王": "#d070e0", "黑鐵將軍": "#b0a0c0", "勇者甲": "#cccccc", "勇者乙": "#cccccc", "勇者丙": "#cccccc"}


func comp_name() -> String:
	var c: String = Game.st["companion"]
	return PEOPLE[c]["name"] if c != "" else "凱爾"


func mate_names() -> String:
	var a: Array = [Game.st["companion"], Game.st["companion2"]].filter(func(x: String) -> bool: return x != "")
	return "和".join(a.map(func(x: String) -> String: return PEOPLE[x]["name"]))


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
		if e.has("weapon") and contest_list().is_empty():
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
			"party":
				Game.st["party"].append(c[1])
				if String(Game.st["companion2"]) == "" and Game.st["companion"] != c[1]:
					Game.st["companion2"] = c[1]
			"goto": go = c
			"like": Game.add_affinity(c[1], int(c[2]))
			"old_steel":
				for i: int in 2:
					Game.add_ingot(0.72, 0.96, "祖父的鋼錠")
	return go


## 能送去品評會的作品，品質高的在前面，最多五把
func contest_list() -> Array:
	var a: Array = (Game.st["weapons"] as Array).filter(func(w: Dictionary) -> bool: return not w.has("hero"))
	a.sort_custom(func(x: Dictionary, y: Dictionary) -> bool: return float(x["quality"]) > float(y["quality"]))
	return a.slice(0, 5)


## 結局條件。只有「兩個名字」需要準備
func ending_open(id: String) -> bool:
	if id != "seal":
		return true
	var top: int = 0
	for c: String in Game.customers:
		top = maxi(top, Game.affinity(c))
	return float(Game.st["flags"].get("sia_quality", 0.0)) >= 65.0 and Game.reputation() >= 70.0 and top >= 50


func ending(id: String) -> Dictionary:
	for e: Dictionary in endings:
		if e["id"] == id:
			return e
	return endings[0]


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
	if Game.has("ev_fever") and not Game.has("med_done"): return "拿到夜晶或買藥，交給店裡的瑪琳"
	if Game.has("ev_notebook") and not Game.has("note_done"): return "打出一把 A 級以上的武器"
	if Game.has("ev_notebook2") and not Game.has("ev_contest"): return "帶著最好的作品，參加王都廣場的品評會" if int(Game.st["day"]) >= 10 else "第 10 天，王都廣場有武器品評會"
	if Game.has("ev_contest"): return "經營武器店；第 12 天會有新消息"
	if (Game.st["orders"] as Dictionary).has("sia"): return "打一把 HRC 57 以上的匕首交給希雅"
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


## 莉恩平常有精神，談到沉重的事時收起笑容
static func heavy(text: String) -> bool:
	if text.begins_with("……") and text.length() > 3 and not "謝謝" in text and not "成了" in text and not "洗碗" in text and not "烤肉" in text:
		return true
	for w: String in ["斷", "碎", "過世", "對不起", "危險", "躺著", "十二歲", "為什麼", "祖父", "二十三年", "睡一覺", "他是誰", "不會彎", "後來呢", "暗紅色", "失敗品", "回火的顏色", "停了", "不賣", "你們的貨", "什麼意思"]:
		if w in text:
			return true
	return text == "……"
