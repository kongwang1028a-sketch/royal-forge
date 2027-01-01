class_name Kit
extends RefCounted
## 共用的幾何體與材質工具，材質會重複使用以減少繪製負擔。

static var _mats: Dictionary = {}
static var _meshes: Dictionary = {}


static func mat(c: Color, rough: float = 0.9, metal: float = 0.0, glow: float = 0.0) -> StandardMaterial3D:
	var key: String = "%s_%.2f_%.2f_%.2f" % [c.to_html(), rough, metal, glow]
	if not _mats.has(key):
		var m: StandardMaterial3D = StandardMaterial3D.new()
		m.albedo_color = c
		m.roughness = rough
		m.metallic = 0.0 if glow <= 0.0 else metal
		m.diffuse_mode = BaseMaterial3D.DIFFUSE_TOON
		m.specular_mode = BaseMaterial3D.SPECULAR_DISABLED
		if c.a < 1.0:
			m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
			m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
			m.cull_mode = BaseMaterial3D.CULL_DISABLED
		if glow > 0.0:
			m.emission_enabled = true
			m.emission = c
			m.emission_energy_multiplier = glow
		elif c.a >= 1.0:
			Sculpt.outline(m, 0.014)
		_mats[key] = m
	return _mats[key]


## 圓角方塊
static func box(x: float, y: float, z: float) -> Mesh:
	var key: String = "b%.3f_%.3f_%.3f" % [x, y, z]
	if not _meshes.has(key):
		var s: Sculpt = Sculpt.new()
		s.rbox(Vector3.ZERO, Vector3(x, y, z), Color.WHITE)
		_meshes[key] = s.mesh()
	return _meshes[key]


static func cyl(top: float, bottom: float, h: float, seg: int = 10) -> Mesh:
	var key: String = "c%.3f_%.3f_%.3f_%d" % [top, bottom, h, seg]
	if not _meshes.has(key):
		var s: Sculpt = Sculpt.new()
		var b: float = minf(0.04, h * 0.2)
		s.loft([Vector3(0, -h / 2, 0), Vector3(0, -h / 2 + b, 0), Vector3(0, h / 2 - b, 0), Vector3(0, h / 2, 0)], [maxf(0.002, bottom - b * 0.7), bottom, maxf(0.003, top), maxf(0.002, top - b * 0.7)], Color.WHITE, seg, seg < 6)
		_meshes[key] = s.mesh()
	return _meshes[key]


static func ball(r: float, seg: int = 12) -> Mesh:
	var key: String = "s%.3f_%d" % [r, seg]
	if not _meshes.has(key):
		var s: Sculpt = Sculpt.new()
		s.ball(Vector3.ZERO, Vector3(r, r, r), Color.WHITE, Vector3.ZERO, 1.0, seg)
		_meshes[key] = s.mesh()
	return _meshes[key]


## 物理材質。where：room 鍛造室、sky 戶外，決定金屬反射的景色
static func pbr_mat(where: String) -> ShaderMaterial:
	var key: String = "pbr_" + where
	if not _mats.has(key):
		_mats[key] = pbr_new(where)
		(_mats[key] as ShaderMaterial).set_shader_parameter("tint", Color("#c9d2e0") if where == "sky" else Color.WHITE)
	return _mats[key]


static func pbr_new(where: String) -> ShaderMaterial:
	var m: ShaderMaterial = ShaderMaterial.new()
	m.shader = load("res://world/pbr.gdshader")
	m.set_shader_parameter("surface", load("res://assets/pbr/surface.png"))
	m.set_shader_parameter("env_map", load("res://assets/pbr/%s.png" % where))
	m.set_shader_parameter("fine", 0.0 if Settings.low else 1.0)
	return m


static func add(parent: Node3D, mesh: Mesh, m: Material, pos: Vector3 = Vector3.ZERO, rot: Vector3 = Vector3.ZERO, shadow: bool = true) -> MeshInstance3D:
	var i: MeshInstance3D = MeshInstance3D.new()
	i.mesh = mesh
	i.material_override = m
	i.position = pos
	i.rotation_degrees = rot
	if not shadow:
		i.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(i)
	return i


## 腳下的圓影：低畫質沒有即時陰影，用它代替
static func blob(parent: Node3D, r: float, pos: Vector3 = Vector3.ZERO) -> void:
	var i: MeshInstance3D = add(parent, _blob_mesh(), blob_mat(), pos + Vector3(0, 0.025, 0), Vector3.ZERO, false)
	i.scale = Vector3(r, 1, r)
	i.add_to_group("blob")
	i.visible = Settings.low


static func blob_mat() -> StandardMaterial3D:
	return mat(Color(0.05, 0.03, 0.09, 0.3))


static func _blob_mesh() -> Mesh:
	if not _meshes.has("blob"):
		var s: Sculpt = Sculpt.new()
		var pts: Array = []
		for i: int in 18:
			pts.append(Vector3(cos(TAU * i / 18.0), 0, sin(TAU * i / 18.0)))
		s.poly(pts, Vector3.UP, [Color.WHITE])
		_meshes["blob"] = s.mesh()
	return _meshes["blob"]


## 貼地扇形，angle 為全角度（360 為圓）；朝 +Z
static func fan(radius: float, angle: float, inner: float = 0.0) -> ArrayMesh:
	var st: SurfaceTool = SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var n: int = maxi(8, int(angle / 9.0))
	var half: float = deg_to_rad(angle) / 2.0
	for i: int in n:
		var a: float = lerpf(-half, half, float(i) / n)
		var b: float = lerpf(-half, half, float(i + 1) / n)
		var va: Vector3 = Vector3(sin(a), 0, cos(a))
		var vb: Vector3 = Vector3(sin(b), 0, cos(b))
		for v: Vector3 in [va * inner, va * radius, vb * radius, va * inner, vb * radius, vb * inner]:
			st.add_vertex(v)
	return st.commit()


## 和人物一致的卡通材質與描邊
static func _toon(c: Color) -> StandardMaterial3D:
	var key: String = "toon" + c.to_html()
	if not _mats.has(key):
		var m: StandardMaterial3D = StandardMaterial3D.new()
		m.albedo_color = c
		m.diffuse_mode = BaseMaterial3D.DIFFUSE_TOON
		m.specular_mode = BaseMaterial3D.SPECULAR_DISABLED
		m.cull_mode = BaseMaterial3D.CULL_DISABLED
		Sculpt.outline(m, 0.011)
		_mats[key] = m
	return _mats[key]


## 握把與護手：刀身根部在原點，握把往 −X。parts 是玩家在工作台選的樣式
static func hilt(p: Node3D, recipe: String, parts: Dictionary) -> void:
	var g: int = int(parts.get("guard", 0))
	var k: int = int(parts.get("grip", 0))
	var wrap: StandardMaterial3D = _toon([Color("#7a2f28"), Color("#7b5232"), Color("#33507e"), Color("#3c3338")][k])
	var brass: StandardMaterial3D = _toon([Color("#d6a94c"), Color("#8d95a6"), Color("#c9784a"), Color("#4a4650")][g])
	if recipe in ["sword", "dagger"]:
		var l: float = 0.48 if recipe == "sword" else 0.38
		match g:
			0: add(p, box(0.07, 0.075, 0.5 if recipe == "sword" else 0.34), brass)
			1: add(p, cyl(0.17, 0.17, 0.045, 20), brass, Vector3.ZERO, Vector3(0, 0, 90))
			2:
				for z: float in [-1.0, 1.0]: add(p, box(0.06, 0.07, 0.28), brass, Vector3(0.045, 0, 0.12 * z), Vector3(0, -24 * z, 0))
			3: add(p, box(0.1, 0.08, 0.2), brass)
		add(p, cyl(0.04, 0.046, l, 10), wrap, Vector3(-l / 2.0 - 0.02, 0, 0), Vector3(0, 0, 90))
		if k >= 2:      # 纏繩、金線
			for i: int in 5: add(p, cyl(0.05, 0.05, 0.018, 10), brass if k == 3 else _toon(Color("#dfe6f0")), Vector3(-0.08 - i * l * 0.19, 0, 0), Vector3(0, 0, 90 + 8))
		match int(parts.get("pommel", 0)):
			0: add(p, ball(0.068, 12), brass, Vector3(-l - 0.05, 0, 0))
			1: add(p, cyl(0.085, 0.085, 0.05, 16), brass, Vector3(-l - 0.06, 0, 0), Vector3(90, 0, 0))
			2: add(p, ball(0.06, 5), _toon(Color("#4fb0c8")), Vector3(-l - 0.05, 0, 0))
	elif recipe == "spear":
		add(p, cyl(0.045, 0.045, 1.9, 10), wrap, Vector3(-0.98, 0, 0), Vector3(0, 0, 90))
		add(p, cyl(0.058 + 0.012 * (g % 2), 0.05, 0.16, 12), brass, Vector3(-0.06, 0, 0), Vector3(0, 0, -90))
		if g >= 2: add(p, cyl(0.06, 0.06, 0.05, 12), brass, Vector3(-0.28, 0, 0), Vector3(0, 0, 90))
	else:
		var x: float = 0.13 if recipe == "axe" else float(Billet.LENGTH["pickaxe"]) / 2.0
		add(p, cyl(0.05, 0.058, 1.7, 10), wrap, Vector3(x, 0, 0.62), Vector3(90, 0, 0))
		add(p, cyl(0.066, 0.066, 0.09, 12), brass, Vector3(x, 0, 0.17), Vector3(90, 0, 0))
		if g >= 2: add(p, cyl(0.066, 0.066, 0.06, 12), brass, Vector3(x, 0, 1.4), Vector3(90, 0, 0))


## 玩家在工坊親手打的武器，照存下來的外形重建
static func crafted(w: Dictionary) -> Node3D:
	var id: String = w["recipe"]
	var b: Billet = Billet.unpack(id, w["geo"])
	if b == null:
		return null
	var root: Node3D = Node3D.new()
	var p: Node3D = Node3D.new()
	root.add_child(p)
	match id:
		"sword", "dagger":
			p.rotation_degrees = Vector3(90, -90, 0)
			p.scale = Vector3.ONE * 0.62
			p.position.z = 0.17
		"spear":
			p.rotation_degrees = Vector3(0, -90, 0)
			p.scale = Vector3.ONE * 0.62
			p.position.z = 1.28
		"axe":
			p.rotation_degrees = Vector3(0, 0, -90)
			p.scale = Vector3.ONE * 0.55
			p.position = Vector3(0, 0.06, 0.78)
		"pickaxe":
			p.rotation_degrees = Vector3(0, 0, 90)
			p.scale = Vector3.ONE * 0.6
			p.position = Vector3(0, -0.45, 0.8)
	var blade: MeshInstance3D = MeshInstance3D.new()
	blade.mesh = b.mesh(false)
	blade.material_override = pbr_mat("sky") if Plus.on("pbr") else _toon(Color("#c9d2e0"))
	p.add_child(blade)
	if id in ["axe", "pickaxe"]:      # 木柄沿用原本的位置
		var c: Color = [Color("#7a2f28"), Color("#7b5232"), Color("#33507e"), Color("#3c3338")][int((w.get("parts", {}) as Dictionary).get("grip", 1))]
		add(root, cyl(0.032, 0.036, 1.1, 8), _toon(c), Vector3(0, 0, 0.35), Vector3(90, 0, 0))
	else:
		hilt(p, id, w.get("parts", {}))
	return root


## 手持武器，握把在原點，朝 +Z。w 是存檔裡的武器資料，有外形就照外形做
static func weapon(recipe: String, w: Dictionary = {}) -> Node3D:
	if w.has("geo") and w["recipe"] == recipe:
		var made: Node3D = crafted(w)
		if made: return made
	var root: Node3D = Node3D.new()
	var steel: StandardMaterial3D = _toon(Color("#c9d2e0"))
	var wood: StandardMaterial3D = _toon(Color("#7b5232"))
	var brass: StandardMaterial3D = _toon(Color("#d6a94c"))
	if recipe == "hammer":      # 魔王的大鐵鎚
		var h: Sculpt = Sculpt.new()
		h.loft([Vector3(0, 0, -0.35), Vector3(0, 0, 0.95)], [0.034, 0.03], Color("#4a2f3a"), 10)
		for i: int in 5:
			h.loft([Vector3(0, 0, -0.3 + i * 0.12), Vector3(0, 0, -0.27 + i * 0.12)], [0.042, 0.042], Color("#c9984a"), 10)
		h.ball(Vector3(0, 0, 0.95), Vector3(0.17, 0.3, 0.17), Color("#5b5468"), Vector3.ZERO, 0.4, 16)
		for y: float in [-1.0, 1.0]:
			h.ball(Vector3(0, 0.27 * y, 0.95), Vector3(0.2, 0.07, 0.2), Color("#c9984a"), Vector3.ZERO, 0.4, 16)
		h.glow().ball(Vector3(0.165, 0, 0.95), Vector3(0.02, 0.12, 0.06), Color("#ff6a3c"))
		h.glow().ball(Vector3(-0.165, 0, 0.95), Vector3(0.02, 0.12, 0.06), Color("#ff6a3c"))
		h.put(root)
		return root
	var blade: MeshInstance3D = MeshInstance3D.new()
	blade.mesh = BladeMesh.build(recipe, 1.0)
	blade.material_override = pbr_mat("sky") if Plus.on("pbr") else steel
	root.add_child(blade)
	match recipe:
		"sword", "dagger":
			blade.rotation_degrees = Vector3(90, -90, 0)
			blade.scale = Vector3.ONE * 0.62
			add(root, box(0.06, 0.28, 0.06), brass, Vector3(0, 0, 0.16))
			add(root, cyl(0.032, 0.036, 0.3, 8), wood, Vector3.ZERO, Vector3(90, 0, 0))
		"spear":
			blade.rotation_degrees = Vector3(0, -90, 0)
			blade.scale = Vector3.ONE * 0.6
			blade.position.z = 1.15
			add(root, cyl(0.03, 0.03, 2.1, 8), wood, Vector3(0, 0, 0.15), Vector3(90, 0, 0))
		"axe":
			blade.rotation_degrees = Vector3(0, -90, 90)
			blade.scale = Vector3.ONE * 0.55
			blade.rotation_degrees = Vector3(0, 0, -90)
			blade.position = Vector3(0, 0.06, 0.78)
			add(root, cyl(0.032, 0.036, 1.1, 8), wood, Vector3(0, 0, 0.35), Vector3(90, 0, 0))
		"pickaxe":
			blade.rotation_degrees = Vector3(0, 0, 90)
			blade.scale = Vector3.ONE * 0.6
			blade.position = Vector3(0, -0.45, 0.8)
			add(root, cyl(0.032, 0.036, 1.1, 8), wood, Vector3(0, 0, 0.35), Vector3(90, 0, 0))
	return root


## 把 root 底下不會動的網格合併：一般顏色全部併成一個頂點上色網格，發光與半透明依材質分開
static func merge(root: Node3D, skip: Array) -> void:
	var tools: Dictionary = {}
	var old: Array[MeshInstance3D] = []
	var todo: Array[Node] = root.get_children()
	while not todo.is_empty():
		var n: Node = todo.pop_back()
		if n in skip or not n is Node3D or n is CPUParticles3D or not ((n as Node3D).visible or n.is_in_group("blob")):
			continue
		todo.append_array(n.get_children())
		if not n is MeshInstance3D or (n as MeshInstance3D).mesh == null:
			continue
		var mi: MeshInstance3D = n
		var tr: Transform3D = mi.transform
		var p: Node = mi.get_parent()
		while p != root:
			tr = (p as Node3D).transform * tr
			p = p.get_parent()
		var nb: Transform3D = Transform3D(tr.basis.inverse().transposed(), Vector3.ZERO)
		for q: int in mi.mesh.get_surface_count():
			var arr: Array = (mi.mesh.get_meta("arr") as Array)[q] if mi.mesh.has_meta("arr") else mi.mesh.surface_get_arrays(q)
			var mm: Material = mi.material_override if mi.material_override else mi.mesh.surface_get_material(q)
			var steel: bool = mm is ShaderMaterial and mm != Sculpt.body_mat()      # 陳列架、地上插的武器
			var m: StandardMaterial3D = Sculpt.scene_mat() if mm == Sculpt.body_mat() or steel else mm as StandardMaterial3D
			var v: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
			var col: PackedColorArray = PackedColorArray()
			var kind: int = int(mi.get_meta("pbr", m.get_meta("pbr", -1)))
			var plain: bool = not m.emission_enabled and m.transparency == BaseMaterial3D.TRANSPARENCY_DISABLED and m.shading_mode != BaseMaterial3D.SHADING_MODE_UNSHADED
			if m.vertex_color_use_as_albedo and arr[Mesh.ARRAY_COLOR] != null:
				col = arr[Mesh.ARRAY_COLOR]
			else:
				col.resize(v.size())
				col.fill(m.albedo_color if plain else Color.WHITE)
			var key: Array = [mm, mi.cast_shadow] if steel else [pbr_mat("room"), mi.cast_shadow] if plain and kind >= 0 else [(Sculpt.scene_mat() if mi.cast_shadow else Sculpt.flat_mat()) if plain else m, mi.cast_shadow]
			if not tools.has(key):
				tools[key] = [PackedVector3Array(), PackedVector3Array(), PackedColorArray(), PackedInt32Array(), PackedVector2Array(), PackedVector2Array()]
			var t: Array = tools[key]
			var av: PackedVector3Array = t[0]
			var an: PackedVector3Array = t[1]
			var ac: PackedColorArray = t[2]
			var ai: PackedInt32Array = t[3]
			var au: PackedVector2Array = t[4]
			var ak: PackedVector2Array = t[5]
			t.fill(null)      # 放掉舊的參照，附加時就不必整份複製
			var base: int = av.size()
			av.append_array(tr * v)
			an.append_array(nb * (arr[Mesh.ARRAY_NORMAL] as PackedVector3Array))
			ac.append_array(col)
			var idx: PackedInt32Array = arr[Mesh.ARRAY_INDEX] if arr[Mesh.ARRAY_INDEX] != null else PackedInt32Array(range(v.size()))
			if base > 0:
				idx = idx.duplicate()
				for i: int in idx.size():
					idx[i] += base
			ai.append_array(idx)
			if steel:
				au.append_array(arr[Mesh.ARRAY_TEX_UV])
				ak.append_array(arr[Mesh.ARRAY_TEX_UV2])
			elif kind >= 0:      # 模型上的位置與材質種類；木紋順著最長的一邊
				var sc: Vector3 = tr.basis.get_scale()
				var long: int = (mi.mesh.get_aabb().size * sc).max_axis_index()
				var shift: Vector3 = Vector3(tr.origin.z * 1.7, tr.origin.x * 1.3, tr.origin.y * 2.1)
				for i: int in v.size():
					var r: Vector3 = v[i] * sc
					r = (Vector3(r.x, r.y, r.z) if long == 0 else (Vector3(r.y, r.z, r.x) if long == 1 else Vector3(r.z, r.x, r.y))) + shift
					au.append(Vector2(r.x, r.y))
					ak.append(Vector2(r.z, 1.0 if kind == 3 and col[i].s < 0.22 else float(kind)))      # 木桶上的灰色部分是鐵箍
			tools[key] = [av, an, ac, ai, au, ak]
		old.append(mi)
	for key: Array in tools:
		var t: Array = tools[key]
		var arr: Array = []
		arr.resize(Mesh.ARRAY_MAX)
		arr[Mesh.ARRAY_VERTEX] = t[0]
		arr[Mesh.ARRAY_NORMAL] = t[1]
		arr[Mesh.ARRAY_COLOR] = t[2]
		arr[Mesh.ARRAY_INDEX] = t[3]
		if not (t[4] as PackedVector2Array).is_empty():
			arr[Mesh.ARRAY_TEX_UV] = t[4]
			arr[Mesh.ARRAY_TEX_UV2] = t[5]
		var am: ArrayMesh = ArrayMesh.new()
		am.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
		var out: MeshInstance3D = MeshInstance3D.new()
		out.mesh = am
		out.material_override = key[0]
		out.cast_shadow = key[1]
		if not key[1]:
			out.layers = 2      # 地面類，水面反射時不畫
		root.add_child(out)
		if key[0] == blob_mat():
			out.add_to_group("blob")
			out.visible = Settings.low
	for mi: MeshInstance3D in old:
		mi.mesh = null
		mi.visible = false
		mi.remove_from_group("blob")


static func label(p: Node3D, text: String, pos: Vector3, size: int = 40, c: Color = Color.WHITE) -> Label3D:
	var l: Label3D = Label3D.new()
	l.text = text
	l.font = preload("res://assets/fonts/NotoSansTC-Bold.otf")
	l.font_size = size
	l.pixel_size = 0.0075
	l.outline_size = 12
	l.modulate = c
	l.outline_modulate = Color(0.06, 0.04, 0.05, 0.9)
	l.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	l.no_depth_test = true
	l.layers = 2
	l.position = pos
	p.add_child(l)
	return l


static func fire(p: Node3D, pos: Vector3) -> OmniLight3D:
	Scenery.campfire(p, pos)
	var l: OmniLight3D = OmniLight3D.new()
	l.light_color = Color("#ff9d4a")
	l.light_energy = 2.2
	l.omni_range = 9.0
	l.position = pos + Vector3(0, 1.4, 0)
	p.add_child(l)
	return l
