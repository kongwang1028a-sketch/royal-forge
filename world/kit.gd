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
		m.metallic = metal
		if c.a < 1.0:
			m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
			m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
			m.cull_mode = BaseMaterial3D.CULL_DISABLED
		if glow > 0.0:
			m.emission_enabled = true
			m.emission = c
			m.emission_energy_multiplier = glow
		_mats[key] = m
	return _mats[key]


static func box(x: float, y: float, z: float) -> Mesh:
	var key: String = "b%.3f_%.3f_%.3f" % [x, y, z]
	if not _meshes.has(key):
		var b: BoxMesh = BoxMesh.new()
		b.size = Vector3(x, y, z)
		_meshes[key] = b
	return _meshes[key]


static func cyl(top: float, bottom: float, h: float, seg: int = 10) -> Mesh:
	var key: String = "c%.3f_%.3f_%.3f_%d" % [top, bottom, h, seg]
	if not _meshes.has(key):
		var c: CylinderMesh = CylinderMesh.new()
		c.top_radius = top
		c.bottom_radius = bottom
		c.height = h
		c.radial_segments = seg
		c.rings = 1
		_meshes[key] = c
	return _meshes[key]


static func ball(r: float, seg: int = 12) -> Mesh:
	var key: String = "s%.3f_%d" % [r, seg]
	if not _meshes.has(key):
		var s: SphereMesh = SphereMesh.new()
		s.radius = r
		s.height = r * 2.0
		s.radial_segments = seg
		s.rings = seg / 2
		_meshes[key] = s
	return _meshes[key]


static func prism(x: float, y: float, z: float) -> Mesh:
	var p: PrismMesh = PrismMesh.new()
	p.size = Vector3(x, y, z)
	return p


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
		m.next_pass = Sculpt.body_mat().next_pass
		_mats[key] = m
	return _mats[key]


## 手持武器，握把在原點，朝 +Z
static func weapon(recipe: String) -> Node3D:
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
	blade.material_override = steel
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


# ---- 佈景 ----
static func tree(p: Node3D, pos: Vector3, s: float, kind: String) -> Node3D:
	var n: Node3D = Node3D.new()
	n.position = pos
	n.scale = Vector3.ONE * s
	n.rotation.y = pos.x * 3.1
	p.add_child(n)
	match kind:
		"pine", "snowpine":
			var g: Color = Color("#355c45") if kind == "pine" else Color("#c9dbe6")
			add(n, cyl(0.14, 0.2, 1.0, 7), mat(Color("#5a3d2a")), Vector3(0, 0.5, 0))
			for i: int in 3:
				add(n, cyl(0.02, 1.15 - i * 0.28, 1.1, 8), mat(g.lightened(i * 0.06)), Vector3(0, 1.35 + i * 0.68, 0))
		"dead":
			add(n, cyl(0.07, 0.2, 2.4, 6), mat(Color("#3d332c")), Vector3(0, 1.2, 0))
			for i: int in 3:
				add(n, cyl(0.02, 0.06, 1.1, 5), mat(Color("#3d332c")), Vector3(0.32 * cos(i * 2.1), 1.7 + i * 0.25, 0.32 * sin(i * 2.1)), Vector3(48 * sin(i * 2.1), 0, -48 * cos(i * 2.1)))
		"swamp":
			add(n, cyl(0.12, 0.34, 1.6, 7), mat(Color("#43392c")), Vector3(0, 0.8, 0))
			add(n, ball(1.0, 8), mat(Color("#4b5f33")), Vector3(0, 2.0, 0))
			add(n, ball(0.7, 8), mat(Color("#5a6e3a")), Vector3(0.6, 1.6, 0.2))
		_:
			add(n, cyl(0.13, 0.2, 1.3, 7), mat(Color("#614330")), Vector3(0, 0.65, 0))
			add(n, ball(0.95, 8), mat(Color("#56794a")), Vector3(0, 1.95, 0))
			add(n, ball(0.7, 8), mat(Color("#658a52")), Vector3(0.5, 2.35, 0.1))
	return n


static func rock(p: Node3D, pos: Vector3, s: float, c: Color) -> void:
	add(p, box(1, 0.8, 0.9), mat(c), pos + Vector3(0, 0.25 * s, 0), Vector3(pos.x * 31, pos.z * 47, 14)).scale = Vector3.ONE * s
	add(p, box(0.6, 0.5, 0.6), mat(c.darkened(0.12)), pos + Vector3(0.55 * s, 0.14 * s, 0.2 * s), Vector3(10, pos.x * 60, 8)).scale = Vector3.ONE * s


static func house(p: Node3D, pos: Vector3, w: float, d: float, h: float, wall: Color, roof: Color, sign_: String = "") -> void:
	var n: Node3D = Node3D.new()
	n.position = pos
	p.add_child(n)
	add(n, box(w, h, d), mat(wall), Vector3(0, h / 2.0, 0))
	add(n, box(w + 0.1, 0.35, d + 0.1), mat(Color("#7d7670")), Vector3(0, 0.17, 0))
	for x: float in [-w / 2.0, 0.0, w / 2.0]:
		add(n, box(0.16, h, 0.12), mat(Color("#4d3324")), Vector3(x, h / 2.0, d / 2.0 + 0.02))
	add(n, box(w, 0.16, 0.12), mat(Color("#4d3324")), Vector3(0, h - 0.1, d / 2.0 + 0.02))
	add(n, prism(d + 0.9, h * 0.62, w + 0.7), mat(roof), Vector3(0, h * 1.31, 0), Vector3(0, 90, 0))
	add(n, box(1.0, 1.7, 0.1), mat(Color("#5c3a24")), Vector3(-w * 0.25, 0.85, d / 2.0 + 0.06))
	for k: int in (2 if w > 5.5 else 1):
		add(n, box(0.85, 0.8, 0.1), mat(Color("#ffcf7d"), 0.9, 0.0, 0.75), Vector3(w * (0.25 - 0.0) - k * 1.15 + (0.3 if w > 5.5 else 0.0), 1.45, d / 2.0 + 0.06))
	if sign_ != "":
		label(n, sign_, Vector3(-w * 0.25, 2.25, d / 2.0 + 0.35), 42, Color("#ffe6bd"))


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
	l.position = pos
	p.add_child(l)
	return l


static func fire(p: Node3D, pos: Vector3) -> OmniLight3D:
	for i: int in 4:
		add(p, cyl(0.06, 0.07, 0.9, 6), mat(Color("#4a3020")), pos + Vector3(0, 0.12, 0), Vector3(82, i * 45, 0))
	add(p, cyl(0.02, 0.24, 0.7, 7), mat(Color("#ff8a2e"), 1.0, 0.0, 1.2), pos + Vector3(0, 0.45, 0), Vector3.ZERO, false)
	add(p, cyl(0.01, 0.13, 0.45, 6), mat(Color("#ffd873"), 1.0, 0.0, 1.3), pos + Vector3(0, 0.38, 0.12), Vector3.ZERO, false)
	var l: OmniLight3D = OmniLight3D.new()
	l.light_color = Color("#ff9d4a")
	l.light_energy = 2.2
	l.omni_range = 9.0
	l.position = pos + Vector3(0, 1.4, 0)
	p.add_child(l)
	return l
