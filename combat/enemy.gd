class_name Enemy
extends Fighter
## 所有魔物共用的行為：發現、接近、前搖、出招、收招、硬直。數據在 enemies.json。

const F: float = 1.0 / 60.0
var id: String
var data: Dictionary
var index: int = 0
var boss: bool = false
var state: String = "idle"
var time: float = 0.0
var home: Vector3
var atk: Dictionary = {}
var atk_target: Vector3
var spots: Array[Vector3] = []
var warn: Array[MeshInstance3D] = []
var hit: bool = false
var cooldown: float = 0.0
var poise: float = 0.0
var mult: float = 1.0
var phase2: bool = false
var weak_t: float = 0.0
var slow_t: float = 0.0
var model: Node3D
var human: Humanoid
var parts: Dictionary = {}
var anim: float = 0.0
var bar: Node3D
var bar_fill: MeshInstance3D
var wander: Vector3 = Vector3.ZERO
var alert: bool = false
var core_mat: StandardMaterial3D
var last_kind: int = -1
var taunt: Node3D
var taunt_t: float = 0.0


static func create(id_: String, night: bool) -> Enemy:
	var e: Enemy = Enemy.new()
	e.id = id_
	e.data = Game.enemies[id_]
	e.boss = e.data.get("boss", false)
	e.mult = float(Game.bal["night_mult"]) if night and not e.boss else 1.0
	e.max_hp = float(e.data["hp"]) * e.mult
	e.hp = e.max_hp
	e.radius = float(e.data["radius"])
	e._build()
	return e


func _build() -> void:
	var c: Color = Color(data["color"])
	if mult > 1.0:
		c = c.lerp(Color("#5a2a7a"), 0.35)
	var s: float = float(data.get("scale", 1.0))
	model = Node3D.new()
	add_child(model)
	var eye: StandardMaterial3D = Kit.mat(Color("#ff5a3c") if mult > 1.0 or boss else Color("#ffe08a"), 1, 0, 1.2)
	var m: StandardMaterial3D = Kit.mat(c)
	match String(data["model"]):
		"slime":
			Kit.add(model, Kit.ball(0.6, 14), m, Vector3(0, 0.45, 0))
			Kit.add(model, Kit.ball(0.22, 10), Kit.mat(c.lightened(0.35)), Vector3(-0.18, 0.8, 0.12))
			for x: float in [-0.18, 0.18]:
				Kit.add(model, Kit.box(0.09, 0.15, 0.05), Kit.mat(Color("#1f2a26")), Vector3(x, 0.5, 0.57))
		"wolf":
			model.scale = Vector3.ONE * s
			Kit.add(model, Kit.box(0.5, 0.5, 1.1), m, Vector3(0, 0.75, -0.05))
			Kit.add(model, Kit.box(0.6, 0.56, 0.5), Kit.mat(c.darkened(0.15)), Vector3(0, 0.85, 0.35))
			var hd: Node3D = Node3D.new()
			hd.position = Vector3(0, 1.0, 0.65)
			model.add_child(hd)
			parts["head"] = hd
			Kit.add(hd, Kit.box(0.42, 0.4, 0.42), m, Vector3(0, 0.05, 0.1))
			Kit.add(hd, Kit.box(0.24, 0.2, 0.34), Kit.mat(c.darkened(0.2)), Vector3(0, -0.04, 0.42))
			for x: float in [-1.0, 1.0]:
				Kit.add(hd, Kit.box(0.07, 0.07, 0.04), eye, Vector3(0.13 * x, 0.12, 0.32))
				Kit.add(hd, Kit.cyl(0.0, 0.06, 0.42, 6), Kit.mat(Color("#e8dcc4")), Vector3(0.15 * x, 0.38, 0.12), Vector3(28, 0, -12 * x))
			for i: int in 4:
				var leg: Node3D = Node3D.new()
				leg.position = Vector3(0.19 * (1 if i % 2 == 0 else -1), 0.6, 0.38 if i < 2 else -0.45)
				model.add_child(leg)
				Kit.add(leg, Kit.box(0.14, 0.6, 0.16), Kit.mat(c.darkened(0.25)), Vector3(0, -0.3, 0))
				parts["leg%d" % i] = leg
			Kit.add(model, Kit.cyl(0.03, 0.13, 0.7, 6), m, Vector3(0, 0.95, -0.85), Vector3(-60, 0, 0))
		"rock":
			Kit.add(model, Kit.box(1.5, 0.8, 1.7), m, Vector3(0, 0.6, 0), Vector3(0, 0, 0))
			Kit.add(model, Kit.box(1.15, 0.5, 1.3), Kit.mat(c.lightened(0.1)), Vector3(0, 1.1, -0.1), Vector3(0, 12, 0))
			Kit.add(model, Kit.box(0.9, 0.5, 0.2), Kit.mat(Color("#d08a6a")), Vector3(0, 0.6, -0.85))
			Kit.add(model, Kit.box(0.7, 0.4, 0.4), Kit.mat(c.darkened(0.3)), Vector3(0, 0.45, 0.95))
			for x: float in [-1.0, 1.0]:
				Kit.add(model, Kit.box(0.1, 0.1, 0.05), eye, Vector3(0.2 * x, 0.55, 1.16))
				for z: float in [-0.5, 0.0, 0.5]:
					Kit.add(model, Kit.box(0.5, 0.14, 0.14), Kit.mat(c.darkened(0.3)), Vector3(0.9 * x, 0.2, z), Vector3(0, 0, -28 * x))
		"golem":
			for x: float in [-1.0, 1.0]:
				Kit.add(model, Kit.box(0.8, 1.2, 0.9), Kit.mat(c.darkened(0.2)), Vector3(0.65 * x, 0.6, 0))
				var arm: Node3D = Node3D.new()
				arm.position = Vector3(1.6 * x, 3.0, 0)
				model.add_child(arm)
				parts["arm%d" % int(x)] = arm
				Kit.add(arm, Kit.box(0.75, 1.5, 0.8), m, Vector3(0.15 * x, -0.6, 0))
				Kit.add(arm, Kit.box(1.0, 1.0, 1.05), Kit.mat(c.darkened(0.1)), Vector3(0.2 * x, -1.75, 0))
			Kit.add(model, Kit.box(2.5, 1.9, 1.6), m, Vector3(0, 2.2, 0))
			Kit.add(model, Kit.box(0.9, 0.7, 0.9), Kit.mat(c.darkened(0.1)), Vector3(0, 3.45, 0.15))
			for x: float in [-0.2, 0.2]:
				Kit.add(model, Kit.box(0.16, 0.12, 0.05), eye, Vector3(x, 3.5, 0.62))
			core_mat = StandardMaterial3D.new()
			core_mat.albedo_color = Color("#3a1a10")
			core_mat.emission_enabled = true
			core_mat.emission = Color("#ff7a24")
			Kit.add(model, Kit.box(0.95, 0.95, 0.2), core_mat, Vector3(0, 2.3, 0.8), Vector3(0, 0, 45))
		"treant":
			Kit.add(model, Kit.cyl(0.8, 1.5, 3.6, 9), m, Vector3(0, 1.8, 0))
			for i: int in 7:
				Kit.add(model, Kit.cyl(0.05, 0.28, 2.6, 6), Kit.mat(c.darkened(0.1)), Vector3(0.9 * cos(i * 0.9), 3.9, 0.9 * sin(i * 0.9)), Vector3(38 * sin(i * 0.9), 0, -38 * cos(i * 0.9)))
				Kit.add(model, Kit.cyl(0.08, 0.3, 1.8, 6), Kit.mat(c.darkened(0.2)), Vector3(1.5 * cos(i * 0.9), 0.25, 1.5 * sin(i * 0.9)), Vector3(-76 * sin(i * 0.9), 0, 76 * cos(i * 0.9)))
			for x: float in [-0.4, 0.4]:
				Kit.add(model, Kit.box(0.34, 0.2, 0.12), eye, Vector3(x, 2.3, 1.08), Vector3(0, 0, -16 * signf(x)))
			Kit.add(model, Kit.box(0.8, 0.22, 0.12), Kit.mat(Color("#1a1210")), Vector3(0, 1.6, 1.2))
		"knight", "mage", "king":
			var hex: String = "#" + c.to_html(false)
			var d: Dictionary = {"top": hex, "bottom": "#2a2430", "skin": "#3a3038", "helmet": true, "scale": s}
			if data["model"] == "mage":
				d = {"top": hex, "bottom": hex, "skin": "#" + c.lightened(0.2).to_html(false), "hair": "#" + c.darkened(0.3).to_html(false), "style": "messy", "cape": hex, "scale": 0.95}
			elif data["model"] == "king":
				d = {"top": "#3a2240", "bottom": "#241628", "skin": "#c8a8a0", "hair": "#d8d4dc", "style": "long", "cape": "#7a1f3a", "horns": true, "scale": s}
			human = Humanoid.create(d)
			model.add_child(human)
			if data["model"] != "mage":
				human.hold("axe" if data["model"] == "king" else "sword")
	bar = Node3D.new()
	bar.position.y = {"slime": 1.5, "wolf": 1.9 * s, "rock": 2.0, "golem": 4.6, "treant": 5.2}.get(data["model"], 2.0 * s + 0.2)
	bar.visible = false
	add_child(bar)
	if not boss:
		Kit.add(bar, Kit.box(1.24, 0.15, 0.03), Kit.mat(Color("#1a1216"), 1, 0, 0.01), Vector3.ZERO, Vector3.ZERO, false)
		bar_fill = Kit.add(bar, Kit.box(1.2, 0.11, 0.05), Kit.mat(Color("#e0573e"), 1, 0, 0.7), Vector3(0, 0, 0.02), Vector3.ZERO, false)


func _go(s: String) -> void:
	state = s
	time = 0.0
	hit = false


func update(dt: float) -> void:
	time += dt
	anim += dt
	cooldown -= dt
	weak_t -= dt
	slow_t -= dt
	taunt_t -= dt
	flash = maxf(0.0, flash - dt * 5.0)
	knock(dt)
	bar.global_rotation = Vector3(-0.7, 0, 0)
	var sp: float = float(data["speed"]) * (0.5 if slow_t > 0.0 else 1.0) * (1.15 if phase2 else 1.0)
	var target: Node3D = taunt if taunt_t > 0.0 and is_instance_valid(taunt) else stage.player
	var d: Vector3 = flat_to(target.position)
	var dist: float = d.length()
	match state:
		"idle":
			if time > 2.5:
				time = 0.0
				wander = Vector3(randf_range(-1, 1), 0, randf_range(-1, 1)) if randf() < 0.6 else Vector3.ZERO
				if position.distance_to(home) > 5.0:
					wander = flat_to(home).normalized()
			shift(wander * sp * 0.3 * dt)
			face(wander, dt, 4.0)
			if not stage.player.dead and dist < float(data["sight"]) * (1.3 if mult > 1.0 else 1.0) and (boss or alert or stage.player.running or absf(angle_difference(yaw, atan2(d.x, d.z))) < 1.5 or dist < 4.0):
				wake()
		"chase": _chase(dt, d, dist, sp)
		"wind": _wind(dt, target)
		"active": _active(dt)
		"rec":
			if time > float(atk["rec"]) * F * (0.8 if phase2 else 1.0):
				cooldown = randf_range(0.15, 0.6)
				_go("chase")
		"stagger":
			if time > (3.0 if boss else 1.2):
				poise = 0.0
				_go("chase")
		"flee":
			shift(-d.normalized() * sp * 0.9 * dt)
			face(-d, dt)
			if time > 5.0 or dist > 16.0:
				_go("chase")
		"dead":
			if id == "king":      # 魔王倒下後還要說話，不會消失
				human.mode = "hurt"
				human.animate(dt)
				return
			model.scale = model.scale.lerp(Vector3(1.2, 0.02, 1.2) * maxf(model.scale.x, 0.5), dt * 4.0)
			if time > 1.0:
				queue_free()
	_pose(dt)


func wake() -> void:
	if state == "idle":
		alert = true
		bar.visible = not boss
		_go("chase")
		for e: Variant in stage.enemies:
			if is_instance_valid(e) and e != self and e.id == id and e.position.distance_to(position) < 6.0:
				e.wake()


func _attacks() -> Array:
	return data["attacks"] + (data.get("phase2", []) if phase2 else [])


func _chase(dt: float, d: Vector3, dist: float, sp: float) -> void:
	if stage.player.dead or (not boss and position.distance_to(home) > 24.0):
		if position.distance_to(home) > 1.0:
			shift(flat_to(home).normalized() * sp * dt)
			face(flat_to(home), dt)
		else:
			alert = false
			_go("idle")
		if stage.player.dead or dist > 14.0:
			return
	face(d, dt, 5.0)
	if cooldown <= 0.0:
		var ok: Array = []
		for i: int in _attacks().size():
			var a: Dictionary = _attacks()[i]
			if not a.has("chain") and dist < float(a["range"]) + stage.player.radius and (i != last_kind or _attacks().size() < 3):
				ok.append(i)
		if not ok.is_empty() and stage.may_attack(self):
			last_kind = ok[randi() % ok.size()]
			begin(_attacks()[last_kind])
			return
	var keep: float = float(data.get("keep", 0.0))
	if keep > 0.0 and dist < keep - 1.0:
		shift(-d.normalized() * sp * 0.7 * dt)
	elif dist > maxf(keep, radius + 1.0):
		shift(d.normalized() * sp * dt)


func begin(a: Dictionary) -> void:
	atk = a
	_go("wind")
	atk_target = stage.player.position
	var size: float = float(a["size"])
	spots = []
	match String(a["shape"]):
		"circle": _warn(Kit.fan(size, 360), Vector3.ZERO if not a.has("lunge") else Vector3(0, 0, minf(float(a["lunge"]), flat_to(atk_target).length())))
		"cone": _warn(Kit.fan(size + radius * 0.5, float(a["angle"])), Vector3.ZERO)
		"line": _warn(Kit.box(size, 0.02, float(a["range"])), Vector3(0, 0, float(a["range"]) / 2.0))
		"ring": _warn(Kit.fan(size, 360, 2.6), Vector3.ZERO)
		"rain":
			for i: int in int(a["count"]):
				var p: Vector3 = stage.player.position + (Vector3.ZERO if i == 0 else Vector3(randf_range(-5, 5), 0, randf_range(-5, 5)))
				spots.append(p)
				_warn(Kit.fan(size, 360), p, true)
	Audio.play("warn", -9.0 if not boss else -4.0, 0.7 if boss else 1.1)


func _warn(mesh: Mesh, pos: Vector3, world: bool = false) -> void:
	var m: MeshInstance3D = MeshInstance3D.new()
	m.mesh = mesh
	var mt: StandardMaterial3D = StandardMaterial3D.new()
	mt.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mt.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mt.cull_mode = BaseMaterial3D.CULL_DISABLED
	mt.albedo_color = Color(1.0, 0.25, 0.12, 0.2)
	m.material_override = mt
	m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	if world:
		stage.add_child(m)
	else:
		add_child(m)
	m.position = pos + Vector3(0, 0.05, 0)
	warn.append(m)


func clear_warn() -> void:
	for m: MeshInstance3D in warn:
		if is_instance_valid(m):
			m.queue_free()
	warn.clear()


func _wind(dt: float, target: Node3D) -> void:
	var total: float = float(atk["wind"]) * F
	var p: float = time / total
	if p < 0.6 and atk["shape"] != "rain":
		face(flat_to(target.position), dt, 3.5)
	for m: MeshInstance3D in warn:
		(m.material_override as StandardMaterial3D).albedo_color.a = lerpf(0.16, 0.62, p * p)
	if time >= total:
		clear_warn()
		_go("active")
		stage.shake = maxf(stage.shake, 0.12 if boss else 0.0)
		if boss or data["model"] == "rock":
			Audio.play("slam", -5.0)
		if atk["shape"] == "shot":
			var n: int = int(atk["count"])
			for i: int in n:
				var a: float = yaw + deg_to_rad((i - (n - 1) / 2.0) * 16.0)
				stage.shoot(position + Vector3(sin(a), 0, cos(a)) * (radius + 0.4), Vector3(sin(a), 0, cos(a)) * float(atk["speed"]), float(atk["size"]), float(atk["dmg"]) * mult, Color(data["color"]).lightened(0.3))


func _active(dt: float) -> void:
	var total: float = float(atk["active"]) * F
	if atk.has("lunge"):
		shift(forward() * float(atk["lunge"]) / total * dt)
	if not hit:
		var size: float = float(atk["size"])
		var who: Array = [stage.player]
		if stage.companion:
			who.append(stage.companion)
		for f: Fighter in who:
			var ok: bool = false
			match String(atk["shape"]):
				"circle": ok = flat_to(f.position).length() < size + f.radius * 0.5
				"cone": ok = in_arc(f.position, f.radius, size + radius * 0.5, float(atk["angle"]))
				"line": ok = in_arc(f.position, f.radius, radius + size * 0.6, 200) if atk.has("lunge") else _in_line(f, size)
				"ring":
					var l: float = flat_to(f.position).length()
					ok = l < size + 0.2 and l > 2.6
				"rain":
					for s: Vector3 in spots:
						ok = ok or f.position.distance_to(s) < size + f.radius * 0.5
			if ok and f == stage.player:
				hit = true
				f.take(float(atk["dmg"]) * mult, position)
			elif ok:
				f.take(float(atk["dmg"]) * mult, position)
	if time >= total:
		if atk.has("next"):
			begin(data["attacks"][int(atk["next"])])
		else:
			_go("rec")


func _in_line(f: Fighter, size: float) -> bool:
	var l: Vector3 = (f.position - position).rotated(Vector3.UP, -yaw)
	return absf(l.x) < size / 2.0 + f.radius * 0.6 and l.z > 0.0 and l.z < float(atk["range"])


func take(dmg: float, _from: Vector3, heavy: bool = false, quiet: bool = false) -> void:
	if dead:
		return
	wake()
	hp -= dmg
	flash = 1.0
	stage.number(position + Vector3(0, bar.position.y - 1.6, 0), str(maxi(1, roundi(dmg))), Color("#fff0c8") if not quiet else Color("#bfe0ff"), heavy)
	if bar_fill:
		bar_fill.scale.x = maxf(0.001, hp / max_hp)
		bar_fill.position.x = -0.6 * (1.0 - bar_fill.scale.x)
	if hp <= 0.0:
		dead = true
		clear_warn()
		_go("dead")
		stage.enemy_down(self)
		return
	if boss and not phase2 and hp < max_hp * 0.5:
		phase2 = true
		stage.boss_phase(self)
	poise += dmg * (2.2 if heavy else 1.0) * (1.6 if phase2 and heavy else 1.0)
	if poise >= float(data["poise"]) * (2.0 if boss else 1.0) and state != "stagger":
		interrupt()
	elif not boss:
		push = (position - _from).normalized() * (4.0 if heavy else 2.0)
		push.y = 0.0
	if data.has("flee") and hp < max_hp * float(data["flee"]) and state == "chase":
		_go("flee")


func interrupt() -> void:
	clear_warn()
	poise = 0.0
	_go("stagger")
	Audio.play("stagger", -4.0)
	stage.number(position + Vector3(0, 0.6, 0), "失去平衡！", Color("#ffd257"))


func _pose(dt: float) -> void:
	var up: float = 0.0
	var sq: float = 1.0
	var tilt: float = 0.0
	var w: float = clampf(time / maxf(0.01, float(atk.get("wind", 40)) * F), 0.0, 1.0) if state == "wind" else 0.0
	match state:
		"chase", "flee", "idle": up = absf(sin(anim * 6.0)) * 0.06
		"wind":
			sq = 1.0 - 0.3 * w if data["model"] == "slime" else 1.0
			tilt = -0.28 * w
		"active":
			sq = 1.25 if data["model"] == "slime" else 1.0
			tilt = 0.32
			up = 0.4 if data["model"] == "slime" else 0.0
		"stagger": tilt = 0.3 + 0.05 * sin(anim * 20.0)
	if state == "dead":
		return
	var k: float = 1.0 - exp(-16.0 * dt)
	model.position.y = lerpf(model.position.y, up, k)
	if human:
		human.swing = 0
		match state:
			"wind": human.mode = "windup"
			"active":
				human.mode = "swing"
				human.progress = clampf(time / 0.12, 0, 1)
			"rec": human.mode = "swing"
			"stagger": human.mode = "hurt"
			"idle": human.mode = "walk" if wander != Vector3.ZERO else "idle"
			_: human.mode = "walk"
		human.animate(dt)
	else:
		model.rotation.x = lerpf(model.rotation.x, tilt if data["model"] != "golem" else tilt * 0.5, k)
	if data["model"] == "slime":
		model.scale = model.scale.lerp(Vector3(1.0 / sqrt(sq), sq + 0.05 * sin(anim * 5.0), 1.0 / sqrt(sq)), k)
	for i: int in 4:
		if parts.has("leg%d" % i):
			parts["leg%d" % i].rotation.x = 0.7 * sin(anim * 11.0 + (PI if i in [1, 2] else 0.0)) if state in ["chase", "flee"] else 0.0
	for s: int in [-1, 1]:
		if parts.has("arm%d" % s):
			var a: float = -2.6 * w if state == "wind" else (-0.7 if state == "active" else 0.15 * sin(anim * 3.0 + s))
			parts["arm%d" % s].rotation.x = lerpf(parts["arm%d" % s].rotation.x, a, k)
	if core_mat:
		core_mat.emission_energy_multiplier = (1.6 if phase2 else 0.5) + 0.3 * sin(anim * 5.0)
	if data["model"] != "slime":
		var base: float = float(data.get("scale", 1.0)) if data["model"] == "wolf" else 1.0
		model.scale = Vector3.ONE * base * (1.0 + 0.09 * flash)
