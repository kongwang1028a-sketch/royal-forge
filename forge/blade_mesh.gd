class_name BladeMesh
extends RefCounted
## 依形狀進度，把方形鋼胚漸變成刀身。沿 +X 方向延伸，根部在原點。

const N: int = 30


static func length_of(id: String, p: float) -> float:
	return lerpf(0.8, {"sword": 2.15, "dagger": 1.2, "spear": 0.95, "axe": 0.75, "pickaxe": 1.5}[id], p)


static func build(id: String, p: float) -> ArrayMesh:
	var st: SurfaceTool = SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var rings: Array = []
	for i: int in N + 1:
		rings.append(_ring(id, p, float(i) / float(N)))
	# 法線：沿著刀身平滑，稜線仍然銳利
	var nn: Array = []
	for i: int in N + 1:
		var row: PackedVector3Array = PackedVector3Array()
		for j: int in 8:
			var along: Vector3 = rings[mini(i + 1, N)][j] + rings[mini(i + 1, N)][(j + 1) % 8] - rings[maxi(i - 1, 0)][j] - rings[maxi(i - 1, 0)][(j + 1) % 8]
			var side: Vector3 = rings[i][(j + 1) % 8] - rings[i][j]
			if side.length() < 0.0001:
				side = rings[maxi(i - 1, 0)][(j + 1) % 8] - rings[maxi(i - 1, 0)][j]
			row.append(along.cross(side).normalized())
		nn.append(row)
	for i: int in N:
		var a: PackedVector3Array = rings[i]
		var b: PackedVector3Array = rings[i + 1]
		for j: int in 8:
			var k: int = (j + 1) % 8
			var na: Vector3 = nn[i][j]
			var nb: Vector3 = nn[i + 1][j]
			for q: Array in [[a[j], na], [b[k], nb], [b[j], nb], [a[j], na], [a[k], na], [b[k], nb]]:
				var v: Vector3 = q[0]
				st.set_uv(Vector2(v.x, v.y))      # 給物理材質：模型上的位置與種類（2 是鋼）
				st.set_uv2(Vector2(v.z, 2.0))
				st.set_normal(q[1])
				st.add_vertex(v)
	for cap: int in 2:
		var r: PackedVector3Array = rings[0 if cap == 0 else N]
		var cn: Vector3 = Vector3.LEFT if cap == 0 else Vector3.RIGHT
		for j: int in range(1, 7):
			for v: Vector3 in ([r[0], r[j + 1], r[j]] if cap == 0 else [r[0], r[j], r[j + 1]]):
				st.set_normal(cn)
				st.set_uv(Vector2(v.x, v.y))
				st.set_uv2(Vector2(v.z, 2.0))
				st.add_vertex(v)
	return st.commit()


static func _ring(id: String, p: float, t: float) -> PackedVector3Array:
	# 從根部往尖端逐段成形，看得出敲打順序
	var lp: float = smoothstep(0.0, 1.0, clampf(p * 1.6 - t * 0.6, 0.0, 1.0))
	var w: float = 0.10
	var h: float = 0.013
	if id == "sword":
		w = 0.105 * (1.0 - 0.22 * t)
	else:
		w = 0.115 * (1.0 - 0.35 * t * t)
	if t < 0.16:
		w = 0.042
		h = 0.022
	match id:
		"spear":
			w = 0.05 if t < 0.25 else 0.15 * (1.0 - (t - 0.25) / 0.75) + 0.004
			h = 0.035 if t < 0.25 else 0.018
		"axe":
			w = 0.10 if t < 0.35 else lerpf(0.10, 0.36, pow((t - 0.35) / 0.65, 1.3))
			h = lerpf(0.09, 0.006, t)
		"pickaxe":
			w = 0.075 * (1.0 - pow(absf(t * 2.0 - 1.0), 2.4)) + 0.012
			h = 0.06 * (1.0 - pow(absf(t * 2.0 - 1.0), 2.0)) + 0.008
	var tip: float = 0.86 if id == "sword" else 0.66
	if t > tip and id in ["sword", "dagger"]:
		var u: float = (t - tip) / (1.0 - tip)
		w *= maxf(0.02, 1.0 - pow(u, 1.8))
	var hw: float = lerpf(0.12, w, lp)
	var top: float = lerpf(0.105, h + 0.008, lp)
	var edge: float = lerpf(0.105, 0.003 if t >= 0.16 else h, lp)
	var flat_part: float = lerpf(0.86, 0.22 if t >= 0.16 else 0.8, lp)
	# 敲打過程的凹凸
	var rough: float = 4.0 * p * (1.0 - p)
	hw *= 1.0 + 0.10 * rough * sin(t * 21.0 + 1.3)
	top *= 1.0 + 0.16 * rough * sin(t * 33.0)
	var x: float = t * length_of(id, p)
	if id == "pickaxe":
		var bow: float = -0.22 * lp * pow(absf(t * 2.0 - 1.0), 2.0)
		var out_: PackedVector3Array = PackedVector3Array()
		for c: Vector3 in [Vector3(x, edge, hw), Vector3(x, top, hw * flat_part), Vector3(x, top, -hw * flat_part), Vector3(x, edge, -hw), Vector3(x, -edge, -hw), Vector3(x, -top, -hw * flat_part), Vector3(x, -top, hw * flat_part), Vector3(x, -edge, hw)]:
			out_.append(c + Vector3(0, 0, -bow))
		return out_
	return PackedVector3Array([
		Vector3(x, edge, hw), Vector3(x, top, hw * flat_part), Vector3(x, top, -hw * flat_part), Vector3(x, edge, -hw),
		Vector3(x, -edge, -hw), Vector3(x, -top, -hw * flat_part), Vector3(x, -top, hw * flat_part), Vector3(x, -edge, hw)])
