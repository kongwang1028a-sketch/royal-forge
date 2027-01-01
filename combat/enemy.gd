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
var meshes: Array[MeshInstance3D] = []      # 建造時是零件，之後換成合併好的 fuse
var fuse: Fuse
var _lit: bool = false
var _soul: bool = false
var stuck_t: float = 0.0       # 被障礙擋住時，繞路的剩餘時間
var stuck_side: float = 1.0
var round_t: float = 0.0
var anim: float = 0.0
var bar: Node3D
var bar_fill: MeshInstance3D
var wander: Vector3 = Vector3.ZERO
var alert: bool = false
var core_mat: StandardMaterial3D
var last_kind: int = -1
var taunt: Node3D
var taunt_t: float = 0.0
var power: float = 1.0        # 傷害倍率：夜晚、菁英、周目、試煉
var grow: float = 1.0         # 體型倍率
var elite: String = ""
var flag: String = ""         # 打倒後要記下的劇情旗標
var crit: bool = false        # 剛失去平衡，下一擊是處決
var dot: float = 0.0          # 中毒或燃燒：每半秒的傷害
var dot_t: float = 0.0
var dot_tick: float = 0.0
var dot_c: Color
var limbs: Array[Dictionary] = []      # 可以打斷的部位（plus.json 的 parts）
var hurt: float = 1.0                  # 部位壞掉後，受到的傷害變多


## title 是 Plus.TITLES 的一項；hard 給試煉逐波加強：[生命倍率, 傷害倍率]
static func create(id_: String, night: bool, title: Array = [], hard: Array = [1.0, 1.0]) -> Enemy:
	var e: Enemy = Enemy.new()
	e.id = id_
	e.data = Game.enemies[id_]
	e.boss = e.data.get("boss", false)
	e.mult = float(Game.bal["night_mult"]) if night and not e.boss else 1.0
	var c: int = Plus.cycle()
	e.power = e.mult * (1.0 + 0.3 * c) * float(hard[1])
	e.max_hp = float(e.data["hp"]) * e.mult * (1.0 + 0.6 * c) * float(hard[0])
	if not title.is_empty():
		var t: Dictionary = title[1]
		e.elite = String(title[0]) + String(e.data["name"])
		e.data = e.data.duplicate(true)
		e.data["speed"] = float(e.data["speed"]) * float(t.get("speed", 1.05))
		e.data["poise"] = float(e.data["poise"]) * float(t.get("poise", 1.4))
		for a: Dictionary in e.data["attacks"]:
			a["rec"] = float(a["rec"]) * float(t.get("rec", 0.9))
		e.power *= 1.2 * float(t.get("dmg", 1.0))
		e.max_hp *= 2.0 * float(t.get("hp", 1.0))
		e.grow = 1.2 * float(t.get("size", 1.0))
		e.data["radius"] = float(e.data["radius"]) * e.grow
	e.hp = e.max_hp
	e.radius = float(e.data["radius"])
	e._build()
	if e.boss and Plus.on("parts") and Plus.data["parts"].has(id_):
		e.data = e.data.duplicate(true)      # 部位壞掉會改招式，不能改到共用資料
		for p: Dictionary in Plus.data["parts"][id_]:
			var most: float = e.max_hp * float(p["hp"])
			e.limbs.append({"cfg": p, "hp": most, "max": most, "broken": false})
	return e


func _build() -> void:
	var c: Color = Color(data["color"])
	if mult > 1.0:
		c = c.lerp(Color("#5a2a7a"), 0.35)
	var s: float = float(data.get("scale", 1.0))
	model = Node3D.new()
	add_child(model)
	var eye: Color = Color("#ff5a3c") if mult > 1.0 or boss else Color("#ffd866")
	var hex: String = "#" + c.to_html(false)
	var kind: String = data["model"]
	match kind:
		"mage":
			var el: String = {"mosskin": "moss", "frostling": "ice", "emberling": "fire"}[id]
			human = Humanoid.create({"outfit": "wraith", "element": el, "top": hex, "sleeve": hex, "bottom": hex, "glove": "#" + c.darkened(0.45).to_html(false), "boot": hex, "skin": "#" + c.darkened(0.5).to_html(false), "eye": "#" + eye.to_html(false), "trim": {"moss": "#d8f07a", "ice": "#bfeaff", "fire": "#ffd25a"}[el], "scale": 1.02})
		"knight":
			var d: Dictionary = {"model": "glen", "outfit": "knight", "armor": true, "male": true, "helm": "full", "metal": hex, "top": hex, "bottom": "#2a2430", "glove": "#2f2a34", "boot": "#2f2a34", "trim": "#a8844a", "cape": "#6e2430", "plume": "#a8303a", "eye": "#" + eye.to_html(false), "scale": s, "wide": 1.08}
			if boss:
				d.merge({"spikes": true, "cape": "#4a1626", "trim": "#d0a050", "cape_len": 0.92, "wide": 1.18}, true)
			else:
				d.erase("cape")
			human = Humanoid.create(d)
		"king":
			human = Humanoid.create({"model": "king", "outfit": "king", "armor": true, "male": true, "metal": "#3a2f44", "top": "#3a2f44", "bottom": "#241c2c", "glove": "#2a2030", "boot": "#2a2030", "skin": "#e2c6c4", "hair": "#e8e4f0", "style": "long", "hair_len": 0.72, "eye": "#d83a4a", "hat": "horns", "beard": true, "stern": true, "trim": "#d0a050", "cape": "#8a1f3c", "cape_len": 0.95, "scale": s, "wide": 1.14})
		_:
			MonsterModel.build(self, c, eye)
			Kit.blob(self, radius * 1.15)
	if human:
		model.add_child(human)
		if boss:
			MonsterModel.plates(self, kind == "king")
		if kind != "mage":
			human.hold("hammer" if kind == "king" else "sword")
	Sculpt.tol = 0.0
	if not meshes.is_empty():
		var reach: float = maxf(2.2, bar_height() * 0.9)
		fuse = Fuse.make(human if human else model, meshes, "%s_%s_%s" % [id, mult > 1.0, "plates" if human else ""], AABB(Vector3(-reach, -0.5, -reach), Vector3(reach * 2, reach * 1.8, reach * 2)))
		meshes = [fuse]
	if human:
		meshes.append(human.fuse)
	bar = Node3D.new()
	bar.position.y = bar_height()
	bar.position.y *= grow
	bar.visible = false
	add_child(bar)
	if elite != "":
		Kit.label(self, elite, Vector3(0, bar.position.y + 0.42, 0), 40, Color("#ffd257"))
		Kit.add(self, Kit.fan(radius + 0.45, 360, radius + 0.3), Kit.mat(Color(1, 0.8, 0.3, 0.75)), Vector3(0, 0.05, 0), Vector3.ZERO, false)
	model.scale = Vector3.ONE * grow
	if not boss:
		Kit.add(bar, Kit.box(1.24, 0.15, 0.03), Kit.mat(Color("#1a1216"), 1, 0, 0.01), Vector3.ZERO, Vector3.ZERO, false)
		bar_fill = Kit.add(bar, Kit.box(1.2, 0.11, 0.05), Kit.mat(Color("#e0573e"), 1, 0, 0.7), Vector3(0, 0, 0.02), Vector3.ZERO, false)


func bar_height() -> float:
	var s: float = float(data.get("scale", 1.0))
	return {"slime": 1.5, "wolf": 1.9 * s, "rock": 2.0, "golem": 5.0, "treant": 5.6}.get(data["model"], 2.0 * s + 0.2)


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
	if dot_t > 0.0 and not dead:
		dot_t -= dt
		dot_tick -= dt
		if dot_tick <= 0.0:
			dot_tick = 0.5
			take(dot, position, false, true)
			flash = 0.0
			if dead:
				return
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
			if id == "king" and stage.trial == null:      # 魔王倒下後還要說話，不會消失
				human.mode = "kneel"
				human.animate(dt)
				_flash()
				return
			_die(dt)
	_pose(dt)


## 倒下、沉入地面，靈魂般的光點飄起
func _die(dt: float) -> void:
	_flash()
	if not _soul:
		_soul = true
		bar.visible = false
		stage.puff(position, radius * 1.6, 8)
		var s: CPUParticles3D = CPUParticles3D.new()
		s.mesh = Kit.ball(0.05, 5)
		s.material_override = Kit.mat(Color("#fff0c0"), 1, 0, 1.6)
		s.amount = 40 if boss else 14
		s.lifetime = 1.4
		s.one_shot = true
		s.explosiveness = 0.55
		s.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
		s.emission_sphere_radius = radius
		s.direction = Vector3.UP
		s.spread = 25.0
		s.gravity = Vector3(0, 1.4, 0)
		s.initial_velocity_min = 0.6
		s.initial_velocity_max = 2.2
		s.position = position + Vector3(0, 0.6, 0)
		var cv: Curve = Curve.new()
		cv.add_point(Vector2(0, 1))
		cv.add_point(Vector2(1, 0))
		s.scale_amount_curve = cv
		stage.add_child(s)
		s.emitting = true
		var tw: Tween = s.create_tween()
		tw.tween_interval(3.0)
		tw.tween_callback(s.queue_free)
	if human:
		human.mode = "dead"
		human.progress = minf(1.0, time * 1.1)
		human.animate(dt)
	elif data["model"] == "slime":
		model.scale = model.scale.lerp(Vector3(1.5, 0.05, 1.5) * grow, 1.0 - exp(-9.0 * dt))
	else:
		var side: float = 1.45 if data["model"] == "wolf" else 0.35
		model.rotation.z = lerpf(model.rotation.z, side, 1.0 - exp(-7.0 * dt))
	if time > 0.75:
		model.position.y -= dt * (1.6 if boss else 0.9)
	if time > (2.2 if boss else 1.6):
		queue_free()


func wake() -> void:
	if state == "idle":
		if boss and not alert:
			stage.boss_wake(self)
		alert = true
		bar.visible = not boss
		_go("chase")
		for e: Variant in stage.enemies:
			if is_instance_valid(e) and e != self and e.id == id and e.position.distance_to(position) < 6.0:
				e.wake()


## 朝目標走。前方不通時，挑偏離最小又走得通的方向，並沿同一側繞完，避免卡在石頭後面
func _walk(dir: Vector3, sp: float, dt: float) -> void:
	stuck_t -= dt
	round_t = round_t + sp * dt if stuck_t > 0.0 else 0.0
	if round_t > 9.0:      # 繞太遠，換另一側
		round_t = 0.0
		stuck_side = -stuck_side
	if not _open(dir):
		if stuck_t <= 0.0:      # 剛碰到障礙：選比較順的一側
			stuck_side = 1.0
			for a: float in [0.4, 0.8, 1.2, 1.6, 2.0]:
				if _open(dir.rotated(Vector3.UP, a)):
					break
				if _open(dir.rotated(Vector3.UP, -a)):
					stuck_side = -1.0
					break
		stuck_t = 1.2
		var found: bool = false
		for i: int in 8:
			var t: Vector3 = dir.rotated(Vector3.UP, stuck_side * 0.35 * (i + 1))
			if _open(t):
				dir = t
				found = true
				break
		if not found:
			stuck_side = -stuck_side
	shift(dir * sp * dt)


## 往這個方向走一小步會不會撞到東西
func _open(dir: Vector3) -> bool:
	for l: float in [0.35, 0.8]:
		var p: Vector3 = position + dir * l
		if stage.resolve(p, radius).distance_squared_to(p) > 0.0025:
			return false
	return true


func _attacks() -> Array:
	return data["attacks"] + (data.get("phase2", []) if phase2 else [])


func _chase(dt: float, d: Vector3, dist: float, sp: float) -> void:
	if stage.player.dead or (not boss and position.distance_to(home) > 24.0):
		if position.distance_to(home) > 1.0:
			_walk(flat_to(home).normalized(), sp, dt)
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
			if not a.has("chain") and not a.has("off") and dist < float(a["range"]) + stage.player.radius and (i != last_kind or _attacks().size() < 3):
				ok.append(i)
		if not ok.is_empty() and stage.may_attack(self):
			last_kind = ok[randi() % ok.size()]
			begin(_attacks()[last_kind])
			return
	var keep: float = float(data.get("keep", 0.0))
	if keep > 0.0 and dist < keep - 1.0:
		shift(-d.normalized() * sp * 0.7 * dt)
	elif dist > maxf(keep, radius + 1.0):
		_walk(d.normalized(), sp, dt)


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
		if atk["shape"] in ["circle", "cone"] and (boss or data["model"] == "rock"):      # 砸下去的力道
			stage.slam(position + (forward() * (radius + float(atk["size"]) * 0.45) if atk["shape"] == "cone" else Vector3.ZERO), clampf(float(atk["size"]) * 0.45, 0.8, 2.2), -4.0)
		elif boss:
			Audio.play("slam", -5.0)
		if atk["shape"] == "shot":
			var n: int = int(atk["count"])
			for i: int in n:
				var a: float = yaw + deg_to_rad((i - (n - 1) / 2.0) * 16.0)
				stage.shoot(position + Vector3(sin(a), 0, cos(a)) * (radius + 0.4), Vector3(sin(a), 0, cos(a)) * float(atk["speed"]), float(atk["size"]), float(atk["dmg"]) * power, Color(data["color"]).lightened(0.3))


func _active(dt: float) -> void:
	var total: float = float(atk["active"]) * F
	if atk.has("lunge"):
		shift(forward() * float(atk["lunge"]) / total * dt)
	if not hit:
		var size: float = float(atk["size"])
		var who: Array = [stage.player]
		who.append_array(stage.mates)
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
				f.take(float(atk["dmg"]) * power, position)
			elif ok:
				f.take(float(atk["dmg"]) * power, position)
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
	dmg *= hurt
	hp -= dmg
	flash = 1.0
	stage.number(position + Vector3(0, bar.position.y - 1.6, 0), str(maxi(1, roundi(dmg))), (Color("#fff0c8") if not quiet else Color("#bfe0ff")) if dot_tick < 0.49 or not quiet else dot_c, heavy)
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
		push = (position - _from).normalized() * (5.5 if heavy else 2.6)
		push.y = 0.0
	if data.has("flee") and hp < max_hp * float(data["flee"]) and state == "chase":
		_go("flee")


## 從 from 的方向打過來，會打到哪個部位；-1 是沒有
func limb_at(from: Vector3) -> int:
	var d: Vector3 = flat_to(from)
	var a: float = rad_to_deg(angle_difference(yaw, atan2(d.x, d.z)))
	var best: int = -1
	var near: float = 1.0
	for i: int in limbs.size():
		var c: Dictionary = limbs[i]["cfg"]
		var off: float = absf(rad_to_deg(angle_difference(deg_to_rad(absf(a) if c.has("both") else a), deg_to_rad(float(c["at"]))))) / float(c["w"])
		if not limbs[i]["broken"] and off < near:
			near = off
			best = i
	return best


func hurt_limb(dmg: float, from: Vector3) -> void:
	var i: int = limb_at(from)
	if dead or i < 0:
		return
	limbs[i]["hp"] = float(limbs[i]["hp"]) - dmg
	if float(limbs[i]["hp"]) <= 0.0:
		_break(i)


## 部位壞掉：零件飛落、頭目失去平衡，招式永久變弱
func _break(i: int) -> void:
	limbs[i]["broken"] = true
	var c: Dictionary = limbs[i]["cfg"]
	for n: String in c["nodes"]:
		if parts.has(n):
			stage.debris(parts[n], position)
			parts[n].visible = false
	for k: String in ["size", "range", "dmg", "lunge"]:
		for j: String in c.get(k, {}):
			var a: Dictionary = data["attacks"][int(j)]
			if a.has(k):
				a[k] = float(a[k]) * float(c[k][j])
	for j: Variant in c.get("off", []):
		data["attacks"][int(j)]["off"] = true
	for j: Variant in c.get("off2", []):
		data["phase2"][int(j)]["off"] = true
	for j: Variant in c.get("nonext", []):
		data["attacks"][int(j)].erase("next")
		data["attacks"][int(j)]["rec"] = 50
	data["speed"] = float(data["speed"]) * float(c.get("speed", 1.0))
	if c.has("aura"):
		data.erase("aura")
	hurt *= float(c.get("hurt", 1.0))
	stage.limb_broken(self, c)
	if hp > 0.0 and state != "stagger":
		interrupt()


func burn(d: float, t: float, c: Color) -> void:
	if dot_t <= 0.0:
		dot_tick = 0.5
	dot = maxf(1.0, d)
	dot_t = t
	dot_c = c


func interrupt() -> void:
	clear_warn()
	poise = 0.0
	crit = true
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
		human.heavy = float(atk.get("wind", 0)) >= 42.0
		human.glint = Color("#ff9a6a") if boss else Color("#ffc8a8")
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
		model.scale = model.scale.lerp(Vector3(1.0 / sqrt(sq), sq + 0.05 * sin(anim * 5.0), 1.0 / sqrt(sq)) * grow, k)
	var moving: bool = state in ["chase", "flee"] or state == "idle" and wander != Vector3.ZERO
	var rate: float = 11.0 if state != "idle" else 6.0
	for i: int in 4:
		if parts.has("leg%d" % i):
			var ph: float = anim * rate + (PI if i in [1, 2] else 0.0)
			var want: float = 0.62 * sin(ph) if moving else (-0.5 if i < 2 and state == "active" else 0.0)
			var bend: float = (maxf(0.0, cos(ph)) * 0.9 if moving else 0.0) * (1.0 if i < 2 else -0.8)
			parts["leg%d" % i].rotation.x = lerpf(parts["leg%d" % i].rotation.x, want, k)
			parts["shin%d" % i].rotation.x = lerpf(parts["shin%d" % i].rotation.x, bend, k)
	for i: int in 6:
		if parts.has("bug%d" % i):
			var ph: float = anim * 12.0 + i * 2.1
			parts["bug%d" % i].rotation = Vector3(0, 0.35 * sin(ph), 0.2 * maxf(0.0, cos(ph)) * (1 if i % 2 == 0 else -1)) if moving else Vector3.ZERO
	if parts.has("tail"):
		parts["tail"].rotation = Vector3(0.12 * sin(anim * 3.0), 0.45 * sin(anim * (7.0 if moving else 2.5)), 0)
	if parts.has("jaw"):
		parts["jaw"].rotation.x = lerpf(parts["jaw"].rotation.x, 0.65 if state in ["wind", "active", "stagger"] else 0.08, k)
	if parts.has("head"):
		var hx: float = {"wind": -0.3, "active": 0.35, "stagger": 0.5}.get(state, 0.06 * sin(anim * 2.2))
		parts["head"].rotation.x = lerpf(parts["head"].rotation.x, hx, k)
	for x: int in [-1, 1]:
		if parts.has("arm%d" % x):
			var a: float = -2.4 * w if state == "wind" else (-0.7 if state == "active" else 0.15 * sin(anim * 3.0 + x))
			parts["arm%d" % x].rotation.x = lerpf(parts["arm%d" % x].rotation.x, a, k)
	if core_mat:
		core_mat.emission_energy_multiplier = (1.6 if phase2 else 0.5) + 0.3 * sin(anim * 5.0)
	if data["model"] != "slime":
		var base: float = float(data.get("scale", 1.0)) if data["model"] == "wolf" else 1.0
		model.scale = Vector3.ONE * base * grow * (1.0 + 0.05 * flash)
	_flash()


## 受擊時全身閃白
func _flash() -> void:
	if fuse:
		fuse.pose()
	var on: bool = flash > 0.55
	if on != _lit:
		_lit = on
		for m: MeshInstance3D in meshes:
			m.material_overlay = Sculpt.flash_mat() if on else null
