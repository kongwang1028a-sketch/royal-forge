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
var held: bool = false      # 重擊鍵還按著
var charge: float = 0.0     # 蓄力秒數
var full: bool = false      # 蓄滿，放開就使出武器技
var see_t: float = 0.0      # 看破後的反擊時間
var step_n: int = 0
var ring: MeshInstance3D    # 腳下的蓄力圈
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
	ring = MeshInstance3D.new()
	ring.mesh = Kit.fan(1.0, 360, 0.9)
	ring.material_override = Kit.mat(Color(1, 0.75, 0.4, 0.8))
	ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	ring.position.y = 0.06
	ring.visible = false
	add_child(ring)
	radius = 0.38
	refresh_weapon()
	stamina = Game.max_stamina()


func refresh_weapon() -> void:
	var w: Dictionary = Game.equipped()
	recipe = w.get("recipe", "")
	h.hold("" if stage and stage.safe and stage.data.get("indoor", false) else recipe, w)
	var inf: String = Plus.infuse_id(w)
	h.glint = Color("#dfeaff") if inf == "" else Color(Plus.data["infuse"][inf]["color"])


var made_cfg: Dictionary = {}
var made_uid: String = ""


func w_cfg() -> Dictionary:
	var c: Dictionary = Game.weapons.get(recipe, {"speed": 0.8, "reach": 1.3, "arc": 90})
	var w: Dictionary = Game.equipped()
	if not w.has("geo"):
		return c
	if made_uid != w["uid"]:      # 親手打的武器，長短輕重會影響手感
		made_uid = w["uid"]
		made_cfg = c.duplicate()
		made_cfg["speed"] = float(c["speed"]) * float(w.get("speed_k", 1.0))
		made_cfg["reach"] = float(c["reach"]) * float(w.get("reach_k", 1.0))
	return made_cfg


func invulnerable() -> bool:
	return mercy > 0.0 or state == "roll" and time >= 3 * F and time <= 15 * F or state == "skill" and recipe in ["dagger", "spear"] and time < 0.24


func use(cost: float) -> bool:
	if state != "roll" and buffer != "roll" and Plus.infuse_id(Game.equipped()) == "hide":
		cost *= 0.85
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
	see_t -= dt
	flash = maxf(0.0, flash - dt * 4.0)
	if (flash > 0.55) != lit:
		lit = flash > 0.55
		h.set_flash(lit)
	knock(dt)
	regen_wait -= dt
	if regen_wait <= 0.0:
		stamina = minf(Game.max_stamina(), stamina + float(cfg["regen"]) * (1.0 + 0.25 * stage.boon("regen")) * dt)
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
		"skill": _skill(dt)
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
	ring.visible = state == "attack" and held and charge > 0.08
	if ring.visible:      # 往內收緊，蓄滿後變亮
		ring.scale = Vector3.ONE * lerpf(1.7, 0.75, minf(1.0, charge / charge_need()))
		ring.material_override = Kit.mat(Color(1, 0.97, 0.8, 0.95) if full else Color(1, 0.75, 0.4, 0.6))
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
			charge = 0.0
			full = false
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
	if heavy and held and not whoosh and recipe != "" and time >= a * 0.8 and charge < 2.2 and Plus.on("skill"):
		_charge(dt, move, a)
	elif full and not whoosh:
		_start_skill()
	elif time < a:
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


## 按住重擊：停在舉起的姿勢蓄力，可以慢慢轉向與移動
func _charge(dt: float, move: Vector3, a: float) -> void:
	time = a * 0.8
	h.mode = "windup"
	h.heavy = recipe != "spear"
	charge += dt
	regen_wait = 0.3
	_step(move, float(cfg["walk"]) * 0.4, dt)
	if not full and charge >= charge_need():
		full = true
		flash = 0.54      # 發亮但不觸發受擊的全白
		stage.charged(position)
		Settings.buzz(30)


func charge_need() -> float:
	return 0.55 * pow(0.7, stage.boon("charge"))


func _start_skill() -> void:
	full = false
	use(12.0)
	var aim: Enemy = lock if lock else stage.nearest_enemy(position, 6.0)
	if aim:
		snap_face(flat_to(aim.position))
	_go("skill")
	step_n = 0
	Plus.bump("skill")
	stage.number(position + Vector3(0, 1.1, 0), {"sword": "月牙斬", "dagger": "影襲", "spear": "穿雲突", "axe": "裂風迴旋", "pickaxe": "地脈震"}[recipe], h.glint, true)


## 五種武器技。step_n 記住已經打出第幾下
func _skill(dt: float) -> void:
	var w: Dictionary = w_cfg()
	var reach: float = float(w["reach"])
	var hv: float = float(cfg["heavy_mult"])
	var total: float = 0.62
	h.mode = "swing"
	h.progress = clampf(time / 0.16, 0.0, 1.0)
	match recipe:
		"sword":
			if _beat(0, 0.0):
				Audio.play("swing", 0.0, 0.6)
			if _beat(1, 0.07):
				stage.player_hit(reach * 1.15, float(w["arc"]), hv, true)
				stage.wave(position, forward(), Game.attack_of(Game.equipped()) * 1.5, h.glint)
		"dagger":
			h.heavy = false
			total = 0.52
			if time < 0.22:
				shift(forward() * 19.0 * dt)
				h.swing = int(time / 0.07)
				h.progress = fmod(time, 0.07) / 0.07
			for i: int in 3:
				if _beat(i, 0.05 + i * 0.075):
					Audio.play("swing", -4.0, 1.25)
					stage.player_hit(2.0, 360.0, 1.0, i == 2)
		"spear":
			h.mode = "stab"
			total = 0.6
			if time < 0.2:
				shift(forward() * 23.0 * dt)
			for i: int in 2:
				if _beat(i, 0.05 + i * 0.12):
					Audio.play("swing", -2.0, 0.8)
					stage.player_hit(reach, 75.0, 1.45, true)
		"axe":
			total = 0.85
			h.heavy = false
			h.rotation.y = -TAU * 2.0 * smoothstep(0.0, 0.55, time)
			h.progress = 0.55
			if time < 0.5:
				shift(forward() * 2.6 * dt)
			for i: int in 2:
				if _beat(i, 0.08 + i * 0.25):
					Audio.play("swing", 0.0, 0.62)
					stage.player_hit(reach * 1.2, 360.0, 1.35, true)
		"pickaxe":
			total = 0.8
			if _beat(0, 0.08):
				stage.player_hit(3.3, 360.0, 1.9, true)
				stage.quake(position, 3.3)
	if time > total:
		h.rotation.y = 0.0
		h.heavy = false
		combo = 0
		_go("free")


func _beat(i: int, at: float) -> bool:
	if step_n == i and time >= at:
		step_n += 1
		return true
	return false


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
			stage.dodged(time, from)
		return false
	if shield:
		shield = false
		stage.number(position, "擋下！", Color("#9ac4ff"))
		Audio.play("block")
		return false
	if Settings.values["half_damage"]:
		dmg *= 0.5
	if Plus.infuse_id(Game.equipped()) == "black_scale":
		dmg *= 0.85
	dmg *= pow(0.88, stage.boon("guard"))
	h.rotation.y = 0.0
	full = false
	charge = 0.0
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
