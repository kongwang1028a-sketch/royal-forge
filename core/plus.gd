class_name Plus
extends RefCounted
## 1.1 版新增功能的規則：鑲嵌、名聲、來客、行情、懸賞、成就、二周目、試煉祝福。
## 每一項都有開關（Settings 的 f_ 開頭），全部關掉就等於 1.0 版的玩法。

const VERSION: String = "1.8.1"
## [開關, 名稱, 說明]
const FEATURES: Array = [
	["lore", "鍛造筆記", "打鐵、煮飯、旅行時，會學到對應的物理與化學小知識，收進筆記本。\n\n按筆記可以看說明、公式與數字，還有兩題測驗。"],
	["lab", "實驗儀表", "在工坊右上角即時顯示鋼的物理量：絕對溫度、散熱功率、最強波長、相變溫度、麻田散鐵比例、真應變。\n\n想對照鍛造筆記的公式時打開。工坊裡也能從筆記切換。"],
	["free", "自由鍛造工坊", "自己挑鋼、加熱、敲打、淬火、回火、研磨、裝握把，順序完全自由。敲哪裡、磨哪裡都會留在成品上，每一把都不一樣。\n\n關掉會換回一步一步照指示做的鍛造。"],
	["parts", "頭目部位破壞", "頭目的手臂、角、裝甲可以打斷。攻擊那一側就會累積傷害，重擊更快。\n\n打斷後頭目會失去平衡，招式永久變弱，還會多掉素材。頭目血條上方會顯示各部位，亮起的是現在打得到的。"],
	["counter", "看破與處決", "看破：敵人快打中時才翻滾，周圍會慢下來，接下來 2 秒內的第一擊傷害 1.5 倍。\n\n處決：敵人失去平衡時，第一擊傷害 2.2 倍。"],
	["skill", "武器技", "按住重擊不放，刀身發亮後放開，就會使出武器技。\n\n長劍：飛出劍氣\n匕首：穿過敵人連斬\n長槍：遠距離突刺\n斧頭：迴旋兩圈\n十字鎬：震倒周圍的敵人"],
	["infuse", "鑲嵌魔物素材", "在鐵砧把魔物素材鑲進武器，得到中毒、燃燒、吸血等效果。一把武器只能鑲一種。"],
	["shop", "親自招呼客人", "在櫃檯選「招呼客人」。聽客人說話，從陳列架挑一把推薦，再決定開價。\n\n推薦得準，名聲會上升，之後來的客人更多。"],
	["bounty", "懸賞板", "王都圖書館前面的告示板，每天有三張新的懸賞，完成後回來領賞金。"],
	["elite", "菁英魔物", "第 3 天起，野外偶爾會出現名字發光的菁英。比較強，但是掉落三倍，還有賞金。"],
	["map", "小地圖", "在野外和城裡顯示小地圖：橘點是營火，褐點是礦石，紅點是敵人，金點是菁英。"],
	["trial", "劍之試煉與結局後內容", "打倒熔爐巨像之後，可以在教堂進入夢中的競技場，一波一波挑戰。倒下不會有任何損失。\n\n結局之後，可以回到各個地區，也能從書桌開始二周目。"],
	["feats", "成就", "共 32 項。每完成一項得到 30 G。"],
	["face", "對話立繪", "對話時顯示半身立繪，主角在左、對方在右。"]]

## 1.2 版的畫面效果
const LOOKS: Array = [
	["green", "動漫風花草樹木", "樹葉、草叢和地面改成手繪感的畫法，會隨風搖動。\n\n關掉會換回原本的積木樹。換場景後生效。"],
	["anime", "日系角色模型", "人物改用日系動漫畫風的模型（VRoid 官方公開素材改造），有表情、飄動的頭髮和裙襬。\n\n關掉會換回原本的木偶風格。換場景後生效。"],
	["pbr", "物理材質（PBR）", "武器、盔甲與鍛造室的金屬、木頭、石頭會照真實方式反光，刀身有磨痕，鐵砧有鎚痕。\n\n換場景或重新進入鍛造室後生效。"],
	["dof", "電影景深（DOF）", "對話、頭目登場時，背景會變模糊。高畫質時，鍛造室也有。戰鬥中不會模糊。"],
	["water", "水面反射（Planar Reflections）", "毒霧沼澤的水面會映出樹木和人物。\n\n只在高畫質時有真正的反射，低畫質會用簡化的水面。"]]

static var data: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/plus.json"))


static func on(k: String) -> bool:
	return bool(Settings.values["f_" + k])


static func fresh() -> Dictionary:
	return {"fame": 0, "stats": {}, "feats": {}, "bounty_day": 0, "offers": [], "bounties": [], "cycle": 0, "trial_best": 0, "infused": {}}


static func bump(stat: String, n: int = 1) -> void:
	var s: Dictionary = Game.st["stats"]
	s[stat] = int(s.get(stat, 0)) + n


# ---- 鑲嵌 ----
static func infuse_id(w: Dictionary) -> String:
	return String(w.get("infuse", "")) if on("infuse") else ""


static func can_infuse(w: Dictionary, id: String) -> bool:
	var f: Dictionary = data["infuse"][id]
	return infuse_id(w) != id and Game.count(id) >= int(f["n"]) and int(Game.st["gold"]) >= int(f["gold"])


static func infuse(w: Dictionary, id: String) -> bool:
	if not can_infuse(w, id):
		return false
	var f: Dictionary = data["infuse"][id]
	Game.add_item(id, -int(f["n"]))
	Game.add_gold(-int(f["gold"]))
	if not w.has("infuse"):      # 換鑲不會重複加價
		w["price"] = roundi(float(w["price"]) * 1.15)
	w["infuse"] = id
	Game.st["infused"][id] = true
	bump("infuse")
	Game.spend("repair")
	return true


# ---- 名聲 ----
static func level() -> int:
	var l: int = 0
	for i: int in data["fame"].size():
		if int(Game.st["fame"]) >= int(data["fame"][i][0]):
			l = i
	return l


static func level_name() -> String:
	return data["fame"][level()][1]


static func add_fame(n: int) -> void:
	var a: int = level()
	Game.st["fame"] = maxi(0, int(Game.st["fame"]) + n)
	if level() > a:
		Game.feat.emit("店的名聲提升：" + level_name(), "boss")
		Audio.play("finish", -6.0)


static func fame_text() -> String:
	var l: int = level()
	var next: String = "" if l >= data["fame"].size() - 1 else "，再 %d 點升級" % (int(data["fame"][l + 1][0]) - int(Game.st["fame"]))
	return "%s（名聲 %d%s）" % [level_name(), int(Game.st["fame"]), next]


# ---- 行情與來客 ----
## 每天固定：一種武器搶手，一種滯銷
static func market() -> Array:
	var r: RandomNumberGenerator = RandomNumberGenerator.new()
	r.seed = hash("market%d" % int(Game.st["day"]))
	var k: Array = Game.weapons.keys()
	var a: int = r.randi() % k.size()
	return [k[a], k[(a + 1 + r.randi() % (k.size() - 1)) % k.size()]]


static func market_text() -> String:
	var m: Array = market()
	return "今天%s搶手（+25%%），%s滯銷（−10%%）" % [Game.weapons[m[0]]["name"], Game.weapons[m[1]]["name"]]


static func guest_count() -> int:
	return 2 + mini(3, level())


static func guest(skip: Array = []) -> Dictionary:
	var list: Array = data["guests"].filter(func(x: Dictionary) -> bool: return not x["name"] in skip)
	var g: Dictionary = (list[Game.rng.randi() % list.size()] as Dictionary).duplicate()
	g["want"] = g["wants"][Game.rng.randi() % (g["wants"] as Array).size()]
	return g


static func want_text(want: Array) -> String:
	var names: Array = (want[1] as Array).map(func(r: String) -> String: return Game.weapons[r]["name"])
	return "%s，%s" % ["或".join(names), Game.req_text({want[2]: want[3]})]


## 0 完全不對、1 只有特性符合、2 種類對、3 完全符合
static func match_of(w: Dictionary, want: Array) -> int:
	return (2 if w["recipe"] in want[1] else 0) + Game.check_req(w, {want[2]: want[3]})


static func fair_price(w: Dictionary, g: Dictionary) -> int:
	var m: Array = market()
	return roundi(float(w["price"]) * float(g.get("rich", 1.0)) * (1.25 if w["recipe"] == m[0] else (0.9 if w["recipe"] == m[1] else 1.0)))


## ask：0 算便宜、1 照估價、2 開高
static func deal_chance(fit: int, ask: int, w: Dictionary) -> float:
	var t: Array = [[0.25, 0.05, 0.0], [0.55, 0.25, 0.05], [0.9, 0.6, 0.18], [1.0, 1.0, 0.65]]
	return clampf(float(t[fit][ask]) + (0.08 if Game.GRADE_VALUE[w["grade"]] >= 4 and fit > 0 else 0.0), 0.0, 1.0)


const ASK: Array = [0.85, 1.0, 1.3]


static func sell_to(w: Dictionary, price: int, fit: int, ask: int) -> int:
	Game._sold(w, price)
	var f: int = [0, 1, 3, 6][fit] + (2 if ask == 0 and fit > 0 else 0)
	if fit == 0:
		f = -1
	if fit == 3:
		bump("match")
	if ask == 2:
		bump("haggle")
	bump("served")
	add_fame(f)
	return f


# ---- 懸賞 ----
static func refresh_offers() -> void:
	if int(Game.st["bounty_day"]) == int(Game.st["day"]):
		return
	Game.st["bounty_day"] = int(Game.st["day"])
	var r: RandomNumberGenerator = RandomNumberGenerator.new()
	r.seed = hash("bounty%d_%d" % [int(Game.st["day"]), int(Game.st["cycle"])])
	var kills: Array = [["slime", 4, 45], ["wolf", 3, 60], ["rock", 2, 70]]
	var goods: Array = [["slime_gel", 4], ["wolf_fang", 3], ["hide", 3], ["shell", 2], ["night_crystal", 1], ["raw_meat", 4], ["rich_ore", 3]]
	if Game.has("ending"):
		kills = [["thornwolf", 2, 90], ["horner", 3, 120], ["soldier", 3, 140], ["emberling", 2, 120], ["frostling", 2, 100], ["wolf", 4, 80]]
		goods += [["frost_horn", 3], ["black_scale", 3], ["ember_stone", 2], ["thorn", 4]]
	var out: Array = []
	var k: Array = kills[r.randi() % kills.size()]
	out.append({"kind": "kill", "id": k[0], "n": int(k[1]), "gold": int(k[2]) + r.randi_range(0, 4) * 5, "fame": 4})
	var g: Array = goods[r.randi() % goods.size()]
	out.append({"kind": "item", "id": g[0], "n": int(g[1]), "gold": roundi(int(Game.items[g[0]]["sell"]) * int(g[1]) * 1.7) + 25, "fame": 3})
	if on("elite") and int(Game.st["day"]) >= 3 and r.randf() < 0.5:
		out.append({"kind": "elite", "id": "", "n": 1, "gold": 150, "fame": 8})
	else:
		var w: String = Game.weapons.keys()[r.randi() % Game.weapons.size()]
		out.append({"kind": "weapon", "id": w, "n": 1, "gold": roundi(float(Game.weapons[w]["price"]) * 1.6), "fame": 5})
	Game.st["offers"] = out


static func bounty_text(b: Dictionary) -> String:
	match String(b["kind"]):
		"kill": return "討伐：%s ×%d" % [Game.enemies[b["id"]]["name"], int(b["n"])]
		"item": return "收購：%s ×%d" % [Game.items[b["id"]]["name"], int(b["n"])]
		"elite": return "討伐：任何一隻菁英魔物"
	return "徵求：B 級以上的%s" % Game.weapons[b["id"]]["name"]


static func bounty_have(b: Dictionary) -> int:
	match String(b["kind"]):
		"kill": return int(Game.st["kills"].get(b["id"], 0)) - int(b["base"])
		"item": return Game.count(b["id"])
		"elite": return int(Game.st["stats"].get("elite", 0)) - int(b["base"])
	return bounty_weapons(b).size()


## 可以交的作品。裝備中、有勇者之名的不算
static func bounty_weapons(b: Dictionary) -> Array:
	return (Game.st["weapons"] as Array).filter(func(w: Dictionary) -> bool: return w["recipe"] == b["id"] and Game.GRADE_VALUE[w["grade"]] >= 3 and w["uid"] != Game.st["equipped"] and not w.has("hero"))


static func bounty_ready(b: Dictionary) -> bool:
	return bounty_have(b) >= int(b["n"])


static func take_bounty(i: int) -> bool:
	if (Game.st["bounties"] as Array).size() >= 3:
		return false
	var b: Dictionary = (Game.st["offers"] as Array).pop_at(i)
	b["base"] = int(Game.st["kills"].get(b["id"], 0)) if b["kind"] == "kill" else int(Game.st["stats"].get("elite", 0))
	Game.st["bounties"].append(b)
	return true


static func claim_bounty(b: Dictionary) -> bool:
	if not bounty_ready(b):
		return false
	match String(b["kind"]):
		"item": Game.add_item(b["id"], -int(b["n"]))
		"weapon":      # 交品質最低的那一把
			var ws: Array = bounty_weapons(b)
			ws.sort_custom(func(x: Dictionary, y: Dictionary) -> bool: return float(x["quality"]) < float(y["quality"]))
			Game.remove_weapon(ws[0]["uid"])
	(Game.st["bounties"] as Array).erase(b)
	Game.add_gold(int(b["gold"]))
	bump("bounty")
	add_fame(int(b["fame"]))
	return true


# ---- 菁英 ----
const TITLES: Array = [["迅捷的", {"speed": 1.3}], ["堅甲的", {"poise": 2.2, "hp": 1.25}], ["狂暴的", {"dmg": 1.2, "rec": 0.65}], ["巨大的", {"hp": 1.4, "size": 1.12}]]


## 這個地點今天有沒有菁英。回傳 [第幾隻, 稱號序號]，沒有時是 [-1, 0]
static func elite_pick(stage: String, count: int, night: bool) -> Array:
	if not on("elite") or count == 0 or int(Game.st["day"]) < 3:
		return [-1, 0]
	var h: int = absi(hash("elite%s%d_%d" % [stage, int(Game.st["day"]), int(Game.st["cycle"])]))
	if h % 100 >= (100 if night else 60):
		return [-1, 0]
	return [(h / 100) % count, (h / 7000) % TITLES.size()]


# ---- 二周目 ----
static func cycle() -> int:
	return int(Game.st["cycle"]) if on("trial") else 0


static func new_cycle() -> void:
	var kills: int = value("kills")
	var o: Dictionary = Game.st
	o["stats"]["old_kills"] = kills
	Game.new_game()
	for k: String in ["weapons", "upgrades", "stats", "feats", "fame", "trial_best", "infused", "history", "uid", "sold", "sold_quality", "equipped", "endings", "play_seconds"]:
		Game.st[k] = o[k]
	Game.st["gold"] = maxi(200, int(o["gold"]) / 2)
	Game.st["cycle"] = int(o["cycle"]) + 1


# ---- 成就 ----
static func value(stat: String) -> int:
	var s: Dictionary = Game.st
	match stat:
		"s": return (s["history"] as Array).filter(func(h: Dictionary) -> bool: return h["grade"] == "S").size()
		"forged": return (s["history"] as Array).size()
		"kinds":
			var k: Dictionary = {}
			for h: Dictionary in s["history"]: k[h["recipe"]] = true
			return k.size()
		"infuse_kinds": return (s["infused"] as Dictionary).size()
		"sold": return int(s["sold"])
		"fame": return int(s["fame"])
		"kills":
			var n: int = 0
			for v: Variant in (s["kills"] as Dictionary).values(): n += int(v)
			return n + int(s["stats"].get("old_kills", 0))
		"friend":
			var m: int = 0
			for id: String in Game.customers: m = maxi(m, Game.affinity(id))
			return m
		"ending": return int(Game.has("ending"))
		"trial": return int(s["trial_best"])
		"endings": return (s["endings"] as Array).size()
		"cycle": return int(s["cycle"])
	return int(s["stats"].get(stat, 0))


static func check_feats() -> void:
	if not on("feats"):
		return
	for f: Array in data["feats"]:
		if not Game.st["feats"].has(f[0]) and value(f[3]) >= int(f[4]):
			Game.st["feats"][f[0]] = int(Game.st["day"])
			Game.add_gold(30)
			Game.message.emit("成就：%s　+30 G" % f[1])
			Audio.play("finish", -8.0, 1.2)
