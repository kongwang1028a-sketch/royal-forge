extends SceneTree
## 執行：godot --headless --path . -s tests/test_forge.gd

var failed: int = 0
var passed: int = 0
var weapons: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/weapons.json"))
var bal: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/balance.json"))


func check(ok: bool, what: String) -> void:
	if ok:
		passed += 1
	else:
		failed += 1
		printerr("  失敗：", what)


func near(a: float, b: float, tol: float = 0.1001) -> bool:
	return absf(a - b) <= tol


func _initialize() -> void:
	test_vectors()
	test_physics()
	test_failures()
	test_rules()
	test_bots()
	print("通過 %d 項，失敗 %d 項" % [passed, failed])
	quit(1 if failed > 0 else 0)


func test_vectors() -> void:
	var rows: Array = [
		["優良長劍", "sword", 0.70, 0.92, 92, 90, 100, 790, "oil", 270, 55.7, 49.9, 86.4, 91.5, "S", 264],
		["新手長劍", "sword", 0.55, 0.80, 65, 60, 90, 830, "oil", 220, 53.7, 51.7, 55.6, 61.4, "C", 145],
		["忘記回火的長劍", "sword", 0.70, 0.92, 92, 90, 100, 790, "oil", 25, 63.4, 14.2, 90.0, 44.3, "D", 89],
		["淬火溫度不足的長劍", "sword", 0.70, 0.92, 92, 90, 100, 730, "oil", 270, 15.0, 97.6, 23.3, 32.0, "D", 55],
		["低碳鐵劍", "sword", 0.15, 0.80, 80, 80, 100, 920, "water", 200, 35.8, 83.6, 49.4, 28.0, "D", 45],
		["優良匕首", "dagger", 0.85, 0.95, 95, 95, 100, 770, "oil", 230, 58.3, 45.6, 95.0, 95.0, "S", 159],
		["優良斧頭", "axe", 0.60, 0.92, 92, 85, 100, 810, "oil", 290, 51.1, 58.6, 74.8, 90.2, "S", 221],
		["淬裂的長劍", "sword", 0.70, 0.92, 92, 90, 50, 790, "water", 290, 56.5, 48.5, 87.6, 45.8, "C", 93],
	]
	for v: Array in rows:
		var r: Dictionary = ForgeMath.finish(weapons[v[1]], v[2], v[3], v[4], v[5], v[6], v[7], v[8], v[9])
		check(near(r["hrc"], v[10]) and near(r["tough"], v[11]) and near(r["sharp"], v[12])
				and near(r["quality"], v[13]) and r["grade"] == v[14] and absi(int(r["price"]) - int(v[15])) <= 1,
				"%s 得到 %s" % [v[0], r])


func test_physics() -> void:
	var r: Dictionary = ForgeMath.smelt(4, 5, 0.55, 0.9)
	check(near(r["carbon"], 0.695, 0.001) and near(r["purity"], 0.9, 0.001) and r["ingots"] == 2, "冶煉")
	var t: float = 25.0
	var sec: float = 0.0
	while t < 1100.0:
		t = ForgeMath.heat_step(t, 1250.0, 0.05)
		sec += 0.05
	check(near(sec, 16.8), "加熱時間 %s" % sec)
	sec = 0.0
	while t > 850.0:
		t = ForgeMath.cool_step(t, 0.05)
		sec += 0.05
	check(near(sec, 12.6, 0.15), "冷卻時間 %s" % sec)


## 自動玩家：jitter 是敲擊誤差（秒），可指定犯哪種錯
func play(id: String, seed_n: int, jitter: float, mistake: String = "") -> Dictionary:
	var s: ForgeSession = ForgeSession.new(bal, id, weapons[id], seed_n)
	var r: RandomNumberGenerator = RandomNumberGenerator.new()
	r.seed = seed_n + 999
	s.do_smelt(5 if id == "sword" else 6, 0.55)
	s.start_forging(s.carbon, s.purity)
	var dt: float = 1.0 / 60.0
	var sec: float = 0.0
	var next: float = 0.0
	while s.step == ForgeSession.Step.FORGE and sec < 400.0:
		if s.in_furnace:
			var target: float = 1400.0 if mistake == "burn" and s.heats == 1 else 1100.0
			s.update(dt, s.furnace < 1230.0 if target < 1200.0 else true)
			if s.temp >= target or (target > 1200.0 and s.burn_loss > 45.0):
				s.toggle_furnace()
				next = 0.9 + r.randfn(0.0, jitter)
		else:
			s.update(dt, false)
			if s.beat_clock >= next:
				s.strike()
				next = (float(s.last_beat) + 1.0) * 0.9 + r.randfn(0.0, jitter)
			if s.step == ForgeSession.Step.FORGE and s.temp < (700.0 if mistake == "cold" else 870.0):
				s.toggle_furnace()
		sec += dt
	if s.step == ForgeSession.Step.SCRAP:
		return {"s": s, "sec": sec}
	s.finish_normalize(2)
	sec += 6.0
	var goal: float = ForgeMath.critical_temp(s.carbon) + (-15.0 if mistake == "cold_quench" else 45.0)
	while s.temp < goal and sec < 500.0:
		s.update(dt, s.furnace < 950.0)
		sec += dt
	s.quench()
	if s.step == ForgeSession.Step.SCRAP:
		return {"s": s, "sec": sec}
	if mistake != "no_temper":
		var tt: float = 262.0 if id == "sword" else 222.0
		while s.temper_now < tt - s.temper_rate * s.temper_rate / 180.0:
			s.update(dt, true)
			sec += dt
		for i: int in 60:
			s.update(dt, false)
	s.finish_temper()
	while s.step == ForgeSession.Step.GRIND:
		var e: float = s.grind_angle + s.grind_vel * 0.12 - 20.0
		s.update(dt, false, -signf(e) if absf(e) > (0.8 if jitter < 0.05 else 2.2) else 0.0)
		sec += dt
	return {"s": s, "sec": sec}


func test_failures() -> void:
	for pair: Array in [["no_temper", "no_temper"], ["cold_quench", "cold_quench"], ["burn", "burn"]]:
		var found: String = ""
		for n: int in range(20):  # 避開隨機淬裂
			var s: ForgeSession = play("sword", n, 0.03, pair[0])["s"]
			if not s.cracked and s.step == ForgeSession.Step.DONE:
				found = ForgeReport.diagnose(s)["id"]
				break
		check(found == pair[1], "犯錯「%s」時的診斷是「%s」" % [pair[0], found])
	var c: ForgeSession = play("sword", 3, 0.03, "cold")["s"]
	check(c.cold_loss > 0.0, "低溫敲打要扣完整度")
	var b: ForgeSession = ForgeSession.new(bal, "sword", weapons["sword"], 1)
	b.start_forging(0.7, 0.9)
	for i: int in 6000:
		b.update(1.0 / 60.0, true)
	check(b.step == ForgeSession.Step.SCRAP, "一直鼓風會燒毀鋼材")


func test_rules() -> void:
	var s: ForgeSession = ForgeSession.new(bal, "sword", weapons["sword"], 1)
	s.start_forging(0.7, 0.8)
	check(s.strike() == "", "鋼在爐中不能敲")
	s.temp = 1100.0
	s.toggle_furnace()
	s.beat_clock = 0.95
	check(s.strike() == "perfect", "誤差 50 毫秒是完美")
	check(s.strike() == "", "同一拍不能敲兩次")
	s.beat_clock = 1.92
	check(s.strike() == "good", "誤差 120 毫秒是良好")
	s.beat_clock = 2.95
	check(s.strike() == "miss", "誤差 250 毫秒是失誤")
	check(near(s.shape_score(), 100.0 * 2.0 / 3.0, 0.01), "形狀分數是平均")
	check(near(s.purity, 0.82, 0.0001), "兩次好的敲擊提升純度 0.02")
	s.temp = 550.0
	s.beat_clock = 3.6
	check(s.strike() == "cold", "低於 600°C 不能敲")
	var low: ForgeSession = ForgeSession.new(bal, "sword", weapons["sword"], 1)
	low.start_forging(0.2, 0.8)
	low.temp = 800.0
	check(not low.magnet_sticks() and low.temp < ForgeMath.critical_temp(0.2), "低碳鋼：磁鐵吸不住時仍未到淬火溫度")


func test_bots() -> void:
	for cfg: Array in [["熟練", 0.03], ["一般", 0.09], ["生疏", 0.2]]:
		for id: String in ["sword", "dagger"]:
			var q: float = 0.0
			var sec: float = 0.0
			var grades: Dictionary = {}
			for n: int in 60:
				var o: Dictionary = play(id, n, cfg[1])
				var s: ForgeSession = o["s"]
				var g: String = s.result.get("grade", "報廢")
				grades[g] = int(grades.get(g, 0)) + 1
				q += float(s.result.get("quality", 0.0)) / 60.0
				sec += float(o["sec"]) / 60.0
			print("  %s %s：平均品質 %.1f，純操作 %.0f 秒，等級 %s" % [cfg[0], id, q, sec, grades])
			if cfg[0] == "熟練":
				check(q > 80.0, "熟練玩家平均應有 A 級")
