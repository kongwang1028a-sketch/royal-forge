class_name ForgeSession
extends RefCounted
## 一把武器從選料到成品的完整狀態。只有規則，沒有畫面，所以可以自動測試。

signal struck(judgement: String, damage: float)
signal burning(active: bool)
signal scrapped(reason: String)
signal shaped
signal quenched(cracked: bool)

enum Step { SMELT, FORGE, NORMALIZE, QUENCH, TEMPER, GRIND, DONE, SCRAP }

var bal: Dictionary
var recipe_id: String
var recipe: Dictionary
var wide_timing: bool = false
var rng: RandomNumberGenerator = RandomNumberGenerator.new()

var step: Step = Step.SMELT
var carbon: float = 0.0
var purity: float = 0.0
var ingots: int = 0
var temp: float = 25.0
var furnace: float = 950.0
var in_furnace: bool = true
var bellows: bool = false
var is_burning: bool = false

var progress: float = 0.0
var scores: Array[float] = []
var integrity: float = 100.0
var heats: int = 1
var beat_clock: float = 0.0
var last_beat: int = 0
var burn_loss: float = 0.0
var cold_loss: float = 0.0
var crack_loss: float = 0.0
var purity_gain: float = 0.0

# 教學用
var safe: bool = false           # 不會燒毀、敲裂、淬裂
var warmup: int = 0              # 還有幾下試敲不算分
var grind_warm: float = 0.0      # 指針要先留在綠色裡這麼久，才開始計時
var last_err: float = 0.0        # 上一下的誤差，負數是太早
var last_judgement: String = ""

var normalize_count: int = 0
var medium: String = "oil"
var quench_t: float = 0.0
var cracked: bool = false

var temper_now: float = 25.0
var temper_peak: float = 25.0
var temper_rate: float = 0.0

var grind_angle: float = 20.0
var grind_vel: float = 0.0
var grind_time: float = 0.0
var grind_clock: float = 0.0
var grind_good: float = 0.0
var grind_phase: float = 0.0
var result: Dictionary = {}


func _init(balance: Dictionary, id: String, weapon: Dictionary, rng_seed: int = -1) -> void:
	bal = balance
	recipe_id = id
	recipe = weapon
	if rng_seed >= 0:
		rng.seed = rng_seed
	else:
		rng.randomize()


# ---- 1. 冶煉 ----
func do_smelt(charcoal: int, air: float) -> void:
	var s: Dictionary = bal["smelt"]
	var r: Dictionary = ForgeMath.smelt(int(s["ore"]), charcoal, air, float(s["ore_purity"]))
	carbon = r["carbon"]
	purity = r["purity"]
	ingots = r["ingots"]


## 用現成鋼錠開始鍛打。base_purity 是冶煉時的純度，不含上一把敲打時的提升。
func start_forging(ingot_carbon: float, base_purity: float) -> void:
	carbon = ingot_carbon
	purity = base_purity
	step = Step.FORGE
	temp = 25.0
	furnace = bal["furnace"]["start"]
	in_furnace = true


# ---- 每幀更新 ----
func update(dt: float, primary_held: bool, steer: float = 0.0) -> void:
	match step:
		Step.FORGE, Step.QUENCH:
			_update_heat(dt, primary_held)
		Step.TEMPER:
			var t: Dictionary = bal["temper"]
			if primary_held:
				temper_rate = minf(float(t["max_rate"]), temper_rate + float(t["accel"]) * dt)
			else:
				temper_rate = maxf(0.0, temper_rate - float(t["decel"]) * dt)
			temper_now = minf(float(t["max_temp"]), temper_now + temper_rate * dt)
			temper_peak = maxf(temper_peak, temper_now)
		Step.GRIND:
			_update_grind(dt, steer)


func _update_heat(dt: float, held: bool) -> void:
	var f: Dictionary = bal["furnace"]
	bellows = held and in_furnace
	furnace = move_toward(furnace, float(f["max"]) if bellows else float(f["min"]),
			(float(f["rise"]) if bellows else float(f["fall"])) * dt)
	if in_furnace:
		temp = ForgeMath.heat_step(temp, furnace, dt)
		if safe:
			temp = minf(temp, ForgeMath.burn_temp(carbon) - 40.0)
	else:
		if warmup <= 0:
			temp = ForgeMath.cool_step(temp, dt)
		beat_clock += dt
	var now_burning: bool = temp > ForgeMath.burn_temp(carbon)
	if now_burning != is_burning:
		is_burning = now_burning
		burning.emit(is_burning)
	if is_burning:
		var loss: float = float(bal["damage"]["burn_per_sec"]) * dt
		burn_loss += loss
		_damage(loss, "鋼材燒毀了。冒出白色火花時，要立刻夾離火爐。")


# ---- 2、3. 加熱與敲打 ----
func toggle_furnace() -> void:
	if step != Step.FORGE:
		return
	in_furnace = not in_furnace
	if in_furnace:
		heats += 1
	else:
		beat_clock = 0.0
		last_beat = 0


## 回傳 perfect / good / miss / cold / ""（這一拍已經敲過）
func strike() -> String:
	if step != Step.FORGE or in_furnace:
		return ""
	var s: Dictionary = bal["strike"]
	if temp < float(s["min_temp"]):
		return "cold"
	var beat: float = s["beat"]
	var k: int = maxi(1, roundi(beat_clock / beat))
	if k <= last_beat:
		return ""
	last_beat = k
	last_err = beat_clock - float(k) * beat
	var err: float = absf(last_err)
	var suffix: String = "_wide" if wide_timing else ""
	var judgement: String = "miss"
	if err <= float(s["perfect" + suffix]):
		judgement = "perfect"
	elif err <= float(s["good" + suffix]):
		judgement = "good"
	last_judgement = judgement
	if warmup > 0:
		warmup -= 1
		struck.emit(judgement, 0.0)
		return judgement
	var score: float = s["score_" + judgement]
	scores.append(score)
	if judgement != "miss" and temp >= float(s["purity_temp"]) and purity_gain < float(s["purity_gain_max"]) - 1e-6:
		purity_gain += float(s["purity_gain"])
		purity = minf(1.0, purity + float(s["purity_gain"]))
	var r: Dictionary = ForgeMath.strike(temp, score)
	progress = minf(100.0, progress + float(r["progress"]))
	var damage: float = 0.0 if safe else float(r["damage"])
	cold_loss += damage
	struck.emit(judgement, damage)
	if damage > 0.0:
		_damage(damage, "鋼材敲裂了。變成暗紅色後就太冷，要先送回爐中。")
	if step == Step.FORGE and progress >= 100.0:
		step = Step.NORMALIZE
		is_burning = false
		burning.emit(false)
		shaped.emit()
	return judgement


func shape_score() -> float:
	if scores.is_empty():
		return 0.0
	var total: float = 0.0
	for v: float in scores:
		total += v
	return 100.0 * total / float(scores.size())


# ---- 4. 正火 ----
func finish_normalize(count: int) -> void:
	normalize_count = clampi(count, 0, 3)
	step = Step.QUENCH
	in_furnace = true
	temp = bal["furnace"]["steel_start_quench"]
	furnace = bal["furnace"]["quench_start"]


# ---- 5. 淬火 ----
## 真實情況：低碳鋼在約 770°C 失去磁性，這時還沒到淬火溫度。
func magnet_sticks() -> bool:
	return temp < minf(float(bal["magnet"]["curie"]), ForgeMath.critical_temp(carbon))


func risk() -> float:
	return ForgeMath.crack_risk(carbon, medium, normalize_count, temp)


func quench() -> void:
	if step != Step.QUENCH:
		return
	quench_t = temp
	cracked = not safe and rng.randf() < risk()
	is_burning = false
	burning.emit(false)
	step = Step.TEMPER
	temp = 25.0
	quenched.emit(cracked)
	if cracked:
		crack_loss = float(bal["damage"]["crack"])
		_damage(crack_loss, "淬火時裂開，加上先前的損傷，這塊鋼救不回來了。")


# ---- 6. 回火 ----
func finish_temper() -> void:
	if step != Step.TEMPER:
		return
	step = Step.GRIND
	grind_phase = rng.randf_range(0.0, TAU)
	grind_angle = float(bal["grind"]["target"])


# ---- 7. 研磨 ----
func _update_grind(dt: float, steer: float) -> void:
	var g: Dictionary = bal["grind"]
	grind_clock += dt
	var push: float = sin(grind_clock * 1.3 + grind_phase) + 0.7 * sin(grind_clock * 2.9 + grind_phase * 2.0)
	grind_vel += (push * float(g["drift"]) + steer * float(g["control"]) - grind_vel * float(g["damping"])) * dt
	grind_angle = clampf(grind_angle + grind_vel * dt, 0.0, 40.0)
	if grind_angle <= 0.0 or grind_angle >= 40.0:
		grind_vel = 0.0
	if grind_warm > 0.0:
		grind_warm -= dt if grind_in_band() else 0.0
		return
	grind_time += dt
	if grind_in_band():
		grind_good += dt
	if grind_time >= float(g["seconds"]):
		_finish()


func grind_band() -> float:
	return float(bal["grind"]["band_wide" if wide_timing else "band"])


func grind_in_band() -> bool:
	return absf(grind_angle - float(bal["grind"]["target"])) <= grind_band()


func grind_score() -> float:
	return clampf(100.0 * grind_good / maxf(grind_time, 0.001), 0.0, 100.0)


func _finish() -> void:
	step = Step.DONE
	result = ForgeMath.finish(recipe, carbon, purity, shape_score(), grind_score(), integrity,
			quench_t, medium, temper_peak)


func _damage(amount: float, reason: String) -> void:
	integrity = maxf(0.0, integrity - amount)
	if integrity <= 0.0 and step != Step.SCRAP:
		step = Step.SCRAP
		is_burning = false
		burning.emit(false)
		scrapped.emit(reason)
