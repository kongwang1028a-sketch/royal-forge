class_name Humanoid
extends Node3D
## 人物模型：平滑曲面、表情、髮型、專屬服裝，手肘與膝蓋會彎。面向 +Z。
## 外觀由字典決定：skin、hair、style、eye、top、bottom、trim、boot、outfit、cape、beard、male、scale……

var torso: Node3D
var head: Node3D
var arm_l: Node3D
var arm_r: Node3D
var fore_l: Node3D
var fore_r: Node3D
var leg_l: Node3D
var leg_r: Node3D
var shin_l: Node3D
var shin_r: Node3D
var hand: Node3D
var held: Node3D
var body: Node3D
var cape: Node3D
var eyes: MeshInstance3D
var lids: MeshInstance3D
var t: float = 0.0
var mode: String = "idle"
var progress: float = 0.0     # 0 到 1，給攻擊、翻滾等一次性動作
var swing: int = 0
var parts: Array[MeshInstance3D] = []

var _d: Dictionary
var _key: String
var _blink: float = 2.0
var _sway: float = 0.0
static var _cache: Dictionary = {}

const HIP: float = 0.6


static func create(d: Dictionary) -> Humanoid:
	var h: Humanoid = Humanoid.new()
	h._d = d
	h._key = JSON.stringify(d)
	h.t = randf() * 6.0
	h._build()
	Kit.blob(h, 0.36)
	return h


func _c(k: String, def: String) -> Color:
	return Color(_d.get(k, def))


## 同樣外觀的人物共用網格
func _put(parent: Node3D, part: String, make: Callable) -> MeshInstance3D:
	var key: String = _key + part
	if not _cache.has(key):
		var s: Sculpt = Sculpt.new()
		make.call(s)
		_cache[key] = s.mesh()
	var i: MeshInstance3D = MeshInstance3D.new()
	i.mesh = _cache[key]
	parent.add_child(i)
	parts.append(i)
	return i


func _node(parent: Node3D, pos: Vector3) -> Node3D:
	var n: Node3D = Node3D.new()
	n.position = pos
	parent.add_child(n)
	return n


func _build() -> void:
	var wide: float = float(_d.get("wide", 1.0))
	body = _node(self, Vector3.ZERO)
	body.scale = Vector3.ONE * float(_d.get("scale", 1.0))
	torso = _node(body, Vector3(0, HIP, 0))
	head = _node(torso, Vector3(0, 0.5, 0))
	for s: float in [-1.0, 1.0]:
		var leg: Node3D = _node(body, Vector3(0.095 * s * wide, HIP, 0))
		var shin: Node3D = _node(leg, Vector3(0, -0.28, 0))
		_put(leg, "leg", _leg)
		_put(shin, "shin", _shin)
		var arm: Node3D = _node(torso, Vector3(0.205 * s * wide, 0.385, 0))
		var fore: Node3D = _node(arm, Vector3(0, -0.2, 0))
		_put(arm, "arm%d" % s, _arm.bind(s))
		_put(fore, "fore%d" % s, _fore.bind(s))
		if s < 0:
			leg_l = leg; shin_l = shin; arm_l = arm; fore_l = fore
		else:
			leg_r = leg; shin_r = shin; arm_r = arm; fore_r = fore
	hand = _node(fore_r, Vector3(0, -0.24, 0.02))
	_put(torso, "torso", _torso)
	_put(head, "head", _head)
	if not _d.get("faceless", false):
		eyes = _put(head, "eyes", _eyes)
		lids = _put(head, "lids", _lids)
		lids.visible = false
	if _d.has("cape"):
		cape = _node(torso, Vector3(0, 0.42, -0.1))
		_put(cape, "cape", _cape)


# ---- 四肢 ----
func _leg(s: Sculpt) -> void:
	var c: Color = _c("bottom", "#444444")
	s.loft([Vector3(0, 0.05, 0), Vector3(0, -0.12, 0.005), Vector3(0, -0.3, 0)], [0.1, 0.088, 0.068], c)
	if _d.get("armor", false):
		s.ball(Vector3(0, -0.27, 0.035), Vector3(0.075, 0.07, 0.06), _c("metal", "#a9b4c6"))
		s.loft([Vector3(0, -0.03, 0.01), Vector3(0, -0.2, 0.015)], [0.104, 0.09], _c("metal", "#a9b4c6"))


func _shin(s: Sculpt) -> void:
	var boot: Color = _c("boot", "#4a3226")
	s.loft([Vector3(0, 0.02, 0), Vector3(0, -0.1, -0.006)], [0.07, 0.064], _c("bottom", "#444444"))
	s.loft([Vector3(0, -0.03, -0.003), Vector3(0, -0.12, -0.006), Vector3(0, -0.24, 0)], [0.079, 0.074, 0.064], boot)
	s.loft([Vector3(0, -0.015, -0.003), Vector3(0, -0.05, -0.003)], [0.085, 0.085], boot.lightened(0.16))
	s.ball(Vector3(0, -0.268, 0.038), Vector3(0.068, 0.052, 0.118), boot, Vector3.ZERO, 0.75)
	s.ball(Vector3(0, -0.306, 0.038), Vector3(0.072, 0.014, 0.123), boot.darkened(0.4), Vector3.ZERO, 0.6)
	if _d.get("armor", false):
		s.loft([Vector3(0, -0.05, 0.012), Vector3(0, -0.22, 0.012)], [0.08, 0.068], _c("metal", "#a9b4c6"))


func _arm(s: Sculpt, side: float) -> void:
	var c: Color = _c("sleeve", _d.get("top", "#888888"))
	var w: float = 1.0 + (float(_d.get("wide", 1.0)) - 1.0) * 1.2
	s.loft([Vector3(-0.05 * side, 0.04, 0), Vector3(-0.018 * side, 0.032, 0), Vector3(0.004 * side, 0.006, 0), Vector3(0.01 * side, -0.05, 0), Vector3(0.004 * side, -0.13, 0), Vector3(0, -0.21, 0)], [0.03 * w, 0.052 * w, 0.068 * w, 0.072 * w, 0.064 * w, 0.055 * w], c)
	match String(_d.get("outfit", "")):
		"smith":
			s.loft([Vector3(0, -0.17, 0), Vector3(0, -0.22, 0)], [0.071, 0.069], c.lightened(0.1))
		"knight", "guard":
			for i: int in 3:
				s.ball(Vector3(0.03 * side, 0.035 - i * 0.052, 0), Vector3(0.112 - i * 0.012, 0.055, 0.112 - i * 0.012), _c("metal", "#a9b4c6").darkened(i * 0.07), Vector3(0, 0, -16 * side))
			if _d.has("spikes"):
				s.spike(Vector3(0.09 * side, 0.06, 0), Vector3(0.22 * side, 0.2, 0), 0.04, _c("metal", "#a9b4c6"))
		"fighter":
			s.ball(Vector3(0.02 * side, 0.03, 0), Vector3(0.12, 0.08, 0.12), _c("trim", "#7a6248"))
			for i: int in 7:
				var a: float = TAU * i / 7.0
				s.spike(Vector3(0.02 * side + 0.09 * cos(a), 0.02, 0.09 * sin(a)), Vector3(0.02 * side + 0.15 * cos(a), -0.06, 0.15 * sin(a)), 0.045, _c("trim", "#7a6248"))


func _fore(s: Sculpt, side: float) -> void:
	var skin: Color = _c("skin", "#f6cfae")
	var c: Color = _c("sleeve", _d.get("top", "#888888"))
	var w: float = 1.0 + (float(_d.get("wide", 1.0)) - 1.0) * 1.2
	var o: String = _d.get("outfit", "")
	var bare: bool = o in ["smith", "fighter", "baker"]
	s.loft([Vector3(0, 0.02, 0), Vector3(0, -0.1, 0), Vector3(0, -0.2, 0.003)], [0.054 * w, 0.05 * w, 0.04 * w], skin if bare else c)
	var glove: Color = _c("glove", _d.get("skin", "#f6cfae"))
	s.ball(Vector3(0, -0.235, 0.004), Vector3(0.043, 0.052, 0.046) * w, glove)
	s.ball(Vector3(-0.036 * side, -0.222, 0.026), Vector3(0.017, 0.032, 0.018) * w, glove, Vector3(-20, 0, 25 * side))
	if _d.has("glove"):
		s.loft([Vector3(0, -0.13, 0), Vector3(0, -0.2, 0)], [0.062 * w, 0.05 * w], glove)
		s.loft([Vector3(0, -0.12, 0), Vector3(0, -0.145, 0)], [0.066 * w, 0.065 * w], glove.lightened(0.2))
	match o:
		"knight", "guard":
			s.loft([Vector3(0, 0.0, 0), Vector3(0, -0.17, 0)], [0.066, 0.054], _c("metal", "#a9b4c6"))
			s.loft([Vector3(0, -0.15, 0), Vector3(0, -0.18, 0)], [0.066, 0.068], _c("trim", "#d8b25a"))
		"robe", "coat", "noble":
			s.loft([Vector3(0, 0.0, 0), Vector3(0, -0.12, 0), Vector3(0, -0.19, 0)], [0.058, 0.07, 0.088], c, 14, false, false)
			s.loft([Vector3(0, -0.175, 0), Vector3(0, -0.2, 0)], [0.087, 0.091], _c("trim", "#d8b25a"), 14, false, false)
		"fighter":
			s.loft([Vector3(0, -0.06, 0), Vector3(0, -0.17, 0)], [0.066, 0.058], _c("trim", "#7a6248").darkened(0.2))


# ---- 軀幹 ----
func _torso(s: Sculpt) -> void:
	var top: Color = _c("top", "#888888")
	var bottom: Color = _c("bottom", "#444444")
	var skin: Color = _c("skin", "#f6cfae")
	var trim: Color = _c("trim", "#d8b25a")
	var w: float = float(_d.get("wide", 1.0))
	var male: bool = _d.get("male", false)
	var waist: float = 0.15 if male else 0.128
	var chest: float = 0.182 if male else 0.166
	s.loft([Vector3(0, 0.33, 0), Vector3(0, 0.43, 0), Vector3(0, 0.53, 0.005)], [0.07, 0.058, 0.054], skin)
	s.loft([Vector3(0, 0.1, 0), Vector3(0, 0.17, 0), Vector3(0, 0.3, 0.008), Vector3(0, 0.385, 0), Vector3(0, 0.425, 0)],
		[Vector2(waist * w, 0.112 * w), Vector2(waist * 1.02 * w, 0.112 * w), Vector2(chest * w, 0.134 * w), Vector2(0.17 * w, 0.112 * w), Vector2(0.085, 0.075)], top, 18)
	if not male:
		for x: float in [-0.062, 0.062]:
			s.ball(Vector3(x, 0.285, 0.075), Vector3(0.072, 0.066, 0.066), top)
	s.loft([Vector3(0, -0.06, 0), Vector3(0, 0.02, 0), Vector3(0, 0.12, 0)], [Vector2(0.15 * w, 0.125 * w), Vector2(0.172 * w, 0.138 * w), Vector2(waist * 1.03 * w, 0.115 * w)], bottom, 18)
	match String(_d.get("outfit", "")):
		"smith": _smith(s, top, trim)
		"dress": _dress(s, top, bottom, trim)
		"knight": _knight(s, trim, w)
		"guard": _knight(s, trim, w)
		"hunter": _hunter(s, trim)
		"coat": _coat(s, top, trim)
		"noble": _noble(s, top, trim)
		"robe": _robe(s, top, trim)
		"fighter": _fighter(s, trim, w)
		"messenger": _messenger(s, top, trim)
		"baker":
			_belt(s, 0.1, trim)
			s.skirt([[0.13, 0.14, 0.125], [-0.1, 0.23, 0.2], [-0.34, 0.27, 0.24]], bottom, 1.0, 8, 0.06)
			_apron(s, Color("#fbf6ea"), Color("#e9dcc4"), 0.3)
		"kid":
			_belt(s, 0.1, trim)
			for x: float in [-0.075, 0.075]:
				s.loft([Vector3(x, 0.12, 0.118), Vector3(x, 0.28, 0.14), Vector3(x, 0.41, 0.07)], [Vector2(0.018, 0.012), Vector2(0.018, 0.012), Vector2(0.018, 0.012)], trim, 8)
		"king": _king(s, trim)
		"wraith": _wraith(s, top, trim)


func _belt(s: Sculpt, y: float, c: Color, w: float = 1.0) -> void:
	s.loft([Vector3(0, y - 0.025, 0), Vector3(0, y + 0.025, 0)], [Vector2(0.158 * w, 0.132 * w), Vector2(0.153 * w, 0.129 * w)], c, 18)
	s.ball(Vector3(0, y, 0.133 * w), Vector3(0.032, 0.027, 0.012), Color("#e2bd62"), Vector3.ZERO, 0.4)


## 沿著胸口曲面的斜背帶
func _strap(s: Sculpt, a: Vector2, b: Vector2, r: float, c: Color, out: float = 0.0, w: float = 1.0) -> void:
	var path: Array = []
	var rad: Array = []
	for i: int in 11:
		var p: Vector2 = a.lerp(b, i / 10.0)
		var deep: float = lerpf(0.115, 0.14, sin(clampf(p.y / 0.42, 0.0, 1.0) * PI)) * w
		path.append(Vector3(p.x, p.y, deep * sqrt(maxf(0.05, 1.0 - pow(p.x / (0.19 * w), 2.0))) + 0.006 + out))
		rad.append(Vector2(r, 0.011))
	s.loft(path, rad, c, 8)


func _apron(s: Sculpt, c: Color, edge: Color, len_: float) -> void:
	for k: int in 2:     # 外圈是鑲邊，內圈是圍裙本體
		var g: float = 0.0 if k == 0 else 0.013
		var rows: Array = []
		for i: int in 7:
			var y: float = lerpf(0.37 - g, -len_ + g, i / 6.0)
			var hw: float = (0.085 if y > 0.2 else 0.15 + maxf(0.0, 0.1 - y) * 0.1) - g
			var z: float = (0.152 if y > 0.2 else 0.158 + maxf(0.0, 0.1 - y) * 0.36) + 0.004 * k
			var row: PackedVector3Array = PackedVector3Array()
			for j: int in 9:
				var x: float = lerpf(-hw, hw, j / 8.0)
				row.append(Vector3(x, y, z - x * x * 1.9))
			rows.append(row)
		for i: int in 7:      # 加厚背面，描邊才完整
			var b: PackedVector3Array = PackedVector3Array()
			for v: Vector3 in rows[6 - i]:
				b.append(v - Vector3(0, 0, 0.012))
			rows.append(b)
		s.grid(rows, [edge if k == 0 else c], false)
	for x: float in [-1.0, 1.0]:
		s.loft([Vector3(0.075 * x, 0.36, 0.145), Vector3(0.085 * x, 0.42, 0.06), Vector3(0.05 * x, 0.42, -0.06)], [Vector2(0.016, 0.01), Vector2(0.016, 0.012), Vector2(0.016, 0.012)], edge, 8)


func _smith(s: Sculpt, top: Color, trim: Color) -> void:
	# 皮圍裙、領巾、工具腰帶
	s.skirt([[0.12, 0.15, 0.13], [-0.02, 0.2, 0.175], [-0.17, 0.235, 0.21]], _c("skirt", "#7c4a3a"), 1.0, 9, 0.07)
	_apron(s, _c("apron", "#8a5230"), Color("#5c3420"), 0.24)
	_belt(s, 0.1, Color("#4a2c1c"))
	s.ball(Vector3(0.0, -0.05, 0.176), Vector3(0.05, 0.04, 0.014), Color("#6f4024"), Vector3(-12, 0, 0), 0.4)
	s.ball(Vector3(-0.165, 0.03, 0.05), Vector3(0.038, 0.055, 0.045), Color("#6b3f24"), Vector3.ZERO, 0.5)
	s.ball(Vector3(-0.17, 0.065, 0.05), Vector3(0.041, 0.025, 0.048), Color("#8a5632"), Vector3.ZERO, 0.5)
	s.loft([Vector3(0.172, 0.12, 0.02), Vector3(0.2, -0.12, 0.03)], [0.013, 0.015], Color("#b0825a"), 8)
	s.ball(Vector3(0.172, 0.13, 0.02), Vector3(0.026, 0.028, 0.06), Color("#8f98a8"), Vector3.ZERO, 0.4)
	s.loft([Vector3(0, 0.4, 0), Vector3(0, 0.45, 0.004)], [Vector2(0.105, 0.098), Vector2(0.072, 0.07)], trim, 16)
	s.ball(Vector3(0, 0.405, 0.095), Vector3(0.032, 0.026, 0.022), trim)
	for x: float in [-1.0, 1.0]:
		s.lock(Vector3(0.01 * x, 0.4, 0.1), Vector3(0.04 * x, 0.36, 0.15), Vector3(0.05 * x, 0.3, 0.16), 0.022, 0.008, trim)
	s.loft([Vector3(-0.055, 0.42, 0.045), Vector3(0, 0.375, 0.11)], [0.012, 0.012], top.lightened(0.3), 6)


func _dress(s: Sculpt, top: Color, bottom: Color, trim: Color) -> void:
	s.skirt([[0.14, 0.135, 0.12], [0.0, 0.2, 0.18], [-0.25, 0.265, 0.24], [-0.5, 0.3, 0.27]], bottom, 1.0, 10, 0.06, 36, trim)
	_apron(s, Color("#efe3d0"), Color("#d9c6a8"), 0.3)
	_belt(s, 0.12, trim)
	s.skirt([[0.44, 0.09, 0.085], [0.37, 0.2, 0.15], [0.27, 0.235, 0.18]], _c("shawl", "#b98a9c"), 0.86, 0, 0.0, 28, Color("#e8cbd2"))
	s.ball(Vector3(0, 0.36, 0.155), Vector3(0.022, 0.022, 0.012), Color("#e2bd62"))


func _knight(s: Sculpt, trim: Color, w: float) -> void:
	var m: Color = _c("metal", "#a9b4c6")
	s.loft([Vector3(0, 0.12, 0.004), Vector3(0, 0.2, 0.006), Vector3(0, 0.3, 0.014), Vector3(0, 0.38, 0.004), Vector3(0, 0.425, 0)],
		[Vector2(0.155 * w, 0.126 * w), Vector2(0.168 * w, 0.135 * w), Vector2(0.198 * w, 0.156 * w), Vector2(0.18 * w, 0.128 * w), Vector2(0.1, 0.09)], [m.darkened(0.1), m, m.lightened(0.08), m, m], 20)
	s.loft([Vector3(0, 0.41, 0), Vector3(0, 0.47, 0.004)], [Vector2(0.1, 0.094), Vector2(0.086, 0.084)], trim, 16, false, false)
	s.lock(Vector3(0, 0.4, 0.13), Vector3(0, 0.3, 0.185), Vector3(0, 0.15, 0.15), 0.014, 0.01, trim)
	for i: int in 6:      # 裙甲
		var a: float = TAU * (i + 0.5) / 6.0
		var d: Vector3 = Vector3(cos(a), 0, sin(a))
		s.ball(Vector3(d.x * 0.17 * w, -0.03, d.z * 0.145 * w), Vector3(0.078, 0.1, 0.02), m.darkened(0.08), Vector3(rad_to_deg(0.22) * -1.0 if d.z > 0 else 12.0, rad_to_deg(atan2(d.x, d.z)), 0), 0.5)
	var tab: Color = _c("cape", "#34509a")
	var rows: Array = []
	for i: int in 6:
		var y: float = lerpf(0.1, -0.3, i / 5.0)
		var row: PackedVector3Array = PackedVector3Array()
		for j: int in 5:
			var x: float = lerpf(-0.07, 0.07, j / 4.0)
			row.append(Vector3(x, y - (0.04 * (1.0 - absf(j - 2) / 2.0) if i == 5 else 0.0), 0.168 * w + (0.1 - y) * 0.26 - x * x * 1.6))
		rows.append(row)
	s.grid(rows, [tab, tab, tab, tab, tab, trim], false)
	_belt(s, 0.1, Color("#4a3326"), 1.02 * w)


func _hunter(s: Sculpt, trim: Color) -> void:
	s.skirt([[0.12, 0.152, 0.13], [-0.03, 0.19, 0.17], [-0.14, 0.215, 0.195]], _c("top", "#6d7a42").darkened(0.15), 0.84, 0, 0.0, 26, trim)
	_belt(s, 0.1, Color("#4a3020"))
	# 毛領、斜背帶、箭袋
	for i: int in 13:
		var a: float = TAU * i / 13.0
		var d: Vector3 = Vector3(cos(a), 0, sin(a))
		s.lock(Vector3(0, 0.43, 0) + d * 0.06, Vector3(0, 0.45, 0) + d * 0.14, Vector3(0, 0.36, 0) + d * Vector3(0.2, 0, 0.17), 0.04, 0.028, Color("#d8c3a0"), Color("#efe2c8"))
	_strap(s, Vector2(-0.12, 0.4), Vector2(0.13, 0.12), 0.022, Color("#5a3823"))
	s.loft([Vector3(0.08, 0.08, -0.15), Vector3(-0.1, 0.44, -0.19)], [0.052, 0.06], Color("#7a4b2c"), 12)
	s.loft([Vector3(-0.09, 0.42, -0.188), Vector3(-0.103, 0.45, -0.19)], [0.066, 0.066], trim, 12)
	for i: int in 4:
		var o: Vector3 = Vector3(0.026 * cos(i * 1.6), 0, 0.026 * sin(i * 1.6))
		s.loft([Vector3(-0.1, 0.44, -0.19) + o, Vector3(-0.145, 0.54, -0.2) + o], [0.006, 0.006], Color("#d9c49a"), 5)
		s.ball(Vector3(-0.142, 0.535, -0.2) + o, Vector3(0.018, 0.036, 0.006), [Color("#e2593c"), Color("#f2efe4")][i % 2], Vector3(0, i * 60, 26))


func _coat(s: Sculpt, top: Color, trim: Color) -> void:
	s.loft([Vector3(0, 0.13, 0.03), Vector3(0, 0.3, 0.05), Vector3(0, 0.42, 0.02)], [Vector2(0.1, 0.1), Vector2(0.1, 0.112), Vector2(0.06, 0.06)], Color("#f0e8d6"), 14)
	s.skirt([[0.43, 0.09, 0.085], [0.38, 0.186, 0.138], [0.26, 0.196, 0.165], [0.12, 0.17, 0.146], [-0.1, 0.215, 0.19], [-0.36, 0.25, 0.225]], top, 0.87, 0, 0.0, 30, trim)
	for x: float in [-1.0, 1.0]:
		s.lock(Vector3(0.05 * x, 0.45, 0.055), Vector3(0.1 * x, 0.37, 0.16), Vector3(0.055 * x, 0.25, 0.165), 0.035, 0.012, top.lightened(0.14))
	s.ball(Vector3(0, 0.405, 0.088), Vector3(0.03, 0.022, 0.02), trim)
	s.lock(Vector3(0, 0.395, 0.09), Vector3(0.01, 0.33, 0.165), Vector3(0, 0.25, 0.165), 0.024, 0.01, trim)
	_strap(s, Vector2(0.12, 0.4), Vector2(-0.16, 0.06), 0.017, Color("#6b4428"), 0.03)
	s.ball(Vector3(-0.215, -0.03, 0.05), Vector3(0.05, 0.085, 0.1), Color("#8a5a34"), Vector3.ZERO, 0.45)
	s.ball(Vector3(-0.225, 0.015, 0.05), Vector3(0.05, 0.045, 0.105), Color("#a5713f"), Vector3.ZERO, 0.45)
	s.crystal(Vector3(-0.2, 0.05, 0.09), Vector3(-0.2, 1, 0.3), 0.09, 0.022, Color("#6fb6d8"), Color("#d8f2ff"))


func _noble(s: Sculpt, top: Color, trim: Color) -> void:
	s.skirt([[0.14, 0.135, 0.12], [0.0, 0.21, 0.19], [-0.25, 0.29, 0.265], [-0.5, 0.33, 0.3]], _c("bottom", "#4b3560"), 1.0, 12, 0.07, 40, trim)
	s.skirt([[0.13, 0.14, 0.126], [0.02, 0.225, 0.2], [-0.2, 0.3, 0.27]], top.lightened(0.12), 0.8, 0, 0.0, 28, trim)
	s.loft([Vector3(0, 0.13, 0), Vector3(0, 0.16, 0)], [Vector2(0.137, 0.122), Vector2(0.137, 0.122)], trim, 18)
	s.skirt([[0.44, 0.085, 0.08], [0.38, 0.19, 0.145], [0.3, 0.215, 0.17]], Color("#f4ecf4"), 1.0, 14, 0.05, 32, trim)
	s.ball(Vector3(0, 0.37, 0.145), Vector3(0.024, 0.028, 0.014), Color("#7fd0ef"))


func _robe(s: Sculpt, top: Color, trim: Color) -> void:
	s.skirt([[0.42, 0.1, 0.09], [0.34, 0.18, 0.14], [0.14, 0.15, 0.13], [-0.1, 0.21, 0.19], [-0.52, 0.28, 0.26]], top, 1.0, 9, 0.05, 36, trim)
	s.loft([Vector3(0, 0.1, 0), Vector3(0, 0.15, 0)], [Vector2(0.172, 0.152), Vector2(0.166, 0.147)], _c("sash", "#5f7fb8"), 18)
	for x: float in [-0.055, 0.055]:
		var rows: Array = []
		for i: int in 8:
			var y: float = lerpf(0.41, -0.42, i / 7.0)
			var z: float = 0.1 + 0.05 * smoothstep(0.41, 0.3, y) + 0.115 * smoothstep(0.14, -0.45, y)
			rows.append(PackedVector3Array([Vector3(x - 0.028, y, z + 0.006), Vector3(x, y, z + 0.012), Vector3(x + 0.028, y, z + 0.006)]))
		s.grid(rows, [_c("sash", "#5f7fb8")], false)
	s.ball(Vector3(0, 0.33, 0.168), Vector3(0.03, 0.03, 0.012), trim)
	s.glow().ball(Vector3(0, 0.33, 0.178), Vector3(0.015, 0.015, 0.01), Color("#bfe8ff"))


func _fighter(s: Sculpt, trim: Color, w: float) -> void:
	_strap(s, Vector2(-0.13 * w, 0.4), Vector2(0.15 * w, 0.12), 0.034, Color("#4a2f20"), 0.0, w)
	s.ball(Vector3(0.0, 0.27, 0.15 * w), Vector3(0.036, 0.036, 0.014), Color("#c9a24e"))
	_belt(s, 0.09, Color("#3b2519"), 1.03 * w)
	s.skirt([[0.08, 0.16 * w, 0.135 * w], [-0.05, 0.2 * w, 0.17 * w], [-0.19, 0.22 * w, 0.19 * w]], trim, 1.0, 11, 0.13)


func _messenger(s: Sculpt, top: Color, trim: Color) -> void:
	s.skirt([[0.12, 0.155, 0.135], [-0.02, 0.2, 0.175], [-0.2, 0.225, 0.2]], top, 0.88, 0, 0.0, 28, trim)
	_belt(s, 0.1, Color("#33231c"))
	for i: int in 4:
		s.ball(Vector3(0, 0.17 + i * 0.06, 0.132 + 0.012 * sin(i * 1.1)), Vector3(0.013, 0.013, 0.01), Color("#f0cf72"))
	s.loft([Vector3(0, 0.42, 0), Vector3(0, 0.475, 0)], [Vector2(0.09, 0.085), Vector2(0.076, 0.074)], trim, 14)
	_strap(s, Vector2(0.12, 0.4), Vector2(-0.16, 0.08), 0.019, Color("#5a3a24"))
	s.ball(Vector3(-0.2, 0.0, 0.05), Vector3(0.05, 0.08, 0.095), Color("#8a5a34"), Vector3.ZERO, 0.4)
	s.loft([Vector3(-0.2, 0.06, 0.0), Vector3(-0.21, 0.14, -0.01)], [0.024, 0.024], Color("#f2e6c8"), 10)


func _king(s: Sculpt, trim: Color) -> void:
	var m: Color = _c("metal", "#2b2230")
	_knight(s, trim, 1.12)
	for x: float in [-1.0, 1.0]:      # 高領與肩甲
		s.lock(Vector3(0.1 * x, 0.4, -0.06), Vector3(0.22 * x, 0.55, -0.12), Vector3(0.2 * x, 0.74, -0.06), 0.08, 0.02, _c("cape", "#7a1f3a"), trim)
		for i: int in 3:
			s.spike(Vector3((0.2 + i * 0.03) * x, 0.42, -0.06 + i * 0.05), Vector3((0.36 + i * 0.05) * x, 0.56 - i * 0.05, -0.1 + i * 0.08), 0.045, m, trim)
	s.skirt([[0.1, 0.18, 0.155], [-0.1, 0.24, 0.22], [-0.48, 0.32, 0.3]], m.lightened(0.08), 0.82, 0, 0.0, 30, trim)
	s.glow().ball(Vector3(0, 0.3, 0.19), Vector3(0.035, 0.045, 0.014), Color("#c050ff"))


func _wraith(s: Sculpt, top: Color, trim: Color) -> void:
	# 沒有腳的漂浮長袍，下襬破碎
	s.skirt([[0.44, 0.09, 0.09], [0.36, 0.19, 0.16], [0.15, 0.15, 0.14], [-0.15, 0.22, 0.21], [-0.36, 0.25, 0.24]], top, 1.0, 7, 0.09, 30)
	for i: int in 9:
		var a: float = TAU * i / 9.0
		var d: Vector3 = Vector3(cos(a), 0, sin(a))
		s.lock(Vector3(0, -0.3, 0) + d * 0.2, Vector3(0, -0.42, 0) + d * 0.25, Vector3(0, -0.56 - 0.05 * (i % 2), 0) + d * 0.2, 0.09, 0.03, top, top.darkened(0.25), 8, 0.2)
	match String(_d.get("element", "")):
		"moss":
			for i: int in 5:
				var a: float = i * 1.35 + 0.5
				var p: Vector3 = Vector3(cos(a) * 0.17, 0.38 - i * 0.035, sin(a) * 0.13)
				s.loft([p, p + Vector3(0, 0.05, 0)], [0.016, 0.014], Color("#efe6cc"), 7)
				s.ball(p + Vector3(0, 0.06, 0), Vector3(0.05, 0.03, 0.05), Color("#c9583c") if i % 2 == 0 else Color("#d9a13e"))
		"ice":
			for i: int in 7:
				var a: float = PI + (i - 3) * 0.42
				s.crystal(Vector3(sin(a) * 0.15, 0.36, cos(a) * 0.11), Vector3(sin(a), 1.0, cos(a) * 0.8), 0.2 + 0.06 * (i % 2), 0.036, Color("#7fc3ec"), Color("#eefaff"))
		"fire":
			var g: Sculpt = s.glow()
			for i: int in 8:
				var a: float = TAU * i / 8.0
				var b: Vector3 = Vector3(cos(a) * 0.19, 0.36, sin(a) * 0.15)
				g.lock(b, b + Vector3(cos(a) * 0.09, 0.08, sin(a) * 0.09), b + Vector3(cos(a) * 0.05, 0.22, sin(a) * 0.05), 0.045, 0.03, Color("#ff7a1e"), Color("#ffe27a"))
	s.glow().ball(Vector3(0, 0.27, 0.15), Vector3(0.03, 0.03, 0.02), trim)


func _cape(s: Sculpt) -> void:
	var c: Color = _c("cape", "#334466")
	var trim: Color = _c("cape_trim", _d.get("trim", "#d8b25a"))
	var len_: float = float(_d.get("cape_len", 0.78))
	var rows: Array = []
	var cols: Array = []
	for side: int in 2:
		for i: int in 10:
			var q: float = (i if side == 0 else 9 - i) / 9.0
			if side == 0 and i == 9 or side == 1 and i == 0: q = 1.0
			var hw: float = lerpf(0.15, 0.28, sqrt(q))
			var row: PackedVector3Array = PackedVector3Array()
			for j: int in 15:
				var u: float = j / 7.0 - 1.0
				var z: float = -0.035 - 0.1 * q + 0.07 * u * u * (1.0 - q * 0.4) + 0.02 * q * sin(u * 9.0) - (0.012 if side == 0 else 0.0)
				row.append(Vector3(u * hw, -q * len_, z))
			rows.append(row)
			cols.append(trim if q > 0.93 else (c if side == 0 else c.darkened(0.3)))
	s.grid(rows, cols, false)
	for x: float in [-1.0, 1.0]:
		s.ball(Vector3(0.13 * x, 0.005, 0.03), Vector3(0.028, 0.028, 0.02), trim)


# ---- 頭 ----
const HC: Vector3 = Vector3(0, 0.235, 0.01)
const HR: Vector3 = Vector3(0.225, 0.24, 0.215)

func _taper(y: float) -> float:
	return 1.0 - 0.3 * pow(maxf(0.0, -y), 1.7) - 0.05 * maxf(0.0, y)


## 臉部座標 (x, y) 對應到頭部表面的點
func _surf(p: Vector2, off: float) -> Vector3:
	var y: float = clampf(p.y / HR.y, -0.98, 0.98)
	var tp: float = _taper(y)
	var r2: float = 1.0 - y * y
	var x: float = p.x / (HR.x * tp)
	var z: float = sqrt(maxf(0.02, r2 - x * x)) * tp
	return HC + Vector3(p.x, p.y, z * HR.z + off + 0.004)


func _head(s: Sculpt) -> void:
	var skin: Color = _c("skin", "#f6cfae")
	var hair: Color = _c("hair", "#553322")
	if _d.get("outfit", "") == "wraith":
		_wraith_head(s)
		return
	var rows: Array = []
	for i: int in 15:
		var u: float = -PI / 2.0 + PI * i / 14.0
		var row: PackedVector3Array = PackedVector3Array()
		var tp: float = _taper(sin(u))
		for k: int in 22:
			var a: float = TAU * k / 22.0
			row.append(HC + Vector3(cos(u) * cos(a) * HR.x * tp, sin(u) * HR.y, cos(u) * sin(a) * HR.z * tp))
		rows.append(row)
	s.grid(rows, [skin])
	for x: float in [-1.0, 1.0]:
		s.ball(HC + Vector3(0.216 * x, -0.03, -0.01), Vector3(0.026, 0.046, 0.034), skin.darkened(0.04), Vector3(0, 0, -8 * x))
	if _d.get("helm", "") == "full":
		_helm(s)
		return
	# 臉頰、嘴、鼻
	if not _d.get("male", false) or _d.get("outfit", "") == "kid":
		for x: float in [-1.0, 1.0]:
			s.patch(_surf, Vector2(0.125 * x, -0.085), Vector2(0.032, 0.018), skin.lerp(Color("#ff7f74"), 0.42), 0.0015)
	s.ball(_surf(Vector2(0, -0.062), -0.004), Vector3(0.012, 0.012, 0.011), skin.lerp(Color("#d98a6c"), 0.25))
	for i: int in 7:      # 微笑的嘴角
		var u: float = i / 3.0 - 1.0
		s.patch(_surf, Vector2(u * 0.034, -0.126 + 0.012 * u * u * (-1.0 if _d.has("stern") else 1.0)), Vector2(0.009, 0.0055), Color("#8a3d38"), 0.003)
	if _d.has("scar"):
		s.patch(_surf, Vector2(0.1, 0.01), Vector2(0.007, 0.085), skin.darkened(0.28), 0.004, 0.3)
	_hair(s, hair)
	_headgear(s)


func _eyes(s: Sculpt) -> void:
	if _d.get("helm", "") == "full":
		for x: float in [-1.0, 1.0]:
			s.glow().ball(HC + Vector3(0.078 * x, 0.0, 0.244), Vector3(0.048, 0.019, 0.02), _c("eye", "#ff5a3c"), Vector3(0, 0, 14 * x))
		return
	if _d.get("outfit", "") == "wraith":
		for x: float in [-1.0, 1.0]:
			s.glow().ball(HC + Vector3(0.075 * x, -0.02, 0.17), Vector3(0.035, 0.045, 0.02), _c("eye", "#ffe08a"), Vector3(0, 0, 18 * x))
		return
	var male: bool = _d.get("male", false)
	var iris: Color = _c("eye", "#7a4a2a")
	var h: float = 0.052 if male else 0.066
	var brow: Color = _c("hair", "#553322").darkened(0.25)
	for x: float in [-1.0, 1.0]:
		var e: Vector2 = Vector2(0.086 * x, -0.018)
		s.patch(_surf, e, Vector2(0.046, h + 0.006), Color("#2c1a1c"), 0.002, 0.0, -h * 0.75)
		s.patch(_surf, e + Vector2(0, -0.005), Vector2(0.041, h - 0.002), Color("#fffaf4"), 0.0035)
		s.patch(_surf, e + Vector2(-0.005 * x, -0.004), Vector2(0.032, h * 0.86), iris.darkened(0.42), 0.005)
		s.patch(_surf, e + Vector2(-0.005 * x, -0.02), Vector2(0.026, h * 0.55), iris.lightened(0.12), 0.0065)
		s.patch(_surf, e + Vector2(-0.005 * x, -0.004), Vector2(0.014, h * 0.42), Color("#1c1014"), 0.008)
		s.patch(_surf, e + Vector2(0.008, h * 0.42), Vector2(0.012, 0.015), Color.WHITE, 0.0095)
		s.patch(_surf, e + Vector2(-0.014, -h * 0.45), Vector2(0.006, 0.007), Color.WHITE, 0.0095)
		# 上睫毛與眉毛
		s.patch(_surf, e + Vector2(0.004 * x, h * 0.8), Vector2(0.05, 0.014), Color("#2c1a1c"), 0.007, -0.14 * x)
		if not male:
			s.patch(_surf, e + Vector2(0.046 * x, h * 0.62), Vector2(0.018, 0.007), Color("#2c1a1c"), 0.007, 0.7 * x)
		s.patch(_surf, e + Vector2(0.002 * x, h + 0.034), Vector2(0.036, 0.011 if male else 0.007), brow, 0.004, (0.42 if _d.has("stern") else (0.16 if male else -0.1)) * x)


## 閉眼
func _lids(s: Sculpt) -> void:
	if _d.get("helm", "") == "full" or _d.get("outfit", "") == "wraith":
		_eyes(s)
		return
	for x: float in [-1.0, 1.0]:
		for i: int in 7:
			var u: float = i / 3.0 - 1.0
			s.patch(_surf, Vector2(0.086 * x + u * 0.038, -0.045 + 0.016 * u * u), Vector2(0.01, 0.007), Color("#2c1a1c"), 0.004)
		s.patch(_surf, Vector2(0.088 * x, 0.075), Vector2(0.036, 0.008), _c("hair", "#553322").darkened(0.25), 0.004, 0.22 * x)


## 貼著頭皮的髮底。front、side、back 是髮際往下到多低（-1 到 1）
func _scalp(s: Sculpt, c: Color, front: float, side: float, back: float, fat: float = 1.07) -> void:
	var rows: Array = []
	var cols: Array = []
	for i: int in 9:
		var row: PackedVector3Array = PackedVector3Array()
		for k: int in 26:
			var a: float = TAU * k / 26.0
			var f: float = sin(a)      # 1 在正面
			var low: float = lerpf(side, front, smoothstep(0.25, 0.8, f)) if f > 0.0 else lerpf(side, back, -f)
			var u: float = lerpf(PI / 2.0, asin(low), i / 8.0)
			row.append(HC + Vector3(cos(u) * cos(a) * HR.x * fat, sin(u) * HR.y * fat, (cos(u) * sin(a) * HR.z) * fat - 0.006))
		rows.append(row)
		cols.append(c.lightened(0.13) if i in [2, 3] else c)     # 頭頂光澤環
	s.grid(rows, cols)


func _fringe(s: Sculpt, c: Color, xs: Array, len_: float, sweep: float = 0.0, w: float = 0.05) -> void:
	for i: int in xs.size():
		var x: float = xs[i]
		var a: Vector3 = HC + Vector3(x * 0.45, 0.225, 0.075)
		var b: Vector3 = _surf(Vector2(x * 0.95 + sweep * 0.3, 0.17), 0.055)
		var d: Vector3 = _surf(Vector2(clampf(x + sweep, -0.19, 0.19), 0.115 - len_ * (1.0 if i % 2 == 0 else 0.72)), 0.018)
		s.lock(a, b, d, w, 0.02, c, c.lightened(0.07))


func _side_locks(s: Sculpt, c: Color, len_: float, w: float = 0.036) -> void:
	for x: float in [-1.0, 1.0]:
		s.lock(HC + Vector3(0.17 * x, 0.13, 0.1), HC + Vector3(0.265 * x, 0.02, 0.1), HC + Vector3(0.2 * x, -len_, 0.12), w, 0.022, c, c.lightened(0.07))


func _hair(s: Sculpt, c: Color) -> void:
	match String(_d.get("style", "short")):
		"tail":
			_scalp(s, c, 0.62, 0.05, -0.35)
			_fringe(s, c, [-0.16, -0.095, -0.03, 0.04, 0.11, 0.165], 0.085, 0.03)
			_side_locks(s, c, 0.16)
			# 高馬尾
			s.lock(HC + Vector3(0, 0.17, -0.2), HC + Vector3(0, 0.26, -0.5), HC + Vector3(0.02, -0.3, -0.38), 0.1, 0.085, c, c.lightened(0.1), 12, 0.45)
			s.lock(HC + Vector3(0.03, 0.17, -0.2), HC + Vector3(0.16, 0.2, -0.44), HC + Vector3(0.13, -0.16, -0.36), 0.055, 0.05, c, c.lightened(0.1))
			s.lock(HC + Vector3(-0.03, 0.17, -0.2), HC + Vector3(-0.16, 0.18, -0.42), HC + Vector3(-0.12, -0.2, -0.34), 0.055, 0.05, c, c.lightened(0.1))
			s.ball(HC + Vector3(0, 0.175, -0.225), Vector3(0.055, 0.055, 0.03), _c("ribbon", "#f0a63c"), Vector3(-25, 0, 0))
			for x: float in [-1.0, 1.0]:
				s.lock(HC + Vector3(0, 0.18, -0.235), HC + Vector3(0.1 * x, 0.29, -0.26), HC + Vector3(0.14 * x, 0.19, -0.25), 0.035, 0.012, _c("ribbon", "#f0a63c"))
		"short":
			_scalp(s, c, 0.55, 0.1, -0.5)
			_fringe(s, c, [-0.15, -0.08, -0.01, 0.06, 0.13], 0.055, 0.055, 0.055)
			for i: int in 7:
				var a: float = PI + (i - 3) * 0.38
				var d: Vector3 = Vector3(sin(a), 0, cos(a))
				s.lock(HC + d * 0.2 + Vector3(0, 0.02, 0), HC + d * 0.26 + Vector3(0, -0.08, 0), HC + d * 0.225 + Vector3(0, -0.18, 0), 0.055, 0.025, c)
			s.lock(HC + Vector3(-0.05, 0.22, -0.05), HC + Vector3(0.06, 0.32, 0.02), HC + Vector3(0.17, 0.25, 0.08), 0.06, 0.03, c, c.lightened(0.1))
		"messy":
			_scalp(s, c, 0.6, 0.0, -0.5)
			_fringe(s, c, [-0.17, -0.11, -0.05, 0.02, 0.09, 0.15], 0.075, -0.02, 0.05)
			_side_locks(s, c, 0.08, 0.04)
			for i: int in 15:
				var a: float = i * 2.399
				var u: float = 0.15 + 0.75 * (i / 15.0)
				var d: Vector3 = Vector3(sin(a) * sqrt(1.0 - u * u), u, cos(a) * sqrt(1.0 - u * u) - 0.25).normalized()
				s.lock(HC + d * 0.19, HC + d * 0.3 + Vector3(0, 0.02, 0), HC + d * 0.31 + Vector3(0.06 * sin(a * 3.0), -0.05, -0.03), 0.06, 0.032, c, c.lightened(0.1))
		"long":
			_scalp(s, c, 0.6, -0.1, -0.7)
			_fringe(s, c, [-0.165, -0.105, -0.04, 0.03, 0.1, 0.16], 0.075, 0.0)
			_side_locks(s, c, 0.36, 0.045)
			var L: float = float(_d.get("hair_len", 0.62))
			for i: int in 7:
				var a: float = PI + (i - 3) * 0.36
				var d: Vector3 = Vector3(sin(a), 0, cos(a))
				s.lock(HC + d * 0.16 + Vector3(0, 0.08, 0), HC + d * 0.29 + Vector3(0, -0.1, -0.02), HC + d * 0.2 + Vector3(0, -L + 0.05 * (i % 2), -0.07), 0.085, 0.045, c, c.lightened(0.08), 9, 0.7)
		"bun":
			_scalp(s, c, 0.55, -0.02, -0.45)
			_fringe(s, c, [-0.16, -0.08, 0.09, 0.16], 0.06, 0.0, 0.06)
			_side_locks(s, c, 0.12, 0.028)
			s.ball(HC + Vector3(0, 0.19, -0.18), Vector3(0.105, 0.095, 0.1), c)
			for i: int in 3:
				s.loft([HC + Vector3(-0.08, 0.17 + i * 0.03, -0.24), HC + Vector3(0, 0.2 + i * 0.03, -0.285 + i * 0.012), HC + Vector3(0.08, 0.17 + i * 0.03, -0.24)], [0.01, 0.018, 0.01], c.lightened(0.12), 7)
			s.loft([HC + Vector3(-0.13, 0.24, -0.2), HC + Vector3(0.13, 0.15, -0.2)], [0.009, 0.009], Color("#c98a4a"), 6)
		"braid":
			_scalp(s, c, 0.55, 0.0, -0.5)
			_fringe(s, c, [-0.16, -0.1, -0.03, 0.05, 0.13], 0.08, 0.07, 0.055)
			_side_locks(s, c, 0.1, 0.034)
			for i: int in 6:
				s.ball(HC + Vector3(0.13 + 0.02 * sin(i * 2.0), -0.1 - i * 0.062, -0.12 + i * 0.035), Vector3(0.045 - i * 0.004, 0.046, 0.042 - i * 0.004), c.lightened(0.05 * (i % 2)))
			s.ball(HC + Vector3(0.13, -0.47, 0.08), Vector3(0.03, 0.016, 0.03), _c("trim", "#c8563a"))
			s.lock(HC + Vector3(0.13, -0.47, 0.08), HC + Vector3(0.13, -0.53, 0.09), HC + Vector3(0.14, -0.57, 0.08), 0.026, 0.024, c)
		"bald":
			for x: float in [-1.0, 1.0]:
				s.ball(HC + Vector3(0.2 * x, -0.02, -0.04), Vector3(0.03, 0.08, 0.09), c)
	if _d.has("beard"):
		var bc: Color = c
		for i: int in 9:
			var x: float = (i - 4) * 0.04
			s.lock(_surf(Vector2(x, -0.145 + absf(x) * 0.62), -0.012), HC + Vector3(x * 1.15, -0.24, 0.2 - absf(x) * 0.5), HC + Vector3(x * 0.7, -0.36 + absf(x) * 0.8, 0.15), 0.036, 0.03, bc, bc.lightened(0.14))
		for x: float in [-1.0, 1.0]:
			s.lock(_surf(Vector2(0.005 * x, -0.09), 0.012), _surf(Vector2(0.07 * x, -0.085), 0.03), _surf(Vector2(0.12 * x, -0.14), 0.02), 0.024, 0.02, bc.lightened(0.06))


func _headgear(s: Sculpt) -> void:
	match String(_d.get("hat", "")):
		"goggles":
			var strap: PackedVector3Array = PackedVector3Array()
			var path: Array = []
			var rad: Array = []
			for i: int in 17:
				var a: float = PI * 1.5 * (i / 16.0) - PI * 0.25
				path.append(HC + Vector3(cos(a) * 0.243, 0.195 - 0.02 * sin(a), sin(a) * 0.185 + 0.01))
				rad.append(Vector2(0.012, 0.018))
			s.loft(path, rad, Color("#5a3724"), 8)
			for x: float in [-1.0, 1.0]:
				s.ball(HC + Vector3(0.072 * x, 0.235, 0.182), Vector3(0.058, 0.046, 0.028), Color("#c9984a"), Vector3(-42, 16 * x, 0))
				s.ball(HC + Vector3(0.076 * x, 0.247, 0.203), Vector3(0.042, 0.034, 0.014), Color("#8fd6e8"), Vector3(-42, 16 * x, 0))
				s.ball(HC + Vector3(0.066 * x, 0.262, 0.211), Vector3(0.012, 0.008, 0.005), Color.WHITE, Vector3(-42, 16 * x, 30))
		"bandana":
			_scalp(s, _c("trim", "#c8563a"), 0.72, 0.42, 0.25, 1.13)
			for x: float in [-1.0, 1.0]:
				s.lock(HC + Vector3(0, 0.08, -0.24), HC + Vector3(0.08 * x, 0.1, -0.33), HC + Vector3(0.12 * x, -0.06, -0.33), 0.04, 0.012, _c("trim", "#c8563a"))
		"glasses":
			for x: float in [-1.0, 1.0]:
				var ring: Array = []
				var rr: Array = []
				for i: int in 17:
					var a: float = TAU * i / 16.0
					ring.append(_surf(Vector2(0.088 * x, -0.018), 0.024) + Vector3(cos(a) * 0.066, sin(a) * 0.066, -absf(cos(a)) * 0.008))
					rr.append(0.0065)
				s.loft(ring, rr, Color("#c79a3e"), 6, false, false)
				s.loft([_surf(Vector2(0.15 * x, -0.01), 0.02), HC + Vector3(0.23 * x, 0.0, 0.0)], [0.006, 0.006], Color("#c79a3e"), 6)
			s.loft([_surf(Vector2(-0.024, -0.01), 0.026), _surf(Vector2(0.024, -0.01), 0.026)], [0.006, 0.006], Color("#c79a3e"), 6)
		"tiara":
			for i: int in 9:
				var x: float = (i - 4) * 0.04
				s.ball(HC + Vector3(x, 0.165 - absf(x) * 0.12, 0.232 - x * x * 2.4), Vector3(0.024, 0.01, 0.01), Color("#f0cd6e"))
			s.lock(HC + Vector3(0, 0.16, 0.24), HC + Vector3(0, 0.2, 0.25), HC + Vector3(0, 0.245, 0.235), 0.022, 0.01, Color("#f0cd6e"))
			s.ball(HC + Vector3(0, 0.178, 0.253), Vector3(0.014, 0.018, 0.01), Color("#7fd0ef"))
		"veil":
			var v: Color = Color("#f7f5f0")
			_scalp(s, v, 0.75, 0.15, -0.6, 1.16)
			for i: int in 7:
				var a: float = PI + (i - 3) * 0.42
				var d: Vector3 = Vector3(sin(a), 0, cos(a))
				s.lock(HC + d * 0.2 + Vector3(0, 0.05, 0), HC + d * 0.31 + Vector3(0, -0.12, 0), HC + d * 0.29 + Vector3(0, -0.52, -0.04), 0.1, 0.025, v, v.darkened(0.06), 8, 0.85)
			s.ball(HC + Vector3(0, 0.21, 0.2), Vector3(0.036, 0.036, 0.014), Color("#e6c25e"), Vector3(-35, 0, 0))
			s.glow().ball(HC + Vector3(0, 0.215, 0.213), Vector3(0.018, 0.018, 0.01), Color("#bfe8ff"))
		"feather":
			var r: Color = _c("top", "#a83a3a")
			s.ball(HC + Vector3(0, 0.23, -0.01), Vector3(0.23, 0.1, 0.22), r, Vector3(-6, 0, 8))
			s.ball(HC + Vector3(0, 0.185, 0.02), Vector3(0.29, 0.022, 0.28), r.darkened(0.18), Vector3(-6, 0, 8))
			s.lock(HC + Vector3(0.2, 0.22, 0.02), HC + Vector3(0.34, 0.46, -0.12), HC + Vector3(0.24, 0.4, -0.38), 0.05, 0.012, Color("#f6f0dc"), Color("#e8c872"))
		"chef":
			s.loft([HC + Vector3(0, 0.15, -0.02), HC + Vector3(0, 0.25, -0.02)], [Vector2(0.262, 0.25), Vector2(0.255, 0.245)], Color("#fffaf0"), 20)
			for i: int in 7:
				var a: float = TAU * i / 7.0
				s.ball(HC + Vector3(cos(a) * 0.15, 0.33, sin(a) * 0.14 - 0.02), Vector3(0.13, 0.11, 0.13), Color("#fffaf0"))
		"kettle":
			var m: Color = _c("metal", "#a9b4c6")
			s.loft([HC + Vector3(0, 0.08, 0), HC + Vector3(0, 0.1, 0), HC + Vector3(0, 0.2, 0), HC + Vector3(0, 0.33, 0)], [Vector2(0.37, 0.37), Vector2(0.31, 0.31), Vector2(0.285, 0.285), Vector2(0.12, 0.12)], [m.darkened(0.12), m, m.lightened(0.06), m.lightened(0.1)], 22)
			s.spike(HC + Vector3(0, 0.32, 0), HC + Vector3(0, 0.41, 0), 0.03, _c("trim", "#d8b25a"))
		"horns":
			for x: float in [-1.0, 1.0]:
				var h: Vector3 = HC + Vector3(0.16 * x, 0.17, 0.03)
				s.lock(h, h + Vector3(0.28 * x, 0.06, -0.04), h + Vector3(0.2 * x, 0.42, 0.06), 0.062, 0.062, Color("#3a2a30"), Color("#e8d4b0"), 10, 0.1)
			for i: int in 5:
				var x: float = (i - 2) * 0.06
				s.spike(HC + Vector3(x, 0.16, 0.22 - x * x * 2.0), HC + Vector3(x * 1.15, 0.29 - absf(x) * 0.6, 0.235 - x * x * 2.0), 0.026, _c("trim", "#d8b25a"))


func _helm(s: Sculpt) -> void:
	var m: Color = _c("metal", "#4a4550")
	var trim: Color = _c("trim", "#8a7a5a")
	s.ball(HC + Vector3(0, 0.02, -0.005), Vector3(0.262, 0.275, 0.262), m, Vector3.ZERO, 0.85, 18, m.lightened(0.12))
	s.ball(HC + Vector3(0, 0.0, 0.2), Vector3(0.17, 0.05, 0.05), Color("#120c12"), Vector3.ZERO, 0.6)
	s.lock(HC + Vector3(0, 0.29, 0.1), HC + Vector3(0, 0.12, 0.34), HC + Vector3(0, -0.2, 0.27), 0.03, 0.03, trim)
	for x: float in [-1.0, 1.0]:
		s.ball(HC + Vector3(0.12 * x, -0.13, 0.17), Vector3(0.1, 0.1, 0.06), m.darkened(0.1), Vector3(0, 32 * x, 0), 0.5)
		for i: int in 3:
			s.ball(HC + Vector3(0.09 * x + 0.03 * i * x, -0.13, 0.232 - i * 0.02), Vector3(0.007, 0.035, 0.008), Color("#120c12"))
	if _d.has("spikes"):
		for x: float in [-1.0, 1.0]:
			s.lock(HC + Vector3(0.2 * x, 0.12, 0), HC + Vector3(0.42 * x, 0.2, -0.04), HC + Vector3(0.36 * x, 0.52, -0.1), 0.055, 0.055, m.lightened(0.1), trim, 9, 0.1)
		for i: int in 8:
			s.lock(HC + Vector3(0, 0.25, 0.08 - i * 0.045), HC + Vector3(0, 0.42, 0.0 - i * 0.05), HC + Vector3(0, 0.36 - i * 0.05, -0.2 - i * 0.045), 0.024, 0.05, _c("plume", "#8a2a34"), _c("plume", "#8a2a34").lightened(0.15))
	else:
		s.lock(HC + Vector3(0, 0.27, 0.05), HC + Vector3(0, 0.42, -0.1), HC + Vector3(0, 0.24, -0.36), 0.035, 0.07, _c("plume", "#8a2a34"))


func _wraith_head(s: Sculpt) -> void:
	var c: Color = _c("top", "#5d8a4a")
	s.ball(HC + Vector3(0, -0.01, 0), Vector3(0.19, 0.21, 0.18), c.darkened(0.72))
	match String(_d.get("element", "")):
		"moss":
			s.ball(HC + Vector3(0, 0.16, -0.02), Vector3(0.36, 0.17, 0.34), Color("#a84a34"), Vector3(-6, 0, 5), 1.0, 20)
			s.ball(HC + Vector3(0, 0.1, -0.02), Vector3(0.33, 0.03, 0.31), Color("#efe2c4"), Vector3(-6, 0, 5), 1.0, 20)
			for i: int in 8:
				var a: float = i * 2.4
				var r: float = 0.1 + 0.19 * (i / 8.0)
				s.ball(HC + Vector3(cos(a) * r, 0.16 + 0.165 * sqrt(maxf(0.05, 1.0 - r * r / 0.12)), sin(a) * r - 0.02), Vector3(0.04, 0.018, 0.04), Color("#f4e6c0"), Vector3(sin(a) * r * 150, 0, -cos(a) * r * 150))
			for i: int in 6:
				var a: float = PI + (i - 2.5) * 0.5
				s.lock(HC + Vector3(sin(a) * 0.2, 0.08, cos(a) * 0.2), HC + Vector3(sin(a) * 0.27, -0.08, cos(a) * 0.27), HC + Vector3(sin(a) * 0.22, -0.26, cos(a) * 0.24), 0.05, 0.03, c, c.lightened(0.2))
		"ice":
			_wraith_hood(s, c)
			for i: int in 7:
				var x: float = (i - 3) / 3.0
				s.crystal(HC + Vector3(0.17 * x, 0.2 - 0.06 * x * x, 0.02), Vector3(x * 0.7, 1.0, -0.15), 0.3 - 0.13 * absf(x), 0.04, Color("#6fb8e6"), Color("#f2fbff"))
		"fire":
			_wraith_hood(s, c.darkened(0.25))
			var g: Sculpt = s.glow()
			for i: int in 11:
				var a: float = TAU * i / 11.0
				var d: Vector3 = Vector3(cos(a), 0, sin(a))
				g.lock(HC + d * 0.15 + Vector3(0, 0.16, -0.03), HC + d * 0.24 + Vector3(0, 0.34, -0.04), HC + d * 0.05 + Vector3(0.03 * sin(i * 2.0), 0.5 + 0.08 * (i % 3), -0.08), 0.075, 0.055, Color("#ff5a12"), Color("#ffe88a"))


func _wraith_hood(s: Sculpt, c: Color) -> void:
	var rows: Array = []
	for i: int in 11:
		var u: float = lerpf(PI / 2.0, -PI / 2.6, i / 10.0)
		var row: PackedVector3Array = PackedVector3Array()
		for k: int in 23:
			var open: float = 0.62 * smoothstep(1.2, 0.35, u)
			var a: float = PI / 2.0 + open + (TAU - open * 2.0) * k / 22.0
			row.append(HC + Vector3(cos(u) * cos(a) * 0.26, sin(u) * 0.27, cos(u) * sin(a) * 0.255 - 0.01))
		rows.append(row)
	s.grid(rows, [c], false)
	s.lock(HC + Vector3(0, 0.22, -0.06), HC + Vector3(0, 0.36, -0.22), HC + Vector3(0, 0.12, -0.42), 0.13, 0.1, c)


# ---- 武器與動作 ----
func hold(recipe: String) -> void:
	if held:
		held.queue_free()
		held = null
	if recipe != "":
		held = Kit.weapon(recipe)
		hand.add_child(held)


func set_flash(on: bool) -> void:
	for p: MeshInstance3D in parts:
		p.material_overlay = Sculpt.flash_mat() if on else null


func animate(dt: float, speed: float = 1.0) -> void:
	t += dt * speed
	var k: float = 1.0 - exp(-14.0 * dt)
	var al: float = 0.05
	var ar: float = -0.05
	var el: float = -0.25
	var er: float = -0.25
	var ll: float = 0.0
	var lr: float = 0.0
	var kl: float = 0.03
	var kr: float = 0.03
	var az: float = 0.14
	var twist: float = 0.0
	var lean: float = 0.0
	var bob: float = 0.0
	var nod: float = 0.0
	var float_: bool = _d.get("outfit", "") == "wraith"
	body.rotation.x = 0.0
	body.position.y = 0.0
	match mode:
		"walk", "run":
			var f: float = 8.0 if mode == "walk" else 11.5
			var a: float = 0.5 if mode == "walk" else 0.85
			var p: float = t * f
			ll = sin(p) * a - (0.1 if mode == "run" else 0.0)
			lr = -sin(p) * a - (0.1 if mode == "run" else 0.0)
			kl = maxf(0.0, cos(p)) * a * 1.5 + 0.06
			kr = maxf(0.0, -cos(p)) * a * 1.5 + 0.06
			al = -sin(p) * a * 0.75
			ar = sin(p) * a * 0.75 - 0.1
			el = -0.45 if mode == "walk" else -1.15
			er = el
			bob = absf(cos(p)) * (0.035 if mode == "walk" else 0.055)
			lean = 0.05 if mode == "walk" else 0.2
			twist = sin(p) * 0.09
			nod = -lean * 0.7
		"idle":
			bob = sin(t * 2.0) * 0.006
			al = 0.05 + 0.03 * sin(t * 2.0)
			nod = 0.03 * sin(t * 1.1)
		"talk":
			ar = -0.55 + 0.2 * sin(t * 5.0)
			er = -1.2 + 0.25 * sin(t * 5.0 + 0.6)
			nod = 0.07 * sin(t * 4.0)
			bob = sin(t * 5.0) * 0.006
		"windup":
			ar = -2.75
			er = -0.55
			al = -0.5
			el = -1.0
			twist = 0.55 if swing % 2 == 0 else -0.55
			lean = -0.1
			ll = 0.2
			lr = -0.3
			kr = 0.35
		"swing":
			var e: float = 1.0 - pow(1.0 - progress, 3.0)
			ar = lerpf(-2.7, -0.75, e)
			er = lerpf(-0.6, -0.08, e)
			al = 0.5
			el = -0.7
			twist = lerpf(0.9, -0.9, e) * (1.0 if swing % 2 == 0 else -1.0)
			az = 0.5
			lean = 0.2
			ll = -0.55
			kl = 0.5
			lr = 0.45
			kr = 0.2
			k = 1.0
		"stab":
			ar = lerpf(-1.0, -1.5, progress)
			er = lerpf(-1.0, -0.05, progress)
			twist = lerpf(0.7, -0.5, progress)
			lean = 0.25
			ll = -0.6
			kl = 0.55
			lr = 0.5
			k = 1.0
		"roll":
			body.rotation.x = progress * TAU
			body.position.y = 0.32 * sin(progress * PI)
			ll = -1.7
			lr = -1.7
			kl = 2.0
			kr = 2.0
			al = -1.2
			ar = -1.2
			el = -1.4
			er = -1.4
		"drink":
			al = -1.5
			el = -1.9
			lean = -0.12
			nod = -0.3
		"hurt":
			lean = -0.35
			al = 0.6
			ar = 0.6
			ll = -0.3
			kl = 0.4
		"kneel":
			lean = 0.35
			ll = -1.35
			kl = 1.5
			lr = 0.1
			kr = 1.5
			nod = 0.35
			ar = -0.3
			body.position.y = -0.27
		"dead":
			body.rotation.x = -PI / 2.0 * minf(1.0, progress * 3.0)
			body.position.y = 0.17
	if float_:
		ll = 0.0
		lr = 0.0
		bob = 0.1 + 0.05 * sin(t * 3.0)
	if not mode in ["roll", "dead", "kneel"]:
		body.position.y = bob
	arm_l.rotation.x = lerp_angle(arm_l.rotation.x, al, k)
	arm_r.rotation.x = lerpf(arm_r.rotation.x, ar, k)
	arm_l.rotation.z = lerpf(arm_l.rotation.z, -0.14, k)
	arm_r.rotation.z = lerpf(arm_r.rotation.z, az, k)
	fore_l.rotation.x = lerpf(fore_l.rotation.x, el, k)
	fore_r.rotation.x = lerpf(fore_r.rotation.x, er, k)
	leg_l.rotation.x = lerpf(leg_l.rotation.x, ll, k)
	leg_r.rotation.x = lerpf(leg_r.rotation.x, lr, k)
	shin_l.rotation.x = lerpf(shin_l.rotation.x, kl, k)
	shin_r.rotation.x = lerpf(shin_r.rotation.x, kr, k)
	torso.rotation.y = lerpf(torso.rotation.y, twist, k)
	torso.rotation.x = lerpf(torso.rotation.x, lean, k)
	if held:      # 平時劍尖斜向上，揮擊時與手臂成一直線
		held.rotation.x = lerpf(held.rotation.x, 0.0 if mode in ["swing", "stab", "windup"] else -0.75, k)
	torso.scale.y = 1.0 + 0.012 * sin(t * 2.0)
	head.rotation.x = lerpf(head.rotation.x, nod - 0.13, k)
	head.rotation.y = lerpf(head.rotation.y, -twist * 0.6, k)
	if cape:
		_sway = lerpf(_sway, 0.75 if mode == "run" else (0.3 if mode == "walk" else (0.55 if mode == "swing" else 0.05)), 1.0 - exp(-7.0 * dt))
		cape.rotation.x = 0.06 + _sway + 0.05 * sin(t * 6.0) * (0.3 + _sway)
	if eyes:
		_blink -= dt
		if _blink < -0.12:
			_blink = randf_range(1.8, 4.5)
		var shut: bool = _blink < 0.0 or mode in ["hurt", "dead", "drink"]
		eyes.visible = not shut
		lids.visible = shut
