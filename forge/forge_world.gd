class_name ForgeWorld
extends Node3D
## 鍛造室的 3D 佈景與演出，全部用基本幾何體。只負責呈現，不決定規則。

const SPOTS: Dictionary = {
	"smelt": {"steel": Vector3(-4.6, 1.25, 0.1), "look": Vector3(-3.6, 1.35, 0.0)},
	"furnace": {"steel": Vector3(-5.33, 1.2, 0.35), "look": Vector3(-3.9, 1.2, 0.0)},
	"anvil": {"steel": Vector3(-0.95, 1.205, 0.3), "look": Vector3(-0.1, 1.1, 0.0)},
	"quench": {"steel": Vector3(3.1, 1.9, 0.3), "look": Vector3(3.0, 1.0, 0.0)},
	"temper": {"steel": Vector3(-5.33, 1.75, 0.95), "look": Vector3(-3.9, 1.3, 0.0)},
	"grind": {"steel": Vector3(5.3, 1.62, 0.5), "look": Vector3(6.3, 1.25, 0.0)},
	"show": {"steel": Vector3(-1.05, 2.2, 1.6), "look": Vector3(0.0, 1.3, 0.5)},
}

var cam: Camera3D
var env: Environment
var moon: DirectionalLight3D
var steel: Node3D
var steel_mesh: MeshInstance3D
var steel_mat: StandardMaterial3D
var steel_light: OmniLight3D
var pbr: bool = Plus.on("pbr")      # 1.2 版的物理材質
var steel_pbr: ShaderMaterial
var finish: float = 0.0             # 0 黑皮、1 磨亮
var dof: Dof
var free: bool = false              # 自由工坊自己管鏡頭與鋼材
var hilt: Node3D
var pole: Node3D
var hammer: Node3D
var fire_light: OmniLight3D
var coal_mat: StandardMaterial3D
var sparks: CPUParticles3D
var burn_sparks: CPUParticles3D
var steam: CPUParticles3D
var grind_sparks: CPUParticles3D
var embers: CPUParticles3D
var wheel: Node3D
var bellows_top: Node3D
var liquids: Dictionary = {}
var spot: String = "smelt"
var shake: float = 0.0
var _cam_look: Vector3 = Vector3(-3.6, 1.35, 0.0)
var _move: Tween
var _swing: Tween
var _time: float = 0.0
var _fire: float = 0.4


func _ready() -> void:
	_build_environment()
	_build_room()
	_build_furnace()
	_build_anvil()
	_build_barrels()
	_build_grinder()
	_build_props()
	if free: _build_benches()
	Kit.merge(self, [bellows_top, hammer, wheel])      # 兩百多塊磚石併成一個網格
	if pbr:
		for n: Node3D in [bellows_top, hammer, wheel]:
			Kit.merge(n, [])
	_build_steel()
	_build_particles()
	cam = Camera3D.new()
	cam.fov = 44.0
	add_child(cam)
	cam.current = true
	_place_camera(1.0)
	dof = Dof.new()
	add_child(dof)
	apply_quality()
	Settings.changed.connect(apply_quality)


func apply_quality() -> void:
	env.glow_enabled = not Settings.low
	moon.shadow_enabled = not Settings.low
	fire_light.shadow_enabled = not Settings.low
	if pbr:
		env.ambient_light_energy = 1.55 if Settings.low else 1.15      # 低畫質沒有陰影與光暈，補亮
		for m: ShaderMaterial in [Kit.pbr_mat("room"), steel_pbr]:
			m.set_shader_parameter("fine", 0.0 if Settings.low else 1.0)


## kind：物理材質種類（見 pbr.gdshader），金屬自動算鐵
func _mat(c: Color, rough: float = 0.85, metal: float = 0.0, kind: int = -1) -> StandardMaterial3D:
	var m: StandardMaterial3D = StandardMaterial3D.new()
	m.albedo_color = c
	m.roughness = rough
	m.metallic = metal
	m.diffuse_mode = BaseMaterial3D.DIFFUSE_TOON
	m.specular_mode = BaseMaterial3D.SPECULAR_DISABLED if metal <= 0.0 else BaseMaterial3D.SPECULAR_SCHLICK_GGX
	if pbr and (kind >= 0 or metal > 0.0):
		m.set_meta("pbr", kind if kind >= 0 else 1)
	return m


## 把剛放好的道具標成某種物理材質
func _tag(kind: int) -> void:
	if pbr:
		get_child(-1).set_meta("pbr", kind)


func _add(parent: Node3D, mesh: Mesh, m: Material, pos: Vector3, rot: Vector3 = Vector3.ZERO) -> MeshInstance3D:
	var i: MeshInstance3D = MeshInstance3D.new()
	i.mesh = mesh
	i.material_override = m
	i.position = pos
	i.rotation_degrees = rot
	parent.add_child(i)
	return i


func _box(x: float, y: float, z: float) -> Mesh:
	return Kit.box(x, y, z)


func _cyl(top: float, bottom: float, h: float, seg: int = 14) -> Mesh:
	return Kit.cyl(top, bottom, h, seg)


func _build_environment() -> void:
	var e: Environment = Environment.new()
	env = e
	e.background_mode = Environment.BG_COLOR
	e.background_color = Color("#0b0b12")
	e.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	e.ambient_light_color = Color("#6b6f96")
	e.ambient_light_energy = 0.42
	e.tonemap_mode = Environment.TONE_MAPPER_LINEAR
	e.glow_enabled = true
	e.glow_intensity = 0.5
	e.glow_bloom = 0.04
	e.glow_hdr_threshold = 0.95
	var we: WorldEnvironment = WorldEnvironment.new()
	we.environment = e
	add_child(we)
	moon = DirectionalLight3D.new()
	moon.light_color = Color("#8fa6e0")
	moon.light_energy = 0.4
	moon.rotation_degrees = Vector3(-48, 28, 0)
	moon.shadow_enabled = true
	add_child(moon)
	var lamp: OmniLight3D = OmniLight3D.new()
	lamp.light_color = Color("#ffc58a")
	lamp.light_energy = 1.5
	lamp.omni_range = 8.0
	lamp.position = Vector3(2.0, 3.7, 1.7)
	add_child(lamp)
	var lamp2: OmniLight3D = lamp.duplicate()
	lamp2.position = Vector3(6.6, 3.5, 1.9)
	lamp2.light_energy = 1.1
	add_child(lamp2)
	if pbr:      # 物理材質的受光比卡通上色柔和，燈光補強
		lamp.light_energy = 3.1
		lamp2.light_energy = 2.6
		e.ambient_light_energy = 1.15
		moon.light_energy = 0.55


func _build_room() -> void:
	var rng: RandomNumberGenerator = RandomNumberGenerator.new()
	rng.seed = 11
	if pbr:      # 磚縫後面的灰泥
		var mortar: StandardMaterial3D = _mat(Color("#2a2322"), 0.9, 0.0, 4)
		_add(self, _box(26, 0.1, 7.4), mortar, Vector3(0, -0.13, 0.7))
		for m: Array in [[-5.8, 13.6, 2.4, 4.8], [7.6, 9.9, 2.4, 4.8], [1.8, 2.0, 1.05, 2.1]]:
			_add(self, _box(m[1], m[3], 0.1), mortar, Vector3(m[0], m[2], -2.46))
	# 石板地
	for ix: int in 23:
		for iz: int in 6:
			var g: float = rng.randf_range(0.17, 0.25)
			_add(self, _box(1.06, 0.12, 1.06), _mat(Color(g * 1.35, g * 1.22, g * 1.2), 0.85, 0.0, 4), Vector3(-11.8 + ix * 1.1, -0.06 + rng.randf_range(-0.015, 0.015), -1.9 + iz * 1.1))
	# 石牆
	for row: int in 8:
		var x: float = -12.4 + (0.45 if row % 2 == 1 else 0.0)
		while x < 12.5:
			var w: float = rng.randf_range(0.75, 1.15)
			var in_window: bool = row in [4, 5, 6] and x + w > 1.0 and x < 2.6
			if not in_window:
				var g: float = rng.randf_range(0.19, 0.29)
				_add(self, _box(w - 0.05, 0.55, 0.3), _mat(Color(g * 1.5, g * 1.22, g * 1.08), 0.85, 0.0, 4), Vector3(x + w / 2.0, 0.29 + row * 0.6, -2.4 + rng.randf_range(-0.04, 0.04)))
			x += w
	# 夜窗
	var sky: StandardMaterial3D = _mat(Color("#27365f"))
	sky.emission_enabled = true
	sky.emission = Color("#2b3f74")
	sky.emission_energy_multiplier = 0.7
	_add(self, _box(3.0, 2.2, 0.05), sky, Vector3(1.8, 3.35, -2.6))
	var moon_m: StandardMaterial3D = _mat(Color("#f2efd8"))
	moon_m.emission_enabled = true
	moon_m.emission = Color("#f2efd8")
	_add(self, _cyl(0.2, 0.2, 0.03, 24), moon_m, Vector3(2.0, 3.7, -2.55), Vector3(90, 0, 0))
	var wood: StandardMaterial3D = _mat(Color("#4a2f1f"), 0.85, 0.0, 3)
	var wood_dark: StandardMaterial3D = _mat(Color("#33211a"), 0.85, 0.0, 3)
	for v: Array in [[Vector3(1.8, 2.38, -2.2), _box(2.3, 0.14, 0.3)], [Vector3(1.8, 4.3, -2.2), _box(2.3, 0.14, 0.3)],
			[Vector3(0.7, 3.35, -2.2), _box(0.14, 1.9, 0.3)], [Vector3(2.9, 3.35, -2.2), _box(0.14, 1.9, 0.3)],
			[Vector3(1.8, 3.35, -2.3), _box(0.06, 1.9, 0.06)], [Vector3(1.8, 3.3, -2.3), _box(2.2, 0.06, 0.06)]]:
		_add(self, v[1], wood, v[0])
	# 木柱
	for x: float in [-7.6, -2.35, 4.45, 8.6]:
		_add(self, _box(0.32, 5.2, 0.32), wood_dark, Vector3(x, 2.6, -2.0))
	# 工具架：鎚、鉗、未完成的刀
	_add(self, _box(2.1, 0.12, 0.12), wood, Vector3(-1.0, 2.95, -2.1))
	var iron: StandardMaterial3D = _mat(Color("#5a5d66"), 0.45, 0.6)
	for i: int in 5:
		var tx: float = -1.8 + i * 0.4
		var l: float = [0.7, 0.9, 0.6, 1.0, 0.75][i]
		_add(self, _cyl(0.025, 0.025, l, 8), wood if i % 2 == 0 else iron, Vector3(tx, 2.9 - l / 2.0, -2.03))
		if i % 2 == 0:
			_add(self, _box(0.24, 0.12, 0.12), iron, Vector3(tx, 2.9 - l, -2.03))
		else:
			_add(self, _box(0.09, 0.2, 0.04), iron, Vector3(tx, 2.86 - l, -2.03))
	# 祖父的盾形招牌與層架
	_add(self, _box(2.3, 0.1, 0.4), wood, Vector3(5.9, 2.75, -2.05))
	for i: int in 5:
		_add(self, _cyl(0.1, 0.13, 0.28 + 0.06 * (i % 3), 10), _mat([Color("#6e3f2a"), Color("#3c4c55"), Color("#7a6a43"), Color("#54343b"), Color("#47553d")][i]), Vector3(5.05 + i * 0.42, 2.95, -2.05))
	# 木炭堆與礦石箱
	_add(self, _box(1.0, 0.5, 0.8), wood, Vector3(-6.9, 0.25, 0.9))
	for i: int in 22:
		_add(self, _box(0.2, 0.16, 0.22), _mat(Color("#151417"), 0.85, 0.0, 4), Vector3(-6.9 + rng.randf_range(-0.38, 0.38), 0.55 + rng.randf_range(0, 0.16), 0.9 + rng.randf_range(-0.28, 0.28)), Vector3(rng.randf_range(0, 90), rng.randf_range(0, 90), 0))


func _build_furnace() -> void:
	var rng: RandomNumberGenerator = RandomNumberGenerator.new()
	rng.seed = 5
	for row: int in 3:
		for i: int in 5:
			var g: float = rng.randf_range(0.2, 0.3)
			_add(self, _box(0.53, 0.3, 1.5), _mat(Color(g * 1.9, g * 1.1, g * 0.86), 0.85, 0.0, 4), Vector3(-5.4 + i * 0.56, 0.17 + row * 0.33, -0.35 + rng.randf_range(-0.02, 0.02)))
	var stone: StandardMaterial3D = _mat(Color("#49342e"), 0.85, 0.0, 4)
	_add(self, _box(0.3, 0.42, 1.5), stone, Vector3(-5.6, 1.2, -0.35))
	_add(self, _box(0.3, 0.42, 1.5), stone, Vector3(-2.95, 1.2, -0.35))
	_add(self, _box(2.9, 0.75, 0.35), stone, Vector3(-4.28, 1.35, -1.05))
	# 煙罩
	var hood: Mesh = _cyl(0.42, 1.75, 1.5, 4)
	_add(self, hood, _mat(Color("#33292b"), 0.85, 0.0, 1), Vector3(-4.28, 3.05, -1.15), Vector3(0, 45, 0))
	_add(self, _box(0.72, 1.6, 0.72), _mat(Color("#33292b"), 0.85, 0.0, 1), Vector3(-4.28, 4.4, -1.15))
	coal_mat = _mat(Color("#1c1210"))
	coal_mat.emission_enabled = true
	_add(self, _box(2.35, 0.12, 1.1), coal_mat, Vector3(-4.28, 1.05, -0.35))
	for i: int in 46:
		var m: Material = coal_mat if i % 3 != 0 else _mat(Color("#1a1415"))
		_add(self, _box(0.2, 0.15, 0.18), m, Vector3(-4.28 + rng.randf_range(-1.1, 1.1), 1.1 + rng.randf_range(0, 0.06), -0.38 + rng.randf_range(-0.5, 0.5)), Vector3(rng.randf_range(0, 90), rng.randf_range(0, 90), 0))
	fire_light = OmniLight3D.new()
	fire_light.light_color = Color("#ff8a3c")
	fire_light.omni_range = 7.5
	fire_light.position = Vector3(-4.2, 2.0, 0.7)
	fire_light.shadow_enabled = true
	add_child(fire_light)
	# 風箱
	var leather: StandardMaterial3D = _mat(Color("#5b3524"), 0.85, 0.0, 5)
	var wood: StandardMaterial3D = _mat(Color("#6a4429"), 0.85, 0.0, 3)
	_add(self, _box(0.95, 0.09, 0.75), wood, Vector3(-2.35, 0.55, -0.6))
	bellows_top = Node3D.new()
	bellows_top.position = Vector3(-2.82, 0.6, -0.6)
	add_child(bellows_top)
	_add(bellows_top, _box(0.9, 0.3, 0.62), leather, Vector3(0.46, 0.1, 0))
	_add(bellows_top, _box(1.15, 0.08, 0.75), wood, Vector3(0.56, 0.28, 0))


func _build_anvil() -> void:
	var iron: StandardMaterial3D = _mat(Color("#4d515c"), 0.38, 0.55)
	_add(self, _cyl(0.55, 0.62, 0.55, 12), _mat(Color("#4b2f20"), 0.85, 0.0, 3), Vector3(0, 0.27, 0.25))
	Scenery.anvil(self, Vector3(0, 0.53, 0.25), 1.12)
	_tag(1)
	hammer = Node3D.new()
	hammer.position = Vector3(0.95, 1.2, 0.95)
	hammer.rotation_degrees = Vector3(0, 32, 62)
	add_child(hammer)
	_add(hammer, _cyl(0.03, 0.036, 1.0, 8), _mat(Color("#7b5232"), 0.85, 0.0, 3), Vector3(-0.42, 0, 0), Vector3(0, 0, 90))
	_add(hammer, _box(0.19, 0.4, 0.2), iron, Vector3(-0.9, 0, 0))


func _build_barrels() -> void:
	for d: Array in [["water", 2.5, Color("#2f6f8f")], ["oil", 3.75, Color("#6d4a17")]]:
		var x: float = d[1]
		_add(self, _cyl(0.5, 0.44, 0.95, 16), _mat(Color("#53351f"), 0.85, 0.0, 3), Vector3(x, 0.47, 0.3))
		for y: float in [0.2, 0.75]:
			_add(self, _cyl(0.515, 0.51 if y > 0.5 else 0.475, 0.07, 16), _mat(Color("#3a3c44"), 0.5, 0.5), Vector3(x, y, 0.3))
		var m: StandardMaterial3D = _mat(d[2], 0.15, 0.1, 6)
		liquids[d[0]] = _add(self, _cyl(0.45, 0.45, 0.02, 16), m, Vector3(x, 0.95, 0.3))


func _build_grinder() -> void:
	var wood: StandardMaterial3D = _mat(Color("#5d3b25"), 0.85, 0.0, 3)
	for z: float in [0.0, 0.7]:
		_add(self, _box(0.12, 1.1, 0.12), wood, Vector3(5.95, 0.55, z - 0.1), Vector3(0, 0, -14))
		_add(self, _box(0.12, 1.1, 0.12), wood, Vector3(6.65, 0.55, z - 0.1), Vector3(0, 0, 14))
	wheel = Node3D.new()
	wheel.position = Vector3(6.3, 1.0, 0.25)
	add_child(wheel)
	_add(wheel, _cyl(0.55, 0.55, 0.26, 28), _mat(Color("#8d8478"), 0.95, 0.0, 4), Vector3.ZERO, Vector3(90, 0, 0))
	for i: int in 4:
		_add(wheel, _box(0.07, 0.9, 0.27), _mat(Color("#7b7267"), 0.85, 0.0, 4), Vector3.ZERO, Vector3(0, 0, i * 45))


func _build_props() -> void:
	Scenery.barrel(self, Vector3(-7.7, 0, -1.3), 1.15)
	_tag(3)
	Scenery.barrel(self, Vector3(-6.9, 0, -1.55), 0.95)
	_tag(3)
	Scenery.crate(self, Vector3(8.0, 0, -1.4), 1.1, 0.3)
	_tag(3)
	Scenery.crate(self, Vector3(7.95, 0.68, -1.4), 0.8, 0.7)
	_tag(3)
	Scenery.crate(self, Vector3(1.2, 0, -1.7), 0.95, 0.1)
	_tag(3)
	Scenery.pot(self, Vector3(1.35, 2.45, -2.1), Color("#f59ab0"))
	Scenery.lamp(self, Vector3(4.45, -0.2, -1.65))
	_tag(1)


## 自由工坊：左邊的材料桌、右邊的組裝台
func _build_benches() -> void:
	var wood: StandardMaterial3D = _mat(Color("#6a4429"), 0.85, 0.0, 3)
	var dark: StandardMaterial3D = _mat(Color("#3b261a"), 0.85, 0.0, 3)
	for x: float in [-10.0, 10.2]:
		for i: int in 4: _add(self, _box(2.9, 0.1, 0.3), wood, Vector3(x, 0.95, -0.35 + i * 0.32))
		for lx: float in [-1.3, 1.3]:
			for z: float in [-0.35, 0.6]: _add(self, _box(0.14, 0.92, 0.14), dark, Vector3(x + lx, 0.46, z))
		_add(self, _box(2.7, 0.08, 0.9), dark, Vector3(x, 0.3, 0.12))
		var l: OmniLight3D = OmniLight3D.new()
		l.light_color = Color("#ffcf9a")
		l.light_energy = 2.4 if pbr else 1.2
		l.omni_range = 6.0
		l.position = Vector3(x + (0.8 if x < 0.0 else -0.6), 3.3, 1.6)
		add_child(l)
	var g: RandomNumberGenerator = RandomNumberGenerator.new()      # 左右兩面牆
	g.seed = 4
	for x: float in [-12.3, 12.5]:
		for row: int in 8:
			for i: int in 6:
				var q: float = g.randf_range(0.19, 0.29)
				_add(self, _box(0.3, 0.55, 1.0), _mat(Color(q * 1.5, q * 1.22, q * 1.08), 0.85, 0.0, 4), Vector3(x + g.randf_range(-0.04, 0.04), 0.29 + row * 0.6, -2.2 + i * 1.06 + (0.5 if row % 2 else 0.0)))
	# 牆上的圖紙
	for i: int in 3:
		_add(self, _box(0.78, 1.0, 0.03), _mat(Color("#d9c7a0").darkened(0.06 * i), 0.9, 0.0, 0), Vector3(-10.9 + i * 0.92, 2.35 + 0.06 * (i % 2), -2.16), Vector3(0, 0, [-2.0, 1.5, -1.0][i]))
		_add(self, _box(0.05 + 0.03 * i, 0.72, 0.035), _mat(Color("#4a6a8a")), Vector3(-10.9 + i * 0.92, 2.35 + 0.06 * (i % 2), -2.14), Vector3(0, 0, 28))
	# 組裝台上的護手、皮料、木料
	for i: int in 4:
		_add(self, _cyl(0.05, 0.05, 0.42, 10), _mat([Color("#7a2f28"), Color("#7b5232"), Color("#33507e"), Color("#3c3338")][i], 0.85, 0.0, 5 if i != 1 else 3), Vector3(9.15 + i * 0.16, 1.05, -0.3), Vector3(90, 0, 0))
		_add(self, _box(0.08, 0.06, 0.34), _mat([Color("#d6a94c"), Color("#8d95a6"), Color("#c9784a"), Color("#4a4650")][i], 0.35, 0.6), Vector3(10.5 + i * 0.2, 1.03, -0.32), Vector3(0, 12 * i, 0))


func _build_steel() -> void:
	steel = Node3D.new()
	add_child(steel)
	steel_mat = _mat(Color("#54565c"), 0.42, 0.35)
	steel_mat.emission_enabled = true
	steel_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	steel_mesh = MeshInstance3D.new()
	steel_mesh.material_override = steel_mat
	if pbr:
		steel_pbr = Kit.pbr_new("room")
		steel_mesh.material_override = steel_pbr
	steel.add_child(steel_mesh)
	steel_light = OmniLight3D.new()
	steel_light.omni_range = 2.6
	steel_light.position = Vector3(0.7, 0.45, 0.3)
	steel_light.light_energy = 0.0
	steel.add_child(steel_light)
	hilt = Node3D.new()
	hilt.visible = false
	steel.add_child(hilt)
	pole = Node3D.new()
	pole.visible = false
	steel.add_child(pole)
	var brass: StandardMaterial3D = _mat(Color("#b58a3e"), 0.35, 0.5)
	_add(hilt, _box(0.07, 0.07, 0.52), brass, Vector3(0.3, 0, 0))
	_add(hilt, _cyl(0.045, 0.05, 0.46, 10), _mat(Color("#5a2a22"), 0.85, 0.0, 5), Vector3(0.05, 0, 0), Vector3(0, 0, 90))
	_add(hilt, Kit.ball(0.075, 12), brass, Vector3(-0.22, 0, 0))
	if pbr:
		Kit.merge(hilt, [])
	steel.visible = false


func _particles(n: int, life: float, c: Color, size: float, glow: bool = true) -> CPUParticles3D:
	var p: CPUParticles3D = CPUParticles3D.new()
	p.amount = n
	p.lifetime = life
	p.emitting = false
	p.mesh = _box(size, size, size)
	var m: StandardMaterial3D = _mat(c)
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	if not glow:
		m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	p.material_override = m
	add_child(p)
	return p


func _build_particles() -> void:
	sparks = _particles(46, 0.55, Color("#ffc65c"), 0.026)
	sparks.one_shot = true
	sparks.explosiveness = 1.0
	sparks.direction = Vector3(0, 1, 0.4)
	sparks.spread = 70.0
	sparks.initial_velocity_min = 2.0
	sparks.initial_velocity_max = 5.5
	burn_sparks = _particles(50, 0.6, Color("#fff6d8"), 0.022)
	burn_sparks.direction = Vector3.UP
	burn_sparks.spread = 60.0
	burn_sparks.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	burn_sparks.emission_box_extents = Vector3(0.5, 0.02, 0.1)
	burn_sparks.initial_velocity_min = 1.0
	burn_sparks.initial_velocity_max = 3.0
	grind_sparks = _particles(70, 0.45, Color("#ffb347"), 0.02)
	grind_sparks.position = Vector3(6.4, 1.56, 0.4)
	grind_sparks.direction = Vector3(1, 0.35, 0.2)
	grind_sparks.spread = 16.0
	grind_sparks.initial_velocity_min = 3.0
	grind_sparks.initial_velocity_max = 6.0
	embers = _particles(26, 1.9, Color("#ff8b35"), 0.024)
	embers.position = Vector3(-4.28, 1.15, -0.35)
	embers.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	embers.emission_box_extents = Vector3(1.0, 0.02, 0.4)
	embers.gravity = Vector3(0, 0.5, 0)
	embers.direction = Vector3.UP
	embers.initial_velocity_min = 0.3
	embers.initial_velocity_max = 1.0
	embers.emitting = true
	steam = _particles(44, 1.5, Color(0.85, 0.88, 0.92, 0.16), 0.24, false)
	steam.direction = Vector3.UP
	steam.spread = 24.0
	steam.gravity = Vector3(0, 0.8, 0)
	steam.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
	steam.emission_sphere_radius = 0.3
	steam.initial_velocity_min = 0.8
	steam.initial_velocity_max = 2.0
	steam.angle_max = 360.0


# ---- 供主程式呼叫 ----
func set_shape(id: String, p: float) -> void:
	steel_mesh.mesh = BladeMesh.build(id, p)
	# 讓鋼材中心固定在 steel 節點右側 1.05，長短變化時仍對準鐵砧與敲擊圈
	steel_mesh.position.x = 1.05 - BladeMesh.length_of(id, p) * 0.5
	hilt.position.x = steel_mesh.position.x
	steel_light.position.x = 1.05


func paint_heat(t: float) -> void:
	var c: Color = SteelColor.heat(t)
	var k: float = clampf((t - 520.0) / 200.0, 0.0, 1.0)
	steel_mat.albedo_color = Color("#54565c").lerp(Color.BLACK, k)
	steel_mat.metallic = 0.35 * (1.0 - k)
	steel_mat.emission = c
	steel_mat.emission_energy_multiplier = k
	steel_light.light_color = c.lightened(0.15)
	steel_light.light_energy = clampf((t - 600.0) / 260.0, 0.0, 2.4)
	if pbr:
		if t > 700.0:
			finish = 0.0      # 重新燒紅會長回氧化皮
		_steel(Color("#7c818c"), c, k)


func paint_temper(t: float) -> void:
	steel_mat.albedo_color = SteelColor.temper(t).darkened(0.45)
	steel_mat.metallic = 0.12
	steel_mat.roughness = 0.4
	steel_mat.emission = SteelColor.temper(t)
	steel_mat.emission_energy_multiplier = 0.62
	steel_light.light_energy = 0.0
	if pbr:      # 氧化膜的顏色染在金屬反光上；保留一點自發光，火候才看得清楚
		finish = maxf(finish, 0.8)
		_steel(SteelColor.temper(t), SteelColor.temper(t), 0.68)


func _steel(tint: Color, heat: Color, k: float) -> void:
	steel_pbr.set_shader_parameter("tint", tint)
	steel_pbr.set_shader_parameter("heat", heat)
	steel_pbr.set_shader_parameter("heat_k", k)
	steel_pbr.set_shader_parameter("finish", finish)


## 完工：磨亮的刀身
func polish() -> void:
	steel_mat.metallic = 0.4
	steel_mat.roughness = 0.3
	steel_mat.albedo_color = Color("#c9ced6")
	steel_mat.emission_energy_multiplier = 0.12
	if pbr:
		finish = 1.0
		_steel(Color("#a9afbb"), Color.BLACK, 0.0)


func go(to: String, time: float = 0.45, rot: Vector3 = Vector3.ZERO, medium: String = "") -> void:
	spot = to
	if _move:
		_move.kill()
	var target: Vector3 = SPOTS[to]["steel"]
	if to == "quench" and medium != "":
		target.x = 2.5 if medium == "water" else 3.75
	_move = create_tween().set_parallel(true).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	_move.tween_property(steel, "position", target, time)
	_move.tween_property(steel, "rotation_degrees", rot, time)


func swing(judgement: String, heat: float) -> void:
	if _swing:
		_swing.kill()
	hammer.position = Vector3(1.0, 1.36, 0.42)
	hammer.rotation_degrees = Vector3(0, 0, 3)
	_swing = create_tween()
	_swing.tween_property(hammer, "rotation_degrees:z", -52.0, 0.2).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	sparks.position = Vector3(0.1, 1.25, 0.4)
	sparks.amount = {"perfect": 60, "good": 34, "miss": 12}.get(judgement, 6)
	(sparks.material_override as StandardMaterial3D).albedo_color = SteelColor.heat(maxf(heat, 900.0)).lightened(0.2)
	if heat > 750.0:
		sparks.restart()
	shake = {"perfect": 0.05, "good": 0.03, "miss": 0.015}.get(judgement, 0.01)


## 完成後裝上握柄或木柄
func assemble(id: String, on: bool) -> void:
	hilt.visible = on and id in ["sword", "dagger"]
	pole.visible = on and id in ["spear", "axe", "pickaxe"]
	for c: Node in pole.get_children():
		c.queue_free()
	if not pole.visible:
		return
	var wood: StandardMaterial3D = _mat(Color("#7b5232"), 0.85, 0.0, 3)
	var x: float = steel_mesh.position.x
	if id == "spear":
		_add(pole, _cyl(0.05, 0.05, 1.7, 10), wood, Vector3(x - 0.7, 0, 0), Vector3(0, 0, 90))
	else:
		var at: float = x + (0.12 if id == "axe" else 0.75)
		_add(pole, _cyl(0.05, 0.06, 1.7, 10), wood, Vector3(at, 0, 0.62), Vector3(90, 0, 0))
	if pbr:
		Kit.merge(pole, [])


func splash(medium: String) -> void:
	steam.position = Vector3(2.5 if medium == "water" else 3.75, 1.0, 0.3)
	(steam.material_override as StandardMaterial3D).albedo_color = Color(0.85, 0.88, 0.92, 0.16) if medium == "water" else Color(0.55, 0.5, 0.45, 0.2)
	steam.emitting = true
	shake = 0.04


func screen_pos_of(p: Vector3) -> Vector2:
	return cam.unproject_position(p)


func _place_camera(w: float) -> void:
	_cam_look = _cam_look.lerp(SPOTS[spot]["look"], w)
	var off: Vector3 = Vector3(0.0, 2.35, 5.1)
	if Settings.values["shake"]:
		off += Vector3(randf_range(-1, 1), randf_range(-1, 1), 0) * shake
	cam.position = _cam_look + off
	cam.look_at(_cam_look + Vector3(0, 0.12, 0))


## furnace_ratio：爐溫 0 到 1；blowing：正在鼓風；grinding：0 或 1
func animate(dt: float, furnace_ratio: float, blowing: bool, grinding: bool) -> void:
	_time += dt
	shake = move_toward(shake, 0.0, dt * 0.25)
	if not free: _place_camera(1.0 - exp(-4.5 * dt))
	_fire = lerpf(_fire, furnace_ratio, 1.0 - exp(-5.0 * dt))
	var flicker: float = 1.0 + 0.09 * sin(_time * 11.0) + 0.07 * sin(_time * 17.3 + 1.0)
	coal_mat.emission = Color("#b32c08").lerp(Color("#ffb347"), _fire)
	coal_mat.emission_energy_multiplier = (0.55 + 0.9 * _fire) * flicker
	fire_light.light_energy = (1.3 + 2.6 * _fire) * flicker * ((2.1 if Settings.low else 1.35) if pbr else 1.0)
	embers.speed_scale = 0.7 + 1.6 * _fire
	bellows_top.rotation_degrees.z = 9.0 + (9.0 * sin(_time * 7.0) if blowing else 0.0)
	wheel.rotation.z -= dt * (13.0 if grinding else 0.0)
	grind_sparks.emitting = grinding
	if pbr:
		Kit.pbr_mat("room").set_shader_parameter("fire", (0.5 + 1.1 * _fire) * flicker)
		steel_pbr.set_shader_parameter("fire", (0.5 + 1.1 * _fire) * flicker)
		if grinding and finish < 1.0:      # 越磨越亮
			finish = minf(1.0, finish + dt * 0.12)
			steel_pbr.set_shader_parameter("finish", finish)
	if free: return
	dof.step(dt, not Settings.low, cam, steel.position + Vector3(1.0, 0, 0) if steel.visible else SPOTS[spot]["look"], Vector2(0.42, 0.3), 0.75)
	burn_sparks.position = steel.position + Vector3(1.05, 0.12, 0)
