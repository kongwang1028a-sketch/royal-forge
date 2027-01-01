class_name Sculpt
extends RefCounted
## 造型工具：把許多平滑曲面合併成一個網格，用頂點顏色上色。
## 一個身體部位只用一次繪製，再加一次描邊。

var _v: PackedVector3Array = PackedVector3Array()
var _n: PackedVector3Array = PackedVector3Array()
var _c: PackedColorArray = PackedColorArray()
var _i: PackedInt32Array = PackedInt32Array()
var _glow: Sculpt = null        # 自發光的部分另成一個表面
var xf: Transform3D = Transform3D.IDENTITY
## 材質種類，之後畫的東西都套用（見 figure.gdshader）
const PLAIN: int = 0
const CLOTH: int = 1
const LEATHER: int = 2
const METAL: int = 3
const HAIR: int = 4
const SKIN: int = 5
const WET: int = 6
var kind: int = PLAIN:
	set(k):
		kind = k
		_kinds.append(Vector2i(_v.size(), k))
var _kinds: Array[Vector2i] = []

static var _body_mat: ShaderMaterial
static var _glow_mat: StandardMaterial3D
static var _flash_mat: StandardMaterial3D
static var _soft_mat: StandardMaterial3D


static var outline_on: bool = true
static var _outlined: Array[Array] = []      # [材質, 描邊]
static var _scene_mat: StandardMaterial3D
static var _flat_mat: StandardMaterial3D


## 替材質加上描邊；低畫質時會全部關掉
static func outline(m: Material, width: float) -> void:
	var o: StandardMaterial3D = StandardMaterial3D.new()
	o.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	o.albedo_color = Color("#23151a")
	o.cull_mode = BaseMaterial3D.CULL_FRONT
	o.grow = true
	o.grow_amount = width
	if m is ShaderMaterial:      # 人物：線條用各部位自己的深色，比全黑柔和
		o.vertex_color_use_as_albedo = true
		o.vertex_color_is_srgb = true
		o.albedo_color = Color("#6b3f45")
	_outlined.append([m, o])
	m.next_pass = o if outline_on else null


static func set_outline(on: bool) -> void:
	outline_on = on
	body_mat().set_shader_parameter("fine", 1.0 if on else 0.0)
	for a: Array in _outlined:
		(a[0] as Material).next_pass = a[1] if on else null
	Anime.set_outline(on)


static func _toon_vertex() -> StandardMaterial3D:
	var m: StandardMaterial3D = StandardMaterial3D.new()
	m.vertex_color_use_as_albedo = true
	m.vertex_color_is_srgb = true
	m.diffuse_mode = BaseMaterial3D.DIFFUSE_TOON
	m.specular_mode = BaseMaterial3D.SPECULAR_DISABLED
	m.roughness = 0.75
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	return m


## 佈景：和人物相同，描邊稍粗
static func scene_mat() -> StandardMaterial3D:
	if _scene_mat == null:
		_scene_mat = _toon_vertex()
		outline(_scene_mat, 0.017)
	return _scene_mat


## 地面、花草：不描邊
static func flat_mat() -> StandardMaterial3D:
	if _flat_mat == null:
		_flat_mat = _toon_vertex()
	return _flat_mat


static func body_mat() -> ShaderMaterial:
	if _body_mat == null:
		_body_mat = ShaderMaterial.new()
		_body_mat.shader = load("res://world/figure.gdshader")
		outline(_body_mat, 0.005)
	return _body_mat


static func glow_mat() -> StandardMaterial3D:
	if _glow_mat == null:
		_glow_mat = StandardMaterial3D.new()
		_glow_mat.vertex_color_use_as_albedo = true
		_glow_mat.vertex_color_is_srgb = true
		_glow_mat.albedo_color = Color(1.5, 1.5, 1.5)
		_glow_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		_glow_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	return _glow_mat


## 受擊閃白用的覆蓋材質
static func flash_mat() -> StandardMaterial3D:
	if _flash_mat == null:
		_flash_mat = StandardMaterial3D.new()
		_flash_mat.albedo_color = Color(1, 0.95, 0.88, 0.75)
		_flash_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		_flash_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	return _flash_mat


func glow() -> Sculpt:
	if _glow == null:
		_glow = Sculpt.new()
	_glow.xf = xf
	return _glow


## 省略細節：拿掉之後，形狀差不到 tol（公尺）的列與欄就不畫。0 為全部保留
static var tol: float = 0.0
var exact: bool = false

static func _off(p: Vector3, a: Vector3, b: Vector3) -> float:
	var ab: Vector3 = b - a
	var l: float = ab.length_squared()
	return p.distance_squared_to(a + ab * clampf((p - a).dot(ab) / l, 0.0, 1.0) if l > 1e-12 else a)


static func _thin(rows: Array, colors: Array, wrap: bool) -> Array:
	var lim: float = tol * tol
	var nr: int = rows.size()
	var nk: int = rows[0].size()
	var last_c: int = colors.size() - 1
	var keep: Array = [0]
	for r: int in range(1, nr - 1):
		var p: int = keep[-1]
		var drop: bool = r - p < 3
		if drop:
			var c0: Color = colors[mini(p, last_c)]
			var c1: Color = colors[mini(r, last_c)]
			var c2: Color = colors[mini(r + 1, last_c)]
			var m: Color = c0.lerp(c2, float(r - p) / (r + 1 - p))
			drop = absf(m.r - c1.r) + absf(m.g - c1.g) + absf(m.b - c1.b) < 0.07
		if drop:
			for q: int in range(p + 1, r + 1):
				for k: int in range(0, nk, 2 if nk > 9 else 1):
					if _off(rows[q][k], rows[p][k], rows[r + 1][k]) > lim:
						drop = false
						break
				if not drop: break
		if not drop:
			keep.append(r)
	keep.append(nr - 1)
	var cols: Array = []
	var out: Array = []
	for r: int in keep:
		cols.append(colors[mini(r, last_c)])
		out.append(rows[r])
	while nk >= 8 and (nk % 2 == 0 if wrap else nk % 2 == 1):
		var ok: bool = true
		for row: PackedVector3Array in out:
			for k: int in range(1, nk, 2):
				if _off(row[k], row[k - 1], row[(k + 1) % nk]) > lim:
					ok = false
					break
			if not ok: break
		if not ok: break
		for i: int in out.size():
			var half: PackedVector3Array = PackedVector3Array()
			for k: int in range(0, nk, 2):
				half.append(out[i][k])
			out[i] = half
		nk = out[0].size()
	return [out, cols]


## rows[r][k] 是曲面上的點，左右相接。colors 每列一色。flat 為硬邊
func grid(rows: Array, colors: Array, wrap: bool = true, flat: bool = false) -> void:
	if tol > 0.0 and not flat and not exact:
		var thin: Array = _thin(rows, colors, wrap)
		rows = thin[0]
		colors = thin[1]
	var nr: int = rows.size()
	var nk: int = rows[0].size()
	var last: int = nk if wrap else nk - 1
	var tris: Array[Vector3i] = []
	var pts: PackedVector3Array = PackedVector3Array()
	var cols: PackedColorArray = PackedColorArray()
	for r: int in nr:
		for k: int in nk:
			pts.append(xf * (rows[r][k] as Vector3))
			cols.append(colors[mini(r, colors.size() - 1)])
	for r: int in nr - 1:
		for k: int in last:
			var a: int = r * nk + k
			var b: int = r * nk + (k + 1) % nk
			tris.append(Vector3i(a, b, a + nk))
			tris.append(Vector3i(b, b + nk, a + nk))
	# 判斷法線朝外的方向
	var way: float = 0.0
	var mids: PackedVector3Array = PackedVector3Array()
	for r: int in nr:
		var s: Vector3 = Vector3.ZERO
		for k: int in nk:
			s += pts[r * nk + k]
		mids.append(s / nk)
	var norm: PackedVector3Array = PackedVector3Array()
	norm.resize(pts.size())
	for t: Vector3i in tris:
		var f: Vector3 = (pts[t.y] - pts[t.x]).cross(pts[t.z] - pts[t.x])
		norm[t.x] += f
		norm[t.y] += f
		norm[t.z] += f
		var g: Vector3 = (pts[t.x] + pts[t.y] + pts[t.z]) / 3.0
		way += f.dot(g - (mids[t.x / nk] + mids[t.z / nk]) * 0.5)
	var sgn: float = 1.0 if way >= 0.0 else -1.0
	if flat:
		for t: Vector3i in tris:
			var f: Vector3 = (pts[t.y] - pts[t.x]).cross(pts[t.z] - pts[t.x]) * sgn
			if f.length_squared() < 1e-12:
				continue
			f = f.normalized()
			var shade: float = 0.06 * sin(f.x * 9.0 + f.y * 7.0 + f.z * 5.0)
			var c: Color = cols[t.x]
			c = c.lightened(shade) if shade > 0.0 else c.darkened(-shade)
			for q: int in ([t.x, t.z, t.y] if sgn > 0.0 else [t.x, t.y, t.z]):
				_i.append(_v.size())
				_v.append(pts[q])
				_n.append(f)
				_c.append(c)
		return
	# 接縫與極點共用法線
	if wrap:
		for r: int in [0, nr - 1]:
			if pts[r * nk].distance_to(pts[r * nk + nk / 2]) < 0.0005:
				var s: Vector3 = Vector3.ZERO
				for k: int in nk:
					s += norm[r * nk + k]
				for k: int in nk:
					norm[r * nk + k] = s
	var base: int = _v.size()
	for p: int in pts.size():
		_v.append(pts[p])
		_n.append((norm[p] * sgn).normalized())
		_c.append(cols[p])
	for t: Vector3i in tris:
		_i.append(base + t.x)
		if sgn > 0.0:
			_i.append(base + t.z)
			_i.append(base + t.y)
		else:
			_i.append(base + t.y)
			_i.append(base + t.z)


## 橢球；box 越小越接近圓角方塊（1 為橢球，0.35 為圓角盒）
func ball(at: Vector3, r: Vector3, c: Color, rot: Vector3 = Vector3.ZERO, box: float = 1.0, seg: int = 14, c2: Variant = null) -> void:
	var b: Basis = Basis.from_euler(rot * PI / 180.0)
	var rows: Array = []
	var cols: Array = []
	var nr: int = maxi(6, seg * 2 / 3)
	for i: int in nr + 1:
		var u: float = -PI / 2.0 + PI * i / nr
		var row: PackedVector3Array = PackedVector3Array()
		for k: int in seg:
			var a: float = TAU * k / seg + (PI / seg if box < 0.9 else 0.0)
			row.append(at + b * Vector3(_se(cos(u), box) * _se(cos(a), box) * r.x, _se(sin(u), box) * r.y, _se(cos(u), box) * _se(sin(a), box) * r.z))
		rows.append(row)
		cols.append(c if c2 == null else c.lerp(c2, float(i) / nr))
	grid(rows, cols)


func _se(v: float, e: float) -> float:
	return signf(v) * pow(absf(v), e)


## 沿路徑的管狀曲面。rad 每點一個 Vector2（左右、前後半徑），首尾自動封口
func loft(path: Array, rad: Array, c: Variant, seg: int = 12, flat: bool = false, cap: bool = true) -> void:
	var rows: Array = []
	var cols: Array = []
	var n: int = path.size()
	for i: int in n:
		var t: Vector3 = ((path[mini(i + 1, n - 1)] as Vector3) - (path[maxi(i - 1, 0)] as Vector3)).normalized()
		var ref: Vector3 = Vector3.RIGHT if absf(t.x) < 0.8 else Vector3.BACK
		var side: Vector3 = (ref - t * ref.dot(t)).normalized()
		var oth: Vector3 = t.cross(side)
		var r: Vector2 = rad[i] if rad[i] is Vector2 else Vector2(rad[i], rad[i])
		var row: PackedVector3Array = PackedVector3Array()
		for k: int in seg:
			var a: float = TAU * k / seg
			row.append((path[i] as Vector3) + side * cos(a) * r.x + oth * sin(a) * r.y)
		var col: Color = (c[i] if c is Array else c)
		if cap and i == 0:
			var p0: PackedVector3Array = PackedVector3Array()
			p0.resize(seg)
			p0.fill(path[0])
			rows.append(p0)
			cols.append(col)
		rows.append(row)
		cols.append(col)
		if cap and i == n - 1:
			var p1: PackedVector3Array = PackedVector3Array()
			p1.resize(seg)
			p1.fill(path[i])
			rows.append(p1)
			cols.append(col)
	grid(rows, cols, true, flat)


## 髮束、角、尾巴、尖刺：貝茲曲線，尾端變尖
func lock(a: Vector3, b: Vector3, d: Vector3, w: float, th: float, c: Color, tip: Variant = null, seg: int = 8, full: float = 0.55, n: int = 8) -> void:
	if tol > 0.0 and tol < 0.01:      # 場上人物的髮束
		seg = 5
		n = mini(n, 6)
	var path: Array = []
	var rad: Array = []
	var cols: Array = []
	for i: int in n:
		var t: float = i / (n - 1.0)
		path.append(a.lerp(b, t).lerp(b.lerp(d, t), t))
		var k: float = 1.0 - pow(maxf(0.0, (t - full) / (1.0 - full)), 1.6) if t > full else lerpf(0.72, 1.0, t / full)
		rad.append(Vector2(w * maxf(k, 0.02), th * maxf(k, 0.02)))
		cols.append(c if tip == null else c.lerp(tip, t))
	loft(path, rad, cols, seg)


func spike(a: Vector3, d: Vector3, r: float, c: Color, tip: Variant = null, seg: int = 7) -> void:
	loft([a, a.lerp(d, 0.5), d], [r, r * 0.55, 0.002], [c, c, c if tip == null else tip], seg)


## 稜角分明的石塊
func rock(at: Vector3, r: Vector3, c: Color, sd: int, rot: Vector3 = Vector3.ZERO, seg: int = 7) -> void:
	var rng: RandomNumberGenerator = RandomNumberGenerator.new()
	rng.seed = sd
	var b: Basis = Basis.from_euler(rot * PI / 180.0)
	var rows: Array = []
	for i: int in 5:
		var u: float = -PI / 2.0 + PI * i / 4.0
		var row: PackedVector3Array = PackedVector3Array()
		var pole: Vector3 = Vector3(0, sin(u) * rng.randf_range(0.85, 1.0), 0)
		for k: int in seg:
			var a: float = TAU * (k + rng.randf_range(-0.22, 0.22)) / seg
			var w: float = _se(cos(u), 0.6) * rng.randf_range(0.86, 1.08)
			var p: Vector3 = pole if i in [0, 4] else Vector3(cos(a) * w, _se(sin(u), 0.75) + rng.randf_range(-0.1, 0.1), sin(a) * w)
			row.append(at + b * (p * r))
		rows.append(row)
	grid(rows, [c], true, true)


func crystal(at: Vector3, dir: Vector3, len_: float, r: float, c: Color, tip: Color) -> void:
	var d: Vector3 = dir.normalized()
	loft([at, at + d * len_ * 0.7, at + d * len_], [r * 0.8, r, 0.003], [c, c.lerp(tip, 0.6), tip], 6, true)


## 開口的裙襬、斗篷：每列 [高度, 左右半徑, 前後半徑, 前後偏移]。arc 小於 1 時前面留開口
func skirt(prof: Array, c: Variant, arc: float = 1.0, folds: int = 0, depth: float = 0.0, seg: int = 28, hem: Variant = null) -> void:
	var rows: Array = []
	var cols: Array = []
	for i: int in prof.size():
		var q: Array = prof[i]
		var row: PackedVector3Array = PackedVector3Array()
		for k: int in seg + (0 if arc >= 1.0 else 1):
			var a: float = -PI / 2.0 + (float(k) / seg - 0.5) * TAU * arc + (0.0 if arc < 1.0 else PI)
			var f: float = 1.0 + (depth * sin(a * folds) * float(i) / prof.size() if folds > 0 else 0.0)
			row.append(Vector3(cos(a) * q[1] * f, q[0], sin(a) * q[2] * f + (q[3] if q.size() > 3 else 0.0)))
		rows.append(row)
		cols.append(hem if hem != null and i == prof.size() - 1 else c)
	if hem != null:      # 下襬鑲邊要有清楚的分界
		rows.insert(rows.size() - 1, _mix(rows[-2], rows[-1], 0.86))
		cols.insert(cols.size() - 1, c)
		rows.insert(rows.size() - 1, _mix(rows[-2], rows[-1], 0.05))
		cols.insert(cols.size() - 1, hem)
	grid(rows, cols, arc >= 1.0)


func _mix(a: PackedVector3Array, b: PackedVector3Array, t: float) -> PackedVector3Array:
	var o: PackedVector3Array = PackedVector3Array()
	for i: int in a.size():
		o.append(a[i].lerp(b[i], t))
	return o


## 貼在任意曲面上的橢圓片，surf 把 (x, y) 轉成表面點
func patch(surf: Callable, at: Vector2, r: Vector2, c: Color, off: float, rot: float = 0.0, y0: float = -9.0, y1: float = 9.0) -> void:
	var rows: Array = []
	var seg: int = 18 if tol <= 0.0 else (12 if maxf(r.x, r.y) > 0.02 else 7)
	for i: int in 4:
		var row: PackedVector3Array = PackedVector3Array()
		for k: int in seg:
			var a: float = TAU * k / seg
			var p: Vector2 = Vector2(cos(a) * r.x, clampf(sin(a) * r.y, y0, y1)) * (i / 3.0)
			row.append(surf.call(at + p.rotated(rot), off))
		rows.append(row)
	var before: int = _n.size()
	exact = true
	grid(rows, [c])
	exact = false
	for j: int in range(before, _n.size()):   # 臉上的圖案跟著臉一起受光，並固定朝前
		_n[j] = xf.basis * Vector3(0, 0.12, 1).normalized()


## 單面三角形或四邊形，法線固定為 n（花草、屋瓦、地面用）
func poly(pts: Array, n: Vector3, cols: Array) -> void:
	var base: int = _v.size()
	for i: int in pts.size():
		_v.append(xf * (pts[i] as Vector3))
		_n.append((xf.basis * n).normalized())
		_c.append(cols[mini(i, cols.size() - 1)])
	var out: bool = ((pts[1] as Vector3) - pts[0]).cross((pts[2] as Vector3) - pts[0]).dot(n) > 0.0
	for i: int in range(1, pts.size() - 1):
		_i.append(base)
		_i.append(base + (i + 1 if out else i))
		_i.append(base + (i if out else i + 1))


## 圓角方塊：24 個頂點，描邊不會裂開
func rbox(at: Vector3, size: Vector3, c: Color, rot: Vector3 = Vector3.ZERO, bevel: float = 0.05) -> void:
	var h: Vector3 = size / 2.0
	var bv: float = minf(bevel, minf(h.x, minf(h.y, h.z)) * 0.45)
	var b: Basis = Basis.from_euler(rot * PI / 180.0)
	var base: int = _v.size()
	var loc: PackedVector3Array = PackedVector3Array()
	for k: int in 8:
		var sg: Vector3 = Vector3(1 if k & 1 else -1, 1 if k & 2 else -1, 1 if k & 4 else -1)
		for a: int in 3:
			var p: Vector3 = sg * (h - Vector3.ONE * bv)
			p[a] = sg[a] * h[a]
			var n: Vector3 = Vector3.ZERO
			n[a] = sg[a]
			loc.append(p)
			_v.append(xf * (at + b * p))
			_n.append((xf.basis * (b * n)).normalized())
			_c.append(c)
	for t: int in BOX.size() / 3:
		_i.append(base + BOX[t * 3])
		_i.append(base + BOX[t * 3 + 1])
		_i.append(base + BOX[t * 3 + 2])


static var BOX: PackedInt32Array = _box_index()

static func _box_index() -> PackedInt32Array:
	var out: PackedInt32Array = PackedInt32Array()
	var pos: Callable = func(i: int) -> Vector3:
		var k: int = i / 3
		var sg: Vector3 = Vector3(1 if k & 1 else -1, 1 if k & 2 else -1, 1 if k & 4 else -1)
		var p: Vector3 = sg * 0.9
		p[i % 3] = sg[i % 3]
		return p
	var add_: Callable = func(a: int, b: int, c: int) -> void:
		var pa: Vector3 = pos.call(a)
		var pb: Vector3 = pos.call(b)
		var pc: Vector3 = pos.call(c)
		var ok: bool = (pb - pa).cross(pc - pa).dot(pa + pb + pc) < 0.0
		out.append(a)
		out.append(b if ok else c)
		out.append(c if ok else b)
	for a: int in 3:
		var u: int = 1 << ((a + 1) % 3)
		var w: int = 1 << ((a + 2) % 3)
		for s: int in 2:
			var k: int = s << a
			add_.call(k * 3 + a, (k | u) * 3 + a, (k | u | w) * 3 + a)
			add_.call(k * 3 + a, (k | u | w) * 3 + a, (k | w) * 3 + a)
		# 與下一軸之間的四條斜邊，沿第三軸方向
		var a2: int = (a + 1) % 3
		var a3: int = (a + 2) % 3
		for s: int in 4:
			var k: int = ((s & 1) << a) | ((s >> 1) << a2)
			var k2: int = k | (1 << a3)
			add_.call(k * 3 + a, k * 3 + a2, k2 * 3 + a2)
			add_.call(k * 3 + a, k2 * 3 + a2, k2 * 3 + a)
	for k: int in 8:
		add_.call(k * 3, k * 3 + 1, k * 3 + 2)
	return out


## 朝上的面換色，做積雪、青苔、受光的石頭頂
func cap(c: Color, amount: float, from: float = 0.55) -> void:
	for j: int in _v.size():
		if _n[j].y > from:
			_c[j] = _c[j].lerp(c, amount)


## 畫好的資料：[[陣列, 是否發光], …]
func surfs(rig: Array = []) -> Array:
	var out: Array = []
	for s: Sculpt in [self, _glow]:
		if s == null or s._v.is_empty():
			continue
		var arr: Array = []
		arr.resize(Mesh.ARRAY_MAX)
		arr[Mesh.ARRAY_VERTEX] = s._v
		arr[Mesh.ARRAY_NORMAL] = s._n
		arr[Mesh.ARRAY_COLOR] = s._c
		arr[Mesh.ARRAY_INDEX] = s._i
		if s != _glow:      # 原始位置與材質種類給材質用
			var a: PackedVector2Array = PackedVector2Array()
			var b: PackedVector2Array = PackedVector2Array()
			a.resize(s._v.size())
			b.resize(s._v.size())
			var j: int = 0
			var now: int = PLAIN
			for i: int in s._v.size():
				while j < s._kinds.size() and s._kinds[j].x <= i:
					now = s._kinds[j].y
					j += 1
				var v: Vector3 = s._v[i]
				a[i] = Vector2(v.x, v.y)
				b[i] = Vector2(v.z, now)
			arr[Mesh.ARRAY_TEX_UV] = a
			arr[Mesh.ARRAY_TEX_UV2] = b
			if not rig.is_empty():
				arr[Mesh.ARRAY_BONES] = rig[0]
				arr[Mesh.ARRAY_WEIGHTS] = rig[1]
		out.append([arr, s == _glow])
	return out


static func build(list: Array) -> ArrayMesh:
	var m: ArrayMesh = ArrayMesh.new()
	var keep: Array = []
	for q: Array in list:
		m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, q[0])
		m.surface_set_material(m.get_surface_count() - 1, glow_mat() if q[1] else body_mat())
		keep.append(q[0])
	m.set_meta("arr", keep)      # 合併佈景時直接用，不必向顯示卡讀回
	return m


func mesh() -> ArrayMesh:
	return build(surfs())


func put(parent: Node3D, pos: Vector3 = Vector3.ZERO) -> MeshInstance3D:
	var i: MeshInstance3D = MeshInstance3D.new()
	i.mesh = mesh()
	i.position = pos
	parent.add_child(i)
	return i
