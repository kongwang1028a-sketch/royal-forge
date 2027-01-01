class_name Stage
extends Node3D
## 一個可以走動的地點：佈景、碰撞、互動點、敵人、投射物、鏡頭、日夜光線。

signal mini_down
signal interact(item: Dictionary)
signal player_dead(pos: Vector3)
signal boss_down(id: String)

var id: String
var data: Dictionary
var half: Vector2
var safe: bool = false
var player: Player
var companion: Companion
var mates: Array[Companion] = []      # 同行的夥伴，最多兩位；companion 是第一位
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
var mood: Mood
var kick: Vector3 = Vector3.ZERO      # 命中時鏡頭順著力道頓一下
var punch: float = 0.0                # 鏡頭瞬間拉近
var chips: CPUParticles3D
var dust: Array[CPUParticles3D] = []
var slow: float = 0.0                 # 看破後，敵人與投射物變慢
var trial: Trial
var water: Water
var dof: Dof
var reveal: float = 0.0               # 頭目現身時鏡頭移向牠


static func create(id_: String, spawn: String) -> Stage:
	var s: Stage = Stage.new()
	s.id = id_
	s.data = Game.load_json("stages")[id_]
	s.half = Vector2(s.data["size"][0], s.data["size"][1]) / 2.0
	s.safe = s.data.get("safe", false) or s.data.get("indoor", false)
	Sculpt.tol = 0.02
	var look: Array = [(Game.st["smelting"] as Dictionary).is_empty(), Game.st["mined"], Plus.on("bounty")]      # 會影響佈景造型的狀態
	for it: Dictionary in s.data["interact"]:
		if it.has("flag"): look.append(Game.has(it["flag"]))
	Scenery.scope = "%s_%d" % [id_, str(look).hash()]
	Scenery.count = 0
	s._build()
	Scenery.scope = ""
	Sculpt.tol = 0.0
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
	if String(Game.st["companion"]) != "" and (Game.away() or Game.has("ending") and Plus.on("trial") and not s.safe and id_ != "trial") or (String(Game.st["companion"]) != "" and id_ in ["swamp"]):
		for who: String in [Game.st["companion"], Game.st["companion2"]]:
			s.add_mate(who)
	s._spawn_enemies()
	s._spawn_people()
	s.mood = Mood.create(s)
	s.add_child(s.mood)
	s.mood.apply_quality()
	if id_ == "trial":
		s.trial = Trial.new()
		s.trial.stage = s
		s.add_child(s.trial)
	s._cam(1.0)
	s.mood.refresh(1.0)
	return s


# ---- 建立佈景 ----
func _build() -> void:
	env = Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	env.tonemap_white = 1.6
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
	sun.shadow_normal_bias = 2.6      # 布料的皺褶才不會有一條條的假影
	sun.directional_shadow_mode = DirectionalLight3D.SHADOW_ORTHOGONAL
	add_child(sun)
	cam = Camera3D.new()
	cam.fov = 38.0
	add_child(cam)
	cam.current = true
	sparks = CPUParticles3D.new()
	sparks.mesh = Kit.box(0.028, 0.26, 0.028)
	sparks.particle_flag_align_y = true
	sparks.gravity = Vector3(0, -7, 0)
	sparks.damping_min = 6.0
	sparks.damping_max = 10.0
	sparks.material_override = Kit.mat(Color("#ffd98a"), 1, 0, 1.5)
	sparks.amount = 16
	sparks.lifetime = 0.35
	sparks.one_shot = true
	sparks.explosiveness = 1.0
	sparks.emitting = false
	sparks.spread = 55.0
	sparks.initial_velocity_min = 4.0
	sparks.initial_velocity_max = 10.0
	sparks.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(sparks)
	chips = CPUParticles3D.new()      # 碎片：黏液、毛、石屑、鐵片
	chips.mesh = Kit.box(0.09, 0.07, 0.08)
	chips.amount = 12
	chips.lifetime = 0.7
	chips.one_shot = true
	chips.explosiveness = 1.0
	chips.emitting = false
	chips.spread = 50.0
	chips.gravity = Vector3(0, -14, 0)
	chips.initial_velocity_min = 2.5
	chips.initial_velocity_max = 6.0
	chips.angular_velocity_max = 500.0
	chips.scale_amount_min = 0.4
	chips.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(chips)
	for i: int in 3:
		var q: CPUParticles3D = CPUParticles3D.new()
		var qm: QuadMesh = QuadMesh.new()
		qm.size = Vector2(0.9, 0.9)
		q.mesh = qm
		q.material_override = _dust_mat()
		q.lifetime = 0.8
		q.one_shot = true
		q.explosiveness = 1.0
		q.emitting = false
		q.direction = Vector3.UP
		q.spread = 88.0
		q.gravity = Vector3(0, 0.5, 0)
		q.damping_min = 4.0
		q.damping_max = 6.0
		var g: Gradient = Gradient.new()
		g.colors = PackedColorArray([Color(1, 1, 1, 0.5), Color(1, 1, 1, 0.0)])
		q.color_ramp = g
		q.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(q)
		dust.append(q)
	lock_ring = Kit.add(self, Kit.fan(1.0, 360, 0.86), Kit.mat(Color(1, 0.8, 0.4, 0.8)), Vector3.ZERO, Vector3.ZERO, false)
	lock_ring.visible = false
	var ground: Color = Color(data["ground"])
	var rng: RandomNumberGenerator = RandomNumberGenerator.new()
	rng.seed = int(data.get("seed", 1))
	var green: bool = Plus.on("green") and not data.get("indoor", false)
	var tr: String = data.get("tree", "none")
	var floor_: MeshInstance3D = Kit.add(self, Kit.box(half.x * 2 + 30, 0.2, half.y * 2 + 30), Kit.mat(ground.darkened(0.12)), Vector3(0, -0.12 if not green else -0.1, 0), Vector3.ZERO, false)
	if green:
		var dirt: Color = ground.lerp({"oak": Color("#c2a878"), "swamp": Color("#7c7452"), "snowpine": Color("#a9bccb"), "dead": Color("#6e564c")}.get(tr, ground), 0.65)
		floor_.material_override = Foliage.ground(ground, dirt, tr != "none" and not data.has("ring"), {"oak": 1.0, "swamp": 0.8, "snowpine": 0.3, "dead": 0.5}.get(tr, 0.2))
	for i: int in (0 if id == "town" or green else int(half.x * half.y / 6.0)):
		var g: Color = ground.lightened(0.03 * rng.randi_range(0, 1)) if rng.randf() < 0.55 else ground.darkened(0.03 * rng.randi_range(1, 2))
		var gp: Vector3 = Vector3(rng.randf_range(-half.x, half.x), -0.014 + rng.randf() * 0.006, rng.randf_range(-half.y, half.y))
		var yaw: float = rng.randf_range(0, 90)
		if not data.get("indoor", false):
			Scenery.patch(self, gp, Vector2(1.9, 1.5), g, yaw)
	if data.get("indoor", false):
		_shop()
	elif id == "town":
		_town()
	else:
		_wild(rng)
	for it: Dictionary in data["interact"]:
		if it["t"] == "board" and not Plus.on("bounty"):
			continue
		_add_item(it.duplicate())
	for i: int in (data.get("mines", []) as Array).size():
		var m: Array = data["mines"][i]
		_add_mine(i, Vector3(m[0], 0, m[1]))
	_merge_static()
	if data.has("ponds"):
		water = Water.create(self)
		add_child(water)
	dof = Dof.new()
	add_child(dof)
	var d: Dictionary = Game.st["drop"]
	if not d.is_empty() and d["stage"] == id:
		_add_drop(d)
	_light(1.0)
	ClothRig.wind = Vector3.ZERO if data.get("indoor", false) else Vector3(1.6, 0.0, 0.7) * (2.2 if data.get("snow", false) else 1.0)
	apply_quality()
	Settings.changed.connect(apply_quality)


func apply_quality() -> void:
	sun.shadow_enabled = not Settings.low
	env.glow_enabled = Settings.rich
	if water:
		water.apply_quality()
	var metal: float = 0.0 if not Plus.on("pbr") else (0.35 if data.get("indoor", false) or data.get("dark", false) else 0.75)
	Sculpt.body_mat().set_shader_parameter("env_map", load("res://assets/pbr/sky.png"))
	Sculpt.body_mat().set_shader_parameter("env_k", metal)
	Kit.pbr_mat("sky").set_shader_parameter("env_k", metal * 1.15)
	Kit.pbr_mat("sky").set_shader_parameter("fine", 0.0 if Settings.low else 1.0)
	if mood:
		mood.apply_quality()
	var we: CPUParticles3D = get_node_or_null("Weather")
	if we:
		we.amount = 36 if Settings.low else 90


## 把不會動的佈景合併成少數幾個網格，減少繪製次數（網頁版與手機特別需要）
func _merge_static() -> void:
	var skip: Array = [lock_ring, _shelf]
	skip.append_array(trees)
	for it: Dictionary in items:
		if it.has("node"):
			skip.append(it["node"])
	Kit.merge(self, skip)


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
			Scenery.tent(self, t)
			circles.append(Vector3(t.x, t.z, 1.4))
			var a: Vector3 = it["pos"] + Vector3(2.0, 0, -1.4)
			Kit.add(self, Kit.cyl(0.3, 0.34, 0.4, 10), Kit.mat(Color("#7a5236")), a + Vector3(0, 0.2, 0))
			Scenery.anvil(self, a + Vector3(0, 0.4, 0), 0.75)
			Scenery.crate(self, a + Vector3(0.25, 0, -0.85), 0.9, 0.4)
			circles.append(Vector3(a.x, a.z, 0.5))
		"board":
			Scenery.notice_board(self, it["pos"])
			rects.append(Rect2(it["pos"].x - 1.1, it["pos"].z - 0.25, 2.2, 0.4))
		"sign":
			Scenery.sign_post(self, it["pos"])
			circles.append(Vector3(it["pos"].x, it["pos"].z, 0.3))
		"bossgate":
			var open: bool = not it.has("flag") or Game.has(it["flag"])
			var rc: Color = Color(data["rock"]).lightened(0.05)
			Scenery._once(self, func(q: Sculpt) -> void:
				for x: float in [-1.0, 1.0]:
					for i: int in 4:
						q.rock(Vector3(x * (1.55 - 0.06 * i), 0.4 + i * 0.85, -0.6), Vector3(0.62, 0.55, 0.62), rc.darkened(0.1 + 0.05 * (i % 2)), 40 + i + int(x), Vector3.ZERO, 8)
				for i: int in 5:
					q.rock(Vector3(-1.3 + i * 0.65, 3.55 + 0.25 * sin(i * PI / 4.0), -0.6), Vector3(0.52, 0.45, 0.6), rc.darkened(0.05 * (i % 2)), 50 + i, Vector3.ZERO, 8)
				q.cap(rc.lightened(0.25), 0.5)
				q.rbox(Vector3(0, 1.6, -0.8), Vector3(2.4, 3.2, 0.3), Color("#120b10") if open else rc.darkened(0.2)), it["pos"])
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
	Scenery.rock(n, Vector3.ZERO, 1.35, Color(data["rock"]))
	if not used:
		var ore: bool = i % 3 != 2
		Scenery._once(n, func(q: Sculpt) -> void:
			for k: int in 6:
				var a: float = k * 1.05
				q.crystal(Vector3(0.42 * cos(a), 0.62 - 0.08 * (k % 2), 0.36 * sin(a)), Vector3(cos(a) * 0.8, 1.0, sin(a) * 0.8), 0.42 + 0.1 * (k % 3), 0.1, Color("#d87038") if ore else Color("#6c8cd0"), Color("#ffd29a") if ore else Color("#e4f0ff")))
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
		var walls: Sculpt = Sculpt.new()
		var x: float = -half.x - 1.0
		while x <= half.x + 1.0:
			var h: float = rng.randf_range(2.6, 4.2)
			var cc: Color = c.darkened(snappedf(rng.randf() * 0.2, 0.05))
			var turn: float = rng.randf_range(-9, 9)
			walls.rock(Vector3(x, h * 0.42, -half.y - 0.75), Vector3(1.35, h * 0.62, 1.15), cc, int(h * 100.0), Vector3(0, turn, 0), 9)
			if absf(x) > 2.0:
				walls.rock(Vector3(x + 0.8, 0.25, -half.y + 0.25), Vector3(0.5, 0.42, 0.45), cc.lightened(0.06), int(h * 70.0), Vector3.ZERO, 7)
			x += 2.0
		for z: int in int(half.y * 2.0 / 2.0) + 1:
			for s: float in [-1.0, 1.0]:
				walls.rock(Vector3(s * (half.x + 0.85), 1.3, -half.y + z * 2.0), Vector3(1.1, 1.9, 1.35), c.darkened(snappedf(rng.randf() * 0.2, 0.05)), z * 3 + int(s), Vector3.ZERO, 8)
		walls.cap(c.lightened(0.22), 0.6)
		walls.put(self)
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
				trees.append(Scenery.tree(self, p + Vector3(rng.randf_range(-0.7, 0.7), 0, rng.randf_range(-0.7, 0.7)), rng.randf_range(1.0, 1.6), tree))
			else:
				Scenery.rock(self, p, rng.randf_range(1.6, 2.6), rock)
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
		if in_pond(p, 1.05):      # 水裡不長樹、不放石頭（亂數照樣用掉，其他位置才不會變）
			rng.randf()
			continue
		if i < int(n[0]) and tree != "none":
			trees.append(Scenery.tree(self, p, rng.randf_range(0.8, 1.35), tree))
			circles.append(Vector3(p.x, p.z, 0.45))
		else:
			var s: float = rng.randf_range(0.7, 1.5)
			Scenery.rock(self, p, s, rock)
			circles.append(Vector3(p.x, p.z, 0.6 * s))
	for i: int in (data.get("ponds", []) as Array).size():      # 對岸的樹，倒影才有內容
		var q: Array = data["ponds"][i]
		for j: int in 3:
			var f: float = [-0.62, 0.08, 0.7][j]
			var p: Vector3 = Vector3(q[0] + f * q[2], 0, q[1] - q[3] * (sqrt(1.0 - f * f) + 0.3))
			if keep.all(func(v: Vector3) -> bool: return Vector2(p.x - v.x, p.z - v.y).length() > v.z) and absf(p.z) > 2.2 and absf(p.z) < half.y - 1.0:
				trees.append(Scenery.tree(self, p, [0.95, 0.75, 1.1][(i + j) % 3], tree))
				circles.append(Vector3(p.x, p.z, 0.45))
	var green: bool = Plus.on("green")
	if tree != "none" and not data.has("ring") and not green:      # 踩出來的小路
		for i: int in int(half.x * 1.1):
			var px: float = -half.x + i * 1.85
			Scenery.patch(self, Vector3(px, -0.006, 0.45 * sin(px * 0.35)), Vector2(1.7, 0.95 + 0.12 * sin(i * 2.0)), Color(data["ground"]).lerp({"oak": Color("#c2a878"), "swamp": Color("#7c7452"), "snowpine": Color("#a9bccb"), "dead": Color("#6e564c")}[tree], 0.6), 0.0)
	for i: int in int(half.x * half.y / (1.6 if green and Settings.level() > 0 else 3.0 if green else 4.5)):
		var p: Vector3 = Vector3(rng.randf_range(-half.x, half.x), 0, rng.randf_range(-half.y, half.y))
		var c: Color = {"oak": Color("#86b058"), "swamp": Color("#7f9a4a"), "snowpine": Color("#9fb8b4"), "dead": Color("#8a6250")}.get(tree, rock)
		if green: c = Color(data["ground"]).lerp(c, 0.45).lightened(0.12)
		var kind: String = {"oak": ["grass", "grass", "flower", "grass", "pebble"], "swamp": ["grass", "shroom", "grass", "shroom", "pebble"], "snowpine": ["grass", "pebble", "pebble"], "dead": ["grass", "pebble"]}.get(tree, ["pebble"])[i % {"oak": 5, "swamp": 5, "snowpine": 3, "dead": 2}.get(tree, 1)]
		if tree != "none" and absf(p.z) < 1.2 and not data.has("ring"):
			continue
		Scenery.tuft(self, p, kind, rock.lightened(0.1) if kind == "pebble" else c, i)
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
			var gold: Color = Color("#c9984a")
			Scenery._once(self, func(q: Sculpt) -> void:
				for v: Array in [[3.4, 0.5, 2.8, 0.25], [2.5, 0.5, 2.1, 0.75]]:
					q.rbox(Vector3(0, v[3], 0.0), Vector3(v[0], v[1], v[2]), Color("#6a5c78"))
					q.rbox(Vector3(0, v[3] + 0.22, 0.0), Vector3(v[0] + 0.08, 0.08, v[2] + 0.08), gold, Vector3.ZERO, 0.02)
				q.rbox(Vector3(0, 0.53, 0.55), Vector3(1.1, 0.06, 2.0), Color("#8a2440"))
				q.rbox(Vector3(0, 2.5, -0.75), Vector3(1.5, 3.0, 0.35), Color("#453a54"))
				q.rbox(Vector3(0, 2.4, -0.55), Vector3(1.05, 2.3, 0.1), Color("#a02c48"))
				q.rbox(Vector3(0, 1.4, -0.1), Vector3(1.5, 0.4, 1.1), Color("#a02c48"))
				for s: float in [-1.0, 1.0]:
					q.rbox(Vector3(s * 0.82, 1.7, -0.1), Vector3(0.26, 0.9, 1.2), Color("#453a54"))
					q.ball(Vector3(s * 0.82, 2.2, 0.45), Vector3(0.17, 0.17, 0.17), gold)
					q.lock(Vector3(s * 0.7, 3.8, -0.75), Vector3(s * 1.5, 4.2, -0.75), Vector3(s * 1.1, 5.2, -0.7), 0.2, 0.2, Color("#5a4a68"), gold, 9, 0.1)
				q.ball(Vector3(0, 4.05, -0.6), Vector3(0.22, 0.26, 0.14), Color("#ff6a5c")), Vector3(0, 0, -half.y + 2.0))
			rects.append(Rect2(-1.8, -half.y, 3.6, 3.4))


func _town() -> void:
	var pave: RandomNumberGenerator = RandomNumberGenerator.new()
	pave.seed = 4
	Scenery._once(self, func(q: Sculpt) -> void:      # 石板路與零星鋪石
		for r: int in 7:
			var x: float = -half.x
			while x < half.x:
				var l: float = pave.randf_range(0.62, 1.05)
				q.rbox(Vector3(x + l / 2.0, -0.035, -1.35 + r * 0.6), Vector3(l - 0.04, 0.12, 0.57), Color("#a89c8a").darkened(pave.randf_range(0.0, 0.12)))
				x += l
		for i: int in 150:
			var v: Vector3 = Vector3(pave.randf_range(-half.x, half.x), -0.035, pave.randf_range(-half.y, half.y))
			if v.z < -2.0 or v.z > 3.2:
				for k: int in 3:
					q.rbox(v + Vector3(k * 0.42, 0, 0.16 * (k % 2)), Vector3(0.38, 0.09, 0.32), Color("#988d7e").lightened(0.05 * (k % 2)), Vector3(0, i * 20, 0), 0.12)).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	for h: Array in data["houses"]:
		Scenery.house(self, Vector3(h[0], 0, h[1]), h[2], h[3], h[4], Color(h[5]), Color(h[6]), h[7])
		rects.append(Rect2(h[0] - h[2] / 2.0, h[1] - h[3] / 2.0, h[2], h[3]))
	for p: Array in data["props"]:
		var v: Vector3 = Vector3(p[1], 0, p[2])
		match String(p[0]):
			"fountain":
				Scenery.fountain(self, v)
				circles.append(Vector3(v.x, v.z, 1.9))
			"stall":
				Scenery.stall(self, v)
				rects.append(Rect2(v.x - 1.5, v.z - 0.6, 3.0, 1.2))
			"wallgate":
				Scenery.city_wall(self, v)
				rects.append(Rect2(v.x - 0.6, -half.y, 3, half.y - 2.0))
				rects.append(Rect2(v.x - 0.6, 2.0, 3, half.y))
	for x: float in [-16.0, -6.0, 4.5, 14.0]:
		for z: float in [-3.6, 4.6]:
			var v: Vector3 = Vector3(x, 0, z)
			Scenery.lamp(self, v)
			circles.append(Vector3(x, z, 0.2))
	for v: Vector3 in [Vector3(-16, 0, 8), Vector3(1, 0, 10), Vector3(15, 0, 7), Vector3(-6.5, 0, -7.5), Vector3(20, 0, -7)]:
		Scenery.tree(self, v, 1.3, "oak")
		circles.append(Vector3(v.x, v.z, 0.45))

		for i: int in 5:
			Scenery.tuft(self, v + Vector3(cos(i * 1.3) * 0.6, 0, sin(i * 1.3) * 0.6), "flower" if i % 2 == 0 else "grass", Color("#86b058"), i)
	for h: Array in data["houses"]:      # 窗下的木桶、木箱與盆花，緊貼牆面
		var f: float = h[1] + h[3] / 2.0 + 0.32
		var bx: float = h[0] + h[2] / 2.0 - 0.35
		Scenery.barrel(self, Vector3(bx, 0, f), 0.9)
		Scenery.pot(self, Vector3(h[0] - h[2] * 0.25 - 0.95, 0, f), Color("#f59ab0") if int(h[0]) % 2 == 0 else Color("#ffd35c"))
		circles.append(Vector3(bx, f, 0.32))


func _shop() -> void:
	Scenery.shop(self, half, Color(data["wall"]), not (Game.st["smelting"] as Dictionary).is_empty())
	for r: Array in [[-6.9, -4.5, 1.7, 2.4], [-3.4, -4.5, 1.6, 1.0], [-0.6, -4.5, 2.0, 1.3], [2.1, -4.5, 2.4, 1.3], [1.7, 0.5, 3.4, 0.8], [6.5, 0.4, 1.0, 2.8], [-7.0, 1.1, 1.6, 1.0]]:
		rects.append(Rect2(r[0], r[1], r[2], r[3]))      # 床、灶、冶煉爐、鍛造爐、櫃檯、陳列架、書桌
	circles.append(Vector3(2.6, -2.0, 0.5))
	var l: OmniLight3D = OmniLight3D.new()
	l.light_color = Color("#ff9548")
	l.light_energy = 1.1
	l.omni_range = 7.0
	l.position = Vector3(3.0, 1.9, -2.6)
	add_child(l)
	refresh_shelf()
	# 書桌
	Kit.add(self, Kit.box(1.4, 0.8, 0.8), Kit.mat(Color("#6b452c")), Vector3(-6.2, 0.4, 1.6))
	Kit.add(self, Kit.box(0.5, 0.05, 0.4), Kit.mat(Color("#e6d3ae")), Vector3(-6.1, 0.84, 1.6), Vector3(0, 14, 0))
	rects.append(Rect2(-7.0, 1.1, 1.6, 1.0))
	for i: int in 3:
		var w: Node3D = Kit.weapon(["sword", "axe", "spear"][i])
		w.position = Vector3(-1.4 + i * 0.6, 1.95 + 0.25 * (i % 2), -half.y + 0.16)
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
		var w: Node3D = Kit.weapon(Game.weapon(Game.st["display"][i])["recipe"], Game.weapon(Game.st["display"][i]))
		w.position = Vector3(6.55, 0.5 + i * 0.45, 1.1)
		_shelf.add_child(w)


func _spawn_enemies() -> void:
	var night: bool = Game.is_night()
	var list: Array = data.get("enemies", [])
	var pick: Array = Plus.elite_pick(id, list.size(), night)
	for i: int in list.size():
		var e: Array = list[i]
		var bossy: bool = Game.enemies[e[0]].has("boss")
		if bossy and Game.has("beat_" + e[0]) or Game.st["slain"].has("%s_%d" % [id, i]):
			continue
		var n: Enemy = Enemy.create(e[0], night, Plus.TITLES[pick[1]] if i == int(pick[0]) and not bossy else [])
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
			if mates.size() == 2:      # 三個人打，頭目也耐打一點
				n.max_hp *= 1.4
				n.hp = n.max_hp
	if data.has("mini"):
		_spawn_mini()


## 地點專屬的強敵：[魔物, 稱號, x, z, 打倒後的旗標]，只出現到被打倒為止
func _spawn_mini() -> void:
	var a: Array = data["mini"]
	if Game.has(a[4]):
		return
	var n: Enemy = Enemy.create(a[0], false, [a[1], {"hp": 1.1, "size": 1.15}])
	n.index = 90
	n.stage = self
	n.flag = a[4]
	n.position = resolve(Vector3(a[2], 0, a[3]), n.radius)
	n.home = n.position
	add_child(n)
	enemies.append(n)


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
func in_pond(p: Vector3, k: float = 1.0) -> bool:
	return (data.get("ponds", []) as Array).any(func(q: Array) -> bool: return Vector2((p.x - q[0]) / q[2], (p.z - q[1]) / q[3]).length() < k)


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
static var _dust_m: StandardMaterial3D

static func _dust_mat() -> StandardMaterial3D:
	if _dust_m == null:
		var g: Gradient = Gradient.new()
		g.colors = PackedColorArray([Color(1, 1, 1, 0.9), Color(1, 1, 1, 0.0)])
		var t: GradientTexture2D = GradientTexture2D.new()
		t.gradient = g
		t.width = 48
		t.height = 48
		t.fill = GradientTexture2D.FILL_RADIAL
		t.fill_from = Vector2(0.5, 0.5)
		t.fill_to = Vector2(0.96, 0.5)
		_dust_m = StandardMaterial3D.new()
		_dust_m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		_dust_m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		_dust_m.vertex_color_use_as_albedo = true
		_dust_m.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
		_dust_m.albedo_texture = t
	return _dust_m


## 揚起一圈塵土
func puff(pos: Vector3, size: float, n: int = 8) -> void:
	if safe:
		return
	var q: CPUParticles3D = dust.pop_front()
	dust.append(q)
	q.amount = maxi(3, n / 2 if Settings.low else n)
	q.position = pos + Vector3(0, 0.15, 0)
	q.color = Color(data["ground"]).lightened(0.35) * (0.6 if Game.is_night() or data.get("dark", false) else 1.0)
	q.color.a = 1.0
	q.initial_velocity_min = size * 1.6
	q.initial_velocity_max = size * 4.0
	q.scale_amount_min = size * 0.5
	q.scale_amount_max = size * 1.2
	q.restart()


## 重擊砸地：塵土、裂痕、低沉的震動
func slam(pos: Vector3, size: float, loud: float = -6.0) -> void:
	puff(pos, size, 12)
	shake = maxf(shake, 0.06 + 0.07 * size)
	Audio.play("slam", loud, clampf(1.25 - 0.2 * size, 0.6, 1.2))
	var s: Sculpt = Sculpt.new()
	for i: int in 9:
		var a: float = TAU * i / 9.0 + randf_range(-0.25, 0.25)
		var d: Vector3 = Vector3(cos(a), 0, sin(a))
		var w: Vector3 = Vector3(-d.z, 0, d.x) * 0.06
		var mid: Vector3 = d * 0.5 + w * randf_range(-1.5, 1.5)
		s.poly([w, mid + w * 0.8, d * randf_range(0.8, 1.15), mid - w * 0.8, -w], Vector3.UP, [Color.WHITE])
	var mt: StandardMaterial3D = StandardMaterial3D.new()
	mt.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mt.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mt.albedo_color = Color(0.06, 0.04, 0.05, 0.75)
	var m: MeshInstance3D = Kit.add(self, s.mesh(), mt, pos + Vector3(0, 0.03, 0), Vector3.ZERO, false)
	m.scale = Vector3(size, 1, size)
	var tw: Tween = m.create_tween()
	tw.tween_interval(0.7)
	tw.tween_property(mt, "albedo_color:a", 0.0, 0.9)
	tw.tween_callback(m.queue_free)


## 一擊命中的火花與碎片，順著揮擊方向噴出
func burst(e: Enemy, dir: Vector3, heavy: bool) -> void:
	var at: Vector3 = e.position + Vector3(0, 0.95 if not e.boss else 1.2, 0) - dir * e.radius * 0.6
	var hard: bool = e.data["model"] in ["rock", "golem", "knight", "king"]
	sparks.amount = 26 if hard else (18 if heavy else 11)
	sparks.direction = (dir * 0.5 + Vector3.UP * 0.7) if not hard else (-dir * 0.7 + Vector3.UP)
	sparks.position = at
	sparks.restart()
	chips.material_override = Kit.mat(Color(e.data["color"]).lightened(0.1))
	chips.amount = 16 if heavy else 8
	chips.direction = dir + Vector3.UP * 0.8
	chips.position = at
	chips.restart()


## 鑲嵌與祝福帶來的倍率（武器技的劍氣也適用）
func _extra(e: Enemy, heavy: bool) -> float:
	var inf: String = Plus.infuse_id(Game.equipped())
	var k: float = 1.0 + 0.15 * boon("atk")
	if inf == "thorn" and (e.boss or e.elite != ""):
		k *= 1.15
	if heavy:
		k *= (1.2 if inf == "frost_horn" else 1.0) * (1.0 + 0.25 * boon("heavy"))
	return k


func _imbue(e: Enemy, inf: String, dmg: float) -> void:
	var heal: float = 2.0 * boon("leech") + (dmg * 0.06 if inf == "night_crystal" else 0.0)
	player.hp = minf(player.max_hp, player.hp + heal)
	if e.dead:
		return
	match inf:
		"moss": e.burn(dmg * 0.045, 5.0, Color("#b8f060"))
		"ember_stone": e.burn(dmg * 0.1, 3.0, Color("#ff9a4a"))
		"ice_crystal": e.slow_t = maxf(e.slow_t, 2.0)
		"shell": e.poise += dmg * 0.4
	if boon("burn") > 0 and inf != "ember_stone":
		e.burn(dmg * 0.07 * boon("burn"), 3.0, Color("#ff9a4a"))


func boss_wake(e: Enemy) -> void:
	reveal = 1.5
	shake = maxf(shake, 0.28)
	puff(e.position, 1.6, 14)
	Audio.play("roar", -1.0, 0.85)
	Game.feat.emit(e.data["name"], "boss")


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
	var killed: bool = false
	var crit: bool = false
	var inf: String = Plus.infuse_id(w)
	for e: Variant in enemies:
		if not is_instance_valid(e) or e.dead or not player.in_arc(e.position, e.radius, reach, arc):
			continue
		var dmg: float = Game.attack_of(w) * mult
		if player.recipe != "" and e.data.get("weak_weapon", "") == player.recipe:
			dmg *= 1.5
		if e.data.has("weak_back") and absf(angle_difference(e.yaw, player.yaw)) < 1.0:
			dmg *= float(e.data["weak_back"])
		dmg *= _extra(e, heavy)
		if player.see_t > 0.0:
			dmg *= 1.5 + 0.3 * boon("see")
		if inf == "wolf_fang" and randf() < 0.15:
			dmg *= 1.8
			number(e.position + Vector3(0, 0.7, 0), "會心！", Color("#fff0a0"))
		if e.state == "stagger":
			if e.crit and Plus.on("counter"):
				dmg *= 2.2
				crit = true
				Plus.bump("crit")
				number(e.position + Vector3(0, 0.7, 0), "處決！", Color("#ff6a4a"), true)
			else:
				dmg *= 1.25
			e.crit = false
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
		if not e.limbs.is_empty():
			e.hurt_limb(dmg * (1.4 if heavy else 1.0), player.position)
		e.take(dmg, player.position, heavy)
		_imbue(e, inf, dmg)
		burst(e, player.forward(), heavy)
		killed = killed or e.dead
		if not any:
			Game.wear(wear)
		any = true
	if any:
		player.see_t = 0.0
		# 越重停頓越久；最後一擊再多停一下
		hitstop = (0.13 if heavy else 0.065) + (0.05 if killed else 0.0) + (0.09 if crit else 0.0)
		shake = maxf(shake, 0.17 if heavy else 0.05)
		kick = player.forward() * (0.42 if heavy else 0.17)
		punch = 1.0 if heavy else 0.35
		Settings.buzz(38 if heavy else 16)
		if crit:
			punch = 1.8
			shake = maxf(shake, 0.3)
			Audio.play("stagger", 0.0, 0.7)
		if heavy:
			Audio.play("slam", -9.0, 1.35)
		Audio.play("hit_heavy" if heavy else "hit_flesh", -2.0, randf_range(0.93, 1.07))


## 旅途中新加入的夥伴，當場就站到身邊
func sync_mates() -> void:
	if Game.away() and not safe:
		add_mate(Game.st["companion"])
		add_mate(Game.st["companion2"])


func add_mate(who: String) -> void:
	if who == "" or mates.size() >= 2 or mates.any(func(c: Companion) -> bool: return c.id == who):
		return
	var c: Companion = Companion.create(who)
	c.stage = self
	c.side = 1.0 if mates.is_empty() else -1.0
	c.skill_cd += mates.size() * 3.0
	c.position = resolve(player.position + Vector3(-1.2 * c.side, 0, 0.6), 0.4)
	add_child(c)
	mates.append(c)
	companion = mates[0]


func boon(k: String) -> int:
	return int(trial.boons.get(k, 0)) if trial else 0


## 蓄滿的瞬間：刀身一閃
func charged(pos: Vector3) -> void:
	sparks.amount = 14
	sparks.direction = Vector3.UP
	sparks.position = pos + Vector3(0, 1.7, 0)
	sparks.restart()
	Audio.play("magnet", -2.0, 1.5)
	puff(pos, 0.7, 8)


## 兩端尖、中間厚的月牙，內緣透明
static var _moon: ArrayMesh
static func _crescent() -> ArrayMesh:
	if _moon == null:
		var s: SurfaceTool = SurfaceTool.new()
		s.begin(Mesh.PRIMITIVE_TRIANGLES)
		var n: int = 24
		for i: int in n:
			for k: Array in [[i, 0], [i, 1], [i + 1, 1], [i, 0], [i + 1, 1], [i + 1, 0]]:
				var f: float = float(k[0]) / n
				var a: float = lerpf(-1.25, 1.25, f)
				var w: float = pow(sin(f * PI), 0.8)
				var r: float = 1.75 - (0.95 * w if k[1] == 0 else 0.0)
				s.set_color(Color(1, 1, 1, 0.0 if k[1] == 0 else 0.95 * minf(1.0, w * 2.0)))
				s.add_vertex(Vector3(sin(a) * r, 0.35 * w * (1.0 if k[1] == 0 else 0.0), cos(a) * r))
		_moon = s.commit()
	return _moon


static func _wave_mat(c: Color) -> StandardMaterial3D:
	var m: StandardMaterial3D = StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	m.vertex_color_use_as_albedo = true
	m.albedo_color = c.lightened(0.35)
	return m


## 長劍武器技：往前飛的月牙形劍氣，會穿過敵人
func wave(pos: Vector3, dir: Vector3, dmg: float, c: Color) -> void:
	var n: MeshInstance3D = Kit.add(self, _crescent(), _wave_mat(c), pos + Vector3(0, 0.9, 0) - dir * 0.6, Vector3.ZERO, false)
	n.rotation.y = atan2(dir.x, dir.z)
	shots.append({"n": n, "v": dir * 15.0, "r": 1.3, "dmg": dmg, "t": 0.55, "f": true, "pierce": []})
	Audio.play("shot", -4.0, 0.7)


## 十字鎬武器技：震開一圈，小怪直接失去平衡
func quake(pos: Vector3, size: float) -> void:
	slam(pos, 2.2, -1.0)
	for e: Variant in enemies:
		if is_instance_valid(e) and not e.dead and not e.boss and e.position.distance_to(pos) < size + e.radius and e.state != "stagger":
			e.interrupt()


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
				if s.has("pierce") and is_instance_valid(e) and not e.dead and not e in s["pierce"] and flat.distance_to(e.position) < e.radius + float(s["r"]):
					s["pierce"].append(e)
					if not e.limbs.is_empty():
						e.hurt_limb(float(s["dmg"]) * 1.4, player.position)
					e.take(float(s["dmg"]) * _extra(e, true), flat, true)
					burst(e, (s["v"] as Vector3).normalized(), true)
					hitstop = 0.05
				elif not s.has("pierce") and not done and is_instance_valid(e) and not e.dead and flat.distance_to(e.position) < e.radius + float(s["r"]) + 0.2:
					e.take(float(s["dmg"]), flat, false, true)
					done = true
		elif flat.distance_to(player.position) < player.radius + float(s["r"]):
			done = player.take(float(s["dmg"]), flat) or done
		if done:
			n.queue_free()
			shots.erase(s)


func enemy_down(e: Enemy) -> void:
	Audio.play("kill" if not e.boss else "slam")
	if trial:
		trial.down(e)
		return
	Game.add_kill(e.id)
	Game.st["slain"]["%s_%d" % [id, e.index]] = true
	var got: Array[String] = []
	var drops: Array = (e.data["drops"] as Array).duplicate()
	if e.mult > 1.0:
		drops.append(["night_crystal", 1, 0.4])
	if e.elite != "":
		var g: int = 40 + int(e.max_hp / 6.0)
		Game.add_gold(g)
		got.append("賞金 %d G" % g)
		Plus.bump("elite")
		Plus.add_fame(3)
		Game.feat.emit("擊敗　" + e.elite, "boss")
		if e.flag != "":
			Game.set_flag(e.flag)
			mini_down.emit()
	for d: Array in drops:
		if randf() < float(d[2]) or e.elite != "":
			var n: int = (3 if e.elite != "" else 1) * (ceili(int(d[1]) * (e.mult if int(d[1]) > 1 else 1.0)) + (1 if e.mult > 1.0 and randf() < 0.5 and d[0] != "night_crystal" else 0))
			Game.add_item(d[0], n)
			got.append("%s ×%d" % [Game.items[d[0]]["name"], n])
	if not got.is_empty():
		Game.message.emit("獲得　" + "、".join(got))
	if e.boss:
		for s: Dictionary in shots:
			(s["n"] as Node3D).queue_free()
		shots.clear()
		shake = 0.6
		reveal = 0.0
		punch = 1.6
		Settings.buzz(180)
		Game.feat.emit("討伐成功", "win")
		player.hp = float(Game.st["max_hp"])
		player.max_hp = float(Game.st["max_hp"])
		boss_down.emit(e.id)


## 打斷部位：零件飛落、掉素材、說明效果
func limb_broken(e: Enemy, c: Dictionary) -> void:
	hitstop = 0.24
	shake = maxf(shake, 0.42)
	punch = 2.0
	Settings.buzz(90)
	Audio.play("slam", 0.0, 1.3)
	Audio.play("stagger", 0.0, 0.6)
	number(e.position + Vector3(0, 1.6, 0), String(c["name"]) + "　破壞！", Color("#ffb04a"), true)
	burst(e, (e.position - player.position).normalized(), true)
	Plus.bump("parts")
	if trial == null:
		Game.add_item(c["drop"][0], int(c["drop"][1]))
		Game.message.emit("%s壞了：%s。獲得 %s ×%d" % [c["name"], c["say"], Game.items[c["drop"][0]]["name"], int(c["drop"][1])])
	else:
		Game.message.emit("%s壞了：%s" % [c["name"], c["say"]])


## 把部位的外觀複製出來，彈開、落地、沉入地面
func debris(n: Node3D, from: Vector3) -> void:
	var c: Node3D = Node3D.new()
	add_child(c)
	c.global_transform = n.global_transform
	for m: Node in n.get_children():
		if m is MeshInstance3D and m.has_meta("surfs"):
			var q: MeshInstance3D = MeshInstance3D.new()
			q.mesh = Fuse.solo(m)
			q.transform = (m as MeshInstance3D).transform
			c.add_child(q)
	var a: Vector3 = c.position
	var out: Vector3 = Vector3(a.x - from.x, 0, a.z - from.z)
	out = (out.normalized() if out.length() > 0.1 else -player.forward()) * randf_range(1.8, 2.8)
	var spin: Vector3 = Vector3(randf_range(-2.4, 2.4), randf_range(-2, 2), randf_range(-2.4, 2.4))
	var r0: Vector3 = c.rotation
	var tw: Tween = c.create_tween()
	tw.tween_method(func(t: float) -> void:
		c.position = a + out * t + Vector3(0, 2.2 * 4.0 * t * (1.0 - t) * 0.5 - (a.y - 0.25) * t * t, 0)
		c.rotation = r0 + spin * t, 0.0, 1.0, 0.7)
	tw.tween_callback(func() -> void: puff(c.position, 1.1, 8))
	tw.tween_interval(2.4)
	tw.tween_property(c, "position:y", -2.0, 1.2)
	tw.tween_callback(c.queue_free)


func boss_phase(e: Enemy) -> void:
	shake = 0.4
	number(e.position + Vector3(0, 2, 0), "第二階段", Color("#ff9a5a"), true)
	Audio.play("roar")


func player_down() -> void:
	Settings.buzz(220)
	Game.feat.emit("你倒下了", "lose")
	Audio.play("fail")
	await get_tree().create_timer(1.6).timeout
	player_dead.emit(player.position)


func dodged(t: float = 1.0, from: Vector3 = Vector3.ZERO) -> void:
	if Plus.on("counter") and t < 0.17 and player.see_t <= 0.0:      # 最後一刻才翻滾
		player.see_t = 2.0 + 0.8 * boon("see")
		player.stamina = minf(Game.max_stamina(), player.stamina + 25.0)
		slow = 0.75
		punch = 0.9
		dodge_msg = 0.6
		Plus.bump("see")
		number(player.position, "看破！", Color("#ffe27a"), true)
		Audio.play("magnet", 0.0, 0.8)
		Settings.buzz(25)
		sparks.amount = 14
		sparks.direction = (player.position - from).normalized() + Vector3.UP
		sparks.position = player.position + Vector3(0, 0.9, 0)
		sparks.restart()
		return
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
	slow -= dt
	if slow > 0.0:
		gdt *= 0.28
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
	for c: Companion in mates:
		c.update(gdt)
	if trial:
		trial.step(dt)
	_update_shots(gdt)
	if not player.dead:
		Game.st["hp"] = player.hp


## 演出期間：只讓倒下的敵人和揮擊殘影播完
func settle(dt: float) -> void:
	for e: Variant in enemies:
		if is_instance_valid(e) and e.dead and not e.is_queued_for_deletion():
			e.update(dt * 0.45)
	var mt: StandardMaterial3D = player.arc_mesh.material_override
	mt.albedo_color.a = move_toward(mt.albedo_color.a, 0.0, dt * 3.5)


## 樹冠擋住主角時先藏起來
func _clear_view() -> void:
	for t: Node3D in trees:
		var d: Vector3 = t.position - player.position
		var hide_: bool = absf(d.x) < 1.9 and d.z > 0.3 and d.z < 4.2
		if t.get_meta("hid", false) != hide_:
			t.set_meta("hid", hide_)
			t.visible = not hide_


func present(dt: float) -> void:
	kick = kick.lerp(Vector3.ZERO, 1.0 - exp(-13.0 * dt))
	punch = lerpf(punch, 0.0, 1.0 - exp(-9.0 * dt))
	reveal = maxf(0.0, reveal - dt)
	for e: Variant in enemies:      # 停頓的瞬間，被打中的身體在原地顫動
		if is_instance_valid(e) and e.model:
			var on: bool = hitstop > 0.0 and e.flash > 0.4
			e.model.position.x = randf_range(-0.06, 0.06) if on else 0.0
			e.model.position.z = randf_range(-0.06, 0.06) if on else 0.0
	_clear_view()
	shake = move_toward(shake, 0.0, dt * 0.7)
	_cam(1.0 - exp(-6.0 * dt))
	_lens(dt)
	_light(1.0 - exp(-2.0 * dt))
	mood.refresh(daylight)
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


## 景深：對話時對焦在說話的人，頭目登場時對焦在頭目；戰鬥中不模糊
func _lens(dt: float) -> void:
	var show: bool = reveal > 0.0 and boss != null and is_instance_valid(boss)
	var talk: bool = focus != Vector3.INF
	var at: Vector3 = boss.position + Vector3(0, 1.4, 0) if show else (focus + Vector3(0, 0.8, 0) if talk else Vector3.ZERO)
	var inner: Vector2 = Vector2(0.4, 0.36) if show else Vector2(0.26, 0.26)
	if talk and not show:      # 主角和旁邊的人都要清楚
		var h: float = cam.get_viewport().get_visible_rect().size.y
		var c: Vector2 = cam.unproject_position(at)
		for n: Variant in people.values() + mates + [player]:
			if n != null and is_instance_valid(n) and n.position.distance_to(focus) < 4.0:
				var d: Vector2 = (cam.unproject_position(n.position + Vector3(0, 0.8, 0)) - c).abs() / h
				inner = inner.max(Vector2(minf(d.x + 0.16, 0.62), minf(d.y + 0.2, 0.5)))
	dof.step(dt, show or talk, cam, at, inner)
	if water:
		water.step(dt)


func _cam(k: float) -> void:
	var look: Vector3 = player.position + Vector3(0, 0.9, 0)
	var off: Vector3 = Vector3(0, 11.5, 11.0)
	if data.get("indoor", false):
		off = Vector3(0, 8.0, 8.6)
		look = Vector3(player.position.x * 0.45, 0.5, player.position.z * 0.35 - 0.4)
	elif boss and is_instance_valid(boss) and (not boss.dead or boss.time < 2.0):
		look = look.lerp(boss.position + Vector3(0, 1.0 if reveal > 0.0 else 0.0, 0), 0.9 if reveal > 0.0 else 0.42)
		off *= 0.85 if reveal > 0.0 else 1.25
	elif Settings.values["near"] and focus == Vector3.INF:
		off = Vector3(0, 7.7, 8.2)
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
	if Settings.values["shake"]:
		cam.h_offset += kick.x
		cam.v_offset -= kick.z * 0.7
		cam.fov = 38.0 - punch * 2.4
	else:
		cam.fov = 38.0


const SKY: Array = [[0, "#1b2140", "#6a7ac0", 0.28, 0.5], [330, "#3a3a5e", "#b09ac0", 0.4, 0.55], [420, "#c8a890", "#ffd9a8", 0.95, 0.75], [600, "#a8c4d8", "#fff2dc", 1.2, 0.85], [960, "#b8c0b8", "#ffe8c0", 1.15, 0.8], [1080, "#c08868", "#ffa868", 0.95, 0.68], [1170, "#4a3a5e", "#a884b8", 0.45, 0.55], [1230, "#1b2140", "#7f90d8", 0.32, 0.5], [1440, "#161b36", "#7f90d8", 0.3, 0.48]]

const LOW_SUN: float = 2.6      # 實測各地點後，讓高低畫質亮度一致

var daylight: float = 1.0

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
	daylight = clampf((se - 0.3) / 0.65, 0.0, 1.0)
	se *= 0.62
	ae *= 0.66
	var wild: bool = not safe and not data.get("dark", false)
	if wild:      # 城外：陽光偏金、陰影偏冷，明暗對比拉大
		se *= 0.94
		ae *= 0.76
		sc = sc.lerp(Color("#ffcf92"), 0.35 * daylight)
	if data.get("snow", false):
		se *= 0.72
		ae *= 0.8
	var amb: Color = bg.lerp(Color("#c0c4d8"), 0.4)
	if wild:
		amb = amb.lerp(Color("#7d8fb8"), 0.55)
	if data.get("indoor", false):
		bg = Color("#0d0a0e"); sc = Color("#ffdcb0"); se = 0.42; ae = 0.5; amb = Color("#b8a8a4")
	elif data.get("dark", false):
		bg = Color("#07060a"); sc = Color("#a8a0dc"); se = 0.5; ae = 0.72; amb = Color("#9a8cac")
	elif data.has("fog"):
		bg = bg.lerp(Color(data["fog"]) * se, 0.6)
		env.fog_light_color = bg
	if Settings.low:      # 沒有陰影的光源疊加方式不同，會偏暗，補回來
		se = se * LOW_SUN
	env.background_color = env.background_color.lerp(bg, k)
	env.ambient_light_color = env.ambient_light_color.lerp(amb, k)
	env.ambient_light_energy = lerpf(env.ambient_light_energy, ae, k)
	sun.light_color = sun.light_color.lerp(sc, k)
	sun.light_energy = lerpf(sun.light_energy, se, k)
	sun.rotation_degrees = Vector3(-52, 38, 0) if safe else Vector3(-41, 44, 0)      # 城外太陽較低，影子拉長
	if lantern:
		lantern.light_energy = lerpf(lantern.light_energy, (1.75 + 0.22 * sin(Time.get_ticks_msec() * 0.011) * sin(Time.get_ticks_msec() * 0.0043)) if (Game.is_night() or data.get("dark", false)) and not data.get("indoor", false) else 0.0, k)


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
	for c: Node in n.get_children().slice(1):
		c.queue_free()
	sparks.position = it["pos"] + Vector3(0, 0.8, 0)
	sparks.restart()
