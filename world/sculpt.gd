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

static var _body_mat: StandardMaterial3D
static var _glow_mat: StandardMaterial3D
static var _flash_mat: StandardMaterial3D
static var _soft_mat: StandardMaterial3D


static func body_mat() -> StandardMaterial3D:
	if _body_mat == null:
		var m: StandardMaterial3D = StandardMaterial3D.new()
		m.vertex_color_use_as_albedo = true
		m.vertex_color_is_srgb = true
		m.diffuse_mode = BaseMaterial3D.DIFFUSE_TOON
		m.specular_mode = BaseMaterial3D.SPECULAR_DISABLED
		m.roughness = 0.75
		m.cull_mode = BaseMaterial3D.CULL_DISABLED
		var o: StandardMaterial3D = StandardMaterial3D.new()
		o.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		o.albedo_color = Color("#23151a")
		o.cull_mode = BaseMaterial3D.CULL_FRONT
		o.grow = true
		o.grow_amount = 0.011
		m.next_pass = o
		_body_mat = m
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


## rows[r][k] 是曲面上的點，左右相接。colors 每列一色。flat 為硬邊
func grid(rows: Array, colors: Array, wrap: bool = true, flat: bool = false) -> void:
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
func lock(a: Vector3, b: Vector3, d: Vector3, w: float, th: float, c: Color, tip: Variant = null, seg: int = 8, full: float = 0.55) -> void:
	var path: Array = []
	var rad: Array = []
	var cols: Array = []
	for i: int in 8:
		var t: float = i / 7.0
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
	for i: int in 4:
		var row: PackedVector3Array = PackedVector3Array()
		for k: int in 18:
			var a: float = TAU * k / 18.0
			var p: Vector2 = Vector2(cos(a) * r.x, clampf(sin(a) * r.y, y0, y1)) * (i / 3.0)
			row.append(surf.call(at + p.rotated(rot), off))
		rows.append(row)
	var before: int = _n.size()
	grid(rows, [c])
	for j: int in range(before, _n.size()):   # 臉上的圖案跟著臉一起受光，並固定朝前
		_n[j] = xf.basis * Vector3(0, 0.12, 1).normalized()


func mesh() -> ArrayMesh:
	var m: ArrayMesh = ArrayMesh.new()
	for s: Sculpt in [self, _glow]:
		if s == null or s._v.is_empty():
			continue
		var arr: Array = []
		arr.resize(Mesh.ARRAY_MAX)
		arr[Mesh.ARRAY_VERTEX] = s._v
		arr[Mesh.ARRAY_NORMAL] = s._n
		arr[Mesh.ARRAY_COLOR] = s._c
		arr[Mesh.ARRAY_INDEX] = s._i
		m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
		m.surface_set_material(m.get_surface_count() - 1, glow_mat() if s == _glow else body_mat())
	return m


func put(parent: Node3D, pos: Vector3 = Vector3.ZERO) -> MeshInstance3D:
	var i: MeshInstance3D = MeshInstance3D.new()
	i.mesh = mesh()
	i.position = pos
	parent.add_child(i)
	return i
