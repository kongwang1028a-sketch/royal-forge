class_name ForgeMath
extends RefCounted
## 規格第 4 節公式的 GDScript 移植。純函式，不碰畫面。
## 改動任何係數前，先更新 SPEC.md 與 tests/test_forge_math.gd。

const GRADES: Array = [["S", 90.0], ["A", 80.0], ["B", 65.0], ["C", 45.0], ["D", 0.0]]


static func smelt(ore: int, charcoal: int, air: float, ore_purity: float) -> Dictionary:
	var carbon: float = clampf(0.10 + 0.5 * float(charcoal) / float(ore) - 0.6 * (air - 0.5), 0.05, 1.6)
	var purity: float = clampf(ore_purity * (1.0 - 0.8 * absf(air - 0.55)), 0.1, 1.0)
	@warning_ignore("integer_division")
	return {"carbon": carbon, "purity": purity, "ingots": ore / 2}


static func heat_step(t: float, furnace: float, dt: float) -> float:
	return t + (furnace - t) / 8.0 * dt


## 熱輻射：散熱速度與絕對溫度的四次方成正比，所以越熱冷得越快。
static func cool_step(t: float, dt: float) -> float:
	return t - 8.5e-12 * (pow(t + 273.0, 4.0) - pow(298.0, 4.0)) * dt


static func burn_temp(c: float) -> float:
	return 1350.0 - 150.0 * c


static func critical_temp(c: float) -> float:
	return 727.0 + 240.0 * maxf(0.0, 0.77 - c)


static func strike(t: float, timing: float) -> Dictionary:
	var progress: float = 8.0 * timing * clampf((t - 750.0) / 250.0, 0.0, 1.0)
	var damage: float = 12.0 if t < 750.0 else (5.0 if t < 850.0 else 0.0)
	return {"progress": progress, "damage": damage}


static func crack_risk(c: float, medium: String, normalize: int, quench_t: float) -> float:
	var base: float
	if medium == "water":
		base = 0.05 + 0.35 * maxf(0.0, c - 0.5)
	else:
		base = 0.02 + 0.05 * maxf(0.0, c - 0.5)
	var hot: float = 0.2 if quench_t > critical_temp(c) + 120.0 else 0.0
	return clampf(base * (1.0 - 0.25 * float(mini(normalize, 3))) + hot, 0.0, 0.9)


static func hardened_ratio(c: float, medium: String, quench_t: float) -> float:
	return clampf((quench_t - critical_temp(c)) / 20.0, 0.0, 1.0) * (1.0 if medium == "water" else 0.95)


static func finish(recipe: Dictionary, c: float, purity: float, shape: float, grind: float,
		integrity: float, quench_t: float, medium: String, temper_t: float) -> Dictionary:
	var lo: float = recipe["hrc_min"]
	var hi: float = recipe["hrc_max"]
	var min_tough: float = recipe["min_tough"]
	var over: float = quench_t - critical_temp(c)
	var hardened: float = hardened_ratio(c, medium, quench_t)
	var hrc: float = 15.0 + hardened * (minf(66.0, 16.0 + 60.0 * sqrt(c)) - 15.0)
	hrc = maxf(15.0, hrc - hardened * 0.068 * maxf(0.0, temper_t - 150.0))
	var tough: float = 100.0 - 1.9 * maxf(0.0, hrc - 30.0)
	tough -= 25.0 * maxf(0.0, c - 0.9) + 0.15 * maxf(0.0, over - 70.0)
	if hardened > 0.5 and temper_t < 150.0:
		tough *= 0.4
	tough = clampf(tough * (0.7 + 0.3 * purity), 0.0, 100.0)
	var miss: float = maxf(maxf(lo - hrc, hrc - hi), 0.0)
	var fit: float = clampf(1.0 - miss / 15.0, 0.0, 1.0) * clampf(tough / min_tough, 0.0, 1.0)
	var sharp: float = grind * clampf(hrc / 58.0, 0.0, 1.0)
	var craft: float = 0.45 * shape + 0.25 * grind + 30.0 * purity
	var q: float = craft * (0.35 + 0.65 * fit) * integrity / 100.0
	return {
		"hrc": snappedf(hrc, 0.1), "tough": snappedf(tough, 0.1), "sharp": snappedf(sharp, 0.1),
		"quality": snappedf(q, 0.1), "grade": grade_of(q),
		"price": roundi(float(recipe["price"]) * pow(q / 60.0, 1.5)), "fit": fit,
	}


static func grade_of(q: float) -> String:
	for g: Array in GRADES:
		if q >= float(g[1]):
			return g[0]
	return "D"
