class_name Player
extends Fighter
## 女主角：移動、攻擊、翻滾、喝藥。影格數據在 balance.json 的 player。

const F: float = 1.0 / 60.0
var cfg: Dictionary = Game.bal["player"]
var h: Humanoid
var state: String = "free"
var time: float = 0.0
var stamina: float = 100.0
var regen_wait: float = 0.0
var combo: int = 0
var heavy: bool = false
var hit_done: bool = false
var buffer: String = ""
var buffer_t: float = 0.0
var roll_dir: Vector3 = Vector3.FORWARD
var shield: bool = false
var lock: Enemy
var recipe: String = ""
var arc_mesh: MeshInstance3D
var mercy: float = 0.0     # 受擊後短暫無敵，避免被連續打到動不了
var drank: bool = false
var step_t: float = 0.0
var running: bool = false
var whoosh: bool = false
var lit: bool = false
var tired_t: float = 0.0
var winded: bool = false    # 跑到只剩翻滾的體力：先改用走的，回到四成再跑


func _init() -> void:
	h = Humanoid.create(Story.PEOPLE["lien"])
	add_child(h)
	arc_mesh = MeshInstance3D.new()
	arc_mesh.material_override = StandardMaterial3D.new()
	var m: StandardMaterial3D = arc_mesh.material_override
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	m.albedo_color = Color(1, 0.95, 0.8, 0)
	arc_mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	arc_mesh.position.y = 0.85
	add_child(arc_mesh)
	radius = 0.38
	refresh_weapon()
	stamina = Game.max_stamina()


func refresh_weapon() -> void:
	var w: Dictionary = Game.equipped()
	recipe = w.get("recipe", "")
	h.hold("" if stage and stage.safe and stage.data.get("indoor", false) else recipe)


func w_cfg() -> Dictionary:
	return Game.weapons.get(recipe, {"speed": 0.8, "reach": 1.3, "arc": 90})


func invulnerable() -> bool:
	return mercy > 0.0 or state == "roll" and time >= 3 * F and time <= 15 * F


func use(cost: float) -> bool:
	if stamina <= 0.0:
		if tired_t <= 0.0 and stage:      # 沒反應時要讓人知道為什麼
			tired_t = 0.8
			stage.number(position, "體力不足", Color("#b8e08a"))
		return false
	stamina = maxf(-float(cfg["overdraw"]), stamina - cost)
	regen_wait = float(cfg["regen_delay"])
	return true


func press(a: String) -> void:
	buffer = a
	buffer_t = float(cfg["buffer"]) * F


func update(dt: float, move: Vector3, want_run: bool) -> void:
	time += dt
	mercy -= dt
	tired_t -= dt
	flash = maxf(0.0, flash - dt * 4.0)
	if (flash > 0.55) != lit:
		lit = flash > 0.55
		h.set_flash(lit)
	knock(dt)
	regen_wait -= dt
	if regen_wait <= 0.0:
		stamina = minf(Game.max_stamina(), stamina + float(cfg["regen"]) * dt)
	buffer_t -= dt
	if buffer_t <= 0.0 and state == "free":
		buffer = ""
	if lock and (not is_instance_valid(lock) or lock.dead):
		lock = null
	var mat: StandardMaterial3D = arc_mesh.material_override
	mat.albedo_color.a = move_toward(mat.albedo_color.a, 0.0, dt * 3.5)
	match state:
		"free": _free(dt, move, want_run)
		"attack": _attack(dt, move)
		"roll": _roll(dt)
		"drink":
			h.mode = "drink"
			_step(move, float(cfg["walk"]) * 0.35, dt)
			if time > float(cfg["drink"]) * F * 0.6 and not drank:
				drank = true
				Game.st["potions"] = int(Game.st["potions"]) - 1
				hp = minf(max_hp, hp + float(cfg["potion_heal"]))
				stage.number(position, "+%d" % int(cfg["potion_heal"]), Color("#8fe8a0"))
				Audio.play("heal")
			if time > float(cfg["drink"]) * F:
				_go("free")
		"hurt":
			h.mode = "hurt"
			if time > 0.38:
				_go("free")
		"dead":
			h.mode = "dead"
			h.progress = clampf(time, 0.0, 1.0)
	h.animate(dt, 1.0)


func _go(s: String) -> void:
	state = s
	time = 0.0
	hit_done = false


func _step(move: Vector3, speed: float, dt: float) -> void:
	if float(Game.st["fatigue"]) >= 80.0:
		speed *= 0.85
	shift(move * speed * dt)
	if move.length_squared() > 0.01:
		if lock and not running:
			face(flat_to(lock.position), dt)
		else:
			face(move, dt)


func _free(dt: float, move: Vector3, want_run: bool) -> void:
	# 奔跑永遠留下一次翻滾的體力，跑步途中隨時閃得開
	if stamina <= float(cfg["roll_cost"]) + 2.0:
		winded = true
	elif stamina >= Game.max_stamina() * 0.4 or not want_run:
		winded = false
	running = want_run and (stage.safe or not winded) and move.length() > 0.3
	if running and not stage.safe:
		stamina -= float(cfg["run_cost"]) * dt
		regen_wait = 0.3
	_step(move, float(cfg["run"]) if running else float(cfg["walk"]), dt)
	h.mode = ("run" if running else "walk") if move.length() > 0.1 else "idle"
	if move.length() > 0.1:
		step_t -= dt
		if step_t <= 0.0:
			step_t = 0.27 if running else 0.38
			Audio.play("step", -16.0, randf_range(0.9, 1.1))
	if buffer != "":
		_act(move)


func _act(move: Vector3) -> bool:
	var a: String = buffer
	if stage.safe:
		buffer = ""
		return false
	match a:
		"light", "heavy":
			if not use(float(cfg["heavy_cost" if a == "heavy" else "light_cost"])):
				return false
			heavy = a == "heavy"
			var aim: Enemy = lock if lock else stage.nearest_enemy(position, 4.0)
			if aim:
				snap_face(flat_to(aim.position))
			elif move.length() > 0.2:
				snap_face(move)
			_go("attack")
			h.swing = combo
			h.heavy = heavy and recipe != "spear"
			whoosh = false
		"roll":
			if not use(float(cfg["roll_cost"])):
				return false
			roll_dir = move.normalized() if move.length() > 0.2 else -forward()
			snap_face(roll_dir)
			_go("roll")
			Audio.play("roll", -8.0)
			stage.puff(position, 0.5, 6)
		"potion":
			if int(Game.st["potions"]) <= 0:
				buffer = ""
				return false
			drank = false
			_go("drink")
	buffer = ""
	return true


func _attack(dt: float, move: Vector3) -> void:
	var w: Dictionary = w_cfg()
	var fr: Array = cfg["heavy" if heavy else "light"]
	var sp: float = float(w["speed"]) * F
	var a: float = float(fr[0]) * sp
	var b: float = a + float(fr[1]) * sp
	var c: float = b + float(fr[2]) * sp
	if time < a:
		h.mode = "windup"
	else:
		if not whoosh:      # 風聲跟著揮出的瞬間，而不是按下的瞬間
			whoosh = true
			Audio.play("swing", -3.0, (0.68 if heavy else 0.92) * randf_range(0.95, 1.05))
		h.mode = "stab" if recipe == "spear" else "swing"
		h.progress = clampf((time - a) / (b - a + 0.06), 0.0, 1.0)
		if time < b:
			shift(forward() * (3.2 if heavy else 2.2) * dt)
		if not hit_done and time >= a + (b - a) * 0.5:      # 刀身掃到面前才算命中，停頓才會停在砍中的瞬間
			hit_done = true
			var reach: float = float(w["reach"]) * (1.15 if heavy else 1.0)
			arc_mesh.mesh = Kit.fan(reach, float(w["arc"]), 0.55)
			(arc_mesh.material_override as StandardMaterial3D).albedo_color.a = 0.3      # 只淡淡提示範圍，主角是刀光
			stage.player_hit(reach, float(w["arc"]), float(cfg["heavy_mult"]) if heavy else 1.0, heavy)
			if h.heavy:
				stage.slam(position + forward() * reach * 0.8, 0.75, -9.0)
	if time > b + (c - b) * 0.5 and buffer == "roll":
		_act(move)
	elif time > c - 4 * F and buffer == "light" and not heavy and combo < 2:
		combo += 1
		if not _act(move):
			combo = 0
			_go("free")
	elif time > c:
		combo = 0
		_go("free")


func _roll(dt: float) -> void:
	var total: float = float(cfg["roll"][2]) * F
	h.mode = "roll"
	h.progress = clampf(time / total, 0.0, 1.0)
	shift(roll_dir * float(cfg["roll_dist"]) / total * dt * (1.35 if time < total * 0.6 else 0.48))
	if time >= total:
		combo = 0
		_go("free")


func take(dmg: float, from: Vector3) -> bool:
	if dead or invulnerable():
		if not dead and state == "roll":
			stage.dodged()
		return false
	if shield:
		shield = false
		stage.number(position, "擋下！", Color("#9ac4ff"))
		Audio.play("block")
		return false
	if Settings.values["half_damage"]:
		dmg *= 0.5
	hp = maxf(0.0, hp - dmg)
	flash = 1.0
	stage.number(position, str(roundi(dmg)), Color("#ff7a66"))
	stage.shake = 0.26
	stage.hitstop = 0.075
	stage.kick = (position - from).normalized() * 0.35
	Settings.buzz(55)
	Audio.play("hurt", -2.0, randf_range(0.95, 1.05))
	push = (position - from).normalized() * 5.0
	push.y = 0.0
	combo = 0
	buffer = ""
	if hp <= 0.0:
		dead = true
		_go("dead")
		stage.player_down()
	else:
		mercy = 0.65
		_go("hurt")
	return true
