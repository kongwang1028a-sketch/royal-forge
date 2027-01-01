class_name Scenery
extends RefCounted
## 日式卡通佈景：樹、石頭、房屋、店內擺設。每種只產生幾個版本，重複使用後再合併成一個網格。

const WOOD: Color = Color("#8a5d3c")
const WOOD_D: Color = Color("#5b3b28")
const STONE: Color = Color("#9a928a")
const IRON: Color = Color("#565b69")

static var _cache: Dictionary = {}


static func _shape(key: String, make: Callable) -> ArrayMesh:
	if not _cache.has(key):
		var s: Sculpt = Sculpt.new()
		make.call(s)
		_cache[key] = s.mesh()
	return _cache[key]


static func _place(p: Node3D, m: Mesh, pos: Vector3, yaw: float = 0.0, sc: Vector3 = Vector3.ONE, shadow: bool = true) -> MeshInstance3D:
	var i: MeshInstance3D = MeshInstance3D.new()
	i.mesh = m
	i.position = pos
	i.rotation.y = yaw
	i.scale = sc
	if not shadow:
		i.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	p.add_child(i)
	return i


## 一次做好的大型擺設
## 只出現一次的佈景。scope 是「哪個場景、什麼狀態」，同一狀態再進來就直接用上次的，不必重捏
static var scope: String = ""
static var count: int = 0
static var _kept: Dictionary = {}

static func _once(p: Node3D, make: Callable, pos: Vector3 = Vector3.ZERO) -> MeshInstance3D:
	count += 1
	var key: String = "%s#%d" % [scope, count]
	var m: Mesh = _kept.get(key)
	if m == null:
		var s: Sculpt = Sculpt.new()
		make.call(s)
		m = s.mesh()
		if scope != "":
			_kept[key] = m
	var i: MeshInstance3D = MeshInstance3D.new()
	i.mesh = m
	i.position = pos
	p.add_child(i)
	return i


# ---- 自然 ----
## 樹幹直接放進場景，回傳樹冠（擋住主角時可以隱藏）
static func tree(p: Node3D, pos: Vector3, s: float, kind: String) -> Node3D:
	var v: int = absi(int(pos.x * 7.0 + pos.z * 13.0)) % 3
	var yaw: float = pos.x * 3.1
	_place(p, _shape("trunk_%s_%d" % [kind, v], _trunk.bind(kind, v)), pos, yaw, Vector3.ONE * s)
	Kit.blob(p, 1.15 * s, pos)
	if Plus.on("green") and kind != "dead":
		var c: MeshInstance3D = _place(p, Foliage.crown(kind, v), pos, yaw, Vector3.ONE * s, false)
		# 影子用實心的簡單樹冠算，比一片片葉子省很多
		_place(c, _shape("crown_%s_%d" % [kind, v], _crown.bind(kind, v)), Vector3.ZERO).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY
		return c
	return _place(p, _shape("crown_%s_%d" % [kind, v], _crown.bind(kind, v)), pos, yaw, Vector3.ONE * s)


static func _trunk(s: Sculpt, kind: String, v: int) -> void:
	var c: Color = {"oak": Color("#80583c"), "pine": Color("#6b4731"), "snowpine": Color("#6e5344"), "swamp": Color("#5a4b38"), "dead": Color("#574a44")}[kind]
	var lean: float = (v - 1) * 0.12
	match kind:
		"dead":
			s.loft([Vector3(0, -0.1, 0), Vector3(0, 0.25, 0), Vector3(lean, 1.1, 0.05), Vector3(-lean, 1.9, 0)], [0.32, 0.2, 0.15, 0.1], [c.darkened(0.2), c, c, c.lightened(0.05)], 8)
			for i: int in 4:
				var a: float = i * 1.57 + v
				var d: Vector3 = Vector3(cos(a), 0, sin(a))
				s.lock(d * 0.15 + Vector3(0, 0.3, 0), d * 0.45 + Vector3(0, 0.2, 0), d * 0.62, 0.09, 0.08, c, c.darkened(0.2), 6, 0.2)
		"swamp":
			s.loft([Vector3(0, -0.1, 0), Vector3(0, 0.3, 0), Vector3(lean, 0.9, 0), Vector3(0, 1.7, 0)], [0.42, 0.28, 0.2, 0.18], [c.darkened(0.2), c, c, c], 9)
			for i: int in 4:
				var a: float = i * 1.57 + v
				var d: Vector3 = Vector3(cos(a), 0, sin(a))
				s.lock(d * 0.2 + Vector3(0, 0.45, 0), d * 0.6 + Vector3(0, 0.35, 0), d * 0.85 + Vector3(0, -0.05, 0), 0.13, 0.11, c, c.darkened(0.25), 5, 0.2)
			for i: int in 3:      # 樹幹上的層菇
				s.ball(Vector3(0.2, 0.5 + i * 0.22, 0.12 - i * 0.1), Vector3(0.15 - i * 0.02, 0.035, 0.14), Color("#c9a05c"), Vector3.ZERO, 1.0, 8)
		_:
			s.loft([Vector3(0, -0.1, 0), Vector3(0, 0.12, 0), Vector3(lean * 0.5, 0.5, 0), Vector3(0, 1.4, 0)], [0.3, 0.2, 0.15, 0.13], [c.darkened(0.2), c.darkened(0.08), c, c], 8)


static func _crown(s: Sculpt, kind: String, v: int) -> void:
	var rng: RandomNumberGenerator = RandomNumberGenerator.new()
	rng.seed = v * 17 + kind.length()
	match kind:
		"pine", "snowpine":
			var snow: bool = kind == "snowpine"
			var g: Color = Color("#4f7f78") if snow else Color("#3f7a52")
			for t: int in 4:
				var y: float = 0.65 + t * 0.6
				var r: float = 1.08 - t * 0.24
				var n: int = 16
				var rows: Array = [PackedVector3Array(), PackedVector3Array(), PackedVector3Array(), PackedVector3Array(), PackedVector3Array()]
				for k: int in n:
					var a: float = TAU * k / n + t * 0.4
					var z: float = 1.0 if k % 2 == 0 else 0.78      # 鋸齒狀的枝葉邊緣
					var d: Vector3 = Vector3(cos(a), 0, sin(a))
					rows[0].append(Vector3(0, y + 1.02 - t * 0.05, 0))
					rows[1].append(d * r * 0.4 + Vector3(0, y + 0.55, 0))
					rows[2].append(d * r * 0.72 * lerpf(1.0, z, 0.5) + Vector3(0, y + 0.25, 0))
					rows[3].append(d * r * z + Vector3(0, y - 0.08 * z, 0))
					rows[4].append(d * r * 0.25 + Vector3(0, y + 0.12, 0))
				var top: Color = Color("#f4f9fd") if snow else g.lightened(0.16)
				s.grid(rows, [top, top, Color("#e2eef6") if snow else g.lightened(0.05), g, g.darkened(0.3)])
		"dead":
			var c: Color = Color("#574a44")
			for i: int in 5:
				var a: float = i * 2.4 + v
				var d: Vector3 = Vector3(cos(a), 0, sin(a))
				var y: float = 1.0 + i * 0.2
				var tip: Vector3 = d * (0.85 - i * 0.05) + Vector3(0, y + 0.95, 0)
				s.lock(Vector3(0, y, 0), d * 0.55 + Vector3(0, y + 0.1, 0), tip, 0.09, 0.09, c, c.lightened(0.08), 6, 0.1)
				s.lock(d * 0.45 + Vector3(0, y + 0.3, 0), d * 0.8 + Vector3(0.1, y + 0.3, 0.1), d * 1.0 + Vector3(0.15, y + 0.6, 0.1), 0.045, 0.045, c, null, 5, 0.1)
		"swamp":
			var g: Color = Color("#5d7a40")
			for i: int in 6:
				var a: float = i * 1.257 + v
				var o: Vector3 = Vector3(cos(a) * 0.72, 1.75 + rng.randf_range(-0.1, 0.15), sin(a) * 0.72) if i < 5 else Vector3(0, 2.2, 0)
				s.ball(o, Vector3(0.68, 0.46, 0.68) * rng.randf_range(0.9, 1.1), g.darkened(0.3), Vector3.ZERO, 1.0, 10, g.lightened(0.1 + 0.05 * (i % 2)))
			for i: int in 5:      # 垂藤
				var a: float = i * 1.26 + 0.3
				var o: Vector3 = Vector3(cos(a) * 1.1, 1.65, sin(a) * 1.1)
				s.lock(o, o + Vector3(0.05, -0.4, 0), o + Vector3(-0.04, -0.75 - 0.2 * (i % 2), 0), 0.05, 0.04, g.darkened(0.12), g.lightened(0.1), 4, 0.4)
		_:
			var g: Color = [Color("#6aa350"), Color("#7cae52"), Color("#5c9a58")][v]
			for i: int in 8:
				var a: float = i * 1.257 + v * 0.5
				var o: Vector3 = Vector3(cos(a) * 0.62, 1.75 + rng.randf_range(-0.12, 0.12), sin(a) * 0.62)
				if i >= 5:
					o = Vector3(cos(a * 1.7) * 0.32, 2.3 + rng.randf_range(0, 0.2), sin(a * 1.7) * 0.32)
				var r: float = rng.randf_range(0.56, 0.7)
				s.ball(o, Vector3(r, r * 0.88, r), g.darkened(0.3), Vector3(0, i * 40, 0), 1.0, 11, g.lightened(0.2))

static func rock(p: Node3D, pos: Vector3, s: float, c: Color) -> Node3D:
	var v: int = absi(int(pos.x * 11.0 + pos.z * 5.0)) % 4
	var m: Mesh = _shape("rock%d_%s" % [v, c.to_html()], func(q: Sculpt) -> void:
		var base: Color = c.lightened(0.08)
		q.rock(Vector3(0, 0.3, 0), Vector3(0.6, 0.52, 0.54), base, 100 + v, Vector3(0, v * 50, 6 - v * 4), 8)
		q.rock(Vector3(0.52, 0.13, 0.22), Vector3(0.32, 0.27, 0.3), base.darkened(0.08), 110 + v, Vector3.ZERO, 7)
		if v % 2 == 0:
			q.rock(Vector3(-0.45, 0.1, 0.34), Vector3(0.22, 0.19, 0.2), base.darkened(0.04), 120 + v, Vector3.ZERO, 6)
		q.cap(c.lightened(0.38), 0.6))
	Kit.blob(p, 0.72 * s, pos + Vector3(0.08 * s, 0, 0.05 * s))
	return _place(p, m, pos, pos.x * 0.7 + pos.z, Vector3.ONE * s)


## 地面的不規則色塊
static func patch(p: Node3D, pos: Vector3, size: Vector2, c: Color, yaw: float) -> void:
	var v: int = absi(int(pos.x * 10.0)) % 3
	_place(p, _shape("patch%d_%s" % [v, c.to_html()], func(q: Sculpt) -> void:
		var pts: Array = [Vector3.ZERO]
		for i: int in 25:
			var a: float = TAU * i / 24.0
			var r: float = 1.0 + 0.13 * sin(a * 3.0 + v * 2.0) + 0.07 * sin(a * 5.0 + v)
			pts.append(Vector3(cos(a) * r, 0, sin(a) * r))
		q.poly(pts, Vector3.UP, [c])), pos, yaw, Vector3(size.x, 1, size.y), false)


## 草叢、花、小菇、碎石
static func tuft(p: Node3D, pos: Vector3, kind: String, c: Color, v: int) -> void:
	if Plus.on("green") and kind in ["grass", "flower"]:
		_place(p, Foliage.tuft(kind, c, v), pos, v * 1.3, Vector3.ONE * 1.35, false)
		return
	_place(p, _shape("tuft_%s_%d_%s" % [kind, v % 4, c.to_html()], func(q: Sculpt) -> void:
		var rng: RandomNumberGenerator = RandomNumberGenerator.new()
		rng.seed = v % 4 + 3
		if kind == "pebble":
			for i: int in 3:
				q.rock(Vector3(rng.randf_range(-0.25, 0.25), 0.03, rng.randf_range(-0.25, 0.25)), Vector3(0.1, 0.07, 0.09) * rng.randf_range(0.7, 1.4), c, i, Vector3.ZERO, 5)
			return
		for i: int in 7:
			var a: float = i * 0.9 + rng.randf()
			var o: Vector3 = Vector3(cos(a), 0, sin(a)) * rng.randf_range(0.02, 0.16)
			var side: Vector3 = Vector3(-sin(a * 2.0), 0, cos(a * 2.0)) * 0.035
			var tip: Vector3 = o * 2.3 + Vector3(0, rng.randf_range(0.22, 0.42), 0)
			q.poly([o - side, o + side, tip], Vector3(0, 1, 0.3).normalized(), [c.darkened(0.1), c.darkened(0.1), c.lightened(0.25)])
		if kind == "flower":
			for i: int in 3:
				var o: Vector3 = Vector3(rng.randf_range(-0.2, 0.2), rng.randf_range(0.28, 0.4), rng.randf_range(-0.2, 0.2))
				var f: Color = [Color("#fff6e0"), Color("#ffd35c"), Color("#f59ab0"), Color("#a9b4ff")][v % 4]
				q.ball(o, Vector3(0.075, 0.03, 0.075), f, Vector3(20, 0, 0), 1.0, 6)
				q.ball(o + Vector3(0, 0.025, 0.01), Vector3(0.03, 0.02, 0.03), Color("#e8a030"), Vector3.ZERO, 1.0, 5)
		elif kind == "shroom":
			for i: int in 2:
				var o: Vector3 = Vector3(-0.1 + i * 0.22, 0, 0.05 * i)
				var h: float = 0.2 - i * 0.07
				q.loft([o, o + Vector3(0, h, 0)], [0.035, 0.03], Color("#efe0c4"), 6)
				q.ball(o + Vector3(0, h, 0), Vector3(0.12 - i * 0.03, 0.075, 0.12 - i * 0.03), Color("#c9543c") if v % 2 == 0 else Color("#b08ad0"), Vector3.ZERO, 1.0, 8)), pos, v * 1.3, Vector3.ONE * 1.25, false)


static func campfire(p: Node3D, pos: Vector3) -> void:
	_place(p, _shape("campfire", func(q: Sculpt) -> void:
		for i: int in 8:
			var a: float = TAU * i / 8.0
			q.rock(Vector3(cos(a) * 0.48, 0.06, sin(a) * 0.48), Vector3(0.14, 0.12, 0.13), STONE, 60 + i, Vector3.ZERO, 6)
		for i: int in 4:
			var d: Vector3 = Vector3(cos(i * 1.57 + 0.4), 0, sin(i * 1.57 + 0.4))
			q.loft([d * 0.42 + Vector3(0, 0.08, 0), d * -0.1 + Vector3(0, 0.36, 0)], [0.07, 0.06], WOOD_D.lightened(0.1), 7)
			q.ball(d * 0.42 + Vector3(0, 0.08, 0), Vector3(0.05, 0.05, 0.05), Color("#d8a872"), Vector3.ZERO, 1.0, 6)), pos)
	_place(p, _shape("flame", func(q: Sculpt) -> void:
		var g: Sculpt = q.glow()
		for i: int in 5:
			var a: float = i * 1.257
			var d: Vector3 = Vector3(cos(a), 0, sin(a))
			g.lock(d * 0.1 + Vector3(0, 0.12, 0), d * 0.3 + Vector3(0, 0.45, 0), d * 0.06 + Vector3(0, 0.75 + 0.1 * (i % 2), 0), 0.13, 0.11, Color("#ff7a26"), Color("#ffb347"), 7, 0.25)
		g.lock(Vector3(0, 0.1, 0.05), Vector3(0.06, 0.5, 0.1), Vector3(0, 1.0, 0.02), 0.17, 0.15, Color("#ffb03c"), Color("#ffe07a"), 8, 0.25)
		g.lock(Vector3(0, 0.12, 0.16), Vector3(0, 0.3, 0.24), Vector3(0, 0.56, 0.14), 0.1, 0.08, Color("#fff0a8"), null, 7, 0.25)), pos, 0.0, Vector3.ONE, false)


static func tent(p: Node3D, pos: Vector3) -> void:
	_once(p, func(q: Sculpt) -> void:
		var c: Color = Color("#c79a66")
		var rows: Array = []
		var cols: Array = []
		for i: int in 7:      # 微微下垂的帳篷布
			var z: float = -1.25 + i * 0.42
			var sag: float = 0.12 * sin(PI * i / 6.0)
			rows.append(PackedVector3Array([Vector3(-1.45, 0, z), Vector3(-0.72, 0.8 - sag, z), Vector3(0, 1.78 - sag, z), Vector3(0.72, 0.8 - sag, z), Vector3(1.45, 0, z), Vector3(0, 0.02, z)]))
			cols.append(c if i % 2 == 0 else Color("#e2c08e"))
		q.grid(rows, cols)
		for z: float in [-1.27, 1.29]:
			q.poly([Vector3(-1.42, 0, z), Vector3(1.42, 0, z), Vector3(0, 1.75, z)], Vector3(0, 0, signf(z)), [c.darkened(0.1)])
			q.loft([Vector3(-1.2, -0.05, z), Vector3(0.12, 1.95, z)], [0.045, 0.04], WOOD_D, 7)
			q.loft([Vector3(1.2, -0.05, z), Vector3(-0.12, 1.95, z)], [0.045, 0.04], WOOD_D, 7)
		q.poly([Vector3(-0.42, 0, 1.31), Vector3(0.42, 0, 1.31), Vector3(0, 1.15, 1.31)], Vector3.BACK, [Color("#3a261d")])
		q.lock(Vector3(0.02, 1.15, 1.33), Vector3(0.5, 0.7, 1.45), Vector3(0.72, 0.02, 1.36), 0.05, 0.16, Color("#e2c08e"), c, 7, 0.8)
		q.ball(Vector3(-1.1, 0.16, 1.7), Vector3(0.2, 0.18, 0.34), Color("#7a8f5a"), Vector3(0, 30, 0), 0.7, 10), pos)


# ---- 小物 ----
static func barrel(p: Node3D, pos: Vector3, sc: float = 1.0, fill: Variant = null) -> void:
	_place(p, _shape("barrel" + str(fill), func(q: Sculpt) -> void:
		q.loft([Vector3(0, 0, 0), Vector3(0, 0.45, 0), Vector3(0, 0.9, 0)], [0.27, 0.35, 0.28], WOOD, 14)
		for y: float in [0.14, 0.72]:
			q.loft([Vector3(0, y, 0), Vector3(0, y + 0.08, 0)], [0.335, 0.345] if y < 0.5 else [0.345, 0.325], IRON, 14)
		q.loft([Vector3(0, 0.88, 0), Vector3(0, 0.92, 0)], [0.24, 0.23], WOOD.lightened(0.18) if fill == null else fill, 14)), pos, pos.x, Vector3.ONE * sc)


static func crate(p: Node3D, pos: Vector3, sc: float = 1.0, yaw: float = 0.0) -> void:
	_place(p, _shape("crate", func(q: Sculpt) -> void:
		q.rbox(Vector3(0, 0.3, 0), Vector3(0.54, 0.54, 0.54), WOOD.lightened(0.1))
		for x: float in [-0.27, 0.27]:
			for z: float in [-0.27, 0.27]:
				q.rbox(Vector3(x, 0.3, z), Vector3(0.09, 0.62, 0.09), WOOD_D, Vector3.ZERO, 0.02)
			for y: float in [0.04, 0.57]:
				q.rbox(Vector3(x, y, 0), Vector3(0.08, 0.08, 0.5), WOOD_D, Vector3.ZERO, 0.02)
				q.rbox(Vector3(0, y, x), Vector3(0.5, 0.08, 0.08), WOOD_D, Vector3.ZERO, 0.02)
		q.rbox(Vector3(0, 0.3, 0.28), Vector3(0.66, 0.07, 0.04), WOOD_D, Vector3(0, 0, 45), 0.02)), pos, yaw, Vector3.ONE * sc)


static func pot(p: Node3D, pos: Vector3, flower: Color) -> void:
	_place(p, _shape("pot" + flower.to_html(), func(q: Sculpt) -> void:
		q.loft([Vector3(0, 0, 0), Vector3(0, 0.26, 0), Vector3(0, 0.27, 0), Vector3(0, 0.33, 0)], [0.14, 0.2, 0.23, 0.23], Color("#c06a45"), 10)
		for i: int in 6:
			var a: float = i * 1.05
			var o: Vector3 = Vector3(cos(a) * 0.13, 0.42 + 0.06 * (i % 2), sin(a) * 0.13)
			q.ball(o, Vector3(0.13, 0.11, 0.13), Color("#6a9c4c"), Vector3.ZERO, 1.0, 7)
			q.ball(o + Vector3(cos(a) * 0.05, 0.1, sin(a) * 0.05 + 0.03), Vector3(0.06, 0.05, 0.06), flower, Vector3.ZERO, 1.0, 6)), pos)


static func sign_post(p: Node3D, pos: Vector3) -> void:
	_once(p, func(q: Sculpt) -> void:
		q.loft([Vector3(0, -0.05, 0), Vector3(0.02, 1.45, 0)], [0.075, 0.06], WOOD_D, 8)
		q.rbox(Vector3(0, 1.15, 0.09), Vector3(1.15, 0.3, 0.09), WOOD.lightened(0.12), Vector3(0, 0, 3))
		q.rbox(Vector3(0.05, 0.84, 0.08), Vector3(0.95, 0.26, 0.09), WOOD, Vector3(0, 0, -3))
		for i: int in 3:
			q.rbox(Vector3(-0.1 + i * 0.05, 1.21 - i * 0.07, 0.145), Vector3(0.7 - i * 0.16, 0.025, 0.02), WOOD_D, Vector3(0, 0, 3), 0.005)
		q.rock(Vector3(0.1, 0.02, 0.1), Vector3(0.18, 0.1, 0.15), STONE, 5), pos)


static func notice_board(p: Node3D, pos: Vector3) -> void:
	_once(p, func(q: Sculpt) -> void:
		for x: float in [-0.95, 0.95]:
			q.loft([Vector3(x, -0.05, 0), Vector3(x, 1.95, 0)], [0.085, 0.07], WOOD_D, 8)
		q.rbox(Vector3(0, 1.2, 0), Vector3(1.85, 1.05, 0.08), WOOD.lightened(0.08))
		q.rbox(Vector3(0, 1.98, 0.02), Vector3(2.3, 0.12, 0.42), WOOD_D, Vector3(8, 0, 0))
		for a: Array in [[-0.58, 1.32, -4, "#efe0c0"], [0.02, 1.2, 3, "#e8d4ac"], [0.6, 1.35, -2, "#f2e8d0"], [0.52, 0.93, 5, "#e4cfa4"], [-0.5, 0.88, 2, "#eadbb8"]]:
			q.rbox(Vector3(a[0], a[1], 0.055), Vector3(0.42, 0.36 if a[1] > 1.0 else 0.26, 0.015), Color(a[3]), Vector3(0, 0, a[2]), 0.004)
			q.ball(Vector3(a[0], a[1] + 0.13, 0.07), Vector3(0.025, 0.025, 0.02), Color("#b8402c"))
			for k: int in 2:
				q.rbox(Vector3(a[0], a[1] + 0.03 - k * 0.07, 0.066), Vector3(0.28, 0.018, 0.006), WOOD_D, Vector3(0, 0, a[2]), 0.002), pos)


static func lamp(p: Node3D, pos: Vector3) -> void:
	_place(p, _shape("lamp", func(q: Sculpt) -> void:
		var c: Color = Color("#4a4654")
		q.loft([Vector3(0, 0, 0), Vector3(0, 0.12, 0), Vector3(0, 0.2, 0), Vector3(0, 2.4, 0)], [0.2, 0.17, 0.08, 0.05], c, 9)
		q.loft([Vector3(0, 2.4, 0), Vector3(0, 2.46, 0)], [0.17, 0.2], c, 8)
		q.loft([Vector3(0, 2.86, 0), Vector3(0, 2.92, 0), Vector3(0, 3.1, 0)], [0.25, 0.22, 0.03], c, 8)
		for i: int in 4:
			var a: float = i * 1.57 + 0.78
			q.loft([Vector3(cos(a) * 0.15, 2.44, sin(a) * 0.15), Vector3(cos(a) * 0.18, 2.88, sin(a) * 0.18)], [0.018, 0.018], c, 5)
		q.glow().ball(Vector3(0, 2.66, 0), Vector3(0.13, 0.17, 0.13), Color("#ffd58a"), Vector3.ZERO, 1.0, 9)), pos)


# ---- 房屋 ----
static func house(p: Node3D, pos: Vector3, w: float, d: float, h: float, wall: Color, roof: Color, sign_: String = "") -> void:
	var beam: Color = Color("#6a4630")
	var f: float = d / 2.0
	var door_x: float = -w * 0.25
	var wins: Array = [w * 0.25 + 0.3, w * 0.25 - 0.95] if w > 5.5 else [w * 0.25]
	_once(p, func(q: Sculpt) -> void:
		q.rbox(Vector3(0, h / 2.0, 0), Vector3(w, h, d), wall.darkened(0.04))
		# 石砌牆腳
		var x: float = -w / 2.0
		var k: int = 0
		while x < w / 2.0 - 0.1:
			var l: float = minf(0.5 + 0.18 * (k % 3), w / 2.0 - x)
			if absf(x + l / 2.0 - door_x) > 0.75:
				q.rbox(Vector3(x + l / 2.0, 0.2, f + 0.03), Vector3(l - 0.03, 0.42 + 0.06 * (k % 2), 0.16), STONE.darkened(0.08 * (k % 3)), Vector3.ZERO, 0.06)
			x += l
			k += 1
		for s: float in [-1.0, 1.0]:
			q.rbox(Vector3(s * w / 2.0, 0.2, 0), Vector3(0.14, 0.42, d), STONE.darkened(0.06))
			q.rbox(Vector3(s * (w / 2.0 - 0.06), h / 2.0, f + 0.02), Vector3(0.22, h, 0.16), beam)
			q.rbox(Vector3(s * w * 0.32, h - 0.55, f + 0.02), Vector3(0.12, 0.95, 0.1), beam, Vector3(0, 0, -38 * s))
		q.rbox(Vector3(0, h / 2.0, f + 0.02), Vector3(0.18, h, 0.14), beam)
		q.rbox(Vector3(0, h - 0.1, f + 0.04), Vector3(w + 0.1, 0.2, 0.18), beam)
		# 門：拱形門框、門板、門把、石階
		q.rbox(Vector3(door_x, 0.06, f + 0.3), Vector3(1.4, 0.14, 0.6), STONE.lightened(0.1))
		q.rbox(Vector3(door_x, 0.92, f + 0.05), Vector3(1.0, 1.65, 0.12), Color("#7d4d30"))
		q.ball(Vector3(door_x, 1.7, f + 0.05), Vector3(0.5, 0.34, 0.06), Color("#7d4d30"), Vector3.ZERO, 1.0, 14)
		for i: int in 3:
			q.rbox(Vector3(door_x - 0.25 + i * 0.25, 1.0, f + 0.115), Vector3(0.025, 1.6, 0.02), Color("#4e2e1e"), Vector3.ZERO, 0.004)
		var arc: Array = [Vector3(door_x - 0.56, 0.1, f + 0.1)]
		for i: int in 9:
			var a: float = PI - PI * i / 8.0
			arc.append(Vector3(door_x + cos(a) * 0.56, 1.68 + sin(a) * 0.42, f + 0.1))
		arc.append(Vector3(door_x + 0.56, 0.1, f + 0.1))
		var rr: Array = []
		rr.resize(arc.size())
		rr.fill(0.075)
		q.loft(arc, rr, beam.lightened(0.08), 6)
		q.ball(Vector3(door_x + 0.32, 0.95, f + 0.15), Vector3(0.05, 0.05, 0.05), Color("#e0b050"), Vector3.ZERO, 1.0, 7)
		# 窗框與花台
		for wx: float in wins:
			for v: Array in [[0, 0.46, 1.06, 0.1], [0, -0.46, 1.06, 0.1], [-0.48, 0, 0.1, 0.95], [0.48, 0, 0.1, 0.95], [0, 0, 0.05, 0.9], [0, 0, 0.95, 0.05]]:
				q.rbox(Vector3(wx + v[0], 1.55 + v[1], f + 0.1), Vector3(v[2], v[3], 0.09), beam.lightened(0.1), Vector3.ZERO, 0.02)
			q.rbox(Vector3(wx, 0.95, f + 0.2), Vector3(1.0, 0.2, 0.28), WOOD)
			for i: int in 6:
				var o: Vector3 = Vector3(wx - 0.4 + i * 0.16, 1.08 + 0.03 * (i % 2), f + 0.22)
				q.ball(o, Vector3(0.11, 0.09, 0.1), Color("#6a9c4c"), Vector3.ZERO, 1.0, 6)
				q.ball(o + Vector3(0, 0.07, 0.05), Vector3(0.05, 0.045, 0.05), [Color("#f08a8a"), Color("#ffd86a"), Color("#fff2e0")][i % 3], Vector3.ZERO, 1.0, 5)
		# 屋頂：前坡鋪弧形瓦片，後坡一整片
		var top: Vector3 = Vector3(0, h + h * 0.62, 0)
		var z1: float = f + 0.55
		var y1: float = h - 0.22
		var hw: float = w / 2.0 + 0.38
		var slope: Vector3 = Vector3(0, y1 - top.y, z1)
		var n: Vector3 = Vector3(0, z1, top.y - y1).normalized()
		q.poly([Vector3(-hw, top.y, 0), Vector3(hw, top.y, 0), Vector3(hw, y1, -z1), Vector3(-hw, y1, -z1)], Vector3(0, z1, y1 - top.y).normalized(), [roof.darkened(0.12)])
		for s: float in [-1.0, 1.0]:      # 山牆與封簷板
			q.poly([Vector3(s * w / 2.0, h - 0.05, -f), Vector3(s * w / 2.0, h - 0.05, f), Vector3(s * w / 2.0, top.y - 0.1, 0)], Vector3(s, 0, 0), [wall.darkened(0.05)])
			for t: float in [-1.0, 1.0]:
				q.loft([Vector3(s * hw, top.y + 0.06, 0), Vector3(s * hw, y1, t * z1)], [Vector2(0.07, 0.13), Vector2(0.07, 0.13)], beam, 6)
		var rows: int = 6
		var tiles: int = int(hw * 2.0 / 0.55)
		var tw: float = hw * 2.0 / tiles
		for r: int in rows:
			var a: Vector3 = top + slope * (float(r) / rows)
			var b: Vector3 = top + slope * (float(r + 1) / rows + 0.035)
			var lift: Vector3 = n * 0.07
			for i: int in tiles:
				var x0: float = -hw + tw * i + (tw * 0.5 if r % 2 == 1 else 0.0)
				var x1: float = minf(x0 + tw, hw)
				var c: Color = roof.lightened(0.1 + 0.06 * ((i * 7 + r * 5) % 3) - 0.03)
				var hem: Array = []
				for j: int in 5:
					var u: float = j / 4.0
					hem.append(b + lift + Vector3(lerpf(x0, x1, u), 0, 0) + slope.normalized() * (0.1 * sin(u * PI)))
				if x1 - x0 > 0.05:
					q.poly([a + Vector3(x0, 0, 0), a + Vector3(x1, 0, 0), hem[4], hem[3], hem[2], hem[1], hem[0]], n, [c, c, c.lightened(0.06)])
					for j: int in 4:
						q.poly([hem[j], hem[j + 1], hem[j + 1] - lift, hem[j] - lift], Vector3(0, -0.3, 1), [roof.darkened(0.35)])
		q.loft([top + Vector3(-hw - 0.08, 0.05, 0), top + Vector3(hw + 0.08, 0.05, 0)], [0.13, 0.13], roof.darkened(0.12), 8)
		# 煙囪
		var cx: float = w * 0.28
		q.rbox(Vector3(cx, top.y - 0.1, -0.7), Vector3(0.62, 1.7, 0.62), Color("#a0705a"))
		q.rbox(Vector3(cx, top.y + 0.75, -0.7), Vector3(0.78, 0.16, 0.78), STONE)
		for i: int in 5:
			q.rbox(Vector3(cx - 0.15 + 0.28 * (i % 2), top.y - 0.3 + i * 0.2, -0.38), Vector3(0.24, 0.12, 0.05), Color("#bd8a6e"), Vector3.ZERO, 0.02)
		if sign_ != "":      # 吊掛招牌
			q.loft([Vector3(door_x + 0.8, 2.5, f), Vector3(door_x + 0.8, 2.5, f + 0.75)], [0.035, 0.03], IRON, 6)
			q.rbox(Vector3(door_x + 0.8, 2.17, f + 0.48), Vector3(0.08, 0.46, 0.5), WOOD.lightened(0.15))
			q.rbox(Vector3(door_x + 0.8, 2.17, f + 0.48), Vector3(0.11, 0.3, 0.32), roof.lightened(0.1)), pos)
	for wx: float in wins:
		Kit.add(p, Kit.box(0.92, 0.9, 0.06), Kit.mat(Color("#ffcf7d"), 0.9, 0.0, 0.7), pos + Vector3(wx, 1.55, f + 0.05), Vector3.ZERO, false)
	if sign_ != "":
		Kit.label(p, sign_, pos + Vector3(door_x, 2.55, f + 0.35), 42, Color("#ffe6bd"))


static func fountain(p: Node3D, pos: Vector3) -> void:
	_once(p, func(q: Sculpt) -> void:
		var c: Color = Color("#a59c92")
		q.loft([Vector3(0, 0, 0), Vector3(0, 0.1, 0), Vector3(0, 0.45, 0), Vector3(0, 0.5, 0), Vector3(0, 0.58, 0)], [1.95, 1.9, 1.72, 1.84, 1.82], [c.darkened(0.15), c.darkened(0.06), c, c.lightened(0.08), c.lightened(0.12)], 24)
		q.loft([Vector3(0, 0.5, 0), Vector3(0, 0.6, 0)], [1.5, 1.54], Color("#6fb8dc"), 24)
		for i: int in 5:      # 水紋
			q.ball(Vector3(cos(i * 1.3) * 0.95, 0.605, sin(i * 1.3) * 0.95), Vector3(0.24, 0.012, 0.07), Color("#c8ecf8"), Vector3(0, i * 70, 0), 1.0, 8)
		q.loft([Vector3(0, 0.55, 0), Vector3(0, 0.75, 0), Vector3(0, 1.2, 0), Vector3(0, 1.45, 0)], [0.36, 0.2, 0.16, 0.26], c, 12)
		q.loft([Vector3(0, 1.4, 0), Vector3(0, 1.55, 0), Vector3(0, 1.68, 0)], [0.25, 0.62, 0.76], c.lightened(0.05), 18)
		q.loft([Vector3(0, 1.66, 0), Vector3(0, 1.71, 0)], [0.6, 0.62], Color("#8fd0ea"), 16)
		q.lock(Vector3(0, 1.65, 0), Vector3(0, 2.1, 0), Vector3(0, 2.35, 0), 0.1, 0.1, Color("#bfe8f6"), Color.WHITE, 8, 0.2)
		for i: int in 6:      # 水柱落下
			var d: Vector3 = Vector3(cos(i * 1.047), 0, sin(i * 1.047))
			q.lock(d * 0.7 + Vector3(0, 1.66, 0), d * 1.05 + Vector3(0, 1.6, 0), d * 1.08 + Vector3(0, 0.6, 0), 0.05, 0.035, Color("#a8dcf0"), Color("#e8f8ff"), 6, 0.9), pos)


static func stall(p: Node3D, pos: Vector3) -> void:
	_once(p, func(q: Sculpt) -> void:
		for i: int in 6:
			q.rbox(Vector3(-1.25 + i * 0.5, 0.42, 0.52), Vector3(0.48, 0.84, 0.08), WOOD.darkened(0.06 * (i % 2)), Vector3.ZERO, 0.02)
		q.rbox(Vector3(0, 0.42, 0), Vector3(2.9, 0.8, 0.95), WOOD_D)
		q.rbox(Vector3(0, 0.88, 0), Vector3(3.15, 0.1, 1.2), WOOD.lightened(0.14))
		for x: float in [-1.45, 1.45]:
			for z: float in [-0.7, 0.8]:
				q.loft([Vector3(x, 0, z), Vector3(x, 2.35 if z > 0 else 2.7, z)], [0.06, 0.05], WOOD_D, 7)
		for i: int in 7:      # 條紋遮雨棚，前緣是半圓花邊
			var c: Color = Color("#d95f4a") if i % 2 == 0 else Color("#fbf0da")
			var x0: float = -1.7 + i * 0.486
			var mid: float = x0 + 0.243
			q.loft([Vector3(mid, 2.74, -0.85), Vector3(mid, 2.62, 0.1), Vector3(mid, 2.32, 1.02)], [Vector2(0.245, 0.03), Vector2(0.245, 0.03), Vector2(0.245, 0.03)], c, 8)
			q.ball(Vector3(mid, 2.26, 1.03), Vector3(0.24, 0.18, 0.03), c, Vector3.ZERO, 1.0, 10)
		for i: int in 5:      # 商品籃
			var o: Vector3 = Vector3(-1.15 + i * 0.57, 0.94, 0.1)
			q.loft([o, o + Vector3(0, 0.16, 0)], [0.19, 0.25], Color("#b98a54"), 10)
			var g: Color = [Color("#5a5a66"), Color("#d0855a"), Color("#8cb858"), Color("#ecb84e"), Color("#a882c0")][i]
			for k: int in 6:
				q.ball(o + Vector3(cos(k * 1.25) * 0.12, 0.19 + 0.06 * (k % 2), sin(k * 1.25) * 0.12), Vector3(0.09, 0.08, 0.09), g.lightened(0.08 * (k % 2)), Vector3.ZERO, 1.0, 7), pos)


static func city_wall(p: Node3D, pos: Vector3) -> void:
	_once(p, func(q: Sculpt) -> void:
		var c: Color = Color("#a29a90")
		for s: float in [-1.0, 1.0]:
			q.rbox(Vector3(0.4, 2.5, s * 8.5), Vector3(1.4, 5.0, 12.0), c)
			for i: int in 8:
				q.rbox(Vector3(0.4, 5.25, s * (3.6 + i * 1.5)), Vector3(1.5, 0.6, 0.8), c.lightened(0.08))
			for r: int in 7:      # 牆面石塊
				for i: int in 8:
					if (r * 3 + i * 5) % 4 != 0:
						q.rbox(Vector3(-0.31, 0.4 + r * 0.66, s * (3.7 + i * 1.4 + 0.35 * (r % 2))), Vector3(0.12, 0.52, 1.15), c.lightened(0.05 - 0.05 * ((r + i) % 3)), Vector3.ZERO, 0.05)
			q.loft([Vector3(0.3, 0, s * 2.75), Vector3(0.3, 0.3, s * 2.75), Vector3(0.3, 6.0, s * 2.75), Vector3(0.3, 6.25, s * 2.75), Vector3(0.3, 6.6, s * 2.75)], [1.05, 0.95, 0.88, 1.08, 1.05], c.lightened(0.06), 12)
			q.loft([Vector3(0.3, 6.6, s * 2.75), Vector3(0.3, 8.1, s * 2.75)], [1.2, 0.03], Color("#5a6a94"), 12)
			q.lock(Vector3(-0.42, 4.7, s * 2.75), Vector3(-0.8, 4.0, s * 2.75), Vector3(-0.62, 2.9, s * 2.75), 0.05, 0.34, Color("#c04a44"), null, 8, 0.75)
		q.rbox(Vector3(0.3, 4.9, 0), Vector3(1.4, 1.5, 4.2), c)
		for i: int in 3:
			q.rbox(Vector3(0.3, 5.9, -1.3 + i * 1.3), Vector3(1.5, 0.55, 0.7), c.lightened(0.08))
		var arc: Array = []
		var rr: Array = []
		for i: int in 11:
			var a: float = PI * i / 10.0
			arc.append(Vector3(-0.42, 3.0 + sin(a) * 1.15, cos(a) * 1.85))
			rr.append(0.17)
		q.loft(arc, rr, c.darkened(0.14), 7), pos)


# ---- 店內 ----
static func shop(p: Node3D, half: Vector2, wall: Color, burning: bool) -> void:
	var back: float = -half.y
	_once(p, func(q: Sculpt) -> void:      # 牆、柱、地板
		for i: int in 18:
			var z: float = back + 0.25 + i * 0.5
			var x: float = -half.x
			var k: int = i
			while x < half.x - 0.05:
				var l: float = minf(2.2 + 0.7 * (k % 3), half.x - x)
				q.rbox(Vector3(x + l / 2.0, -0.05, z), Vector3(l - 0.03, 0.1, 0.47), Color("#a06f48").darkened(0.07 * ((k * 5 + i * 3) % 4)), Vector3.ZERO, 0.025)
				x += l
				k += 1
		q.rbox(Vector3(0, 1.7, back - 0.1), Vector3(half.x * 2 + 0.6, 3.4, 0.3), wall.lightened(0.2))
		for i: int in int(half.x * 2.0 / 0.5):
			q.rbox(Vector3(-half.x + 0.25 + i * 0.5, 0.5, back + 0.07), Vector3(0.47, 1.0, 0.08), WOOD.darkened(0.07 * (i % 3)), Vector3.ZERO, 0.025)
		q.rbox(Vector3(0, 1.03, back + 0.1), Vector3(half.x * 2, 0.1, 0.14), WOOD_D)
		q.rbox(Vector3(0, 3.3, back + 0.08), Vector3(half.x * 2 + 0.5, 0.26, 0.26), WOOD_D)
		for s: float in [-1.0, 1.0]:
			q.rbox(Vector3(s * (half.x + 0.1), 1.6, 0), Vector3(0.3, 3.2, half.y * 2), wall.lightened(0.08))
			q.rbox(Vector3(s * (half.x - 0.06), 0.5, 0), Vector3(0.08, 1.0, half.y * 2), WOOD.darkened(0.1))
			for z: float in [-1.4, 2.0]:
				q.rbox(Vector3(s * (half.x - 0.06), 1.6, z), Vector3(0.2, 3.2, 0.24), WOOD_D)
		for x: float in [-7.0, -3.9, 4.6, 7.0]:
			q.rbox(Vector3(x, 1.65, back + 0.12), Vector3(0.28, 3.3, 0.26), WOOD_D)
			if absf(x) < 6.0:
				for s: float in [-1.0, 1.0]:
					q.rbox(Vector3(x + s * 0.32, 2.95, back + 0.12), Vector3(0.12, 0.85, 0.14), WOOD_D, Vector3(0, 0, -45 * s))
		# 門口地毯
		q.rbox(Vector3(0, 0.02, half.y - 0.75), Vector3(2.0, 0.05, 1.2), Color("#b84c40"))
		q.rbox(Vector3(0, 0.035, half.y - 0.75), Vector3(1.7, 0.05, 0.9), Color("#e8c070"))
		q.rbox(Vector3(0, 0.05, half.y - 0.75), Vector3(1.55, 0.05, 0.75), Color("#b84c40"))
		# 層架：罐子與書
		q.rbox(Vector3(-5.9, 2.0, back + 0.25), Vector3(1.7, 0.08, 0.36), WOOD_D)
		for i: int in 7:
			q.rbox(Vector3(-6.55 + i * 0.14, 2.21, back + 0.24), Vector3(0.11, 0.34 + 0.05 * (i % 3), 0.24), [Color("#a8483c"), Color("#4c6c94"), Color("#6a8a4c"), Color("#c89a48")][i % 4], Vector3.ZERO, 0.02)
		q.loft([Vector3(-5.35, 2.04, back + 0.25), Vector3(-5.35, 2.2, back + 0.25), Vector3(-5.35, 2.35, back + 0.25)], [0.1, 0.14, 0.08], Color("#6fa0a8"), 9))
	_once(p, func(q: Sculpt) -> void:      # 床與書桌
		q.rbox(Vector3(-6.0, 0.24, -3.2), Vector3(1.55, 0.32, 2.3), WOOD)
		q.rbox(Vector3(-6.0, 0.55, -4.32), Vector3(1.6, 1.0, 0.12), WOOD.lightened(0.08))
		q.rbox(Vector3(-6.0, 0.36, -2.08), Vector3(1.6, 0.6, 0.1), WOOD.lightened(0.08))
		q.ball(Vector3(-6.0, 0.48, -3.2), Vector3(0.72, 0.17, 1.05), Color("#f6ecd8"), Vector3.ZERO, 0.35, 14)
		q.ball(Vector3(-6.0, 0.55, -2.85), Vector3(0.77, 0.16, 0.76), Color("#6f94c4"), Vector3.ZERO, 0.35, 14)
		q.ball(Vector3(-6.0, 0.62, -3.55), Vector3(0.76, 0.09, 0.12), Color("#a8c4e4"), Vector3.ZERO, 0.5, 12)
		q.ball(Vector3(-6.0, 0.67, -3.95), Vector3(0.48, 0.14, 0.24), Color("#fff8ea"), Vector3.ZERO, 0.5, 12)
		q.rbox(Vector3(-6.2, 0.78, 1.6), Vector3(1.5, 0.1, 0.9), WOOD.lightened(0.1))
		for x: float in [-6.8, -5.6]:
			q.rbox(Vector3(x, 0.38, 1.6), Vector3(0.12, 0.76, 0.76), WOOD_D)
		q.poly([Vector3(-6.4, 0.84, 1.4), Vector3(-5.95, 0.84, 1.45), Vector3(-6.0, 0.84, 1.85), Vector3(-6.45, 0.84, 1.8)], Vector3.UP, [Color("#f6e6c0")])
		for i: int in 3:
			q.rbox(Vector3(-6.72, 0.87 + i * 0.075, 1.7), Vector3(0.34, 0.07, 0.44), [Color("#a8483c"), Color("#4c6c94"), Color("#c89a48")][i], Vector3(0, i * 12, 0), 0.02)
		q.loft([Vector3(-5.7, 0.83, 1.4), Vector3(-5.7, 0.92, 1.4)], [0.08, 0.05], Color("#3c4060"), 8)
		q.lock(Vector3(-5.7, 0.9, 1.4), Vector3(-5.66, 1.1, 1.4), Vector3(-5.5, 1.28, 1.38), 0.012, 0.05, Color("#fff8ea"), null, 6, 0.7))
	_once(p, func(q: Sculpt) -> void:      # 爐灶、冶煉爐、鍛造爐
		q.rbox(Vector3(-2.6, 0.42, -4.0), Vector3(1.5, 0.84, 0.95), Color("#a49890"))
		for i: int in 8:
			q.rbox(Vector3(-3.2 + (i % 4) * 0.4, 0.22 + 0.34 * (i / 4), -3.51), Vector3(0.36, 0.28, 0.06), Color("#b4a89e").darkened(0.08 * (i % 3)), Vector3.ZERO, 0.04)
		q.rbox(Vector3(-2.6, 0.88, -4.0), Vector3(1.6, 0.1, 1.05), Color("#7f7772"))
		q.loft([Vector3(-2.6, 0.93, -4.0), Vector3(-2.6, 1.02, -4.0), Vector3(-2.6, 1.2, -4.0), Vector3(-2.6, 1.3, -4.0), Vector3(-2.6, 1.33, -4.0)], [0.24, 0.36, 0.38, 0.32, 0.35], IRON.darkened(0.15), 14)
		q.loft([Vector3(-2.6, 1.3, -4.0), Vector3(-2.6, 1.34, -4.0)], [0.27, 0.28], Color("#d8a35c"), 12)
		q.loft([Vector3(-2.5, 1.32, -4.0), Vector3(-2.2, 1.75, -3.9)], [0.025, 0.02], WOOD, 6)
		# 冶煉爐
		var br: Color = Color("#b0664c")
		q.loft([Vector3(0.4, 0, -4.2), Vector3(0.4, 0.2, -4.2), Vector3(0.4, 1.1, -4.2), Vector3(0.4, 1.9, -4.2), Vector3(0.4, 2.3, -4.2), Vector3(0.4, 2.4, -4.2)], [1.05, 1.0, 0.92, 0.68, 0.6, 0.66], [br.darkened(0.25), br.darkened(0.1), br, br, br.lightened(0.05), STONE], 16)
		for r: int in 6:
			for i: int in 7:
				var a: float = PI * (0.08 + 0.84 * (i + 0.5 * (r % 2)) / 7.0)
				var y: float = 0.3 + r * 0.3
				var rad: float = lerpf(1.0, 0.68, clampf((y - 0.2) / 1.7, 0, 1)) + 0.0
				if absf(a - PI / 2.0) > 0.42 or y > 1.2:
					q.rbox(Vector3(0.4 + cos(a) * rad, y, -4.2 + sin(a) * rad), Vector3(0.32, 0.2, 0.09), br.lightened(0.1 - 0.07 * ((r + i * 2) % 3)), Vector3(-8, 90 - rad_to_deg(a), 0), 0.04)
		var arc: Array = []
		var rr: Array = []
		for i: int in 9:
			var a: float = PI * i / 8.0
			arc.append(Vector3(0.4 + cos(a) * 0.38, 0.4 + sin(a) * 0.42, -3.2))
			rr.append(0.1)
		q.loft(arc, rr, STONE.darkened(0.1), 7)
		q.ball(Vector3(0.4, 0.42, -3.24), Vector3(0.34, 0.38, 0.07), Color("#ff9a3c") if burning else Color("#2c1a18"), Vector3.ZERO, 1.0, 12)
		if burning:
			q.glow().ball(Vector3(0.4, 0.38, -3.19), Vector3(0.26, 0.28, 0.05), Color("#ff9a3c"), Vector3.ZERO, 1.0, 10)
		# 鍛造爐
		q.rbox(Vector3(3.3, 0.42, -4.0), Vector3(2.2, 0.84, 1.3), Color("#8a5545"))
		for r: int in 3:
			for i: int in 6:
				q.rbox(Vector3(2.4 + i * 0.37 + 0.1 * (r % 2) - 0.05, 0.16 + r * 0.28, -3.35), Vector3(0.33, 0.23, 0.08), Color("#a86a55").darkened(0.08 * ((r + i) % 3)), Vector3.ZERO, 0.04)
		for v: Array in [[3.3, -3.42, 2.3, 0.2], [2.25, -4.0, 0.2, 1.2], [4.35, -4.0, 0.2, 1.2]]:
			q.rbox(Vector3(v[0], 0.93, v[1]), Vector3(v[2], 0.2, v[3]), STONE.darkened(0.1))
		q.loft([Vector3(3.3, 1.95, -4.15), Vector3(3.3, 2.1, -4.15), Vector3(3.3, 3.4, -4.25)], [Vector2(1.15, 0.62), Vector2(1.12, 0.6), Vector2(0.38, 0.3)], Color("#5a5262"), 4)
		q.rbox(Vector3(3.3, 1.98, -4.12), Vector3(1.75, 0.13, 1.0), Color("#b58a4c"))
		for i: int in 14:
			q.rock(Vector3(2.6 + (i % 7) * 0.23, 0.95, -4.15 + 0.32 * (i / 7)), Vector3(0.12, 0.09, 0.12), Color("#3a2826"), i, Vector3.ZERO, 5)
		# 鐵砧
		q.loft([Vector3(2.6, 0, -2.0), Vector3(2.6, 0.42, -2.0), Vector3(2.6, 0.46, -2.0)], [0.42, 0.36, 0.33], WOOD.darkened(0.1), 12)
		q.loft([Vector3(2.6, 0.13, -2.0), Vector3(2.6, 0.2, -2.0)], [0.415, 0.41], IRON, 12))
	anvil(p, Vector3(2.6, 0.46, -2.0), 0.72)
	_once(p, func(q: Sculpt) -> void:      # 櫃檯與陳列架
		for i: int in 7:
			q.rbox(Vector3(2.0 + i * 0.465, 0.5, 1.2), Vector3(0.44, 0.96, 0.08), WOOD.darkened(0.07 * (i % 2)), Vector3.ZERO, 0.025)
		q.rbox(Vector3(3.4, 0.5, 0.88), Vector3(3.2, 0.96, 0.6), WOOD_D)
		q.rbox(Vector3(3.4, 1.03, 0.9), Vector3(3.5, 0.12, 0.98), WOOD.lightened(0.2))
		q.loft([Vector3(2.3, 1.09, 0.9), Vector3(2.3, 1.13, 0.9)], [0.17, 0.15], Color("#d8a94c"), 12)      # 錢幣與天平
		for i: int in 5:
			q.loft([Vector3(2.25 + 0.05 * (i % 3), 1.13 + i * 0.03, 0.9), Vector3(2.25 + 0.05 * (i % 3), 1.16 + i * 0.03, 0.9)], [0.07, 0.07], Color("#ffd86a"), 9)
		q.loft([Vector3(4.6, 1.09, 0.9), Vector3(4.6, 1.5, 0.9)], [0.05, 0.02], Color("#c9984a"), 7)
		q.rbox(Vector3(4.6, 1.48, 0.9), Vector3(0.6, 0.04, 0.04), Color("#c9984a"), Vector3(0, 0, 6), 0.01)
		for s: float in [-1.0, 1.0]:
			q.loft([Vector3(4.6 + s * 0.28, 1.26 + s * 0.03, 0.9), Vector3(4.6 + s * 0.28, 1.3 + s * 0.03, 0.9)], [0.06, 0.13], Color("#e8c070"), 9)
		q.rbox(Vector3(6.9, 1.15, 1.8), Vector3(0.12, 2.3, 2.7), WOOD_D)
		for z: float in [0.5, 3.1]:
			q.rbox(Vector3(6.8, 1.15, z), Vector3(0.32, 2.35, 0.12), WOOD.lightened(0.05))
		q.rbox(Vector3(6.8, 2.33, 1.8), Vector3(0.42, 0.12, 2.9), WOOD.lightened(0.15))
		for i: int in 4:
			q.rbox(Vector3(6.72, 0.42 + i * 0.45, 1.8), Vector3(0.1, 0.05, 2.5), WOOD.lightened(0.1), Vector3.ZERO, 0.015))
	barrel(p, Vector3(1.75, 0, -4.1), 0.85, Color("#4a8aa8"))
	crate(p, Vector3(-4.4, 0, -4.15), 0.9, 0.2)
	crate(p, Vector3(-4.4, 0.56, -4.15), 0.7, 0.5)
	pot(p, Vector3(5.1, 1.09, 0.95), Color("#f08a9a"))
	_place(p, _shape("coal_glow", func(q: Sculpt) -> void:
		for i: int in 18:
			q.glow().rock(Vector3(-0.72 + (i % 6) * 0.28, 0.02 * (i % 2), -0.3 + 0.28 * (i / 6)), Vector3(0.14, 0.09, 0.14), [Color("#ff7a24"), Color("#ffab3c"), Color("#e8501c")][i % 3], i, Vector3.ZERO, 5)), Vector3(3.3, 0.96, -3.95), 0.0, Vector3.ONE, false)


static func anvil(p: Node3D, pos: Vector3, sc: float) -> void:
	_place(p, _shape("anvil", func(q: Sculpt) -> void:
		var c: Color = Color("#6a7082")
		q.rbox(Vector3(0, 0.07, 0), Vector3(0.75, 0.14, 0.46), c.darkened(0.1))
		q.loft([Vector3(0, 0.12, 0), Vector3(0, 0.22, 0), Vector3(0, 0.34, 0)], [Vector2(0.3, 0.2), Vector2(0.18, 0.13), Vector2(0.3, 0.18)], c.darkened(0.05), 10)
		q.rbox(Vector3(0.05, 0.42, 0), Vector3(0.95, 0.2, 0.4), c)
		q.rbox(Vector3(0.05, 0.515, 0), Vector3(0.9, 0.03, 0.37), c.lightened(0.25), Vector3.ZERO, 0.01)
		q.lock(Vector3(-0.38, 0.42, 0), Vector3(-0.7, 0.44, 0), Vector3(-0.95, 0.5, 0), 0.17, 0.1, c, c.lightened(0.15), 10, 0.1)), pos, 0.0, Vector3.ONE * sc)
