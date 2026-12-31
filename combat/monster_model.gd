class_name MonsterModel
extends RefCounted
## 魔物造型。parts 會放可動的關節：head、jaw、tail、leg0–3（各有 shin0–3）、arm-1／arm1、core。
## 同一種魔物共用網格。

static var _cache: Dictionary = {}


static func _put(e: Enemy, parent: Node3D, part: String, make: Callable) -> MeshInstance3D:
	var key: String = "%s_%s_%s" % [e.id, part, e.mult > 1.0]
	if not _cache.has(key):
		var s: Sculpt = Sculpt.new()
		s.kind = {"slime": Sculpt.WET, "wolf": Sculpt.HAIR, "rock": Sculpt.LEATHER, "golem": Sculpt.LEATHER, "treant": Sculpt.LEATHER}.get(String(e.data["model"]), Sculpt.METAL)
		Sculpt.tol = 0.02 if e.boss else 0.009
		make.call(s)
		Sculpt.tol = 0.0
		_cache[key] = s.surfs()
	var i: MeshInstance3D = MeshInstance3D.new()
	i.set_meta("surfs", _cache[key])
	parent.add_child(i)
	e.meshes.append(i)
	return i


static func _node(parent: Node3D, pos: Vector3) -> Node3D:
	var n: Node3D = Node3D.new()
	n.position = pos
	parent.add_child(n)
	return n


static func build(e: Enemy, c: Color, eye: Color) -> void:
	match String(e.data["model"]):
		"slime": _slime(e, c)
		"wolf": _wolf(e, c, eye)
		"rock": _rock(e, c, eye)
		"golem": _golem(e, c, eye)
		"treant": _treant(e, c, eye)


# ---- 史萊姆 ----
static func _slime(e: Enemy, c: Color) -> void:
	_put(e, e.model, "body", func(s: Sculpt) -> void:
		s.loft([Vector3(0, 0.0, 0), Vector3(0, 0.05, 0), Vector3(0, 0.2, 0), Vector3(0, 0.42, 0), Vector3(0, 0.62, 0), Vector3(0, 0.78, 0), Vector3(0, 0.89, 0), Vector3(0, 0.96, 0)],
			[0.5, 0.62, 0.66, 0.6, 0.47, 0.3, 0.14, 0.03], [c.darkened(0.3), c.darkened(0.22), c, c, c.lightened(0.12), c.lightened(0.2), c.lightened(0.28), c.lightened(0.3)], 24)
		s.lock(Vector3(0, 0.9, 0), Vector3(0.0, 1.08, 0.02), Vector3(0.12, 1.06, 0.04), 0.07, 0.06, c.lightened(0.25), c.lightened(0.4), 10, 0.2)
		for i: int in 5:      # 底部的黏液滴
			var a: float = i * 1.4 + 0.5
			s.ball(Vector3(cos(a) * 0.62, 0.04, sin(a) * 0.62), Vector3(0.15, 0.05, 0.13), c.darkened(0.12))
		for v: Array in [[-0.33, 0.62, 0.32, 0.07, 0.12], [-0.42, 0.42, 0.42, 0.035, 0.05]]:     # 高光
			s.ball(Vector3(v[0], v[1], v[2]), Vector3(v[3], v[4], 0.03), Color("#f4fff8"), Vector3(-30, -45, 12))
		for x: float in [-1.0, 1.0]:
			s.ball(Vector3(0.19 * x, 0.42, 0.565), Vector3(0.075, 0.105, 0.03), Color("#20302c"), Vector3(-8, 18 * x, 0))
			s.ball(Vector3(0.19 * x + 0.024, 0.462, 0.594), Vector3(0.026, 0.034, 0.012), Color.WHITE, Vector3(-8, 18 * x, 0))
			s.ball(Vector3(0.33 * x, 0.31, 0.545), Vector3(0.06, 0.032, 0.018), Color("#ff9a8a").lerp(c, 0.25), Vector3(0, 30 * x, 0))
		s.ball(Vector3(0, 0.31, 0.635), Vector3(0.07, 0.05, 0.022), Color("#5a2030"))
		s.ball(Vector3(0, 0.285, 0.645), Vector3(0.04, 0.022, 0.018), Color("#ff8a8a"))
		s.glow().ball(Vector3(0, 1.0, 0.0), Vector3.ZERO, c))


# ---- 四足獸：角狼、棘狼、霜角獸、雪山之主 ----
static func _wolf(e: Enemy, c: Color, eye: Color) -> void:
	var id: String = e.id
	var sc: float = float(e.data.get("scale", 1.0))
	e.model.scale = Vector3.ONE * sc
	var belly: Color = c.lightened(0.35)
	var dark: Color = c.darkened(0.32)
	var heavy: float = {"horner": 1.18, "beast": 1.22}.get(id, 1.0)
	_put(e, e.model, "body", func(s: Sculpt) -> void:
		var y: float = 0.8
		s.loft([Vector3(0, y + 0.02, -0.62), Vector3(0, y + 0.04, -0.5), Vector3(0, y, -0.25), Vector3(0, y - 0.01, 0.05), Vector3(0, y + 0.05, 0.32), Vector3(0, y + 0.14, 0.5)],
			[Vector2(0.1, 0.1), Vector2(0.19, 0.2) * heavy, Vector2(0.175, 0.19) * heavy, Vector2(0.22, 0.25) * heavy, Vector2(0.25, 0.29) * heavy, Vector2(0.17, 0.2)], c, 16)
		s.ball(Vector3(0, y - 0.13, 0.22), Vector3(0.2, 0.2, 0.3) * heavy, belly)
		for x: float in [-1.0, 1.0]:      # 肩與腿的肌肉
			s.ball(Vector3(0.17 * x * heavy, y - 0.02, 0.3), Vector3(0.12, 0.23, 0.17), c)
			s.ball(Vector3(0.14 * x * heavy, y - 0.03, -0.42), Vector3(0.12, 0.22, 0.2), c)
		s.loft([Vector3(0, y + 0.08, 0.36), Vector3(0, y + 0.2, 0.55), Vector3(0, y + 0.3, 0.68)], [Vector2(0.2, 0.23) * heavy, Vector2(0.17, 0.19), Vector2(0.14, 0.15)], c, 14)
		# 鬃毛
		var mane: Color = {"beast": Color("#ffffff"), "horner": Color("#8ea6bc"), "thornwolf": Color("#3f5230")}.get(id, dark)
		var ring: int = 11
		for r: int in 3:
			for i: int in ring:
				var a: float = PI * 1.5 * (i / (ring - 1.0) - 0.5) + PI / 2.0
				var d: Vector3 = Vector3(cos(a), sin(a), 0)
				var o: Vector3 = Vector3(0, y + 0.24 - r * 0.07, 0.6 - r * 0.14)
				var big: float = heavy * (1.0 + r * 0.12)
				s.lock(o + d * 0.12 * big, o + d * 0.25 * big + Vector3(0, 0, 0.03), o + d * 0.29 * big + Vector3(0, 0, -0.17), 0.07 * big, 0.035, mane, mane.lightened(0.16), 7, 0.3)
		for i: int in 6:
			var z: float = 0.12 - i * 0.13
			s.lock(Vector3(0, y + 0.2, z), Vector3(0, y + 0.33 - i * 0.01, z - 0.04), Vector3(0, y + 0.28 - i * 0.015, z - 0.17), 0.055, 0.045, mane, mane.lightened(0.12), 7, 0.3)
		if id == "thornwolf":
			for i: int in 12:
				var z: float = 0.35 - (i / 2) * 0.17
				var x: float = 0.1 if i % 2 == 0 else -0.1
				s.spike(Vector3(x, y + 0.15, z), Vector3(x * 2.6, y + 0.48, z - 0.12), 0.036, Color("#6b4a2c"), Color("#d8c48a"))
			for i: int in 5:
				s.ball(Vector3(0.2 * sin(i * 2.2), y + 0.14, 0.3 - i * 0.2), Vector3(0.07, 0.03, 0.09), Color("#7fae48"), Vector3(0, i * 40, 20 * sin(i * 2.2)))
		if id == "beast":
			for i: int in 7:
				s.crystal(Vector3(0.05 * sin(i * 3.0), y + 0.16, 0.3 - i * 0.14), Vector3(0.4 * sin(i * 2.4), 1.0, -0.5), 0.28 - 0.02 * i, 0.045, Color("#7cc0ea"), Color("#f4fcff")))
	# 頭
	var hd: Node3D = _node(e.model, Vector3(0, 1.12, 0.66))
	e.parts["head"] = hd
	_put(e, hd, "head", func(s: Sculpt) -> void:
		s.ball(Vector3(0, 0.05, 0.1), Vector3(0.175, 0.165, 0.19), c)
		s.loft([Vector3(0, 0.03, 0.18), Vector3(0, 0.0, 0.32), Vector3(0, -0.015, 0.44)], [Vector2(0.115, 0.1), Vector2(0.078, 0.07), Vector2(0.056, 0.05)], [c, c, c.lightened(0.1)], 12)
		s.ball(Vector3(0, 0.022, 0.475), Vector3(0.04, 0.03, 0.03), Color("#1f1a20"))
		for x: float in [-1.0, 1.0]:
			s.ball(Vector3(0.1 * x, -0.03, 0.2), Vector3(0.07, 0.085, 0.13), belly)
			s.lock(Vector3(0.14 * x, 0.03, 0.1), Vector3(0.24 * x, -0.02, 0.06), Vector3(0.22 * x, -0.15, 0.0), 0.06, 0.03, belly, c, 7, 0.2)
			# 眼睛：發光的吊眼
			s.ball(Vector3(0.097 * x, 0.088, 0.232), Vector3(0.05, 0.032, 0.03), Color("#1f1518"), Vector3(0, 28 * x, 24 * x))
			s.glow().ball(Vector3(0.1 * x, 0.086, 0.248), Vector3(0.034, 0.019, 0.022), eye, Vector3(0, 28 * x, 24 * x))
			# 耳
			s.lock(Vector3(0.11 * x, 0.15, 0.06), Vector3(0.17 * x, 0.27, 0.03), Vector3(0.16 * x, 0.36, -0.02), 0.062, 0.03, c, dark, 8, 0.1)
			s.lock(Vector3(0.112 * x, 0.16, 0.08), Vector3(0.166 * x, 0.25, 0.052), Vector3(0.16 * x, 0.315, 0.01), 0.036, 0.016, Color("#d99a94"), null, 7, 0.1)
			match id:
				"wolf": s.lock(Vector3(0.075 * x, 0.17, 0.15), Vector3(0.12 * x, 0.3, 0.26), Vector3(0.1 * x, 0.45, 0.2), 0.036, 0.036, Color("#8a7a68"), Color("#fff2d8"), 8, 0.05)
				"thornwolf": s.lock(Vector3(0.075 * x, 0.17, 0.15), Vector3(0.2 * x, 0.3, 0.2), Vector3(0.17 * x, 0.44, 0.04), 0.034, 0.034, Color("#6b4a2c"), Color("#d8c48a"), 8, 0.05)
				"horner":
					s.lock(Vector3(0.09 * x, 0.15, 0.14), Vector3(0.42 * x, 0.24, 0.12), Vector3(0.36 * x, 0.3, 0.55), 0.075, 0.075, Color("#5f86a8"), Color("#f0faff"), 10, 0.05)
					for i: int in 4:
						s.loft([Vector3((0.15 + i * 0.045) * x, 0.175 + i * 0.012, 0.14), Vector3((0.165 + i * 0.045) * x, 0.178 + i * 0.012, 0.142)], [0.078 - i * 0.006, 0.078 - i * 0.006], Color("#88aecb"), 10)
		if id == "wolf" or id == "thornwolf":
			s.lock(Vector3(0, 0.18, 0.18), Vector3(0, 0.24, 0.22), Vector3(0, 0.22, 0.02), 0.05, 0.03, dark, null, 7, 0.2)
		s.ball(Vector3(0, 0.05, 0.05), Vector3(0.05, 0.05, 0.05), c))
	if id == "beast":
		var horn: Node3D = _node(hd, Vector3.ZERO)
		e.parts["horn"] = horn
		_put(e, horn, "horn", func(s: Sculpt) -> void:
			s.crystal(Vector3(0, 0.17, 0.2), Vector3(0, 1.0, 0.5), 0.26, 0.05, Color("#66b2e6"), Color("#f6fdff"))
			for x: float in [-1.0, 1.0]:
				for i: int in 4:
					var b: Vector3 = Vector3(0.08 * x, 0.16, 0.1 - i * 0.05)
					s.crystal(b, Vector3(x * (0.5 + 0.3 * i), 1.2 - 0.15 * i, 0.25 - 0.35 * i), 0.46 - 0.05 * i, 0.048, Color("#66b2e6"), Color("#f6fdff")))
	var jaw: Node3D = _node(hd, Vector3(0, -0.05, 0.16))
	e.parts["jaw"] = jaw
	_put(e, jaw, "jaw", func(s: Sculpt) -> void:
		s.loft([Vector3(0, -0.02, 0), Vector3(0, -0.028, 0.14), Vector3(0, -0.015, 0.25)], [Vector2(0.08, 0.042), Vector2(0.056, 0.032), Vector2(0.036, 0.022)], belly.darkened(0.12), 10)
		s.ball(Vector3(0, 0.004, 0.13), Vector3(0.038, 0.012, 0.1), Color("#d8606a"))
		for x: float in [-1.0, 1.0]:
			s.spike(Vector3(0.034 * x, 0.0, 0.225), Vector3(0.036 * x, 0.062, 0.235), 0.013, Color("#fff8ea"))
			s.spike(Vector3(0.05 * x, 0.045, 0.24), Vector3(0.046 * x, -0.04, 0.262), 0.016, Color("#fff8ea")))
	# 尾巴
	var tl: Node3D = _node(e.model, Vector3(0, 0.88, -0.6))
	e.parts["tail"] = tl
	_put(e, tl, "tail", func(s: Sculpt) -> void:
		var big: float = 1.35 if id == "beast" else (0.6 if id == "horner" else 1.0)
		s.lock(Vector3(0, 0, 0), Vector3(0, 0.1, -0.42), Vector3(0, -0.16, -0.72) * Vector3(1, 1, big), 0.12 * big, 0.12 * big, c, belly, 12, 0.5)
		for i: int in 6:
			var a: float = TAU * i / 6.0
			var o: Vector3 = Vector3(cos(a), sin(a), 0) * 0.07 * big
			s.lock(Vector3(0, 0.03, -0.24) + o, Vector3(0, 0.06, -0.42) + o * 1.8, Vector3(0, -0.06, -0.62) + o * 1.4, 0.06 * big, 0.04, c.darkened(0.1), belly, 7, 0.3))
	for i: int in 4:
		var x: float = 1.0 if i % 2 == 0 else -1.0
		var front: bool = i < 2
		var leg: Node3D = _node(e.model, Vector3(0.155 * x * heavy, 0.7, 0.32 if front else -0.46))
		var shin: Node3D = _node(leg, Vector3(0, -0.32, 0.0 if front else -0.06))
		e.parts["leg%d" % i] = leg
		e.parts["shin%d" % i] = shin
		_put(e, leg, "leg%s" % front, func(s: Sculpt) -> void:
			s.loft([Vector3(0, 0.06, 0), Vector3(0, -0.12, 0.01 if front else 0.03), Vector3(0, -0.34, 0.0 if front else -0.06)], [0.105 * heavy, 0.09 * heavy, 0.058], c, 11))
		if id == "beast" and front:      # 前腳上的冰爪，可以打斷
			var ice: Node3D = _node(shin, Vector3.ZERO)
			e.parts["ice%d" % i] = ice
			_put(e, ice, "ice", func(s: Sculpt) -> void:
				for k: int in 5:
					var a: float = TAU * k / 5.0
					s.crystal(Vector3(cos(a) * 0.06, -0.24, sin(a) * 0.06), Vector3(cos(a) * 0.7, 0.9, sin(a) * 0.7 + 0.2), 0.2, 0.034, Color("#66b2e6"), Color("#f6fdff"))
				for k: float in [-1.0, 0.0, 1.0]:
					s.crystal(Vector3(0.04 * k, -0.33, 0.13), Vector3(0.25 * k, -0.1, 1.0), 0.15, 0.024, Color("#7cc0ea"), Color("#ffffff")))
		_put(e, shin, "shin%s" % front, func(s: Sculpt) -> void:
			s.loft([Vector3(0, 0.02, 0), Vector3(0, -0.15, 0.03 if not front else 0.0), Vector3(0, -0.32, 0.05 if not front else 0.01)], [0.06, 0.05, 0.052], [c, dark, dark], 10)
			s.ball(Vector3(0, -0.34, 0.07), Vector3(0.072, 0.045, 0.1), dark)
			for k: float in [-1.0, 0.0, 1.0]:
				s.spike(Vector3(0.036 * k, -0.345, 0.14), Vector3(0.04 * k, -0.375, 0.205), 0.016, Color("#efe4cc")))


# ---- 岩殼蟲 ----
static func _rock(e: Enemy, c: Color, eye: Color) -> void:
	var skin: Color = Color("#c98a62")
	_put(e, e.model, "body", func(s: Sculpt) -> void:
		s.ball(Vector3(0, 0.42, 0.05), Vector3(0.72, 0.3, 0.9), skin.darkened(0.15))
		for i: int in 5:      # 層層疊起的岩殼
			var q: float = i / 4.0
			var r: float = 0.86 - 0.17 * absf(q - 0.42) * 2.0
			s.rock(Vector3(0, 0.62 + 0.26 * sin(q * PI), 0.62 - i * 0.33), Vector3(r, 0.46 + 0.12 * sin(q * PI), 0.36), c.darkened(0.07 * (i % 2)), 20 + i, Vector3(-16 + i * 9, 0, 0), 9)
		for i: int in 8:      # 長在殼上的礦石
			var a: float = i * 2.4
			var p: Vector3 = Vector3(cos(a) * 0.46, 1.2 - 0.22 * absf(sin(a)), sin(a) * 0.6 - 0.08)
			var ore: bool = i % 3 != 0
			s.crystal(p, Vector3(cos(a) * 0.6, 1.0, sin(a) * 0.4), 0.34 + 0.1 * (i % 3), 0.095, Color("#b8683c") if ore else Color("#5f86c0"), Color("#ffc48a") if ore else Color("#d4e8ff"))
		s.ball(Vector3(0, 0.55, -0.92), Vector3(0.42, 0.32, 0.16), skin)      # 沒有殼的背後，是弱點
		s.ball(Vector3(0, 0.55, -1.0), Vector3(0.28, 0.2, 0.12), Color("#f0a07c"))
		for i: int in 3:
			s.loft([Vector3(-0.3, 0.42 + i * 0.12, -1.02), Vector3(0, 0.4 + i * 0.12, -1.09), Vector3(0.3, 0.42 + i * 0.12, -1.02)], [0.014, 0.018, 0.014], skin.darkened(0.3), 6))
	var hd: Node3D = _node(e.model, Vector3(0, 0.45, 0.92))
	e.parts["head"] = hd
	_put(e, hd, "head", func(s: Sculpt) -> void:
		s.ball(Vector3(0, 0, 0.08), Vector3(0.32, 0.24, 0.26), skin)
		s.rock(Vector3(0, 0.18, 0.05), Vector3(0.37, 0.17, 0.3), c.lightened(0.05), 31, Vector3(14, 0, 0), 8)
		for x: float in [-1.0, 1.0]:
			s.ball(Vector3(0.15 * x, 0.03, 0.3), Vector3(0.068, 0.06, 0.04), Color("#1f1518"), Vector3(0, 22 * x, 18 * x))
			s.glow().ball(Vector3(0.155 * x, 0.03, 0.322), Vector3(0.045, 0.036, 0.028), eye, Vector3(0, 22 * x, 18 * x))
			s.lock(Vector3(0.14 * x, -0.1, 0.26), Vector3(0.36 * x, -0.12, 0.42), Vector3(0.08 * x, -0.14, 0.6), 0.062, 0.05, Color("#5a4238"), Color("#e8d4b0"), 9, 0.1)
			s.loft([Vector3(0.12 * x, 0.28, 0.14), Vector3(0.24 * x, 0.46, 0.3), Vector3(0.34 * x, 0.42, 0.48)], [0.02, 0.014, 0.008], skin.darkened(0.3), 6)
			s.ball(Vector3(0.34 * x, 0.42, 0.48), Vector3(0.035, 0.035, 0.035), Color("#ffb45a")))
	for i: int in 6:
		var x: float = 1.0 if i % 2 == 0 else -1.0
		var leg: Node3D = _node(e.model, Vector3(0.6 * x, 0.42, 0.5 - (i / 2) * 0.48))
		e.parts["bug%d" % i] = leg
		_put(e, leg, "leg%d" % (i % 2), func(s: Sculpt) -> void:
			s.loft([Vector3(0, 0, 0), Vector3(0.3 * x, 0.1, 0), Vector3(0.46 * x, -0.12, 0), Vector3(0.52 * x, -0.42, 0)], [0.09, 0.08, 0.06, 0.012], [skin, skin, Color("#5a4238"), Color("#3a2a26")], 9)
			s.rock(Vector3(0.27 * x, 0.12, 0), Vector3(0.14, 0.09, 0.13), c, 40, Vector3.ZERO, 6))


# ---- 熔爐巨像 ----
static func _golem(e: Enemy, c: Color, eye: Color) -> void:
	var hot: Color = Color("#ff8a2a")
	var iron: Color = Color("#57525e")
	_put(e, e.model, "body", func(s: Sculpt) -> void:
		s.rock(Vector3(0, 2.75, -0.05), Vector3(1.55, 0.85, 0.95), c, 3, Vector3.ZERO, 10)
		s.rock(Vector3(0, 1.85, 0), Vector3(1.05, 0.72, 0.75), c.darkened(0.12), 4, Vector3.ZERO, 9)
		s.rock(Vector3(0, 1.25, 0), Vector3(0.95, 0.35, 0.65), c.darkened(0.2), 5, Vector3.ZERO, 8)
		for x: float in [-1.0, 1.0]:
			s.rock(Vector3(1.35 * x, 3.2, -0.05), Vector3(0.72, 0.58, 0.72), c.lightened(0.07), 8 + int(x), Vector3(0, 0, -12 * x), 8)
		# 爐口鐵框
		var ring: Array = []
		var rr: Array = []
		for i: int in 21:
			var a: float = TAU * i / 20.0
			ring.append(Vector3(cos(a) * 0.62, 2.42 + sin(a) * 0.62, 0.86))
			rr.append(0.1)
		s.loft(ring, rr, iron, 8, false, false)
		for i: int in 8:
			var a: float = TAU * i / 8.0
			s.ball(Vector3(cos(a) * 0.62, 2.42 + sin(a) * 0.62, 0.97), Vector3(0.05, 0.05, 0.04), iron.lightened(0.3))
		for x: float in [-0.28, 0.0, 0.28]:
			s.loft([Vector3(x, 1.88 + absf(x) * 0.3, 0.98), Vector3(x, 2.96 - absf(x) * 0.3, 0.98)], [0.04, 0.04], iron.darkened(0.2), 7)
		var g: Sculpt = s.glow()
		for v: Array in [[Vector3(-0.8, 3.1, 0.86), Vector3(-1.05, 2.8, 0.82), Vector3(-0.95, 2.5, 0.8)], [Vector3(0.85, 3.2, 0.84), Vector3(1.0, 2.9, 0.84), Vector3(1.15, 2.7, 0.74)], [Vector3(-0.4, 1.75, 0.76), Vector3(-0.2, 1.55, 0.76), Vector3(-0.3, 1.3, 0.66)], [Vector3(0.35, 1.7, 0.76), Vector3(0.55, 1.5, 0.7), Vector3(0.5, 1.25, 0.6)]]:
			g.loft(v, [0.02, 0.042, 0.012], hot, 6))
	var back: Node3D = _node(e.model, Vector3.ZERO)      # 背上的煙囪，可以打斷
	e.parts["back"] = back
	_put(e, back, "back", func(s: Sculpt) -> void:
		for x: float in [-1.0, 1.0]:
			s.loft([Vector3(0.75 * x, 3.3, -0.75), Vector3(0.95 * x, 4.3, -0.95)], [0.24, 0.19], iron, 10)
			s.loft([Vector3(0.94 * x, 4.22, -0.94), Vector3(0.96 * x, 4.36, -0.96)], [0.26, 0.26], iron.lightened(0.14), 10)
			s.glow().ball(Vector3(0.96 * x, 4.37, -0.96), Vector3(0.17, 0.03, 0.17), hot))
	# 爐心另用會變亮的材質
	e.core_mat = StandardMaterial3D.new()
	e.core_mat.albedo_color = Color("#4a1a0c")
	e.core_mat.emission_enabled = true
	e.core_mat.emission = Color("#ff7a24")
	var orb: Sculpt = Sculpt.new()
	orb.ball(Vector3.ZERO, Vector3(0.58, 0.58, 0.2), Color.WHITE)
	var o: MeshInstance3D = MeshInstance3D.new()
	o.mesh = orb.mesh()
	o.material_override = e.core_mat
	o.position = Vector3(0, 2.42, 0.78)
	e.model.add_child(o)
	var hd: Node3D = _node(e.model, Vector3(0, 3.55, 0.25))
	e.parts["head"] = hd
	_put(e, hd, "head", func(s: Sculpt) -> void:
		s.rock(Vector3(0, 0.18, 0), Vector3(0.52, 0.44, 0.5), c.lightened(0.05), 12, Vector3.ZERO, 8)
		s.rock(Vector3(0, -0.1, 0.16), Vector3(0.42, 0.2, 0.4), c.darkened(0.12), 13, Vector3.ZERO, 8)
		s.ball(Vector3(0, 0.17, 0.42), Vector3(0.34, 0.09, 0.1), Color("#1c1214"), Vector3.ZERO, 0.6)
		for x: float in [-1.0, 1.0]:
			s.glow().ball(Vector3(0.16 * x, 0.17, 0.5), Vector3(0.085, 0.045, 0.04), eye, Vector3(0, 0, 14 * x))
			s.rock(Vector3(0.24 * x, 0.33, 0.36), Vector3(0.24, 0.1, 0.16), c.darkened(0.18), 14, Vector3(0, 0, 18 * x), 7)
			s.spike(Vector3(0.38 * x, 0.42, 0), Vector3(0.62 * x, 0.92, -0.1), 0.13, c.darkened(0.2), c.lightened(0.2), 7))
	for x: int in [-1, 1]:
		_put(e, e.model, "leg%d" % x, func(s: Sculpt) -> void:
			s.rock(Vector3(0.62 * x, 0.78, 0), Vector3(0.42, 0.5, 0.46), c.darkened(0.16), 16, Vector3.ZERO, 8)
			s.rock(Vector3(0.68 * x, 0.24, 0.12), Vector3(0.52, 0.27, 0.62), c.darkened(0.08), 17, Vector3.ZERO, 8)
			s.glow().loft([Vector3(0.45 * x, 0.52, 0.42), Vector3(0.68 * x, 0.55, 0.46), Vector3(0.88 * x, 0.5, 0.38)], [0.012, 0.035, 0.012], hot, 6))
		var arm: Node3D = _node(e.model, Vector3(1.75 * x, 3.05, 0))
		e.parts["arm%d" % x] = arm
		_put(e, arm, "arm%d" % x, func(s: Sculpt) -> void:
			s.rock(Vector3(0.05 * x, -0.45, 0), Vector3(0.4, 0.55, 0.42), c.darkened(0.1), 18, Vector3.ZERO, 8)
			s.rock(Vector3(0.12 * x, -1.3, 0.1), Vector3(0.55, 0.6, 0.56), c, 19, Vector3.ZERO, 9)
			s.rock(Vector3(0.12 * x, -2.0, 0.2), Vector3(0.6, 0.45, 0.62), c.lightened(0.06), 21, Vector3.ZERO, 9)
			for i: int in 4:
				s.rock(Vector3(0.12 * x + (i - 1.5) * 0.26, -2.28, 0.55), Vector3(0.14, 0.2, 0.2), c.darkened(0.14), 23 + i, Vector3.ZERO, 6)
			s.loft([Vector3(0.12 * x, -0.93, 0.05), Vector3(0.12 * x, -1.07, 0.07)], [Vector2(0.52, 0.52), Vector2(0.55, 0.55)], iron, 12)
			s.glow().loft([Vector3(-0.2 * x, -1.7, 0.6), Vector3(0.12 * x, -1.62, 0.7), Vector3(0.45 * x, -1.72, 0.6)], [0.015, 0.045, 0.015], hot, 6))


# ---- 枯藤母樹 ----
static func _treant(e: Enemy, c: Color, eye: Color) -> void:
	var leaf: Color = Color("#7a8a3a")
	var vine: Color = Color("#5f7a34")
	_put(e, e.model, "body", func(s: Sculpt) -> void:
		s.loft([Vector3(0, 0, 0), Vector3(0, 0.35, 0), Vector3(0.05, 1.1, 0.02), Vector3(-0.04, 2.0, 0.05), Vector3(0.04, 2.9, 0.0), Vector3(0.0, 3.6, -0.08), Vector3(0, 4.0, -0.1)],
			[1.5, 1.2, 0.95, 0.98, 0.85, 0.68, 0.4], [c.darkened(0.25), c.darkened(0.1), c, c, c, c.lightened(0.06), c.lightened(0.1)], 18)
		for i: int in 14:      # 樹皮紋路
			var a: float = TAU * i / 14.0
			var path: Array = []
			var rad: Array = []
			for k: int in 8:
				var y: float = 0.1 + k * 0.5
				var r: float = [1.38, 1.05, 0.96, 0.97, 0.98, 0.9, 0.8, 0.68][k]
				var b: float = a + 0.16 * sin(k * 1.3 + i)
				path.append(Vector3(cos(b) * r, y, sin(b) * r))
				rad.append(0.075 - k * 0.006)
			s.loft(path, rad, c.darkened(0.16) if i % 2 == 0 else c.lightened(0.07), 6)
		for i: int in 9:      # 樹根
			var a: float = TAU * i / 9.0 + 0.2
			var d: Vector3 = Vector3(cos(a), 0, sin(a))
			s.lock(d * 0.9 + Vector3(0, 0.55, 0), d * 1.7 + Vector3(0, 0.45, 0), d * (2.2 + 0.3 * (i % 2)) + Vector3(0.3 * sin(i), 0.02, 0), 0.26, 0.24, c.darkened(0.1), c.darkened(0.3), 9, 0.15)
		# 臉：空洞的眼與裂開的嘴
		for x: float in [-1.0, 1.0]:
			s.ball(Vector3(0.36 * x, 2.42, 0.9), Vector3(0.25, 0.2, 0.14), Color("#1c1210"), Vector3(0, 20 * x, 22 * x))
			s.glow().ball(Vector3(0.37 * x, 2.4, 1.0), Vector3(0.12, 0.095, 0.07), eye, Vector3(0, 20 * x, 22 * x))
			s.lock(Vector3(0.06 * x, 2.52, 1.02), Vector3(0.4 * x, 2.74, 1.12), Vector3(0.74 * x, 2.86, 0.68), 0.11, 0.09, c.darkened(0.2), null, 8, 0.4)
		s.ball(Vector3(0, 1.62, 0.92), Vector3(0.44, 0.26, 0.14), Color("#1c1210"))
		for i: int in 6:
			var x: float = (i - 2.5) * 0.14
			s.spike(Vector3(x, 1.84 - absf(x) * 0.22, 1.03), Vector3(x * 0.9, 1.62, 1.08), 0.05, c.lightened(0.25))
			s.spike(Vector3(x, 1.4 + absf(x) * 0.22, 1.03), Vector3(x * 0.9, 1.58, 1.08), 0.045, c.lightened(0.25))
		s.lock(Vector3(0, 2.3, 0.95), Vector3(0, 2.1, 1.4), Vector3(0.03, 1.95, 1.42), 0.12, 0.12, c.lightened(0.05), c.darkened(0.1), 8, 0.4))
	var crown: Node3D = _node(e.model, Vector3.ZERO)
	e.parts["back"] = crown
	_put(e, crown, "crown", func(s: Sculpt) -> void:
		for i: int in 8:      # 枝幹與葉叢
			var a: float = TAU * i / 8.0 + 0.3
			var d: Vector3 = Vector3(cos(a), 0, sin(a))
			var tip: Vector3 = d * (1.7 + 0.3 * (i % 2)) + Vector3(0, 4.7 + 0.5 * (i % 3), -0.1)
			s.lock(d * 0.35 + Vector3(0, 3.5, -0.05), d * 1.1 + Vector3(0, 3.9, 0), tip, 0.2, 0.2, c, c.lightened(0.08), 8, 0.1)
			s.lock(d * 1.0 + Vector3(0, 4.05, 0), d * 1.5 + Vector3(0, 4.0, 0), d * 2.1 + Vector3(0.3 * sin(i * 2.0), 4.4, 0.2 * cos(i)), 0.09, 0.09, c, null, 7, 0.1)
			if i % 3 != 1:
				for q: int in 6:
					var a2: float = q * 1.26 + i
					var o2: Vector3 = Vector3(cos(a2) * 0.42, 0.06, sin(a2) * 0.42) if q < 5 else Vector3(0, 0.3, 0)
					s.ball(tip + o2, Vector3(0.42, 0.34, 0.42), leaf.darkened(0.3), Vector3.ZERO, 1.0, 10, leaf.lightened(0.12 + 0.04 * (i % 3)))
			# 垂下的藤蔓
			var h: Vector3 = d * 1.45 + Vector3(0, 4.2, 0)
			s.loft([h, h + Vector3(0.05, -0.8, 0.05), h + Vector3(-0.06, -1.6, 0) + d * 0.1, h + Vector3(0.04, -2.3 - 0.4 * (i % 2), 0) + d * 0.1], [0.05, 0.045, 0.04, 0.012], vine, 7)
			for k: int in 3:
				s.ball(h + Vector3(0.07 * (1 - 2 * (k % 2)), -0.6 - k * 0.6, 0.03), Vector3(0.12, 0.03, 0.07), vine.lightened(0.18), Vector3(0, i * 50, 25 * (1 - 2 * (k % 2)))))
	for x: int in [-1, 1]:
		var arm: Node3D = _node(e.model, Vector3(0.95 * x, 2.7, 0.15))
		e.parts["arm%d" % x] = arm
		_put(e, arm, "arm%d" % x, func(s: Sculpt) -> void:
			s.lock(Vector3.ZERO, Vector3(1.0 * x, 0.1, 0.1), Vector3(1.2 * x, -1.3, 0.5), 0.26, 0.24, c, c.darkened(0.1), 10, 0.75)
			for i: int in 4:
				var o: Vector3 = Vector3(1.17 * x, -1.12, 0.45)
				s.lock(o, o + Vector3((i - 1.5) * 0.2, -0.3, 0.25), o + Vector3((i - 1.5) * 0.26, -0.72, 0.12), 0.075, 0.07, c.darkened(0.12), c.lightened(0.2), 7, 0.1)
			s.loft([Vector3(0.55 * x, 0.12, 0.2), Vector3(0.75 * x, -0.2, 0.32), Vector3(1.0 * x, -0.35, 0.0), Vector3(1.12 * x, -0.75, 0.45)], [0.05, 0.05, 0.05, 0.03], vine, 7))


# ---- 人形頭目身上可以打斷的裝甲 ----
static func plates(e: Enemy, king: bool) -> void:
	var h: Humanoid = e.human
	var c: Color = Color("#4a4256") if king else Color("#403a4c")
	var trim: Color = Color("#d0a050")
	for side: Array in [["plate_l", h.arm_l], ["plate_r", h.arm_r]]:
		var arm: Node3D = side[1]
		var x: float = signf(arm.position.x)
		var n: Node3D = _node(arm, Vector3.ZERO)
		e.parts["plate_l" if x > 0.0 else "plate_r"] = n      # 面向 +Z 時，+X 是自己的左手
		_put(e, n, "plate%d" % int(x), func(s: Sculpt) -> void:
			s.kind = Sculpt.METAL
			s.ball(Vector3(0.05 * x, 0.03, 0), Vector3(0.15, 0.11, 0.15), c, Vector3(0, 0, -18 * x))
			s.ball(Vector3(0.08 * x, -0.04, 0), Vector3(0.13, 0.08, 0.14), c.lightened(0.1), Vector3(0, 0, -24 * x))
			s.loft([Vector3(0.02 * x, 0.075, 0.12), Vector3(0.14 * x, 0.06, 0.0), Vector3(0.02 * x, 0.075, -0.12)], [0.014, 0.018, 0.014], trim, 7)
			for i: int in 3:
				s.spike(Vector3(0.09 * x, 0.09, 0.07 - i * 0.07), Vector3(0.21 * x, 0.25 + 0.03 * (i % 2), 0.09 - i * 0.09), 0.03, c.darkened(0.2), trim, 7))
	var b: Node3D = _node(h.torso, Vector3.ZERO)
	e.parts["plate_b"] = b
	_put(e, b, "plateb", func(s: Sculpt) -> void:
		s.kind = Sculpt.METAL
		s.ball(Vector3(0, 0.26, -0.2), Vector3(0.17, 0.2, 0.08), c)
		s.loft([Vector3(0, 0.44, -0.25), Vector3(0, 0.27, -0.295), Vector3(0, 0.08, -0.25)], [0.018, 0.026, 0.016], trim, 7)
		for x: float in [-1.0, 1.0]:
			s.spike(Vector3(0.09 * x, 0.36, -0.26), Vector3(0.24 * x, 0.6, -0.42), 0.036, c.darkened(0.2), trim, 7)
		if king:
			s.glow().ball(Vector3(0, 0.27, -0.28), Vector3(0.075, 0.09, 0.03), Color("#ff7a2c")))
	if king:
		var k: Node3D = _node(h.head, Vector3.ZERO)
		e.parts["crown"] = k
		_put(e, k, "ironcrown", func(s: Sculpt) -> void:
			s.kind = Sculpt.METAL
			for i: int in 9:
				var a: float = TAU * i / 9.0 + PI / 2.0
				var d: Vector3 = Vector3(cos(a), 0, sin(a))
				s.spike(d * 0.205 + Vector3(0, 0.36, 0), d * 0.27 + Vector3(0, 0.62 if i == 0 else 0.5 + 0.05 * (i % 2), 0), 0.036, trim.darkened(0.25), trim.lightened(0.2), 7))
