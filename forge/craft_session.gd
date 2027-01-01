class_name CraftSession
extends ForgeSession
## 自由工坊的一把武器：沒有固定順序，鋼的狀態全在 Billet。沿用 ForgeSession 的欄位，結算與成品畫面共用。

signal note(text: String, good: bool)

var b: Billet
var air: float = 0.15            # 爐裡的風量 0–1
var fuel: float = 1.0            # 木炭
var hits: int = 0
var was_hot: bool = false        # 整塊燒過臨界溫度，之後自然冷卻就是一次正火
var extra_minutes: int = 0
var parts: Dictionary = {"guard": 0, "grip": 0, "pommel": 0}
var m: Dictionary = {}
var touched: bool = false        # 已經動過工，離開就拿不回鋼錠
var quench_sum: float = 0.0
var quench_n: int = 0
var _tilt: float = 0.0


func begin(ingot_carbon: float, base_purity: float) -> void:
	carbon = ingot_carbon
	purity = base_purity
	b = Billet.stock(recipe_id)
	step = Step.FORGE
	furnace = 900.0


func avg() -> float:
	return b.mean("temp")


func hottest() -> float:
	var t: float = 0.0
	for v: float in b.temp: t = maxf(t, v)
	return t


## k：每段靠近火的程度；pump：這一格鼓進來的風
func tick(dt: float, k: PackedFloat32Array, pump: float) -> void:
	air = clampf(air + pump - 0.1 * air * dt, 0.0, 1.0)
	fuel = maxf(0.0, fuel - (0.004 + 0.012 * air) * dt)
	var goal: float = 640.0 + 760.0 * pow(air, 0.7) * lerpf(0.55, 1.0, clampf(fuel * 2.5, 0.0, 1.0))
	furnace = lerpf(furnace, goal, 1.0 - exp(-dt / 2.2))
	if b == null:
		return
	var burn: int = b.heat(dt, k, furnace, carbon)
	if hottest() > 150.0: touched = true
	var on: bool = burn > 2
	if on != is_burning:
		is_burning = on
		burning.emit(on)
	if on and not safe:
		var loss: float = float(bal["damage"]["burn_per_sec"]) * dt * clampf(burn / 12.0, 0.3, 1.0)
		burn_loss += loss
		_damage(loss, "鋼材燒毀了。冒出白色火花時，要立刻夾離火爐。")
	var a: float = avg()
	if a > ForgeMath.critical_temp(carbon) + 15.0: was_hot = true
	elif was_hot and a < 480.0:
		was_hot = false
		if normalize_count < 3:
			normalize_count += 1
			note.emit("慢慢冷下來了，鋼裡的應力消掉一些（正火 %d 次）" % normalize_count, true)


## 回傳 good / soft / cold / thin
func hammer(x: float, u: float, power: float, face: int, peen: bool) -> String:
	var hardened: bool = b.hard[b.ring_at(x)] > 0.3 and b.temp[b.ring_at(x)] < 600.0
	var r: Dictionary = b.hit(x, u, power, face, peen)
	hits += 1
	touched = true
	var t: float = r["temp"]
	if t > 980.0 and purity_gain < float(bal["strike"]["purity_gain_max"]) - 1e-6:      # 趁熱敲會擠出雜質
		purity_gain += 0.004 * power
		purity = minf(1.0, purity + 0.004 * power)
	var d: float = 0.0
	if hardened: d = 16.0 * power
	elif t < 700.0: d = 7.0 * power
	elif t < 790.0: d = 2.0 * power
	if safe: d *= 0.3
	if d > 0.0:
		cold_loss += d
		_damage(d, "鋼材敲裂了。淬過火的鋼不能敲。" if hardened else "鋼材敲裂了。變成暗紅色後就太冷，要先送回爐中。")
	if t < 790.0: return "cold"
	return "good" if t > 930.0 else "soft"


## 每格呼叫。tilt：下水時歪斜的程度
func dip(dt: float, wet: PackedByteArray, liquid: String, tilt: float) -> void:
	var before: PackedFloat32Array = b.temp.duplicate()
	var n: int = b.dip(dt, wet, liquid, carbon)
	if n > 0:
		for i: int in Billet.N:
			if wet[i] and before[i] > ForgeMath.critical_temp(carbon):
				quench_sum += before[i]
				quench_n += 1
		medium = liquid
		_tilt = maxf(_tilt, absf(tilt))
		was_hot = false


## 從液體拿出來時結算：歪斜會翹曲，太急會裂
func lift() -> String:
	if quench_n < 4:
		quench_n = 0
		quench_sum = 0.0
		_tilt = 0.0
		return ""
	quench_t = quench_sum / quench_n
	temper_peak = 25.0
	for i: int in Billet.N:      # 太早拿出來，餘熱會自己回火
		if b.tmp[i] < 0.0: b.tmp[i] = b.temp[i] if b.temp[i] > 200.0 else 25.0
	var bend: float = (_tilt * 0.02 + 0.0016) * rng.randf_range(0.6, 1.2) * (1.0 if rng.randf() < 0.5 else -1.0)
	for i: int in Billet.N: b.wp[i] += bend * sin(PI * i / (Billet.N - 1.0)) * 0.5
	var p: float = ForgeMath.crack_risk(carbon, medium, normalize_count, quench_t) * (0.25 if safe else 1.0)
	var bad: bool = rng.randf() < p
	quench_n = 0
	quench_sum = 0.0
	var tilted: bool = _tilt > 0.5
	_tilt = 0.0
	if bad:
		cracked = true
		b.crack_at = rng.randi_range(10, 30)
		crack_loss += 35.0
		_damage(35.0, "淬火時裂開，加上先前的損傷，這塊鋼救不回來了。")
		return "crack"
	return "warp" if tilted else "ok"


func rack() -> void:
	extra_minutes += 15
	was_hot = avg() > ForgeMath.critical_temp(carbon) + 15.0 or was_hot
	b.temp.fill(25.0)


func hard_mean() -> float:
	var s: float = 0.0
	var n: float = 0.0
	for i: int in Billet.N:
		if b.is_edge(i):
			s += b.hard[i]
			n += 1.0
	return s / n


func temper_mean() -> float:
	var s: float = 0.0
	var n: float = 0.0
	for i: int in Billet.N:
		if b.hard[i] > 0.3 and b.is_edge(i):
			s += b.tmp[i]
			n += 1.0
	return s / n if n > 0.0 else 25.0


func complete() -> void:
	m = b.measure()
	var h: float = hard_mean()
	temper_peak = temper_mean()
	var crit: float = ForgeMath.critical_temp(carbon)
	var qt: float = maxf(quench_t, crit + 20.0) if h > 0.9 else crit + 20.0 * clampf(h / (1.0 if medium == "water" else 0.95), 0.0, 1.0)
	quench_t = qt
	step = Step.DONE
	result = ForgeMath.finish(recipe, carbon, purity, shape_score(), grind_score(), integrity, qt, medium, temper_peak)
	result["geo"] = b.pack()
	result["trait"] = Billet.traits(m, recipe_id)
	result["parts"] = parts.duplicate()
	# 長相影響手感：長的搆得遠，重的打得痛但慢
	var mass: float = clampf(float(m["len"]) * float(m["width"]) * float(m["thick"]), 0.5, 1.8)
	result["reach_k"] = snappedf(clampf(1.0 + (float(m["len"]) - 1.0) * 0.6, 0.88, 1.15), 0.01)
	result["attack_k"] = snappedf(clampf(1.0 + (mass - 1.0) * 0.2, 0.92, 1.1), 0.01)
	result["speed_k"] = snappedf(clampf(1.0 + (mass - 1.0) * 0.18, 0.92, 1.1), 0.01)


func shape_score() -> float:
	return m.get("shape", 0.0)


func grind_score() -> float:
	return m.get("grind", 0.0)


## 成品哪裡不好：對照量出來的數字
func shape_note() -> Array:
	var p: Dictionary = m["parts"]
	var worst: String = "len"
	for k: String in p:
		if float(p[k]) < float(p[worst]): worst = k
	match worst:
		"len": return ["shape", "刀身太%s了" % ("長" if m["len"] > 1.0 else "短"), "敲太多尖頭鎚會變長，可以用鑿子切短。" if m["len"] > 1.0 else "換成尖頭鎚，沿著刀身一路敲，鋼會往長的方向延伸。"]
		"wide": return ["shape", "寬窄和圖紙差很多", "看著圖紙的虛線敲。太窄就平放敲，太寬就立起來敲側面。"]
		"thick": return ["shape", "刀身太%s了" % ("厚" if m["thick"] > 1.0 else "薄"), "每一段都要敲到，才會一樣薄。" if m["thick"] > 1.0 else "敲到符合圖紙就可以停手了。"]
		"rough": return ["shape", "刀身凹凸不平", "落點平均分散，最後用輕一點的力道把表面敲平。"]
		"warp": return ["shape", "刀身彎掉了", "平放敲可以壓平翹起來的地方。淬火時要筆直放下去。"]
	return ["shape", "沒有尖端", "用鑿子在兩側各斜切一刀，就會有尖端。"]


func grind_note() -> Array:
	if m["edge"] < 0.75: return ["grind", "有些地方沒有磨到", "沿著刀身來回磨，兩側都要磨到發亮。"]
	if m["angle"] < 0.7: return ["grind", "刃口角度不合適", "20 度左右最好。太薄會崩，太厚不利。"]
	return ["grind", "刀面還沒磨亮", "把角度放到最低，可以磨亮刀面。"]
