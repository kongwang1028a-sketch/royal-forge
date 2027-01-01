class_name Foliage
extends RefCounted
## 動漫風的花草樹木：一片片有葉叢貼圖的卡片，合併後整個場景只多一兩次繪製。

static var _mat: ShaderMaterial
static var _cache: Dictionary = {}


static func mat() -> ShaderMaterial:
	if _mat == null:
		_mat = ShaderMaterial.new()
		_mat.shader = load("res://world/foliage.gdshader")
		_mat.set_shader_parameter("tex", load("res://assets/nature/leaves.png"))
	return _mat


static func ground(base: Color, path: Color, road: bool, mottle: float = 1.0) -> ShaderMaterial:
	var m: ShaderMaterial = ShaderMaterial.new()
	m.shader = load("res://world/ground.gdshader")
	m.set_shader_parameter("tex", load("res://assets/nature/ground.png"))
	m.set_shader_parameter("base", base)
	m.set_shader_parameter("path", path)
	m.set_shader_parameter("road", 1.0 if road else 0.0)
	m.set_shader_parameter("mottle", mottle)
	return m


class Cards:
	var v: PackedVector3Array = PackedVector3Array()
	var n: PackedVector3Array = PackedVector3Array()
	var c: PackedColorArray = PackedColorArray()
	var u: PackedVector2Array = PackedVector2Array()
	var u2: PackedVector2Array = PackedVector2Array()
	var i: PackedInt32Array = PackedInt32Array()

	## at 是中心，x、y 是半寬與半高的方向
	func card(cell: int, at: Vector3, x: Vector3, y: Vector3, nb: Vector3, nt: Vector3, cb: Color, ct: Color, wb: float, wt: float) -> void:
		var b: int = v.size()
		v.append_array([at - x - y, at + x - y, at + x + y, at - x + y])
		n.append_array([nb, nb, nt, nt])
		c.append_array([cb, cb, ct, ct])
		var l: float = cell * 0.25 + 0.004
		var r: float = cell * 0.25 + 0.246
		u.append_array([Vector2(l, 0.985), Vector2(r, 0.985), Vector2(r, 0.015), Vector2(l, 0.015)])
		u2.append_array([Vector2(wb, 0), Vector2(wb, 0), Vector2(wt, 0), Vector2(wt, 0)])
		i.append_array([b, b + 1, b + 2, b, b + 2, b + 3])

	func mesh() -> ArrayMesh:
		var a: Array = []
		a.resize(Mesh.ARRAY_MAX)
		a[Mesh.ARRAY_VERTEX] = v; a[Mesh.ARRAY_NORMAL] = n; a[Mesh.ARRAY_COLOR] = c
		a[Mesh.ARRAY_TEX_UV] = u; a[Mesh.ARRAY_TEX_UV2] = u2; a[Mesh.ARRAY_INDEX] = i
		var m: ArrayMesh = ArrayMesh.new()
		m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, a)
		m.surface_set_material(0, Foliage.mat())
		m.set_meta("arr", [a])
		return m


static func crown(kind: String, v: int) -> ArrayMesh:
	var key: String = "%s%d" % [kind, v]
	if not _cache.has(key):
		var k: Cards = Cards.new()
		var rng: RandomNumberGenerator = RandomNumberGenerator.new()
		rng.seed = v * 31 + kind.length()
		if kind in ["pine", "snowpine"]:
			_pine(k, rng, kind == "snowpine")
		else:
			_round(k, rng, kind, v)
		_cache[key] = k.mesh()
	return _cache[key]


static func _round(k: Cards, rng: RandomNumberGenerator, kind: String, v: int) -> void:
	var swamp: bool = kind == "swamp"
	var g: Color = Color("#7d9a5a") if swamp else [Color("#7fb26a"), Color("#96bc6e"), Color("#6ca678")][v]
	var mid: Vector3 = Vector3(0, 1.85, 0)
	var puffs: Array = []      # 幾團大小不一的葉叢組成樹冠
	for i: int in 7:
		var a: float = i * 1.257 + v * 0.7
		if i < 5: puffs.append([Vector3(cos(a) * 0.68, 1.62 + rng.randf_range(-0.14, 0.2), sin(a) * 0.68), rng.randf_range(0.52, 0.68)])
		else: puffs.append([Vector3(cos(a * 1.9) * 0.26, 2.2 + 0.28 * (i - 5), sin(a * 1.9) * 0.26), rng.randf_range(0.56, 0.68)])
	for p: Array in puffs:
		for i: int in 13:      # 平均散布在球面上，底部少放
			var y: float = 1.0 - 1.45 * (i + 0.5) / 13.0
			var a: float = i * 2.39996 + v
			var d: Vector3 = Vector3(cos(a) * sqrt(1.0 - y * y), y, sin(a) * sqrt(1.0 - y * y))
			var at: Vector3 = p[0] + d * (p[1] as float) * Vector3(1, 0.8 if not swamp else 0.6, 1)
			var out: Vector3 = ((at - mid) * Vector3(1, 1.2, 1)).normalized().lerp(d, 0.45).normalized()
			var face: Vector3 = (d + Vector3(rng.randf_range(-0.5, 0.5), 0.35, rng.randf_range(-0.5, 0.5))).normalized()
			var x: Vector3 = face.cross(Vector3.UP if absf(face.y) < 0.9 else Vector3.BACK).normalized()
			var yy: Vector3 = x.cross(face).normalized()
			x = x.rotated(face, rng.randf() * TAU); yy = yy.rotated(face, 0.0)
			yy = face.cross(x).normalized()
			var s: float = rng.randf_range(0.4, 0.52)
			var hi: float = clampf((at.y - 1.2) / 1.5, 0.0, 1.0)
			var c: Color = (g.darkened(0.42).lerp(g, smoothstep(0.0, 0.6, hi))).lerp(Color("#dfe6a4") if not swamp else Color("#b8c080"), 0.3 * smoothstep(0.45, 1.0, hi)).lightened(rng.randf_range(-0.05, 0.05))
			k.card(0, at, x * s, yy * s, out, out, c, c, 0.6, 0.6)
	if swamp:
		for i: int in 7:      # 垂藤
			var a: float = i * 0.9 + 0.3
			var o: Vector3 = Vector3(cos(a) * 1.02, 1.1, sin(a) * 1.02)
			k.card(2, o, Vector3(-sin(a), 0, cos(a)) * 0.13, Vector3(0, 0.5, 0), Vector3(cos(a), 0.4, sin(a)), Vector3(cos(a), 0.6, sin(a)), g.darkened(0.15), g.darkened(0.3), 1.2, 0.2)


static func _pine(k: Cards, rng: RandomNumberGenerator, snow: bool) -> void:
	var g: Color = Color("#6f9a96") if snow else Color("#5f9a6c")
	for t: int in 7:
		var q: float = t / 6.0
		var r: float = lerpf(1.15, 0.3, q)
		var y: float = lerpf(0.75, 2.75, q)
		var n: int = 11 - t
		for i: int in n:
			var a: float = TAU * (i + 0.5 * (t % 2)) / n + rng.randf_range(-0.12, 0.12)
			var d: Vector3 = Vector3(cos(a), 0, sin(a))
			var tip: Vector3 = d * r + Vector3(0, y - 0.16 * r, 0)
			var root: Vector3 = d * 0.02 + Vector3(0, y + 0.42, 0)
			var half: Vector3 = (root - tip) / 2.0
			var side: Vector3 = Vector3(-d.z, 0, d.x) * (0.3 * r + 0.17)
			var nn: Vector3 = (d * 0.7 + Vector3(0, 0.8, 0)).normalized()
			var top: Color = Color("#f2f8fc") if snow else g.lightened(0.22)
			k.card(2, (tip + root) / 2.0, side, half, nn, nn, Color("#dcebf4") if snow and i % 3 != 0 else g.lightened(0.05 + 0.2 * q), g.darkened(0.3) if not snow else top.darkened(0.25), 0.5, 0.0)
	for i: int in 3:      # 樹頂
		var x: Vector3 = Vector3(cos(i * 1.05), 0, sin(i * 1.05)) * 0.2
		k.card(2, Vector3(0, 3.0, 0), x, Vector3(0, -0.32, 0), Vector3(0, 0.7, 0.7), Vector3(0, 0.7, 0.7), g, Color("#f2f8fc") if snow else g.lightened(0.3), 0.3, 0.7)


## 草叢：三片交叉，顏色由地面色往上變亮；花朵平放在草上
static func tuft(kind: String, c: Color, v: int) -> ArrayMesh:
	var key: String = "t%s%d%s" % [kind, v % 4, c.to_html()]
	if not _cache.has(key):
		var k: Cards = Cards.new()
		var rng: RandomNumberGenerator = RandomNumberGenerator.new()
		rng.seed = v % 4 + 3
		for i: int in 3:
			var a: float = i * 2.1 + rng.randf() * 0.5
			var x: Vector3 = Vector3(cos(a), 0, sin(a)) * rng.randf_range(0.2, 0.3)
			var h: float = rng.randf_range(0.15, 0.24)
			var o: Vector3 = Vector3(rng.randf_range(-0.22, 0.22), h - 0.02, rng.randf_range(-0.22, 0.22))
			k.card(1, o, x, Vector3(0, h, -0.3 * h), Vector3.UP, Vector3.UP, c.lightened(0.05), c.lightened(0.42), 0.0, 0.8)
		if kind == "flower":
			var f: Color = [Color("#ffffff"), Color("#fff0a0"), Color("#ffb8d0"), Color("#c0c8ff")][v % 4]
			for i: int in 2:
				var o: Vector3 = Vector3(rng.randf_range(-0.16, 0.16), 0.34 + 0.05 * i, 0.06 + rng.randf_range(-0.12, 0.12))
				k.card(3, o, Vector3(0.19, 0, 0), Vector3(0, 0.09, -0.16), Vector3.UP, Vector3.UP, f, f, 0.8, 0.8)
		_cache[key] = k.mesh()
	return _cache[key]
