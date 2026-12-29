class_name Stage
extends Node3D
## 一個可以走動的地點：佈景、碰撞、互動點、敵人、投射物、鏡頭、日夜光線。

signal interact(item: Dictionary)
signal player_dead(pos: Vector3)
signal boss_down(id: String)

var id: String
var data: Dictionary
var half: Vector2
var safe: bool = false
var player: Player
var companion: Companion
var enemies: Array[Enemy] = []
var shots: Array[Dictionary] = []
var circles: Array[Vector3] = []      # x, z, 半徑
var rects: Array[Rect2] = []
var items: Array[Dictionary] = []
var people: Dictionary = {}
var boss: Enemy
var cam: Camera3D
var env: Environment
var sun: DirectionalLight3D
var lantern: OmniLight3D
var shake: float = 0.0
var hitstop: float = 0.0
var focus: Vector3 = Vector3.INF       # 對話時鏡頭看向的位置
var numbers: Array[Label3D] = []
var sparks: CPUParticles3D
var dodge_msg: float = 0.0
var rule_t: float = 0.0
var lock_ring: MeshInstance3D
var trees: Array[Node3D] = []


static func create(id_: String, spawn: String) -> Stage:
	var s: Stage = Stage.new()
	s.id = id_
	s.data = Game.load_json("stages")[id_]
	s.half = Vector2(s.data["size"][0], s.data["size"][1]) / 2.0
	s.safe = s.data.get("safe", false) or s.data.get("indoor", false)
	s._build()
	var p: Array = s.data["spawns"].get(spawn, s.data["spawns"].values()[0])
	s.player = Player.new()
	s.player.stage = s
	s.player.refresh_weapon()
	s.player.max_hp = float(Game.st["max_hp"])
	s.player.hp = clampf(float(Game.st["hp"]), 1.0, s.player.max_hp)
	s.player.position = Vector3(p[0], 0, p[1])
	s.add_child(s.player)
	s.lantern = OmniLight3D.new()
	s.lantern.light_color = Color("#ffc07a")
	s.lantern.omni_range = 8.0
	s.lantern.position.y = 2.4
	s.player.add_child(s.lantern)
	if String(Game.st["companion"]) != "" and Game.away() or (String(Game.st["companion"]) != "" and id_ in ["swamp"]):
		s.companion = Companion.create(Game.st["companion"])
		s.companion.stage = s
		s.companion.position = s.resolve(s.player.position + Vector3(-1.2, 0, 0.6), 0.4)
		s.add_child(s.companion)
	s._spawn_enemies()
	s._spawn_people()
	s._cam(1.0)
	return s


# ---- 建立佈景 ----
func _build() -> void:
	env = Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	env.tonemap_white = 1.6
	env.glow_enabled = true
	env.glow_intensity = 0.4
	env.glow_hdr_threshold = 1.0
	if data.has("fog"):
		env.fog_enabled = true
		env.fog_light_color = Color(data["fog"])
		env.fog_density = 0.012
		env.fog_sky_affect = 1.0
	var we: WorldEnvironment = WorldEnvironment.new()
	we.environment = env
	add_child(we)
	sun = DirectionalLight3D.new()
	sun.shadow_enabled = true
	sun.directional_shadow_max_distance = 40.0
	sun.directional_shadow_mode = DirectionalLight3D.SHADOW_ORTHOGONAL
	add_child(sun)
	cam = Camera3D.new()
	cam.fov = 38.0
	add_child(cam)
	cam.current = true
	sparks = CPUParticles3D.new()
	sparks.mesh = Kit.box(0.07, 0.07, 0.07)
	sparks.material_override = Kit.mat(Color("#ffd98a"), 1, 0, 1.5)
	sparks.amount = 16
	sparks.lifetime = 0.35
	sparks.one_shot = true
	sparks.explosiveness = 1.0
	sparks.emitting = false
	sparks.spread = 180.0
	sparks.initial_velocity_min = 3.0
	sparks.initial_velocity_max = 6.0
	add_child(sparks)
	lock_ring = Kit.add(self, Kit.fan(1.0, 360, 0.86), Kit.mat(Color(1, 0.8, 0.4, 0.8)), Vector3.ZERO, Vector3.ZERO, false)
	lock_ring.visible = false
	var ground: Color = Color(data["ground"])
	var rng: RandomNumberGenerator = RandomNumberGenerator.new()
	rng.seed = int(data.get("seed", 1))
	Kit.add(self, Kit.box(half.x * 2 + 30, 0.2, half.y * 2 + 30), Kit.mat(ground.darkened(0.12)), Vector3(0, -0.12, 0))
	for i: int in (0 if id == "town" else int(half.x * half.y / 6.0)):
		var g: Color = ground.lightened(0.03 * rng.randi_range(0, 1)) if rng.randf() < 0.55 else ground.darkened(0.03 * rng.randi_range(1, 2))
		Kit.add(self, Kit.box(2.6, 0.02, 2.0), Kit.mat(g), Vector3(rng.randf_range(-half.x, half.x), -0.012 + rng.randf() * 0.006, rng.randf_range(-half.y, half.y)), Vector3(0, rng.randf_range(0, 90) if not data.get("indoor", false) else 0.0, 0), false)
	if data.get("indoor", false):
		_shop()
	elif id == "town":
		_town()
	else:
		_wild(rng)
	for it: Dictionary in data["interact"]:
		_add_item(it.duplicate())
	for i: int in (data.get("mines", []) as Array).size():
		var m: Array = data["mines"][i]
		_add_mine(i, Vector3(m[0], 0, m[1]))
	_merge_static()
	var d: Dictionary = Game.st["drop"]
	if not d.is_empty() and d["stage"] == id:
		_add_drop(d)
	_light(1.0)


## 把不會動的佈景依材質合併成少數幾個網格，減少繪製次數（網頁版特別需要）
func _merge_static() -> void:
	var skip: Array = [lock_ring, _shelf]
	skip.append_array(trees)
	for it: Dictionary in items:
		if it.has("node"):
			skip.append(it["node"])
	var tools: Dictionary = {}
	var old: Array[MeshInstance3D] = []
	var todo: Array[Node] = get_children()
	while not todo.is_empty():
		var n: Node = todo.pop_back()
		if n in skip or not n is Node3D or n is CPUParticles3D:
			continue
		todo.append_array(n.get_children())
		if n is MeshInstance3D:
			var mi: MeshInstance3D = n
			var key: Array = [mi.material_override, mi.cast_shadow]
			if not tools.has(key):
				tools[key] = SurfaceTool.new()
			var tr: Transform3D = mi.transform
			var p: Node = mi.get_parent()
			while p != self:
				tr = (p as Node3D).transform * tr
				p = p.get_parent()
			(tools[key] as SurfaceTool).append_from(mi.mesh, 0, tr)
			old.append(mi)
	for key: Array in tools:
		var m: MeshInstance3D = MeshInstance3D.new()
		m.mesh = (tools[key] as SurfaceTool).commit()
		m.material_override = key[0]
		m.cast_shadow = key[1]
		add_child(m)
	for mi: MeshInstance3D in old:
		mi.mesh = null
		mi.visible = false


func _add_item(it: Dictionary) -> void:
	it["pos"] = Vector3(it["p"][0], 0, it["p"][1])
	items.append(it)
	match String(it["t"]):
		"campfire":
			Kit.fire(self, it["pos"])
			circles.append(Vector3(it["pos"].x, it["pos"].z, 0.5))
		"camp":
			Kit.fire(self, it["pos"])
			circles.append(Vector3(it["pos"].x, it["pos"].z, 0.5))
			var t: Vector3 = it["pos"] + Vector3(-1.4, 0, -3.0)
			Kit.add(self, Kit.prism(2.6, 1.7, 2.4), Kit.mat(Color("#a8845a")), t + Vector3(0, 0.85, 0))
			Kit.add(self, Kit.box(0.7, 1.0, 0.05), Kit.mat(Color("#33241c")), t + Vector3(0, 0.5, 1.2))
			circles.append(Vector3(t.x, t.z, 1.4))
			var a: Vector3 = it["pos"] + Vector3(2.0, 0, -1.4)
			Kit.add(self, Kit.box(0.5, 0.4, 0.4), Kit.mat(Color("#6b452c")), a + Vector3(0, 0.2, 0))
			Kit.add(self, Kit.box(0.8, 0.2, 0.36), Kit.mat(Color("#5a5e6a"), 0.4, 0.4), a + Vector3(0, 0.5, 0))
			circles.append(Vector3(a.x, a.z, 0.5))
		"sign":
			Kit.add(self, Kit.box(0.12, 1.2, 0.12), Kit.mat(Color("#5a3d2a")), it["pos"] + Vector3(0, 0.6, 0))
			Kit.add(self, Kit.box(1.1, 0.6, 0.08), Kit.mat(Color("#8a6444")), it["pos"] + Vector3(0, 1.2, 0.08))
			circles.append(Vector3(it["pos"].x, it["pos"].z, 0.3))
		"bossgate":
			var open: bool = not it.has("flag") or Game.has(it["flag"])
			for x: float in [-1.5, 1.5]:
				Kit.add(self, Kit.box(0.9, 3.2, 1.0), Kit.mat(Color(data["rock"]).darkened(0.15)), it["pos"] + Vector3(x, 1.6, -0.6), Vector3(0, x * 6, x * 2))
			Kit.add(self, Kit.box(4.2, 0.9, 1.1), Kit.mat(Color(data["rock"]).darkened(0.1)), it["pos"] + Vector3(0, 3.3, -0.6))
			Kit.add(self, Kit.box(2.2, 2.9, 0.3), Kit.mat(Color("#140d10") if open else Color(data["rock"])), it["pos"] + Vector3(0, 1.45, -0.7))
			if open:
				Kit.label(self, "？" if not Game.has("beat_" + it["to"]) else "", it["pos"] + Vector3(0, 4.3, 0), 60, Color("#ff9a6a"))
		"exit":
			if not data.get("indoor", false) and id != "town":
				Kit.label(self, "→" if it["pos"].x > 0 else "←", it["pos"] + Vector3(0, 1.5, 0), 80, Color("#ffe6bd"))


func _add_mine(i: int, pos: Vector3) -> void:
	var used: bool = Game.st["mined"].has("%s_%d" % [id, i])
	var n: Node3D = Node3D.new()
	n.position = pos
	add_child(n)
	Kit.rock(n, Vector3.ZERO, 1.35, Color(data["rock"]))
	if not used:
		for k: int in 4:
			Kit.add(n, Kit.box(0.2, 0.2, 0.2), Kit.mat(Color("#d9824a") if i % 3 != 2 else Color("#8fa4c8"), 0.3, 0.3, 0.25), Vector3(0.5 * cos(k * 1.5), 0.65 + 0.1 * (k % 2), 0.45 * sin(k * 1.5)), Vector3(k * 40, k * 70, 20))
	circles.append(Vector3(pos.x, pos.z, 0.9))
	items.append({"t": "mine", "pos": pos, "i": i, "node": n, "text": "採礦", "off": used, "r": 2.1})


func _add_drop(d: Dictionary) -> void:
	var p: Vector3 = resolve(Vector3(float(d["x"]), 0, float(d["z"])), 0.4)
	var n: Node3D = Node3D.new()
	n.position = p
	add_child(n)
	Kit.add(n, Kit.ball(0.28, 10), Kit.mat(Color("#8fd0ff"), 1, 0, 1.2), Vector3(0, 0.6, 0), Vector3.ZERO, false)
	Kit.add(n, Kit.cyl(0.05, 0.16, 5.0, 8), Kit.mat(Color(0.5, 0.8, 1.0, 0.25)), Vector3(0, 2.5, 0), Vector3.ZERO, false)
	items.append({"t": "drop", "pos": p, "node": n, "text": "撿回掉落的物品"})


func _wild(rng: RandomNumberGenerator) -> void:
	var tree: String = data.get("tree", "oak")
	var rock: Color = Color(data["rock"])
	var keep: Array[Vector3] = []
	for v: Array in data["spawns"].values():
		keep.append(Vector3(v[0], v[1], 3.0))
	for it: Dictionary in data["interact"]:
		keep.append(Vector3(it["p"][0], it["p"][1], 4.5))
	for v: Array in data.get("mines", []):
		keep.append(Vector3(v[0], v[1], 2.6))
	for v: Array in data.get("enemies", []):
		keep.append(Vector3(v[1], v[2], 2.2))
	# 邊界
	if data.has("cave"):
		var c: Color = Color(data["cave"])
		var x: float = -half.x - 1.0
		while x <= half.x + 1.0:
			var h: float = rng.randf_range(2.6, 4.2)
			Kit.add(self, Kit.box(2.3, h, 1.8), Kit.mat(c.darkened(snappedf(rng.randf() * 0.2, 0.05))), Vector3(x, h / 2.0, -half.y - 0.7), Vector3(0, rng.randf_range(-9, 9), 0))
			x += 2.0
		for z: int in int(half.y * 2.0 / 2.0) + 1:
			for s: float in [-1.0, 1.0]:
				Kit.add(self, Kit.box(1.8, 3.0, 2.3), Kit.mat(c.darkened(snappedf(rng.randf() * 0.2, 0.05))), Vector3(s * (half.x + 0.8), 1.5, -half.y + z * 2.0))
		for i: int in 4:
			var p: Vector3 = Vector3((half.x - 1.4) * (1 if i % 2 == 0 else -1), 0, (half.y - 2.0) * (0.75 if i < 2 else -0.75))
			Kit.fire(self, p)
			circles.append(Vector3(p.x, p.z, 0.5))
	else:
		var k: int = 0
		for i: int in int((half.x + half.y) * 1.5):
			var a: float = float(i) / ((half.x + half.y) * 1.5) * 4.0
			var side: int = int(a)
			var f: float = fmod(a, 1.0) * 2.0 - 1.0
			var p: Vector3 = [Vector3(f * half.x, 0, -half.y - 1.2), Vector3(half.x + 1.2, 0, f * half.y), Vector3(-f * half.x, 0, half.y + 1.6), Vector3(-half.x - 1.2, 0, -f * half.y)][side]
			if side == 2 and i % 2 == 0:
				continue
			if tree != "none" and k % 4 != 0:
				trees.append(Kit.tree(self, p + Vector3(rng.randf_range(-0.7, 0.7), 0, rng.randf_range(-0.7, 0.7)), rng.randf_range(1.0, 1.6), tree))
			else:
				Kit.rock(self, p, rng.randf_range(1.6, 2.6), rock)
			k += 1
	var n: Array = data.get("scatter", [0, 0])
	for i: int in int(n[0]) + int(n[1]):
		var p: Vector3 = Vector3.ZERO
		var ok: bool = false
		for t: int in 12:
			p = Vector3(rng.randf_range(-half.x + 1, half.x - 1), 0, rng.randf_range(-half.y + 1, half.y - 1))
			ok = absf(p.z) > 2.2 or data.has("ring")
			if data.has("ring") and p.length() < half.y * 0.72:
				ok = false
			for q: Vector3 in keep:
				ok = ok and Vector2(p.x - q.x, p.z - q.y).length() > q.z
			if ok:
				break
		if not ok:
			continue
		if i < int(n[0]) and tree != "none":
			trees.append(Kit.tree(self, p, rng.randf_range(0.8, 1.35), tree))
			circles.append(Vector3(p.x, p.z, 0.45))
		else:
			var s: float = rng.randf_range(0.7, 1.5)
			Kit.rock(self, p, s, rock)
			circles.append(Vector3(p.x, p.z, 0.6 * s))
	for i: int in int(half.x * 2.0):
		var p: Vector3 = Vector3(rng.randf_range(-half.x, half.x), 0.1, rng.randf_range(-half.y, half.y))
		var c: Color = {"oak": Color("#7d9a58"), "swamp": Color("#7f9a4a"), "snowpine": Color("#eef4f8"), "dead": Color("#6b4a3c")}.get(tree, rock)
		Kit.add(self, Kit.cyl(0.0, 0.12, 0.32, 5), Kit.mat(c), p, Vector3(rng.randf_range(-15, 15), 0, rng.randf_range(-15, 15)), false)
	if data.get("snow", false) or data.get("ember", false):
		var s: CPUParticles3D = CPUParticles3D.new()
		s.name = "Weather"
		s.mesh = Kit.box(0.06, 0.06, 0.06)
		s.material_override = Kit.mat(Color("#ffffff") if data.has("snow") else Color("#ff8a45"), 1, 0, 0.8)
		s.amount = 90
		s.lifetime = 4.0
		s.preprocess = 4.0
		s.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
		s.emission_box_extents = Vector3(14, 0.5, 10)
		s.direction = Vector3(0.5, -1, 0) if data.has("snow") else Vector3(0.3, 1, 0)
		s.gravity = Vector3.ZERO
		s.initial_velocity_min = 1.4
		s.initial_velocity_max = 2.4
		s.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(s)
	if data.get("swords", false):
		for i: int in int(half.x):
			var w: Node3D = Kit.weapon("sword")
			w.position = Vector3(-half.x + 1.5 + i * 2.0, 1.9, -half.y + 0.4)
			w.rotation_degrees = Vector3(90, 0, 0)
			add_child(w)
		if id == "king":
			for v: Array in [[3.2, 0.5, 2.6, 0.25], [2.4, 0.5, 2.0, 0.75]]:
				Kit.add(self, Kit.box(v[0], v[1], v[2]), Kit.mat(Color("#4d4356")), Vector3(0, v[3], -half.y + 2.0))
			Kit.add(self, Kit.box(1.8, 3.4, 0.6), Kit.mat(Color("#2a2230")), Vector3(0, 2.6, -half.y + 1.2))
			rects.append(Rect2(-1.8, -half.y, 3.6, 3.4))


func _town() -> void:
	for i: int in 22:
		Kit.add(self, Kit.box(1.9, 0.03, 3.0), Kit.mat(Color("#a39a8c") if i % 2 == 0 else Color("#9a9184")), Vector3(-21 + i * 2.0, 0.0, 0.4), Vector3.ZERO, false)
	for h: Array in data["houses"]:
		Kit.house(self, Vector3(h[0], 0, h[1]), h[2], h[3], h[4], Color(h[5]), Color(h[6]), h[7])
		rects.append(Rect2(h[0] - h[2] / 2.0, h[1] - h[3] / 2.0, h[2], h[3]))
	for p: Array in data["props"]:
		var v: Vector3 = Vector3(p[1], 0, p[2])
		match String(p[0]):
			"fountain":
				Kit.add(self, Kit.cyl(1.7, 1.8, 0.5, 16), Kit.mat(Color("#b0aaa0")), v + Vector3(0, 0.25, 0))
				Kit.add(self, Kit.cyl(1.45, 1.45, 0.04, 16), Kit.mat(Color("#5f9ec4"), 0.2), v + Vector3(0, 0.5, 0))
				Kit.add(self, Kit.cyl(0.18, 0.3, 1.5, 10), Kit.mat(Color("#b0aaa0")), v + Vector3(0, 0.9, 0))
				Kit.add(self, Kit.cyl(0.6, 0.25, 0.25, 12), Kit.mat(Color("#b0aaa0")), v + Vector3(0, 1.6, 0))
				circles.append(Vector3(v.x, v.z, 1.9))
			"stall":
				Kit.add(self, Kit.box(3.0, 0.9, 1.1), Kit.mat(Color("#7a5236")), v + Vector3(0, 0.45, 0))
				for i: int in 6:
					Kit.add(self, Kit.box(0.5, 0.06, 2.0), Kit.mat(Color("#c4503a") if i % 2 == 0 else Color("#efe2c8")), v + Vector3(-1.25 + i * 0.5, 2.4, 0), Vector3(12, 0, 0))
				for x: float in [-1.4, 1.4]:
					Kit.add(self, Kit.box(0.1, 2.4, 0.1), Kit.mat(Color("#5a3d2a")), v + Vector3(x, 1.2, 0.8))
				for i: int in 5:
					Kit.add(self, Kit.box(0.36, 0.26, 0.36), Kit.mat([Color("#4a4a52"), Color("#c47a48"), Color("#7fa050"), Color("#d0a050"), Color("#8a6a9a")][i]), v + Vector3(-1.1 + i * 0.55, 1.03, 0))
				rects.append(Rect2(v.x - 1.5, v.z - 0.6, 3.0, 1.2))
			"wallgate":
				for z: float in [-8.5, 8.5]:
					Kit.add(self, Kit.box(1.4, 5.0, 12.0), Kit.mat(Color("#8b867f")), v + Vector3(0.4, 2.5, z))
				for z: float in [-2.6, 2.6]:
					Kit.add(self, Kit.box(1.9, 6.2, 1.5), Kit.mat(Color("#9a948b")), v + Vector3(0.3, 3.1, z))
				Kit.add(self, Kit.box(1.4, 1.2, 4.2), Kit.mat(Color("#8b867f")), v + Vector3(0.3, 4.8, 0))
				rects.append(Rect2(v.x - 0.6, -half.y, 3, half.y - 2.0))
				rects.append(Rect2(v.x - 0.6, 2.0, 3, half.y))
	for x: float in [-16.0, -6.0, 4.5, 14.0]:
		for z: float in [-3.6, 4.6]:
			var v: Vector3 = Vector3(x, 0, z)
			Kit.add(self, Kit.cyl(0.05, 0.08, 2.6, 7), Kit.mat(Color("#3a3638")), v + Vector3(0, 1.3, 0))
			Kit.add(self, Kit.box(0.28, 0.36, 0.28), Kit.mat(Color("#ffd58a"), 1, 0, 1.1), v + Vector3(0, 2.7, 0), Vector3.ZERO, false)
			circles.append(Vector3(x, z, 0.2))
	for v: Vector3 in [Vector3(-16, 0, 8), Vector3(1, 0, 10), Vector3(15, 0, 7), Vector3(-6.5, 0, -7.5), Vector3(20, 0, -7)]:
		Kit.tree(self, v, 1.2, "oak")
		circles.append(Vector3(v.x, v.z, 0.45))


func _shop() -> void:
	var wall: Color = Color(data["wall"])
	Kit.add(self, Kit.box(half.x * 2 + 0.6, 3.2, 0.3), Kit.mat(wall), Vector3(0, 1.6, -half.y - 0.1))
	for s: float in [-1.0, 1.0]:
		Kit.add(self, Kit.box(0.3, 3.2, half.y * 2), Kit.mat(wall.darkened(0.12)), Vector3(s * (half.x + 0.1), 1.6, 0))
	for x: float in [-7.0, -3.9, 4.6, 7.0]:
		Kit.add(self, Kit.box(0.22, 3.3, 0.22), Kit.mat(Color("#4d3324")), Vector3(x, 1.65, -half.y + 0.1))
	Kit.add(self, Kit.box(1.8, 0.03, 1.2), Kit.mat(Color("#9a3f34")), Vector3(0, 0.01, half.y - 0.7))
	# 床
	Kit.add(self, Kit.box(1.5, 0.4, 2.2), Kit.mat(Color("#6b452c")), Vector3(-6.0, 0.2, -3.2))
	Kit.add(self, Kit.box(1.4, 0.2, 1.5), Kit.mat(Color("#5f7fa8")), Vector3(-6.0, 0.5, -2.9))
	Kit.add(self, Kit.box(1.0, 0.18, 0.45), Kit.mat(Color("#efe6d4")), Vector3(-6.0, 0.52, -3.95))
	rects.append(Rect2(-6.9, -4.5, 1.7, 2.4))
	# 灶
	Kit.add(self, Kit.box(1.5, 0.9, 0.9), Kit.mat(Color("#7a6e68")), Vector3(-2.6, 0.45, -4.0))
	Kit.add(self, Kit.cyl(0.35, 0.28, 0.35, 12), Kit.mat(Color("#35363c"), 0.4, 0.4), Vector3(-2.6, 1.05, -4.0))
	rects.append(Rect2(-3.4, -4.5, 1.6, 1.0))
	# 冶煉爐
	Kit.add(self, Kit.cyl(0.6, 1.0, 2.3, 10), Kit.mat(Color("#7d4a3a")), Vector3(0.4, 1.15, -4.2))
	Kit.add(self, Kit.box(0.6, 0.5, 0.3), Kit.mat(Color("#ff8a2e") if not (Game.st["smelting"] as Dictionary).is_empty() else Color("#2a1814"), 1, 0, 1.0), Vector3(0.4, 0.45, -3.3))
	rects.append(Rect2(-0.6, -4.5, 2.0, 1.3))
	# 鍛造爐與鐵砧
	Kit.add(self, Kit.box(2.2, 0.9, 1.3), Kit.mat(Color("#6e4236")), Vector3(3.3, 0.45, -4.0))
	Kit.add(self, Kit.box(1.7, 0.12, 0.8), Kit.mat(Color("#ff7a24"), 1, 0, 1.1), Vector3(3.3, 0.93, -3.95))
	Kit.add(self, Kit.cyl(0.35, 1.1, 1.5, 4), Kit.mat(Color("#3c3436")), Vector3(3.3, 2.7, -4.2), Vector3(0, 45, 0))
	rects.append(Rect2(2.1, -4.5, 2.4, 1.3))
	Kit.add(self, Kit.cyl(0.33, 0.38, 0.45, 10), Kit.mat(Color("#5a3a26")), Vector3(2.6, 0.22, -2.0))
	Kit.add(self, Kit.box(0.95, 0.26, 0.4), Kit.mat(Color("#5a5e6a"), 0.4, 0.4), Vector3(2.6, 0.6, -2.0))
	circles.append(Vector3(2.6, -2.0, 0.5))
	var l: OmniLight3D = OmniLight3D.new()
	l.light_color = Color("#ff9548")
	l.light_energy = 1.1
	l.omni_range = 7.0
	l.position = Vector3(3.0, 1.9, -2.6)
	add_child(l)
	# 櫃檯
	Kit.add(self, Kit.box(3.2, 1.0, 0.7), Kit.mat(Color("#7a5236")), Vector3(3.4, 0.5, 0.9))
	Kit.add(self, Kit.box(3.4, 0.08, 0.9), Kit.mat(Color("#94694a")), Vector3(3.4, 1.03, 0.9))
	rects.append(Rect2(1.7, 0.5, 3.4, 0.8))
	# 陳列架，展示實際陳列的武器
	Kit.add(self, Kit.box(0.3, 2.2, 2.6), Kit.mat(Color("#5d3d29")), Vector3(6.85, 1.1, 1.8))
	rects.append(Rect2(6.5, 0.4, 1.0, 2.8))
	refresh_shelf()
	# 書桌
	Kit.add(self, Kit.box(1.4, 0.8, 0.8), Kit.mat(Color("#6b452c")), Vector3(-6.2, 0.4, 1.6))
	Kit.add(self, Kit.box(0.5, 0.05, 0.4), Kit.mat(Color("#e6d3ae")), Vector3(-6.1, 0.84, 1.6), Vector3(0, 14, 0))
	rects.append(Rect2(-7.0, 1.1, 1.6, 1.0))
	for i: int in 3:
		var w: Node3D = Kit.weapon(["sword", "axe", "spear"][i])
		w.position = Vector3(-1.2 + i * 0.7 - 0.2, 1.3 + 0.25 * (i % 2), -half.y + 0.12)
		w.rotation_degrees = Vector3(-90, 0, 0)
		if i < 2:
			add_child(w)


var _shelf: Node3D
func refresh_shelf() -> void:
	if _shelf:
		_shelf.queue_free()
	_shelf = Node3D.new()
	add_child(_shelf)
	for i: int in (Game.st["display"] as Array).size():
		var w: Node3D = Kit.weapon(Game.weapon(Game.st["display"][i])["recipe"])
		w.position = Vector3(6.55, 0.5 + i * 0.45, 1.1)
		_shelf.add_child(w)


func _spawn_enemies() -> void:
	var night: bool = Game.is_night()
	var list: Array = data.get("enemies", [])
	for i: int in list.size():
		var e: Array = list[i]
		var bossy: bool = Game.enemies[e[0]].has("boss")
		if bossy and Game.has("beat_" + e[0]) or Game.st["slain"].has("%s_%d" % [id, i]):
			continue
		var n: Enemy = Enemy.create(e[0], night)
		n.index = i
		n.stage = self
		n.position = resolve(Vector3(e[1], 0, e[2]), n.radius)
		n.home = n.position
		n.yaw = randf() * TAU if not bossy else 0.0
		n.rotation.y = n.yaw
		add_child(n)
		enemies.append(n)
		if bossy:
			boss = n


## 劇情結束後也會呼叫，讓新出現的人物直接留在場上
func sync_people() -> void:
	for p: Array in Story.npcs(id):
		if not people.has(p[0]):
			add_person(p[0], Vector3(p[1], 0, p[2]), true)


func _spawn_people() -> void:
	for p: Array in Story.npcs(id):
		add_person(p[0], Vector3(p[1], 0, p[2]), true)


func add_person(who: String, pos: Vector3, talkable: bool) -> Humanoid:
	var h: Humanoid = Humanoid.create(Story.PEOPLE[who])
	h.position = resolve(pos, 0.4)
	add_child(h)
	people[who] = h
	if talkable:
		items.append({"t": "npc", "id": who, "pos": h.position, "node": h, "text": "和%s說話" % Story.PEOPLE[who]["name"], "r": 2.0})
		Kit.label(h, Story.PEOPLE[who]["name"], Vector3(0, 2.05 * float(Story.PEOPLE[who].get("scale", 1.0)), 0), 34, Color(Story.PEOPLE[who]["color"]))
		circles.append(Vector3(h.position.x, h.position.z, 0.35))
	return h


func remove_person(who: String) -> void:
	if people.has(who):
		people[who].queue_free()
		people.erase(who)


# ---- 碰撞 ----
func resolve(p: Vector3, r: float) -> Vector3:
	p.x = clampf(p.x, -half.x + r, half.x - r)
	p.z = clampf(p.z, -half.y + r, half.y - r)
	for c: Vector3 in circles:
		var d: Vector2 = Vector2(p.x - c.x, p.z - c.y)
		var m: float = c.z + r
		if d.length_squared() < m * m:
			d = d.normalized() * m if d.length() > 0.001 else Vector2(m, 0)
			p.x = c.x + d.x
			p.z = c.y + d.y
	for q: Rect2 in rects:
		var g: Rect2 = q.grow(r)
		if g.has_point(Vector2(p.x, p.z)):
			var l: float = p.x - g.position.x
			var rr: float = g.end.x - p.x
			var u: float = p.z - g.position.y
			var b: float = g.end.y - p.z
			var m: float = minf(minf(l, rr), minf(u, b))
			if m == l: p.x = g.position.x
			elif m == rr: p.x = g.end.x
			elif m == u: p.z = g.position.y
			else: p.z = g.end.y
	return p


# ---- 戰鬥回呼 ----
func nearest_enemy(from: Vector3, reach: float, awake: bool = false) -> Enemy:
	var best: Enemy = null
	var bd: float = reach
	for e: Variant in enemies:
		if not is_instance_valid(e) or e.dead or (awake and e.state == "idle"):
			continue
		var d: float = from.distance_to(e.position) - e.radius
		if d < bd:
			bd = d
			best = e
	return best


## 一次最多一隻小怪出招，間隔至少半秒，避免被圍毆到無法反應
var attack_gap: float = 0.0
func may_attack(e: Enemy) -> bool:
	if e.boss:
		return true
	if attack_gap > 0.0:
		return false
	for o: Variant in enemies:
		if is_instance_valid(o) and o != e and o.state in ["wind", "active"]:
			return false
	attack_gap = 0.5
	return true


func player_hit(reach: float, arc: float, mult: float, heavy: bool) -> void:
	var w: Dictionary = Game.equipped()
	var any: bool = false
	for e: Variant in enemies:
		if not is_instance_valid(e) or e.dead or not player.in_arc(e.position, e.radius, reach, arc):
			continue
		var dmg: float = Game.attack_of(w) * mult
		if player.recipe != "" and e.data.get("weak_weapon", "") == player.recipe:
			dmg *= 1.5
		if e.data.has("weak_back") and absf(angle_difference(e.yaw, player.yaw)) < 1.0:
			dmg *= float(e.data["weak_back"])
		if e.state == "stagger":
			dmg *= 1.25
		if e.weak_t > 0.0:
			dmg *= 1.3
		var wear: int = 2 if heavy else 1
		if e.data.has("rule"):
			var r: Dictionary = e.data["rule"]
			var v: float = 0.0 if w.is_empty() else float(w[{"tough": "toughness", "sharp": "sharpness", "hrc": "hrc"}[r["stat"]]])
			if v < float(r["min"]):
				if r["effect"] == "half": dmg *= 0.5
				else: wear *= 2
				if rule_t <= 0.0:
					rule_t = 6.0
					Game.message.emit(r["text"])
		e.take(dmg, player.position, heavy)
		sparks.position = e.position + Vector3(0, 0.9, 0) - player.forward() * e.radius * 0.6
		sparks.restart()
		if not any:
			Game.wear(wear)
		any = true
	if any:
		hitstop = 0.09 if heavy else 0.045
		shake = maxf(shake, 0.13 if heavy else 0.05)
		Audio.play("hit_heavy" if heavy else "hit_flesh", -2.0, randf_range(0.93, 1.07))


func shoot(pos: Vector3, vel: Vector3, size: float, dmg: float, c: Color, friendly: bool = false) -> void:
	var n: MeshInstance3D = Kit.add(self, Kit.ball(maxf(0.12, size * 0.6), 8), Kit.mat(c, 1, 0, 1.3), pos + Vector3(0, 0.9, 0), Vector3.ZERO, false)
	shots.append({"n": n, "v": vel, "r": size, "dmg": dmg, "t": 2.2, "f": friendly})
	Audio.play("shot", -10.0, 1.3 if friendly else 0.9)


func _update_shots(dt: float) -> void:
	for i: int in range(shots.size() - 1, -1, -1):
		if i >= shots.size():     # 打倒王時會清空所有投射物
			return
		var s: Dictionary = shots[i]
		var n: MeshInstance3D = s["n"]
		n.position += (s["v"] as Vector3) * dt
		s["t"] = float(s["t"]) - dt
		var flat: Vector3 = Vector3(n.position.x, 0, n.position.z)
		var done: bool = float(s["t"]) <= 0.0
		if s["f"]:
			for e: Variant in enemies:
				if not done and is_instance_valid(e) and not e.dead and flat.distance_to(e.position) < e.radius + float(s["r"]) + 0.2:
					e.take(float(s["dmg"]), flat, false, true)
					done = true
		elif flat.distance_to(player.position) < player.radius + float(s["r"]):
			done = player.take(float(s["dmg"]), flat) or done
		if done:
			n.queue_free()
			shots.erase(s)


func enemy_down(e: Enemy) -> void:
	Audio.play("kill" if not e.boss else "slam")
	Game.add_kill(e.id)
	Game.st["slain"]["%s_%d" % [id, e.index]] = true
	var got: Array[String] = []
	var drops: Array = (e.data["drops"] as Array).duplicate()
	if e.mult > 1.0:
		drops.append(["night_crystal", 1, 0.4])
	for d: Array in drops:
		if randf() < float(d[2]):
			var n: int = ceili(int(d[1]) * (e.mult if int(d[1]) > 1 else 1.0)) + (1 if e.mult > 1.0 and randf() < 0.5 and d[0] != "night_crystal" else 0)
			Game.add_item(d[0], n)
			got.append("%s ×%d" % [Game.items[d[0]]["name"], n])
	if not got.is_empty():
		Game.message.emit("獲得　" + "、".join(got))
	if e.boss:
		for s: Dictionary in shots:
			(s["n"] as Node3D).queue_free()
		shots.clear()
		shake = 0.5
		player.hp = float(Game.st["max_hp"])
		player.max_hp = float(Game.st["max_hp"])
		boss_down.emit(e.id)


func boss_phase(e: Enemy) -> void:
	shake = 0.4
	number(e.position + Vector3(0, 2, 0), "第二階段", Color("#ff9a5a"), true)
	Audio.play("roar")


func player_down() -> void:
	Audio.play("fail")
	await get_tree().create_timer(1.6).timeout
	player_dead.emit(player.position)


func dodged() -> void:
	if dodge_msg <= 0.0:
		dodge_msg = 0.5
		number(player.position, "閃過", Color("#bfe6ff"))


func number(pos: Vector3, text: String, c: Color, big: bool = false) -> void:
	var l: Label3D = Kit.label(self, text, pos + Vector3(randf_range(-0.25, 0.25), 2.1, 0), 62 if big else 46, c)
	numbers.append(l)
	var tw: Tween = create_tween()
	tw.tween_property(l, "position:y", l.position.y + 0.9, 0.7).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_CUBIC)
	tw.parallel().tween_property(l, "modulate:a", 0.0, 0.3).set_delay(0.45)
	tw.tween_callback(l.queue_free)


# ---- 每幀 ----
func update(dt: float, move: Vector3, run: bool) -> void:
	hitstop -= dt
	dodge_msg -= dt
	attack_gap -= dt
	rule_t -= dt
	var gdt: float = dt * (0.06 if hitstop > 0.0 else 1.0)
	player.update(gdt, move, run)
	if boss and is_instance_valid(boss) and not boss.dead:
		var m: Vector3 = player.position - boss.position
		if m.length() < boss.radius + 0.35 and m.length() > 0.01 and player.state != "roll":
			player.position = resolve(boss.position + m.normalized() * (boss.radius + 0.35), 0.38)
		if boss.phase2 and boss.data.has("aura") and m.length() < float(boss.data["aura"]) and not player.dead and player.hp > 6.0:
			player.hp -= 5.0 * gdt
	for i: int in range(enemies.size() - 1, -1, -1):
		if not is_instance_valid(enemies[i]) or enemies[i].is_queued_for_deletion():
			enemies.remove_at(i)
		else:
			enemies[i].update(gdt)
	if companion:
		companion.update(gdt)
	_update_shots(gdt)
	if not player.dead:
		Game.st["hp"] = player.hp


## 演出期間：只讓倒下的敵人和揮擊殘影播完
func settle(dt: float) -> void:
	for e: Variant in enemies:
		if is_instance_valid(e) and e.dead and not e.is_queued_for_deletion():
			e.update(dt)
	var mt: StandardMaterial3D = player.arc_mesh.material_override
	mt.albedo_color.a = move_toward(mt.albedo_color.a, 0.0, dt * 3.5)


## 樹冠擋住主角時先藏起來
func _clear_view() -> void:
	for t: Node3D in trees:
		var d: Vector3 = t.position - player.position
		var hide_: bool = absf(d.x) < 1.9 and d.z > 0.3 and d.z < 4.2
		if t.get_meta("hid", false) != hide_:
			t.set_meta("hid", hide_)
			for c: Node in t.get_children().slice(1):
				(c as Node3D).visible = not hide_


func present(dt: float) -> void:
	_clear_view()
	shake = move_toward(shake, 0.0, dt * 0.7)
	_cam(1.0 - exp(-6.0 * dt))
	_light(1.0 - exp(-2.0 * dt))
	for w: String in people:
		var h: Humanoid = people[w]
		if focus == Vector3.INF:
			h.mode = "idle"
			var d: Vector3 = player.position - h.position
			if d.length() < 5.0:
				h.rotation.y = rotate_toward(h.rotation.y, atan2(d.x, d.z), dt * 5.0)
		h.animate(dt)
	if player.lock and is_instance_valid(player.lock):
		lock_ring.visible = true
		lock_ring.position = player.lock.position + Vector3(0, 0.06, 0)
		lock_ring.scale = Vector3.ONE * (player.lock.radius + 0.35)
	else:
		lock_ring.visible = false
	var we: Node = get_node_or_null("Weather")
	if we:
		(we as Node3D).position = player.position + Vector3(0, 7.0 if data.has("snow") else 0.0, 0)


func _cam(k: float) -> void:
	var look: Vector3 = player.position + Vector3(0, 0.9, 0)
	var off: Vector3 = Vector3(0, 11.5, 11.0)
	if data.get("indoor", false):
		off = Vector3(0, 8.0, 8.6)
		look = Vector3(player.position.x * 0.45, 0.5, player.position.z * 0.35 - 0.4)
	elif boss and is_instance_valid(boss) and not boss.dead:
		look = look.lerp(boss.position, 0.42)
		off *= 1.25
	if focus != Vector3.INF:
		look = focus + Vector3(0, 0.9, 0)
		off *= 0.62
	var goal: Vector3 = look + off
	cam.position = cam.position.lerp(goal, k)
	if k >= 1.0:
		cam.position = goal
	cam.rotation = Vector3(-atan2(off.y, off.z), 0, 0)
	if shake > 0.0 and Settings.values["shake"]:
		cam.h_offset = randf_range(-1, 1) * shake * 0.5
		cam.v_offset = randf_range(-1, 1) * shake * 0.5
	else:
		cam.h_offset = 0.0
		cam.v_offset = 0.0


const SKY: Array = [[0, "#1b2140", "#6a7ac0", 0.28, 0.5], [330, "#3a3a5e", "#b09ac0", 0.4, 0.55], [420, "#c8a890", "#ffd9a8", 0.95, 0.75], [600, "#a8c4d8", "#fff2dc", 1.2, 0.85], [960, "#b8c0b8", "#ffe8c0", 1.15, 0.8], [1080, "#c08868", "#ffa868", 0.95, 0.68], [1170, "#4a3a5e", "#a884b8", 0.45, 0.55], [1230, "#1b2140", "#7f90d8", 0.32, 0.5], [1440, "#161b36", "#7f90d8", 0.3, 0.48]]

func _light(k: float) -> void:
	var m: float = float(Game.st["minutes"])
	var a: Array = SKY[0]
	var b: Array = SKY[1]
	for i: int in range(1, SKY.size()):
		if m <= float(SKY[i][0]):
			a = SKY[i - 1]
			b = SKY[i]
			break
	var f: float = clampf((m - float(a[0])) / (float(b[0]) - float(a[0])), 0.0, 1.0)
	var bg: Color = Color(a[1]).lerp(Color(b[1]), f)
	var sc: Color = Color(a[2]).lerp(Color(b[2]), f)
	var se: float = lerpf(a[3], b[3], f)
	var ae: float = lerpf(a[4], b[4], f)
	se *= 0.62
	ae *= 0.66
	if data.get("snow", false):
		se *= 0.72
		ae *= 0.8
	var amb: Color = bg.lerp(Color("#c0c4d8"), 0.4)
	if data.get("indoor", false):
		bg = Color("#0d0a0e"); sc = Color("#ffdcb0"); se = 0.42; ae = 0.5; amb = Color("#b8a8a4")
	elif data.get("dark", false):
		bg = Color("#0a080c"); sc = Color("#b8a8d8"); se = 0.6; ae = 0.95; amb = Color("#9a8cac")
	elif data.has("fog"):
		bg = bg.lerp(Color(data["fog"]) * se, 0.6)
		env.fog_light_color = bg
	env.background_color = env.background_color.lerp(bg, k)
	env.ambient_light_color = env.ambient_light_color.lerp(amb, k)
	env.ambient_light_energy = lerpf(env.ambient_light_energy, ae, k)
	sun.light_color = sun.light_color.lerp(sc, k)
	sun.light_energy = lerpf(sun.light_energy, se, k)
	sun.rotation_degrees = Vector3(-52, 38, 0)
	if lantern:
		lantern.light_energy = lerpf(lantern.light_energy, 1.6 if (Game.is_night() or data.get("dark", false)) and not data.get("indoor", false) else 0.0, k)


func near_item() -> Dictionary:
	var best: Dictionary = {}
	var bd: float = 99.0
	for it: Dictionary in items:
		if it.get("off", false):
			continue
		var d: float = player.position.distance_to(it["pos"])
		if d < float(it.get("r", 1.9)) and d < bd:
			bd = d
			best = it
	return best


func mined(it: Dictionary) -> void:
	it["off"] = true
	var n: Node3D = it["node"]
	for c: Node in n.get_children().slice(2):
		c.queue_free()
	sparks.position = it["pos"] + Vector3(0, 0.8, 0)
	sparks.restart()
