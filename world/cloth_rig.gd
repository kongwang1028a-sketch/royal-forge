class_name ClothRig
extends Skeleton3D
## 布料與頭髮的物理：每條「鏈」是一串質點，受重力、慣性、風影響，會被身體與腿頂開，再帶動網格的骨頭。
## 並排的鏈（裙襬、披風）互相牽動，看起來才像一整塊布。


## 造型定義，同一造型的人物共用
class Def:
	extends RefCounted
	var rest: PackedVector3Array = PackedVector3Array()   # 所有質點的原始位置
	var off: PackedInt32Array = PackedInt32Array()        # 每條鏈的起點
	var size: PackedInt32Array = PackedInt32Array()
	var bone: PackedInt32Array = PackedInt32Array()       # 每條鏈的第一根骨頭
	var groups: Array[Dictionary] = []
	var bones: int = 1                                    # 0 號固定不動
	var tags: Array[Array] = []
	var s: Sculpt = Sculpt.new()

	func _chain(p: PackedVector3Array) -> void:
		off.append(rest.size())
		size.append(p.size())
		bone.append(bones)
		bones += p.size() - 1
		rest.append_array(p)

	## 一組並排的鏈。hold 是維持原形的力量（根部、尾端）
	func group(chains: Array, wrap: bool, hold: Vector2, weight: float = 1.0, col: Callable = Callable()) -> int:
		groups.append({"first": off.size(), "n": chains.size(), "wrap": wrap, "hold": hold, "weight": weight, "col": col, "len": (chains[0] as PackedVector3Array).size()})
		for c: PackedVector3Array in chains:
			_chain(c)
		return groups.size() - 1

	## make 畫出來的部分由第 g 組帶動
	func bind(g: int, make: Callable) -> void:
		var a: int = s._v.size()
		make.call()
		tags.append([a, s._v.size(), g])

	## 髮束、飄帶：自己一條鏈
	func lock(a: Vector3, b: Vector3, d: Vector3, w: float, th: float, c: Color, tip: Variant = null, n: int = 4, hold: Vector2 = Vector2(0.2, 0.05), seg: int = 9, full: float = 0.55) -> void:
		var p: PackedVector3Array = PackedVector3Array()
		for i: int in n:
			var t: float = i / (n - 1.0)
			p.append(a.lerp(b, t).lerp(b.lerp(d, t), t))
		bind(group([p], false, hold), func() -> void: s.lock(a, b, d, w, th, c, tip, seg, full, 12))

	## 每個頂點受哪幾根骨頭帶動
	func weights() -> Array:
		var nv: int = s._v.size()
		var bi: PackedInt32Array = PackedInt32Array()
		var bw: PackedFloat32Array = PackedFloat32Array()
		bi.resize(nv * 4)
		bw.resize(nv * 4)
		for i: int in nv:
			bw[i * 4] = 1.0
		for t: Array in tags:
			var g: Dictionary = groups[t[2]]
			var n: int = g["n"]
			for i: int in range(t[0], t[1]):
				var v: Vector3 = s._v[i]
				var u: float = 0.0
				if n > 1:
					u = (g["col"] as Callable).call(v)
					u = fposmod(u, n) if g["wrap"] else clampf(u, 0.0, n - 1.0)
				var c0: int = mini(int(u), n - 1)
				var f: float = u - c0
				var c1: int = (c0 + 1) % n if g["wrap"] else mini(c0 + 1, n - 1)
				var slot: int = i * 4
				for q: int in 2:
					var side: float = 1.0 - f if q == 0 else f
					var r: Vector3 = _along(int(g["first"]) + (c0 if q == 0 else c1), v)
					bi[slot + q * 2] = int(r.x)
					bi[slot + q * 2 + 1] = int(r.y)
					bw[slot + q * 2] = side * (1.0 - r.z)
					bw[slot + q * 2 + 1] = side * r.z
		return [bi, bw]

	## 投影到鏈上：回傳 [骨頭 a, 骨頭 b, b 的比重]
	func _along(c: int, v: Vector3) -> Vector3:
		var best: float = INF
		var at: float = 0.0
		for i: int in size[c] - 1:
			var a: Vector3 = rest[off[c] + i]
			var ab: Vector3 = rest[off[c] + i + 1] - a
			var t: float = (v - a).dot(ab) / ab.length_squared()
			var k: float = clampf(t, 0.0, 1.0)
			var d: float = (a + ab * k).distance_squared_to(v)
			if d < best - 1e-7:
				best = d
				at = i + (minf(t, 0.0) if i == 0 else k)
		if at < -0.02:
			return Vector3(0, 0, 0)      # 高於起點：跟著身體
		at = maxf(at, 0.0) - 0.5
		if at < 0.0:
			return Vector3(bone[c], bone[c], 0)
		var j: int = mini(int(at), size[c] - 2)
		return Vector3(bone[c] + j, bone[c] + mini(j + 1, size[c] - 2), smoothstep(0.0, 1.0, at - j))


static var wind: Vector3 = Vector3.ZERO
var def: Def
var p: PackedVector3Array
var q: PackedVector3Array
var ready_: bool = false
var last_h: float = 1.0 / 60.0
var clock: float = randf() * 9.0


static func make(d: Def, mesh: Mesh, skin: Skin) -> ClothRig:
	var r: ClothRig = ClothRig.new()
	r.def = d
	r.add_bone("root")
	for c: int in d.off.size():
		for i: int in d.size[c] - 1:
			var b: int = r.get_bone_count()
			r.add_bone("b%d" % b)
			r.set_bone_rest(b, Transform3D(Basis.IDENTITY, d.rest[d.off[c] + i]))
			r.set_bone_pose_position(b, d.rest[d.off[c] + i])
	var m: MeshInstance3D = MeshInstance3D.new()
	m.mesh = mesh
	m.skin = skin if skin else r.create_skin_from_rest_transforms()
	r.add_child(m)
	m.skeleton = NodePath("..")
	return r


func mesh_node() -> MeshInstance3D:
	return get_child(0)


## solids：[起點, 終點, 半徑]，世界座標
func simulate(dt: float, solids: Array, floor_y: float) -> void:
	var A: Transform3D = global_transform
	var n: int = def.rest.size()
	if not ready_ or p[0].distance_squared_to(A * def.rest[0]) > 1.2:      # 剛出現或瞬間移動
		p = A * def.rest
		q = p.duplicate()
		ready_ = true
	clock += dt
	var steps: int = clampi(ceili(dt * 45.0), 1, 3)
	var h: float = minf(dt / steps, 0.034)
	for k: int in steps:
		_step(h, A, solids, floor_y)
	_pose(A.affine_inverse())


func _step(h: float, A: Transform3D, solids: Array, floor_y: float) -> void:
	var damp: float = pow(0.962, h * 60.0) * h / last_h
	last_h = h
	var k60: float = h * 60.0
	var B: Basis = A.basis
	var rest: PackedVector3Array = def.rest
	var air: Vector3 = wind * (0.6 + 0.4 * sin(clock * 2.1) + 0.3 * sin(clock * 5.3))
	for g: Dictionary in def.groups:
		var first: int = g["first"]
		var cn: int = g["n"]
		var ln: int = g["len"]
		var hold: Vector2 = g["hold"]
		var pull: Vector3 = (Vector3(0, -9.0 * float(g["weight"]), 0) + air) * h * h
		for c: int in cn:
			var o: int = def.off[first + c]
			p[o] = A * rest[o]
		for i: int in range(1, ln):
			var keep: float = 1.0 - pow(1.0 - lerpf(hold.x, hold.y, float(i) / (ln - 1)), k60)
			var d: PackedVector3Array = PackedVector3Array()
			var goal: PackedVector3Array = PackedVector3Array()
			for c: int in cn:
				var k: int = def.off[first + c] + i
				var cur: Vector3 = p[k]
				var tgt: Vector3 = p[k - 1] + B * (rest[k] - rest[k - 1])
				goal.append(tgt)
				d.append((cur + (cur - q[k]) * damp + pull - tgt) * (1.0 - keep))
				q[k] = cur
			for c: int in cn:
				var k: int = def.off[first + c] + i
				var e: Vector3 = d[c]
				if cn > 1:      # 和左右鄰居互相牽動
					var l: int = c - 1
					var r: int = c + 1
					if g["wrap"]:
						l = (l + cn) % cn
						r = r % cn
					e = e * 0.5 + d[maxi(l, 0)] * 0.25 + d[mini(r, cn - 1)] * 0.25
				var v: Vector3 = goal[c] + e
				for s: Array in solids:
					var a: Vector3 = s[0]
					var ab: Vector3 = s[1] - a
					var m: Vector3 = v - a - ab * clampf((v - a).dot(ab) / ab.length_squared(), 0.0, 1.0)
					var r2: float = s[2]
					if m.length_squared() < r2 * r2:
						m += (goal[c] - A.origin) * Vector3(0.08, 0, 0.08)      # 往原本的外側推，不會被推到身體裡
						v += m.normalized() * r2 - (v - a - ab * clampf((v - a).dot(ab) / ab.length_squared(), 0.0, 1.0))
				var up: Vector3 = p[k - 1]
				v = up + (v - up).normalized() * (B * (rest[k] - rest[k - 1])).length()
				if cn == 7:      # 披風有重量，跑再快也不會翻過肩膀
					v.y = minf(v.y, up.y - 0.3 * v.distance_to(up))
				if v.y < floor_y:
					v.y = floor_y
				p[k] = v


func _pose(inv: Transform3D) -> void:
	for c: int in def.off.size():
		var o: int = def.off[c]
		var a: Vector3 = inv * p[o]
		for i: int in def.size[c] - 1:
			var b: Vector3 = inv * p[o + i + 1]
			var r: Vector3 = (def.rest[o + i + 1] - def.rest[o + i]).normalized()
			var t: Vector3 = (b - a).normalized()
			set_bone_pose_position(def.bone[c] + i, a)
			if r.dot(t) > -0.999:
				set_bone_pose_rotation(def.bone[c] + i, Quaternion(r, t))
			a = b
