class_name Companion
extends Fighter
## 同行夥伴：跟隨、簡單攻擊、每隔一段時間使用支援技能。不會死亡，倒下後片刻就站起來。

var id: String
var h: Humanoid
var skill_cd: float = 5.0
var atk_cd: float = 1.0
var mode_t: float = 0.0
var down_t: float = 0.0
var side: float = 1.0      # 跟在主角的左邊或右邊
const WEAPON: Dictionary = {"kai": "sword", "ada": "spear", "noa": "", "baro": "axe", "mila": ""}
const SKILL_CD: Dictionary = {"kai": 11.0, "ada": 9.0, "noa": 14.0, "baro": 15.0, "mila": 15.0}


static func create(id_: String) -> Companion:
	var c: Companion = Companion.new()
	c.id = id_
	c.h = Humanoid.create(Story.PEOPLE[id_])
	c.add_child(c.h)
	c.h.hold(WEAPON[id_])
	return c


func update(dt: float) -> void:
	skill_cd -= dt
	atk_cd -= dt
	mode_t -= dt
	knock(dt)
	if down_t > 0.0:
		down_t -= dt
		h.mode = "dead"
		h.progress = 1.0
		h.animate(dt)
		return
	var p: Player = stage.player
	var foe: Enemy = stage.nearest_enemy(position, 9.0, true)
	var goal: Vector3 = p.position - p.forward() * 1.7 + p.forward().rotated(Vector3.UP, PI / 2.0) * 1.2 * side
	var ranged: bool = id in ["ada", "noa", "mila"]
	if foe and p.position.distance_to(position) < 11.0:
		var d: Vector3 = flat_to(foe.position)
		d = d.rotated(Vector3.UP, 0.35 * side)      # 兩位同伴從不同方向靠近
		goal = foe.position - d.normalized() * (5.5 if ranged else foe.radius + 1.3)
		d = flat_to(foe.position)
		if mode_t <= 0.0:
			face(d, dt)
		if atk_cd <= 0.0 and d.length() < (8.0 if ranged else foe.radius + 1.9):
			atk_cd = 2.1
			mode_t = 0.35
			h.swing += 1
			snap_face(d)
			if ranged:
				stage.shoot(position + forward() * 0.6, forward() * 13.0, 0.16, 6.0, Color(Story.PEOPLE[id]["color"]), true)
			else:
				foe.take(8.0, position, false, true)
		if skill_cd <= 0.0:
			_skill(foe)
	var to: Vector3 = flat_to(goal)
	var moving: bool = to.length() > 0.5 and mode_t <= 0.0
	if position.distance_to(p.position) > 18.0:
		position = p.position - p.forward()
	if moving:
		var v: float = minf(5.4, to.length() * 2.5)
		shift(to.normalized() * v * dt)
		if not foe:
			face(to, dt)
	h.mode = "swing" if mode_t > 0.0 else (("run" if to.length() > 2.5 else "walk") if moving else "idle")
	h.progress = clampf(1.0 - mode_t / 0.35, 0, 1)
	h.animate(dt)


func _skill(foe: Enemy) -> void:
	var p: Player = stage.player
	match id:
		"kai":
			if p.shield:
				return
			p.shield = true
			stage.number(position, "舉盾！", Color("#9ac4ff"), true)
		"ada":
			if foe.state != "wind":
				return
			foe.interrupt()
			foe.take(12.0, position, false, true)
			stage.number(position, "就是現在！", Color("#ffb070"), true)
		"noa":
			foe.weak_t = 6.0
			p.hp = minf(p.max_hp, p.hp + 15.0)
			stage.number(p.position, "+15", Color("#8fe8a0"))
			stage.number(position, "弱點在那裡！", Color("#a6dcae"), true)
		"baro":
			foe.taunt = self
			foe.take(20.0, position, true, true)
			foe.taunt_t = 5.0
			stage.number(position, "看這邊！", Color("#d9a878"), true)
		"mila":
			p.hp = minf(p.max_hp, p.hp + 25.0)
			foe.slow_t = 5.0
			stage.number(p.position, "+25", Color("#8fe8a0"))
			stage.number(position, "安靜下來", Color("#cfe4ff"), true)
	Audio.play("skill", -4.0)
	skill_cd = SKILL_CD[id] * (1.25 if stage.mates.size() > 1 else 1.0)


func take(_dmg: float, from: Vector3) -> bool:
	if down_t <= 0.0:
		push = (position - from).normalized() * 6.0
		push.y = 0.0
		down_t = 2.2
	return true
