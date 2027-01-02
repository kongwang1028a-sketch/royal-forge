extends SceneTree
## 自由工坊的規則測試：三種程度的模擬玩家各打幾把，分數要拉得開，而且每把都長得不一樣
var bal: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/balance.json"))
var wp: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/weapons.json"))
var ok: int = 0
var bad: int = 0

func check(c: bool, t: String) -> void:
	if c: ok += 1
	else:
		bad += 1
		print("  失敗：", t)

func full(v: float) -> PackedFloat32Array:
	var a: PackedFloat32Array = PackedFloat32Array()
	a.resize(Billet.N)
	a.fill(v)
	return a

func heat_to(s: CraftSession, t: float) -> void:
	var n: int = 0
	while s.avg() < t and n < 6000:
		s.tick(1.0 / 60.0, full(0.97), 0.006 if s.furnace < t + 130.0 else 0.0)
		n += 1

func wait_cool(s: CraftSession, sec: float) -> void:
	for i: int in int(sec * 30): s.tick(1.0 / 30.0, PackedFloat32Array(), 0.0)

## skill 1 很準、0 亂敲
func play(id: String, skill: float, sd: int, carbon: float) -> CraftSession:
	var r: RandomNumberGenerator = RandomNumberGenerator.new()
	r.seed = sd
	var s: CraftSession = CraftSession.new(bal, id, wp[id], sd)
	s.begin(carbon, 0.88)
	heat_to(s, 1090.0)
	var n: int = 0
	while n < 110 and s.step == ForgeSession.Step.FORGE:
		if s.avg() < lerpf(780.0, 900.0, skill): heat_to(s, 1090.0)
		var b: Billet = s.b
		var l: float = b.length()
		var worst: int = -1
		var w: float = 0.1
		for i: int in Billet.N:
			var p: Vector2 = Billet.plan(id, b.at(i) / l)
			var e: float = log(b.th[i] / p.y) + r.randfn(0.0, 0.5 * (1.0 - skill))
			if e > w:
				w = e
				worst = i
		if worst < 0: break
		var p: Vector2 = Billet.plan(id, b.at(worst) / l)
		var half: float = (b.zr[worst] - b.zl[worst]) / 2.0
		var peen: bool = (half > p.x * 1.02) if skill > 0.4 else r.randf() < 0.3
		s.hammer(b.at(worst) + r.randfn(0, 0.12 * (1.0 - skill)), clampf(r.randfn(0, 0.5 * (1.0 - skill)), -1, 1), 0.9, 0 if n % 2 == 0 else 2, peen)
		wait_cool(s, 0.55)
		n += 1
	if s.avg() < 850.0: heat_to(s, 1000.0)
	if not id in Billet.ENDS and skill > 0.25:
		var l: float = s.b.length()
		var from: float = {"sword": 0.84, "dagger": 0.62, "spear": 0.28}[id] + r.randfn(0, 0.05 * (1.0 - skill))
		s.b.cut(l * from, 0.8)
		if skill > 0.4: s.b.cut(l * from, -0.8)
	if skill > 0.5:
		for k: int in 2:
			heat_to(s, 860.0)
			s.rack()
			s.tick(0.02, PackedFloat32Array(), 0.0)
	heat_to(s, ForgeMath.critical_temp(carbon) + lerpf(110.0, 45.0, skill))
	var wet: PackedByteArray = PackedByteArray()
	wet.resize(Billet.N)
	wet.fill(1)
	for i: int in 120: s.dip(1.0 / 60.0, wet, "oil", (1.0 - skill) * 0.6)
	s.lift()
	var hot: float = 15.0 + 0.95 * (minf(66.0, 16.0 + 60.0 * sqrt(carbon)) - 15.0)
	var goal: float = 150.0 + (hot - (float(wp[id]["hrc_min"]) + float(wp[id]["hrc_max"])) / 2.0) / (0.95 * 0.068) + r.randfn(0, 60.0 * (1.0 - skill))
	for z: int in 3000:
		if s.temper_mean() >= goal or s.step == ForgeSession.Step.SCRAP: break
		s.tick(1.0 / 60.0, full(0.42), 0.006 if s.furnace < 1000.0 else 0.0)
	s.b.temp.fill(25.0)
	for side: int in ([-1, 1, 0] if skill > 0.4 else [-1, 1]):
		var x: float = 0.0
		for q: int in 2:
			while x < s.b.length() + 0.05:
				s.b.grind(1.0 / 30.0, x, side, 20.0 + r.randfn(0, 8.0 * (1.0 - skill)), 0.5 if side else -0.4, 1.0)
				x += 0.02 * (1.0 + r.randf_range(-0.5, 0.9) * (1.0 - skill))
			x = 0.0
	if s.step != ForgeSession.Step.SCRAP: s.complete()
	s.hits = n
	return s

func _init() -> void:
	var seen: Dictionary = {}
	for id: String in ["sword", "dagger", "spear", "axe", "pickaxe"]:
		var avg: Array = []
		for sk: float in [0.95, 0.6, 0.15]:
			var q: float = 0.0
			var line: String = ""
			for k: int in 6:
				var s: CraftSession = play(id, sk, k * 7 + 3, {"sword": 0.7, "dagger": 0.85, "spear": 0.65, "axe": 0.6, "pickaxe": 0.6}[id])
				if s.result.is_empty():
					line += " 報廢"
					continue
				q += float(s.result["quality"])
				line += " %s%d%s" % [s.result["grade"], roundi(s.result["quality"]), s.result["trait"]]
				seen[s.result["geo"]] = true
				if k == 0:
					print("    ", id, " 下數 ", s.hits, " 形 %.0f 磨 %.0f 硬 %.1f 韌 %.1f 完整 %.0f  " % [s.shape_score(), s.grind_score(), s.result["hrc"], s.result["tough"], s.integrity], "")
					var back: Billet = Billet.unpack(id, s.result["geo"])
					check(back != null and absf(back.length() - s.b.length()) < 0.002, id + " 存檔後形狀不變")
					check(back.mesh(false).get_surface_count() == 1 and s.b.mesh(true) != null, id + " 可以產生模型")
			avg.append(q / 6.0)
			print("%s 熟練 %.2f 平均 %.0f：%s" % [id, sk, q / 6.0, line])
		check(avg[0] > 82.0, id + " 高手能打出好武器")
		check(avg[1] > 55.0 and avg[1] < avg[0] + 4.0, id + " 一般玩家中等以上")
		check(avg[2] < avg[1] - 8.0, id + " 亂敲比較差")
	# 敲的位置不同，形狀就不同
	var a: Billet = Billet.stock("sword")
	var b: Billet = Billet.stock("sword")
	var c: Billet = Billet.stock("sword")
	for q: Billet in [a, b, c]: q.temp.fill(1080.0)
	for i: int in 8:
		a.hit(0.3, 0.0, 1.0, 0, false)
		b.hit(0.3, 0.9, 1.0, 0, false)
		c.hit(0.3, 0.0, 1.0, 0, true)
	check(absf(a.measure()["bend"]) < 0.002 and absf(b.measure()["bend"]) > 0.004, "敲單側會彎")
	check(c.length() > a.length() + 0.05, "尖頭鎚比較會變長")
	for f: int in 4:
		var e: Billet = Billet.stock("sword")
		var v0: float = e.volume()
		e.temp.fill(1080.0)
		for i: int in 20: e.hit(0.1 + 0.05 * i, 0.3 if i % 2 else -0.3, 1.0, f, i % 3 == 0)
		check(absf(e.volume() / v0 - 1.0) < 0.04, "敲打前後體積不變 %.3f" % (e.volume() / v0))
	var cold: Billet = Billet.stock("sword")
	cold.hit(0.3, 0.0, 1.0, 0, false)
	check(is_equal_approx(cold.length(), Billet.stock("sword").length()), "冷的鋼敲不動")
	print("檔案大小 ", (seen.keys()[0] as String).length(), " 字元，不同外形 ", seen.size())
	print("通過 %d 項，失敗 %d 項" % [ok, bad])
	quit()
