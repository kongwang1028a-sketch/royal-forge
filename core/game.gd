extends Node
## 全域遊戲狀態與規則（PlayerState、Clock、Shop、Story 旗標、存檔）。不碰畫面，可自動測試。

signal changed                       # 任何數值變動，介面重畫用
signal collapsed                     # 24:00 仍未睡覺
signal day_ended(day: int)
signal bankrupt
signal weapon_forged(weapon: Dictionary)
signal order_completed(customer: String, weapon: Dictionary, result: Dictionary)
signal affinity_changed(id: String, value: int)
signal flag_set(flag: String)
signal feat(text: String, kind: String)      # 畫面中央的大字：boss、win、lose
signal message(text: String)

const SAVE_DIR: String = "user://saves"
const SAVE_VERSION: int = 1
const GRADE_VALUE: Dictionary = {"S": 5, "A": 4, "B": 3, "C": 2, "D": 1}

var items: Dictionary = load_json("items")
var weapons: Dictionary = load_json("weapons")
var bal: Dictionary = load_json("balance")
var customers: Dictionary = load_json("customers")
var upgrades: Dictionary = load_json("upgrades")
var enemies: Dictionary = load_json("enemies")
var st: Dictionary = {}
var rng: RandomNumberGenerator = RandomNumberGenerator.new()
var save_dir: String = SAVE_DIR


static func load_json(n: String) -> Variant:
	return JSON.parse_string(FileAccess.get_file_as_string("res://data/%s.json" % n))


func _ready() -> void:
	rng.randomize()
	new_game()
	backup_old()


func new_game() -> void:
	var s: Dictionary = bal["start"]
	st = {
		"version": SAVE_VERSION, "day": 1, "minutes": float(bal["day"]["start"]), "gold": int(s["gold"]),
		"hp": float(bal["player"]["hp"]), "max_hp": float(bal["player"]["hp"]), "fatigue": 0.0, "food": 80.0,
		"potions": int(bal["player"]["potions"]), "meal_bonus": 0, "items": (s["items"] as Dictionary).duplicate(),
		"ingots": [], "weapons": [], "equipped": "", "display": [], "smelting": {}, "affinity": {}, "chatted": {},
		"orders": {}, "order_idx": {}, "next_order": {}, "flags": {}, "upgrades": [], "drop": {},
		"checkpoint": {"stage": "town", "spawn": "church"}, "debt_days": 0, "companion": "", "companion2": "", "love": "", "endings": [], "party": [], "kills": {},
		"mined": {}, "slain": {}, "stage": "shop", "spawn": "bed", "uid": 0, "sold": 0, "sold_quality": 0.0, "history": [], "play_seconds": 0.0,
	}
	st.merge(Plus.fresh())
	for a: Array in s["ingots"]:
		add_ingot(a[0], a[1], a[2])
	for id: String in customers:
		st["affinity"][id] = int(bal["affinity"]["start"])
		st["order_idx"][id] = 0
	changed.emit()


# ---- 時鐘與身體 ----
func minutes() -> int:
	return int(st["minutes"])


func clock_text() -> String:
	return "%02d:%02d" % [minutes() / 60 % 24, minutes() % 60]


func is_night() -> bool:
	return minutes() >= int(bal["day"]["night"])


func away() -> bool:
	return has("departed") and not has("ending")


func spend(kind: String, extra_minutes: int = 0) -> void:
	var c: Array = bal["cost"][kind]
	pass_time(float(c[0]) + extra_minutes, float(c[1]), float(c[2]))


func pass_time(min_: float, fatigue: float = 0.0, food: float = 0.0) -> void:
	st["minutes"] = float(st["minutes"]) + min_
	st["fatigue"] = clampf(float(st["fatigue"]) + fatigue, 0.0, 100.0)
	st["food"] = clampf(float(st["food"]) - food, 0.0, 100.0)
	changed.emit()
	if float(st["minutes"]) >= float(bal["day"]["end"]):
		st["minutes"] = float(bal["day"]["end"]) - 0.01
		collapsed.emit()


## 在外面走動時每幀呼叫，現實 1 秒等於 1 分鐘
func tick_outside(dt: float) -> void:
	var d: Dictionary = bal["day"]
	pass_time(dt, float(d["walk_fatigue"]) * dt / 60.0, float(d["walk_food"]) * dt / 60.0)


func too_tired() -> bool:
	return float(st["fatigue"]) >= 100.0


func max_stamina() -> float:
	var m: float = float(bal["player"]["stamina"]) + float(st["meal_bonus"])
	if float(st["food"]) <= 0.0:
		return m * 0.5
	return m * 0.7 if float(st["food"]) < 30.0 else m


func eat(amount: float) -> void:
	st["food"] = clampf(float(st["food"]) + amount, 0.0, 100.0)
	changed.emit()


func rest_refill() -> void:
	st["hp"] = st["max_hp"]
	st["potions"] = int(bal["player"]["potions"])
	st["slain"] = {}


## 睡覺或昏倒：結算一天。回傳要顯示的訊息
func end_day(collapse: bool) -> Array[String]:
	var out: Array[String] = []
	day_ended.emit(int(st["day"]))
	st["day"] = int(st["day"]) + 1
	st["minutes"] = float(bal["day"]["collapse_start" if collapse else "start"])
	st["fatigue"] = minf(float(st["fatigue"]), 40.0) if collapse else 0.0
	st["meal_bonus"] = 0
	st["chatted"] = {}
	st["mined"] = {}
	rest_refill()
	if not away():
		st["gold"] = int(st["gold"]) - int(bal["day"]["daily_cost"])
		out.append("支付家用與店租 %d G" % int(bal["day"]["daily_cost"]))
		if int(st["gold"]) < 0:
			st["debt_days"] = int(st["debt_days"]) + 1
			out.append("錢不夠，欠款第 %d 天。連續欠 %d 天，店就保不住了。" % [st["debt_days"], bal["day"]["debt_limit"]])
		else:
			st["debt_days"] = 0
	if not (st["smelting"] as Dictionary).is_empty():
		out.append("爐子裡的鋼可以取出了")
	for id: String in (st["orders"] as Dictionary).keys():
		var o: Dictionary = st["orders"][id]
		if int(o["due"]) > 0 and int(st["day"]) > int(o["due"]):
			st["orders"].erase(id)
			st["next_order"][id] = int(st["day"]) + 1
			add_affinity(id, int(bal["affinity"]["late"]))
			out.append("%s的訂單過期了" % customers[id]["name"])
	changed.emit()
	if int(st["debt_days"]) >= int(bal["day"]["debt_limit"]):
		bankrupt.emit()
	else:
		autosave()
	return out


# ---- 物品 ----
func count(id: String) -> int:
	return int(st["items"].get(id, 0))


func add_item(id: String, n: int) -> void:
	st["items"][id] = maxi(0, count(id) + n)
	if count(id) == 0:
		st["items"].erase(id)
	changed.emit()


func add_gold(n: int) -> void:
	st["gold"] = int(st["gold"]) + n
	changed.emit()


func buy(id: String, n: int = 1) -> bool:
	var cost: int = int(items[id]["buy"]) * n
	if int(st["gold"]) < cost:
		return false
	add_gold(-cost)
	add_item(id, n)
	return true


func sell(id: String, n: int) -> void:
	n = mini(n, count(id))
	add_gold(int(items[id]["sell"]) * n)
	add_item(id, -n)


# ---- 冶煉、鋼錠、武器 ----
func add_ingot(carbon: float, purity: float, name_: String = "鋼錠") -> void:
	st["ingots"].append({"carbon": carbon, "purity": purity, "name": name_})
	changed.emit()


func start_smelt(ore: String, charcoal: int, air: float) -> bool:
	if count(ore) < 4 or count("charcoal") < charcoal or not (st["smelting"] as Dictionary).is_empty():
		return false
	add_item(ore, -4)
	add_item("charcoal", -charcoal)
	var r: Dictionary = ForgeMath.smelt(4, charcoal, air, 0.98 if ore == "rich_ore" else 0.9)
	st["smelting"] = {"carbon": r["carbon"], "purity": r["purity"], "n": r["ingots"], "day": int(st["day"]), "name": "精煉鋼錠" if ore == "rich_ore" else "鋼錠"}
	spend("smelt")
	return true


func smelt_ready() -> bool:
	return not (st["smelting"] as Dictionary).is_empty() and int(st["day"]) > int(st["smelting"]["day"])


func collect_smelt() -> Dictionary:
	var s: Dictionary = st["smelting"]
	for i: int in int(s["n"]):
		add_ingot(s["carbon"], s["purity"], s["name"])
	st["smelting"] = {}
	changed.emit()
	return s


## 把 ForgeSession 的結果收進背包
func add_weapon(recipe: String, s: Dictionary, ingot_name: String = "") -> Dictionary:
	st["uid"] = int(st["uid"]) + 1
	var w: Dictionary = {
		"uid": "w_%06d" % int(st["uid"]), "recipe": recipe, "carbon": s["carbon"], "purity": s["purity"], "hrc": s["hrc"],
		"toughness": s["tough"], "sharpness": s["sharp"], "quality": s["quality"], "grade": s["grade"], "price": s["price"],
		"durability": durability_max({"toughness": s["tough"]}), "forged_day": int(st["day"]), "steel": ingot_name,
	}
	for k: String in ["geo", "trait", "parts", "reach_k", "attack_k", "speed_k"]:      # 自由工坊：外形與手感
		if s.has(k): w[k] = s[k]
	if ingot_name == "核心鋼錠" and recipe == "sword":
		w["hero"] = true
		set_flag("hero_sword")
	st["weapons"].append(w)
	st["history"].append({"recipe": recipe, "grade": w["grade"], "quality": w["quality"], "day": int(st["day"])})
	set_flag("forged_any")
	if String(st["equipped"]) == "" or w.has("hero"):
		st["equipped"] = w["uid"]
	weapon_forged.emit(w)
	changed.emit()
	return w


func weapon(uid: String) -> Dictionary:
	for w: Dictionary in st["weapons"]:
		if w["uid"] == uid:
			return w
	return {}


func equipped() -> Dictionary:
	return weapon(st["equipped"])


func remove_weapon(uid: String) -> void:
	st["weapons"] = (st["weapons"] as Array).filter(func(w: Dictionary) -> bool: return w["uid"] != uid)
	(st["display"] as Array).erase(uid)
	if st["equipped"] == uid:
		st["equipped"] = ""
	changed.emit()


func weapon_name(w: Dictionary) -> String:
	return ("【勇者】" if w.has("hero") else "") + String(w.get("trait", "")) + "%s %s" % [weapons[w["recipe"]]["name"], w["grade"]]


func weapon_stats(w: Dictionary) -> String:
	var inf: String = Plus.infuse_id(w)
	return "硬度 %.1f　韌性 %.1f　鋒利 %.1f\n攻擊 %.1f　耐久 %d／%d　品質 %.1f　估價 %d G" % [w["hrc"], w["toughness"], w["sharpness"], attack_of(w), w["durability"], durability_max(w), w["quality"], w["price"]] + ("" if inf == "" else "\n鑲嵌【%s】%s" % [Plus.data["infuse"][inf]["name"], Plus.data["infuse"][inf]["desc"]])


func durability_max(w: Dictionary) -> int:
	return roundi(60.0 + 2.0 * float(w["toughness"]))


func attack_of(w: Dictionary) -> float:
	if w.is_empty():
		return float(bal["player"]["fist"])
	var a: float = float(weapons[w["recipe"]]["attack"]) * (0.5 + float(w["sharpness"]) / 170.0) * float(w.get("attack_k", 1.0))
	if w.has("hero"):
		a *= 1.25
	return a if int(w["durability"]) > 0 else a * 0.5


func wear(n: int) -> void:
	var w: Dictionary = equipped()
	if w.is_empty() or int(w["durability"]) <= 0 or st["stage"] == "trial":
		return
	if Plus.infuse_id(w) == "slime_gel" and randf() < 0.5:
		return
	w["durability"] = maxi(0, int(w["durability"]) - n)
	if int(w["durability"]) == 0:
		message.emit("武器崩口了，攻擊力減半。回鐵砧可以維修。")


func repair_cost(w: Dictionary) -> int:
	return ceili((durability_max(w) - int(w["durability"])) / 10.0)


func repair(uid: String) -> bool:
	var w: Dictionary = weapon(uid)
	if int(st["gold"]) < repair_cost(w):
		return false
	add_gold(-repair_cost(w))
	w["durability"] = durability_max(w)
	spend("repair")
	return true


# ---- 店鋪 ----
func display_slots() -> int:
	return 4 if "shelf" in st["upgrades"] else 2


func toggle_display(uid: String) -> bool:
	var d: Array = st["display"]
	if uid in d:
		d.erase(uid)
	elif d.size() < display_slots() and uid != st["equipped"]:
		d.append(uid)
	else:
		return false
	changed.emit()
	return true


## 開店接待一輪路人。品質越好越容易賣掉
func open_shop() -> Array[String]:
	var out: Array[String] = []
	for uid: String in (st["display"] as Array).duplicate():
		var w: Dictionary = weapon(uid)
		var chance: float = clampf(0.35 + float(w["quality"]) / 160.0, 0.3, 0.95)
		if rng.randf() < chance:
			var p: int = roundi(float(w["price"]) * 0.8)
			_sold(w, p)
			out.append("路人買走了%s，%d G" % [weapon_name(w), p])
		else:
			out.append("有人拿起%s看了看，又放回去" % weapon_name(w))
	spend("shop")
	return out


func _sold(w: Dictionary, price: int) -> void:
	st["sold"] = int(st["sold"]) + 1
	st["sold_quality"] = float(st["sold_quality"]) + float(w["quality"])
	add_gold(price)
	remove_weapon(w["uid"])
	set_flag("sold_any")


func reputation() -> float:
	return float(st["sold_quality"]) / maxf(1.0, float(st["sold"]))


func buy_upgrade(id: String) -> bool:
	if id in st["upgrades"] or int(st["gold"]) < int(upgrades[id]["price"]):
		return false
	add_gold(-int(upgrades[id]["price"]))
	st["upgrades"].append(id)
	changed.emit()
	return true


# ---- 訂單與好感 ----
func affinity(id: String) -> int:
	return int(st["affinity"].get(id, 0))


func add_affinity(id: String, n: int) -> void:
	st["affinity"][id] = clampi(affinity(id) + n, 0, 100)
	affinity_changed.emit(id, affinity(id))
	changed.emit()


func give_order(id: String, order: Dictionary) -> void:
	var o: Dictionary = order.duplicate(true)
	o["due"] = int(st["day"]) + int(order["days"]) if int(order["days"]) > 0 else 0
	st["orders"][id] = o
	changed.emit()


## 常客想下新訂單時回傳內容，否則空字典
func next_order(id: String) -> Dictionary:
	if st["orders"].has(id) or int(st["day"]) < int(st["next_order"].get(id, 0)):
		return {}
	var list: Array = customers[id]["orders"]
	return list[int(st["order_idx"][id]) % list.size()]


func check_req(w: Dictionary, req: Dictionary) -> int:
	var met: int = 0
	for k: String in req:
		match k:
			"hrc": met += int(float(w["hrc"]) >= float(req[k]))
			"tough": met += int(float(w["toughness"]) >= float(req[k]))
			"sharp": met += int(float(w["sharpness"]) >= float(req[k]))
			"grade": met += int(GRADE_VALUE[w["grade"]] >= GRADE_VALUE[req[k]])
	return met


func req_text(req: Dictionary) -> String:
	var a: Array[String] = []
	var names: Dictionary = {"hrc": "硬度 HRC ≥ %s", "tough": "韌性 ≥ %s", "sharp": "鋒利 ≥ %s", "grade": "等級 %s 以上"}
	for k: String in req:
		a.append(names[k] % str(req[k] if k == "grade" else int(req[k])))
	return "、".join(a)


func deliver(id: String, uid: String) -> Dictionary:
	var o: Dictionary = st["orders"][id]
	var w: Dictionary = weapon(uid)
	var met: int = check_req(w, o["req"])
	var all: bool = met == (o["req"] as Dictionary).size()
	var a: Dictionary = bal["affinity"]
	var gain: int = int(a["late"])
	if all:
		gain = int(a["great"]) if GRADE_VALUE[w["grade"]] >= 4 else int(a["full"])
	elif met > 0:
		gain = int(a["partial"])
	var mult: float = 1.2 if affinity(id) >= 50 else 1.0
	var price: int = roundi(float(w["price"]) * mult * (1.0 if all else 0.6))
	var r: Dictionary = {"all": all, "met": met, "gain": gain, "price": price, "grade": w["grade"]}
	st["orders"].erase(id)
	st["order_idx"][id] = int(st["order_idx"].get(id, 0)) + 1
	if id == "sia":
		st["flags"]["sia_quality"] = float(w["quality"])
	st["next_order"][id] = int(st["day"]) + 1
	_sold(w, price)
	add_affinity(id, gain)
	set_flag("order_" + id)
	order_completed.emit(id, w, r)
	return r


func best_companions() -> Array[String]:
	var top: int = 0
	for id: String in customers:
		top = maxi(top, affinity(id))
	var out: Array[String] = []
	if String(st["love"]) != "":      # 戀人一定會來
		out.append(st["love"])
		return out
	if top < 25:
		out.append("kai")
		return out
	for id: String in customers:
		if affinity(id) == top:
			out.append(id)
	return out


# ---- 旗標 ----
func has(flag: String) -> bool:
	return st["flags"].has(flag)


func set_flag(flag: String) -> void:
	if not has(flag):
		st["flags"][flag] = int(st["day"])
		flag_set.emit(flag)
		changed.emit()


func add_kill(id: String) -> void:
	st["kills"][id] = int(st["kills"].get(id, 0)) + 1
	if enemies[id].has("boss"):
		if not has("beat_" + id):
			st["max_hp"] = float(st["max_hp"]) + float(bal["player"]["hp_per_boss"])
			st["hp"] = st["max_hp"]
		set_flag("beat_" + id)


# ---- 死亡 ----
func die(stage: String, pos: Vector2) -> void:
	var lost: Dictionary = {}
	for id: String in (st["items"] as Dictionary).keys():
		if not items[id].has("key"):
			lost[id] = count(id)
			st["items"].erase(id)
	var g: int = maxi(0, int(st["gold"]) / 2)
	st["gold"] = int(st["gold"]) - g
	st["drop"] = {"stage": stage, "x": pos.x, "z": pos.y, "items": lost, "gold": g}
	st["slain"] = {}
	var m: float = float(st["minutes"]) + 360.0
	if m >= float(bal["day"]["end"]):
		end_day(true)
	else:
		st["minutes"] = m
	st["hp"] = st["max_hp"]
	st["fatigue"] = minf(float(st["fatigue"]), 60.0)
	st["food"] = maxf(float(st["food"]), 40.0)
	st["potions"] = int(bal["player"]["potions"])
	changed.emit()


func recover_drop() -> Dictionary:
	var d: Dictionary = st["drop"]
	for id: String in d["items"]:
		add_item(id, int(d["items"][id]))
	add_gold(int(d["gold"]))
	st["drop"] = {}
	changed.emit()
	return d


# ---- 存檔 ----
func save_to(slot: String) -> bool:
	DirAccess.make_dir_recursive_absolute(save_dir)
	var path: String = "%s/%s.json" % [save_dir, slot]
	var f: FileAccess = FileAccess.open(path + ".tmp", FileAccess.WRITE)
	if f == null:
		return false
	var data: Dictionary = st.duplicate(true)
	data["saved_at"] = Time.get_datetime_string_from_system(false, true)
	f.store_string(JSON.stringify(data))
	f.close()
	if read_save(slot, ".tmp").is_empty():
		return false
	var d: DirAccess = DirAccess.open(save_dir)
	if FileAccess.file_exists(path):
		if FileAccess.file_exists(path + ".bak"):
			d.remove(path + ".bak")
		d.rename(path, path + ".bak")
	return d.rename(path + ".tmp", path) == OK


## 第一次執行 1.1 版時，把舊版最新的存檔另存一份，退回舊版時可以接著玩
func backup_old() -> void:
	if FileAccess.file_exists(save_dir + "/before_1.json"):
		return
	var s: String = latest_save()
	if s != "" and not read_save(s).has("fame"):
		DirAccess.copy_absolute("%s/%s.json" % [save_dir, s], save_dir + "/before_1.json")


func read_save(slot: String, suffix: String = "") -> Dictionary:
	var path: String = "%s/%s.json%s" % [save_dir, slot, suffix]
	if not FileAccess.file_exists(path):
		return {}
	var j: JSON = JSON.new()
	if j.parse(FileAccess.get_file_as_string(path)) != OK or not (j.data is Dictionary) or not (j.data as Dictionary).has("version"):
		return {}
	return j.data


## 壞檔時改讀上一份備份
func load_from(slot: String) -> bool:
	var d: Dictionary = read_save(slot)
	if d.is_empty():
		d = read_save(slot, ".bak")
		if d.is_empty():
			return false
		message.emit("存檔損壞，已改用上一份備份")
	new_game()
	for k: String in d:
		st[k] = d[k]
	changed.emit()
	return true


## 保留最近 4 天，才能在破產時退回 3 天前
func autosave() -> void:
	save_to("auto_%d" % (int(st["day"]) % 4))


func latest_save() -> String:
	var best: String = ""
	var at: String = ""
	for slot: String in ["auto_0", "auto_1", "auto_2", "auto_3", "slot_1", "slot_2", "slot_3", "camp"]:
		var d: Dictionary = read_save(slot)
		if not d.is_empty() and String(d.get("saved_at", "")) >= at:
			at = d["saved_at"]
			best = slot
	return best


func load_before_debt() -> bool:
	var want: int = maxi(1, int(st["day"]) - 3)
	var slot: String = "auto_%d" % (want % 4)
	if int(read_save(slot).get("day", -1)) == want:
		return load_from(slot)
	new_game()
	return false
