class_name Humanoid
extends Node3D
## 以幾何體組成的人物，動作由程式計算。面向 +Z。

var torso: Node3D
var head: Node3D
var arm_l: Node3D
var arm_r: Node3D
var leg_l: Node3D
var leg_r: Node3D
var hand: Node3D
var held: Node3D
var body: Node3D
var cape: Node3D
var t: float = 0.0
var mode: String = "idle"
var progress: float = 0.0     # 0 到 1，給攻擊、翻滾等一次性動作
var swing: int = 0
var tint: Array[MeshInstance3D] = []


static func create(d: Dictionary) -> Humanoid:
	var h: Humanoid = Humanoid.new()
	h._build(d)
	return h


func _m(d: Dictionary, k: String, def: String) -> StandardMaterial3D:
	return Kit.mat(Color(d.get(k, def)))


func _build(d: Dictionary) -> void:
	var skin: StandardMaterial3D = _m(d, "skin", "#f0c8a8")
	var top: StandardMaterial3D = _m(d, "top", "#888888")
	var bottom: StandardMaterial3D = _m(d, "bottom", "#444444")
	var hair: StandardMaterial3D = _m(d, "hair", "#553322")
	var boot: StandardMaterial3D = Kit.mat(Color("#3a2a22"))
	body = Node3D.new()
	add_child(body)
	body.scale = Vector3.ONE * float(d.get("scale", 1.0))
	for s: float in [-1.0, 1.0]:
		var leg: Node3D = Node3D.new()
		leg.position = Vector3(0.12 * s, 0.56, 0)
		body.add_child(leg)
		Kit.add(leg, Kit.cyl(0.095, 0.085, 0.42, 8), bottom, Vector3(0, -0.2, 0))
		Kit.add(leg, Kit.box(0.17, 0.18, 0.27), boot, Vector3(0, -0.47, 0.03))
		if s < 0: leg_l = leg
		else: leg_r = leg
	torso = Node3D.new()
	torso.position.y = 0.56
	body.add_child(torso)
	Kit.add(torso, Kit.cyl(0.2, 0.25, 0.55, 10), top, Vector3(0, 0.27, 0))
	Kit.add(torso, Kit.cyl(0.255, 0.27, 0.14, 10), bottom, Vector3(0, 0.04, 0))
	if d.has("apron"):
		Kit.add(torso, Kit.box(0.34, 0.62, 0.05), _m(d, "apron", "#6b4228"), Vector3(0, 0.1, 0.235))
	if d.has("cape"):
		cape = Node3D.new()
		cape.position = Vector3(0, 0.5, -0.2)
		torso.add_child(cape)
		Kit.add(cape, Kit.box(0.46, 0.85, 0.04), _m(d, "cape", "#334466"), Vector3(0, -0.42, 0))
	for s: float in [-1.0, 1.0]:
		var arm: Node3D = Node3D.new()
		arm.position = Vector3(0.28 * s, 0.48, 0)
		torso.add_child(arm)
		Kit.add(arm, Kit.cyl(0.08, 0.07, 0.28, 8), top, Vector3(0, -0.13, 0))
		Kit.add(arm, Kit.cyl(0.062, 0.058, 0.2, 8), skin, Vector3(0, -0.35, 0))
		if s < 0: arm_l = arm
		else: arm_r = arm
	hand = Node3D.new()
	hand.position = Vector3(0, -0.45, 0.02)
	arm_r.add_child(hand)
	head = Node3D.new()
	head.position.y = 0.62
	torso.add_child(head)
	Kit.add(head, Kit.ball(0.27, 14), skin, Vector3(0, 0.22, 0))
	for s: float in [-1.0, 1.0]:
		Kit.add(head, Kit.box(0.05, 0.085, 0.03), Kit.mat(Color("#2a1c20")), Vector3(0.095 * s, 0.21, 0.253), Vector3.ZERO, false)
	_hair(d, hair)
	if d.get("glasses", false):
		for s: float in [-1.0, 1.0]:
			Kit.add(head, Kit.box(0.14, 0.11, 0.02), Kit.mat(Color(0.75, 0.9, 1.0, 0.45)), Vector3(0.1 * s, 0.21, 0.275), Vector3.ZERO, false)
	if d.get("helmet", false):
		Kit.add(head, Kit.ball(0.31, 12), top, Vector3(0, 0.26, -0.01))
		Kit.add(head, Kit.box(0.4, 0.07, 0.1), Kit.mat(Color("#ff5a3c"), 1, 0, 1.2), Vector3(0, 0.22, 0.27))
	if d.get("horns", false):
		for s: float in [-1.0, 1.0]:
			Kit.add(head, Kit.cyl(0.01, 0.075, 0.5, 7), Kit.mat(Color("#d9c9b0")), Vector3(0.25 * s, 0.52, 0), Vector3(0, 0, -32 * s))


func _hair(d: Dictionary, m: Material) -> void:
	var s: String = d.get("style", "short")
	if s == "bald":
		Kit.add(head, Kit.box(0.3, 0.16, 0.1), m, Vector3(0, 0.05, 0.2))
		return
	Kit.add(head, Kit.ball(0.295, 14), m, Vector3(0, 0.27, -0.045))
	Kit.add(head, Kit.box(0.42, 0.1, 0.1), m, Vector3(0, 0.38, 0.2), Vector3(18, 0, 0))
	match s:
		"tail":
			Kit.add(head, Kit.cyl(0.1, 0.03, 0.5, 8), m, Vector3(0, 0.14, -0.36), Vector3(24, 0, 0))
			Kit.add(head, Kit.box(0.13, 0.07, 0.09), Kit.mat(Color("#e0713a")), Vector3(0, 0.38, -0.31))
		"bun": Kit.add(head, Kit.ball(0.14, 10), m, Vector3(0, 0.5, -0.2))
		"long":
			Kit.add(head, Kit.box(0.44, 0.6, 0.14), m, Vector3(0, 0.02, -0.21))
		"messy":
			for i: int in 5:
				Kit.add(head, Kit.box(0.13, 0.17, 0.13), m, Vector3(0.2 * cos(i * 1.3), 0.49, 0.17 * sin(i * 1.3) - 0.05), Vector3(i * 33, i * 50, 20))


func hold(recipe: String) -> void:
	if held:
		held.queue_free()
		held = null
	if recipe != "":
		held = Kit.weapon(recipe)
		hand.add_child(held)


func animate(dt: float, speed: float = 1.0) -> void:
	t += dt * speed
	var k: float = 1.0 - exp(-14.0 * dt)
	var al: float = 0.0
	var ar: float = 0.0
	var ll: float = 0.0
	var lr: float = 0.0
	var az: float = 0.12
	var twist: float = 0.0
	var lean: float = 0.0
	var bob: float = 0.0
	body.rotation.x = 0.0
	body.position.y = 0.0
	match mode:
		"walk", "run":
			var f: float = 8.0 if mode == "walk" else 11.5
			var a: float = 0.55 if mode == "walk" else 0.95
			ll = sin(t * f) * a
			lr = -ll
			al = lr * 0.8
			ar = ll * 0.8 - 0.2
			bob = absf(cos(t * f)) * 0.05
			lean = 0.06 if mode == "walk" else 0.2
		"idle":
			bob = sin(t * 2.0) * 0.012
			ar = -0.12
		"talk":
			ar = -0.7 + 0.25 * sin(t * 5.0)
			bob = sin(t * 5.0) * 0.012
		"windup":
			ar = -2.9
			twist = 0.6 if swing % 2 == 0 else -0.6
			lean = -0.12
		"swing":
			var e: float = 1.0 - pow(1.0 - progress, 3.0)
			ar = lerpf(-2.7, -0.7, e)
			twist = lerpf(0.9, -0.9, e) * (1.0 if swing % 2 == 0 else -1.0)
			az = 0.5
			lean = 0.22
			ll = -0.4
			lr = 0.45
			k = 1.0
		"stab":
			ar = lerpf(-1.0, -1.5, progress)
			twist = lerpf(0.7, -0.5, progress)
			lean = 0.25
			ll = -0.5
			lr = 0.5
			k = 1.0
		"roll":
			body.rotation.x = progress * TAU
			body.position.y = 0.35 * sin(progress * PI)
			ll = -1.4
			lr = -1.4
			al = -1.2
			ar = -1.2
		"drink":
			al = -2.4
			lean = -0.12
		"hurt":
			lean = -0.4
			al = 0.6
			ar = 0.6
		"dead":
			body.rotation.x = -PI / 2.0 * minf(1.0, progress * 3.0)
			body.position.y = 0.2
	if mode != "roll" and mode != "dead":
		body.position.y = bob
	arm_l.rotation.x = lerp_angle(arm_l.rotation.x, al, k)
	arm_r.rotation.x = lerpf(arm_r.rotation.x, ar, k)
	arm_l.rotation.z = -0.12
	arm_r.rotation.z = lerpf(arm_r.rotation.z, az, k)
	leg_l.rotation.x = lerpf(leg_l.rotation.x, ll, k)
	leg_r.rotation.x = lerpf(leg_r.rotation.x, lr, k)
	torso.rotation.y = lerpf(torso.rotation.y, twist, k)
	torso.rotation.x = lerpf(torso.rotation.x, lean, k)
	if cape:
		cape.rotation.x = 0.12 + (0.5 if mode == "run" else 0.2 if mode == "walk" else 0.0) + 0.05 * sin(t * 6.0)
