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
var eyes: MeshInstance3D
var lids: MeshInstance3D
var t: float = 0.0
var mode: String = "idle"
var progress: float = 0.0     # 0 到 1，給攻擊、翻滾等一次性動作
var swing: int = 0
var heavy: bool = false       # 雙手高舉、砸到底
var glint: Color = Color("#dfeaff")
var trail: BladeTrail
var parts: Array[MeshInstance3D] = []      # 關節上的零件，實際畫的是 fuse
var fuse: Fuse
var fine: bool = false
var anime: Anime      # 有日系模型時，身體由它畫，這裡的零件只剩裝備
var rigs: Array[ClothRig] = []      # 會飄動的布料與頭髮
var owed: float = 0.0
var _yaw: float = 0.0
var _tilt: float = 0.0
static var _rig_cache: Dictionary = {}
var _beat: int = randi() % 2

var _d: Dictionary
var _key: String
var _blink: float = 2.0
var calm: bool = false      # 收起笑容（沉重的台詞）
var _an: bool = false
static var _cache: Dictionary = {}

const LEG: float = 1.13        # 腿拉長的比例
const HIP: float = 0.6 * LEG


## fine：立繪用的精細版。場上的人物只有一百多點高，省略看不出來的細節
static func create(d: Dictionary, fine: bool = false) -> Humanoid:
	var h: Humanoid = Humanoid.new()
	Sculpt.tol = 0.0 if fine else 0.006
	h._d = d
	h.fine = fine
	h._an = Anime.has(d)
	h._key = ("anime" if h._an else "") + ("fine" if fine else "") + JSON.stringify(d)
	h.t = randf() * 6.0
	h._build()
	Sculpt.tol = 0.0
	var w: float = float(d.get("scale", 1.0))
	if h.anime:
		for m: MeshInstance3D in h.parts.duplicate():      # 沒有裝備的部位不必畫
			if (m.get_meta("surfs") as Array).is_empty(): h.parts.erase(m)
	h.fuse = Fuse.make(h, h.parts, h._key, AABB(Vector3(-1.3, -0.4, -1.3) * w, Vector3(2.6, 2.8, 2.6) * w))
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
		_cache[key] = s.surfs()
	var i: MeshInstance3D = MeshInstance3D.new()
	i.set_meta("surfs", _cache[key])
	parent.add_child(i)
	parts.append(i)
	return i


## 會飄動的部分：make(造型定義) 畫出網格並設好質點
func _put_rig(parent: Node3D, part: String, make: Callable) -> void:
	var key: String = _key + part
	if not _rig_cache.has(key):
		var d: ClothRig.Def = ClothRig.Def.new()
		make.call(d)
		_rig_cache[key] = [d, null if d.groups.is_empty() else d.s.surfs(d.weights())]
	var c: Array = _rig_cache[key]
	if c[1] == null:
		return
	var r: ClothRig = ClothRig.make(c[0], c[1])
	parent.add_child(r)
	rigs.append(r)
	parts.append(r.mesh_node())


func _node(parent: Node3D, pos: Vector3) -> Node3D:
	var n: Node3D = Node3D.new()
	n.position = pos
	parent.add_child(n)
	return n


func _build() -> void:
	var wide: float = float(_d.get("wide", 1.0))
	body = _node(self, Vector3.ZERO)
	body.scale = Vector3.ONE * float(_d.get("scale", 1.0))
	if _an:
		_build_anime()
		return
	torso = _node(body, Vector3(0, HIP, 0))
	head = _node(torso, Vector3(0, 0.485, 0))
	head.scale = Vector3.ONE * (1.0 if _d.get("outfit", "") == "kid" else 0.93)
	for s: float in [-1.0, 1.0]:
		var leg: Node3D = _node(body, Vector3(0.082 * s * wide, HIP, 0))
		leg.scale = Vector3(0.92, LEG, 0.92)
		var shin: Node3D = _node(leg, Vector3(0, -0.28, 0))
		_put(leg, "leg", _leg)
		_put(shin, "shin", _shin)
		var arm: Node3D = _node(torso, Vector3(0.186 * s * wide, 0.385, 0))
		arm.scale = Vector3(0.88, 1.0, 0.88)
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
		_put_rig(torso, "cape", _cape)
	_put_rig(torso, "cloth", _garment)
	if _d.get("outfit", "") != "wraith" and _d.get("helm", "") != "full" or _d.has("plume"):
		_put_rig(head, "hair", _loose_hair)


## 關節放在模型骨頭的位置，裝備就會貼合
func _build_anime() -> void:
	anime = Anime.make(self, _d["model"])
	body.add_child(anime)
	body.scale = Vector3.ONE * float(_d.get("scale", 1.0)) * (0.9 if _d.get("male", false) else 0.95)
	var hip: Vector3 = anime.at("Hips")
	torso = _node(body, hip)
	head = _node(torso, anime.at("Head") - hip)
	for s: float in [-1.0, 1.0]:
		var k: String = "L_" if s > 0 else "R_"
		var leg: Node3D = _node(body, anime.at(k + "UpperLeg"))
		var shin: Node3D = _node(leg, Vector3(0, anime.at(k + "LowerLeg").y - anime.at(k + "UpperLeg").y, 0))
		var arm: Node3D = _node(torso, anime.at(k + "UpperArm") - hip)
		var fore: Node3D = _node(arm, Vector3(0, -absf(anime.at(k + "LowerArm").x - anime.at(k + "UpperArm").x), 0))
		_put(arm, "arm%d" % s, _gear_arm.bind(s))
		_put(fore, "fore%d" % s, _gear_fore.bind(s))
		_put(shin, "shin", _gear_shin)
		if s < 0:
			leg_l = leg; shin_l = shin; arm_l = arm; fore_l = fore
		else:
			leg_r = leg; shin_r = shin; arm_r = arm; fore_r = fore
	hand = _node(fore_r, Vector3(0, -absf(anime.at("L_Hand").x - anime.at("L_LowerArm").x) - 0.075, 0.012))
	_put(torso, "torso", _gear_torso)
	var hat: Node3D = _node(head, Vector3.ZERO)
	_put(head, "beard", _gear_beard)
	_put(hat, "hat", _helm if _d.get("helm", "") == "full" else _headgear)
	hat.scale = Vector3.ONE * 0.6      # 帽子原本是照大頭做的
	hat.position = Vector3(0, 0, -0.006)
	if _d.get("helm", "") == "full":      # 全罩頭盔，臉不必畫
		hat.scale = Vector3.ONE * 0.74
		hat.position = Vector3(0, -0.055, 0)
		anime.face.visible = false
	elif _d.get("hat", "") == "tiara":      # 壓低一點、收窄，貼著頭髮
		hat.scale = Vector3(0.5, 0.56, 0.56)
		hat.position = Vector3(0, -0.022, 0)
	elif _d.get("hat", "") == "glasses":
		hat.scale = Vector3.ONE * 0.55
		hat.position = Vector3(0, -0.037, 0.012)
	if _d.has("cape"):
		_put_rig(torso, "cape", _cape)
	_put_rig(torso, "cloth", _gear_cloth)


func _gear_arm(s: Sculpt, side: float) -> void:
	if _d.get("outfit", "") in ["knight", "guard", "king"]:
		s.kind = Sculpt.METAL
		var m: Color = _c("metal", "#a9b4c6")
		for i: int in 3:
			s.ball(Vector3(0.012 * side, 0.02 - i * 0.045, 0), Vector3(0.088 - i * 0.007, 0.05, 0.09 - i * 0.007), m.darkened(i * 0.07), Vector3(0, 0, -16 * side), 1.0, 18)
		s.loft([Vector3(-0.05 * side, 0.052, 0.06), Vector3(0.02 * side, 0.076, 0.0), Vector3(-0.05 * side, 0.052, -0.06)], [0.009, 0.011, 0.009], _c("trim", "#d8b25a"), 8)
		if _d.has("spikes"):
			s.spike(Vector3(0.07 * side, 0.05, 0), Vector3(0.2 * side, 0.18, 0), 0.034, m)
	elif _d.get("outfit", "") == "fighter":
		s.kind = Sculpt.HAIR
		var c: Color = _c("trim", "#7a6248")
		for i: int in 16:
			var a: float = i * 2.4
			var r: float = 0.4 + 0.6 * i / 16.0
			var b: Vector3 = Vector3(0.01 * side + 0.085 * r * cos(a), 0.085 - 0.05 * r, 0.09 * r * sin(a))
			s.lock(b, b + Vector3(0.05 * r * cos(a), -0.005, 0.05 * r * sin(a)), b + Vector3(0.05 * r * cos(a), -0.08, 0.05 * r * sin(a)), 0.036, 0.022, c.lightened(0.05 * (i % 3)), c.lightened(0.25), 7, 0.3, 6)


func _gear_fore(s: Sculpt, _side: float) -> void:
	var len_: float = fore_len()
	if _d.get("outfit", "") in ["knight", "guard", "king"]:
		var m: Color = _c("metal", "#a9b4c6")
		s.kind = Sculpt.METAL
		s.loft([Vector3(0, 0.01, 0), Vector3(0, -0.03, 0), Vector3(0, -len_ + 0.03, 0)], [0.056, 0.061, 0.046], m, 16)
		s.loft([Vector3(0, -len_ + 0.055, 0), Vector3(0, -len_ + 0.04, 0), Vector3(0, -len_ + 0.02, 0)], [0.05, 0.057, 0.052], _c("trim", "#d8b25a"), 16)
	elif _d.has("glove") and not _d.get("outfit", "") in ["noble", "robe"]:      # 皮革護腕
		s.kind = Sculpt.LEATHER
		var g: Color = _c("glove", "#6a4630")
		var w: float = 0.052 if _d.get("male", false) else 0.045
		s.loft([Vector3(0, -len_ + 0.11, 0), Vector3(0, -len_ + 0.1, 0), Vector3(0, -len_ + 0.01, 0), Vector3(0, -len_ - 0.01, 0)], [w, w * 1.1, w * 0.84, w * 0.7], g, 16)
		s.loft([Vector3(0, -len_ + 0.112, 0), Vector3(0, -len_ + 0.1, 0), Vector3(0, -len_ + 0.086, 0)], [w * 1.03, w * 1.17, w * 1.06], g.lightened(0.2), 16)


func fore_len() -> float:
	return absf(anime.at("L_Hand").x - anime.at("L_LowerArm").x)


func _gear_shin(s: Sculpt) -> void:
	if not _d.get("male", false) or _d.get("outfit", "") == "kid":
		return
	var armor: bool = _d.get("armor", false)      # 男性角色原本是長褲，加上靴筒
	var c: Color = _c("metal", "#a9b4c6") if armor else _c("boot", "#4a3226")
	s.kind = Sculpt.METAL if armor else Sculpt.LEATHER
	s.loft([Vector3(0, -0.1, 0.0), Vector3(0, -0.115, 0.0), Vector3(0, -0.25, -0.006), Vector3(0, -0.38, 0.0), Vector3(0, -0.43, 0.006)], [Vector2(0.06, 0.064), Vector2(0.064, 0.069), Vector2(0.061, 0.067), Vector2(0.047, 0.054), Vector2(0.05, 0.062)], c, 16)
	s.loft([Vector3(0, -0.09, 0), Vector3(0, -0.108, 0), Vector3(0, -0.135, 0)], [Vector2(0.063, 0.067), Vector2(0.069, 0.074), Vector2(0.065, 0.07)], _c("trim", "#d8b25a") if armor else c.lightened(0.16), 16)


func _gear_torso(s: Sculpt) -> void:
	var trim: Color = _c("trim", "#d8b25a")
	var top: Color = _c("top", "#888888")
	match String(_d.get("outfit", "")):
		"smith":      # 領巾與工具腰帶
			s.kind = Sculpt.CLOTH
			s.loft([Vector3(0, 0.395, 0.0), Vector3(0, 0.418, 0.002), Vector3(0, 0.445, 0.0)], [Vector2(0.07, 0.066), Vector2(0.075, 0.072), Vector2(0.05, 0.05)], trim, 18)
			s.ball(Vector3(0, 0.405, 0.074), Vector3(0.022, 0.02, 0.016), trim.darkened(0.08))
			for x: float in [-1.0, 1.0]:
				s.lock(Vector3(0.006 * x, 0.4, 0.076), Vector3(0.03 * x, 0.36, 0.115), Vector3(0.042 * x, 0.29, 0.112), 0.024, 0.008, trim, trim.lightened(0.08), 8, 0.5)
			_slim_belt(s, 0.1, Color("#4a2e20"), 0.108, 0.088)
		"knight", "guard", "king":
			var m: Color = _c("metal", "#a9b4c6")
			s.kind = Sculpt.METAL
			s.loft([Vector3(0, 0.1, 0.0), Vector3(0, 0.17, 0.004), Vector3(0, 0.27, 0.012), Vector3(0, 0.345, 0.004), Vector3(0, 0.395, -0.004)],
				[Vector2(0.152, 0.116), Vector2(0.155, 0.122), Vector2(0.176, 0.14), Vector2(0.158, 0.122), Vector2(0.092, 0.084)], [m.darkened(0.1), m, m.lightened(0.08), m, m], 22)
			s.loft([Vector3(0, 0.385, -0.002), Vector3(0, 0.44, 0.002)], [Vector2(0.094, 0.088), Vector2(0.078, 0.076)], trim, 16, false, false)
			s.lock(Vector3(0, 0.37, 0.118), Vector3(0, 0.27, 0.168), Vector3(0, 0.13, 0.134), 0.013, 0.01, trim)
			_slim_belt(s, 0.08, Color("#4a3326"), 0.158, 0.124)
		"hunter":
			_slim_belt(s, 0.08, Color("#5a3a26"), 0.118 if not _d.get("male", false) else 0.168, 0.1 if not _d.get("male", false) else 0.14)
			s.kind = Sculpt.LEATHER      # 箭袋與背帶
			s.loft([Vector3(-0.14, 0.38, -0.1), Vector3(0.1, 0.06, -0.15)], [0.045, 0.04], Color("#6a4226"), 14)
			for i: int in 5:
				var o: Vector3 = Vector3(-0.155 - 0.012 * (i % 3), 0.4 + 0.012 * i, -0.1 + 0.02 * (i - 2))
				s.loft([o, o + Vector3(-0.055, 0.085, 0.012)], [0.009, 0.009], Color("#d8c8a0"), 6)
				s.ball(o + Vector3(-0.055, 0.085, 0.012), Vector3(0.012, 0.022, 0.012), trim if i % 2 == 0 else Color("#efe6d0"))
			_strap(s, Vector2(-0.12, 0.39), Vector2(0.11, 0.1), 0.015, Color("#5a3a26"), -0.006, 0.8 if _d.get("male", false) else 0.66)
		"coat", "messenger", "noble", "fighter", "kid":
			if _d.get("outfit", "") == "fighter":
				_slim_belt(s, 0.06, Color("#4a3020"), 0.175 * float(_d.get("wide", 1.0)), 0.145 * float(_d.get("wide", 1.0)))
			elif _d.get("male", false):
				_slim_belt(s, 0.08, Color("#4a3020"), 0.166, 0.138)
			if _d.get("outfit", "") in ["coat", "messenger"]:      # 斜背包
				_strap(s, Vector2(0.11, 0.38), Vector2(-0.13, 0.05), 0.014, Color("#6a4226"), 0.0, 0.9)
				s.kind = Sculpt.LEATHER
				s.rbox(Vector3(-0.2, -0.05, 0.03), Vector3(0.07, 0.15, 0.17), Color("#7a4c2c"), Vector3(0, 0, -6), 0.02)
				s.rbox(Vector3(-0.238, -0.01, 0.03), Vector3(0.014, 0.085, 0.175), Color("#64391f"), Vector3(0, 0, -6), 0.006)
			if _d.get("outfit", "") == "noble" and _d.get("male", false):
				s.kind = Sculpt.METAL
				for i: int in 3: s.ball(Vector3(0, 0.15 + i * 0.06, 0.118), Vector3(0.011, 0.011, 0.008), trim)


func _slim_belt(s: Sculpt, y: float, c: Color, rx: float, rz: float) -> void:
	s.kind = Sculpt.LEATHER
	s.loft([Vector3(0, y - 0.024, 0), Vector3(0, y - 0.018, 0), Vector3(0, y + 0.018, 0), Vector3(0, y + 0.024, 0)], [Vector2(rx - 0.006, rz - 0.006), Vector2(rx, rz), Vector2(rx, rz), Vector2(rx - 0.006, rz - 0.006)], c, 22)
	s.kind = Sculpt.METAL
	s.rbox(Vector3(0, y, rz + 0.004), Vector3(0.05, 0.044, 0.014), Color("#e2bd62"), Vector3.ZERO, 0.005)
	s.rbox(Vector3(0, y, rz + 0.01), Vector3(0.028, 0.022, 0.012), c.darkened(0.2), Vector3.ZERO, 0.003)
	s.kind = Sculpt.CLOTH


func _gear_beard(s: Sculpt) -> void:
	if _d.get("beard", false):
		s.kind = Sculpt.HAIR
		var c: Color = _c("hair", "#553322")
		for t2: int in 2:
			for i: int in 7:
				var x: float = (i - 3) / 3.0
				var a: Vector3 = Vector3(0.066 * x, 0.035 + 0.02 * absf(x) + 0.006 * t2, 0.085 - 0.045 * x * x + 0.006 * t2)
				s.lock(a, a + Vector3(0.012 * x, -0.03, 0.026), Vector3(0.05 * x, -0.055 - 0.05 * (1.0 - absf(x)) + 0.03 * t2, 0.1 - 0.05 * x * x), 0.024, 0.015, c, c.lightened(0.12), 7, 0.4, 7)


func _gear_cloth(d: ClothRig.Def) -> void:
	var trim: Color = _c("trim", "#d8b25a")
	var top: Color = _c("top", "#888888")
	var w: float = float(_d.get("wide", 1.0))
	d.s.kind = Sculpt.CLOTH
	match String(_d.get("outfit", "")):
		"knight", "guard": _plates(d, trim, 0.98)
		"king":
			_plates(d, trim, 1.05)
			_cloth(d, [[0.08, 0.17, 0.145], [-0.1, 0.22, 0.2], [-0.6, 0.32, 0.3]], _c("metal", "#2b2230").lightened(0.08), 0.8, 12, 0.05, trim, 9, 4, Vector2(0.16, 0.04))
		"coat": _cloth(d, [[0.07, 0.172, 0.15], [-0.1, 0.212, 0.2], [-0.5, 0.272, 0.262]], top, 0.87, 11, 0.05, trim, 9, 4, Vector2(0.18, 0.05))
		"noble":
			if _d.get("male", false): _cloth(d, [[0.07, 0.17, 0.148], [-0.1, 0.21, 0.198], [-0.42, 0.26, 0.25]], top, 0.85, 11, 0.05, trim, 9, 4, Vector2(0.18, 0.05))
		"messenger": _cloth(d, [[0.07, 0.17, 0.148], [-0.05, 0.202, 0.19], [-0.3, 0.245, 0.236]], top, 0.88, 11, 0.045, trim, 9, 3, Vector2(0.24, 0.08))
		"fighter": _cloth(d, [[0.05, 0.172 * w, 0.142 * w], [-0.06, 0.198 * w, 0.17 * w], [-0.24, 0.225 * w, 0.195 * w]], trim.darkened(0.1), 1.0, 13, 0.1, null, 10, 3, Vector2(0.26, 0.1))
		"hunter":
			if _d.get("male", false): _cloth(d, [[0.06, 0.17, 0.148], [-0.05, 0.2, 0.186], [-0.24, 0.235, 0.224]], top.darkened(0.15), 0.9, 11, 0.045, trim, 9, 3, Vector2(0.24, 0.09))


# ---- 四肢 ----
## 布袖、褲管：沿著長度有細微皺褶，關節附近較明顯
func _tube(s: Sculpt, a: Vector3, b: Vector3, r0: float, r1: float, c: Color, wrinkle: float = 0.035) -> void:
	var path: Array = []
	var rad: Array = []
	for i: int in 10:
		var t: float = i / 9.0
		path.append(a.lerp(b, t))
		var w: float = 1.0 + wrinkle * sin(t * 21.0 + a.x * 30.0) * (0.35 + absf(t - 0.5) * 1.6)
		rad.append(Vector2(lerpf(r0, r1, t) * w, lerpf(r0, r1, t) * (1.0 + wrinkle * sin(t * 17.0 + 1.3))))
	s.loft(path, rad, c, 16)


func _leg(s: Sculpt) -> void:
	var c: Color = _c("bottom", "#444444")
	s.kind = Sculpt.CLOTH
	_tube(s, Vector3(0, 0.05, 0), Vector3(0, -0.31, 0), 0.1, 0.066, c, 0.025)
	if _d.get("armor", false):
		s.kind = Sculpt.METAL
		s.ball(Vector3(0, -0.27, 0.03), Vector3(0.078, 0.074, 0.066), _c("metal", "#a9b4c6"), Vector3.ZERO, 1.0, 16)
		s.loft([Vector3(0, -0.02, 0.01), Vector3(0, -0.04, 0.01), Vector3(0, -0.14, 0.014), Vector3(0, -0.21, 0.014)], [0.1, 0.106, 0.1, 0.086], _c("metal", "#a9b4c6"), 16)


func _shin(s: Sculpt) -> void:
	var boot: Color = _c("boot", "#4a3226")
	var armor: bool = _d.get("armor", false)
	s.kind = Sculpt.CLOTH
	s.loft([Vector3(0, 0.02, 0), Vector3(0, -0.1, -0.006)], [0.07, 0.064], _c("bottom", "#444444"), 16)
	s.kind = Sculpt.METAL if armor else Sculpt.LEATHER
	# 靴筒到腳背是一條連續的曲線，腳踝有皺褶
	s.loft([Vector3(0, -0.03, -0.003), Vector3(0, -0.09, -0.006), Vector3(0, -0.15, -0.006), Vector3(0, -0.19, -0.004), Vector3(0, -0.215, 0.0), Vector3(0, -0.24, 0.006), Vector3(0, -0.268, 0.02)],
		[0.079, 0.077, 0.068, 0.064, 0.067, 0.063, 0.06], boot, 16)
	s.loft([Vector3(0, -0.012, -0.003), Vector3(0, -0.028, -0.003), Vector3(0, -0.052, -0.003)], [0.082, 0.088, 0.081], boot.lightened(0.16), 16)
	s.ball(Vector3(0, -0.266, 0.04), Vector3(0.066, 0.05, 0.115), boot, Vector3(4, 0, 0), 0.85, 18)
	s.ball(Vector3(0, -0.303, 0.04), Vector3(0.07, 0.015, 0.121), boot.darkened(0.45), Vector3.ZERO, 0.8, 18)
	if armor:
		s.loft([Vector3(0, -0.05, 0.012), Vector3(0, -0.13, 0.014), Vector3(0, -0.22, 0.012)], [0.081, 0.079, 0.066], _c("metal", "#a9b4c6"), 16)
	else:
		s.loft([Vector3(0, -0.2, 0.0), Vector3(0, -0.216, 0.0)], [0.07, 0.07], boot.darkened(0.25), 16)
		s.kind = Sculpt.METAL
		s.ball(Vector3(0.069, -0.208, 0.012), Vector3(0.008, 0.013, 0.014), Color("#d8b25a"), Vector3.ZERO, 0.6, 10)


func _arm(s: Sculpt, side: float) -> void:
	var c: Color = _c("sleeve", _d.get("top", "#888888"))
	var w: float = 1.0 + (float(_d.get("wide", 1.0)) - 1.0) * 1.2
	var o: String = _d.get("outfit", "")
	var puff: float = 1.18 if o in ["smith", "dress", "noble", "baker"] else 1.0
	s.kind = Sculpt.CLOTH
	s.ball(Vector3(-0.012 * side, -0.004, 0), Vector3(0.07, 0.074, 0.07) * w * Vector3(puff, 1, puff), c, Vector3(0, 0, -24 * side), 1.0, 20)
	_tube(s, Vector3(0, 0.0, 0), Vector3(0, -0.215, 0), 0.066 * w * puff, 0.053 * w, c, 0.03)
	match o:
		"smith":
			s.loft([Vector3(0, -0.165, 0), Vector3(0, -0.18, 0), Vector3(0, -0.205, 0), Vector3(0, -0.222, 0)], [0.062, 0.071, 0.071, 0.06], c.lightened(0.1), 16)
		"knight", "guard", "king":
			s.kind = Sculpt.METAL
			for i: int in 3:
				s.ball(Vector3(0.026 * side, 0.032 - i * 0.05, 0), Vector3(0.112 - i * 0.012, 0.058, 0.112 - i * 0.012), _c("metal", "#a9b4c6").darkened(i * 0.07), Vector3(0, 0, -16 * side), 1.0, 20)
			s.loft([Vector3(-0.06 * side, 0.075, 0.075), Vector3(0.03 * side, 0.1, 0.0), Vector3(-0.06 * side, 0.075, -0.075)], [0.012, 0.014, 0.012], _c("trim", "#d8b25a"), 8)
			if _d.has("spikes"):
				s.spike(Vector3(0.09 * side, 0.06, 0), Vector3(0.22 * side, 0.2, 0), 0.04, _c("metal", "#a9b4c6"))
		"fighter":
			s.kind = Sculpt.HAIR
			s.ball(Vector3(0.02 * side, 0.03, 0), Vector3(0.115, 0.08, 0.115), _c("trim", "#7a6248"))
			for i: int in 16:      # 毛皮護肩
				var a: float = i * 2.4
				var r: float = 0.4 + 0.6 * i / 16.0
				var b: Vector3 = Vector3(0.02 * side + 0.1 * r * cos(a), 0.09 - 0.06 * r, 0.1 * r * sin(a))
				s.lock(b, b + Vector3(0.05 * r * cos(a), -0.005, 0.05 * r * sin(a)), b + Vector3(0.055 * r * cos(a), -0.075, 0.055 * r * sin(a)), 0.036, 0.022, _c("trim", "#7a6248").lightened(0.05 * (i % 3)), _c("trim", "#7a6248").lightened(0.25), 7, 0.3, 6)


func _fore(s: Sculpt, side: float) -> void:
	var skin: Color = _c("skin", "#f6cfae")
	var c: Color = _c("sleeve", _d.get("top", "#888888"))
	var w: float = 1.0 + (float(_d.get("wide", 1.0)) - 1.0) * 1.2
	var o: String = _d.get("outfit", "")
	var bare: bool = o in ["smith", "fighter", "baker"]
	if bare:
		s.kind = Sculpt.SKIN
		s.loft([Vector3(0, 0.025, 0), Vector3(0, -0.05, 0.002), Vector3(0, -0.12, 0), Vector3(0, -0.2, 0.003)], [0.052 * w, 0.054 * w, 0.046 * w, 0.037 * w], skin, 16)
	else:
		s.kind = Sculpt.CLOTH
		s.ball(Vector3.ZERO, Vector3(0.056, 0.05, 0.056) * w, c)
		_tube(s, Vector3(0, 0.01, 0), Vector3(0, -0.2, 0.003), 0.056 * w, 0.042 * w, c)
	var glove: Color = _c("glove", _d.get("skin", "#f6cfae"))
	s.kind = (Sculpt.METAL if _d.get("armor", false) else Sculpt.LEATHER) if _d.has("glove") else Sculpt.SKIN
	s.loft([Vector3(0, -0.185, 0.002), Vector3(0, -0.21, 0.003), Vector3(0, -0.235, 0.006), Vector3(0, -0.262, 0.012), Vector3(0, -0.28, 0.02)], [Vector2(0.034, 0.034) * w, Vector2(0.034, 0.041) * w, Vector2(0.036, 0.047) * w, Vector2(0.032, 0.042) * w, Vector2(0.018, 0.026) * w], glove, 14)
	s.lock(Vector3(-0.022 * side, -0.205, 0.02), Vector3(-0.055 * side, -0.215, 0.045), Vector3(-0.036 * side, -0.258, 0.05), 0.017 * w, 0.016 * w, glove, null, 8, 0.85)
	if _d.has("glove"):
		s.loft([Vector3(0, -0.11, 0), Vector3(0, -0.125, 0), Vector3(0, -0.15, 0), Vector3(0, -0.2, 0)], [0.058 * w, 0.066 * w, 0.06 * w, 0.045 * w], glove, 16)
		s.loft([Vector3(0, -0.108, 0), Vector3(0, -0.12, 0), Vector3(0, -0.134, 0)], [0.062 * w, 0.069 * w, 0.063 * w], glove.lightened(0.2), 16)
	match o:
		"knight", "guard", "king":
			s.kind = Sculpt.METAL
			s.loft([Vector3(0, 0.0, 0), Vector3(0, -0.04, 0), Vector3(0, -0.17, 0)], [0.062, 0.068, 0.054], _c("metal", "#a9b4c6"), 16)
			s.ball(Vector3(0, 0.0, -0.012), Vector3(0.07, 0.056, 0.066), _c("metal", "#a9b4c6").lightened(0.08))
			s.loft([Vector3(0, -0.145, 0), Vector3(0, -0.163, 0), Vector3(0, -0.18, 0)], [0.06, 0.069, 0.064], _c("trim", "#d8b25a"), 16)
		"robe", "coat", "noble":
			s.kind = Sculpt.CLOTH
			var rows: Array = []
			var n: int = 24
			for i: int in 8:      # 寬袖口，有垂褶，內外兩層
				var q: float = i / 4.0 if i < 5 else (7 - i) / 4.0 + 0.25
				var row: PackedVector3Array = PackedVector3Array()
				for k: int in n:
					var a: float = TAU * k / n
					var r: float = lerpf(0.057, 0.098, q * q) * (1.0 + 0.07 * q * sin(a * 6.0)) - (0.006 if i > 4 else 0.0)
					row.append(Vector3(cos(a) * r, -0.02 - 0.17 * q - 0.03 * q * maxf(0.0, -sin(a)), sin(a) * r))
				rows.append(row)
			s.grid(rows, [c, c, c, c, _c("trim", "#d8b25a"), c.darkened(0.35)])
		"fighter":
			s.kind = Sculpt.LEATHER
			s.loft([Vector3(0, -0.05, 0), Vector3(0, -0.065, 0), Vector3(0, -0.17, 0), Vector3(0, -0.18, 0)], [0.06 * w, 0.063 * w, 0.053 * w, 0.048 * w], _c("trim", "#7a6248").darkened(0.35), 16)
			for i: int in 3:
				s.loft([Vector3(0, -0.075 - i * 0.035, 0), Vector3(0, -0.085 - i * 0.035, 0)], [0.066 * w - i * 0.003, 0.066 * w - i * 0.003], _c("trim", "#7a6248"), 16)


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
	s.kind = Sculpt.SKIN
	s.loft([Vector3(0, 0.33, 0), Vector3(0, 0.42, 0), Vector3(0, 0.46, 0), Vector3(0, 0.53, 0.005)], [0.085, 0.05, 0.04, 0.04], skin, 16)
	s.kind = Sculpt.CLOTH
	s.loft([Vector3(0, 0.1, 0), Vector3(0, 0.135, 0), Vector3(0, 0.17, 0), Vector3(0, 0.24, 0.004), Vector3(0, 0.3, 0.008), Vector3(0, 0.35, 0.003), Vector3(0, 0.39, 0), Vector3(0, 0.418, 0), Vector3(0, 0.435, 0)],
		[Vector2(waist * w, 0.112 * w), Vector2(waist * 1.05 * w, 0.118 * w), Vector2(waist * 1.0 * w, 0.112 * w), Vector2(lerpf(waist, chest, 0.6) * w, 0.125 * w), Vector2(chest * w, 0.134 * w), Vector2(chest * 1.02 * w, 0.128 * w), Vector2(0.135 * w, 0.1 * w), Vector2(0.085, 0.074), Vector2(0.052, 0.05)], top, 24)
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
			_apron(s, Color("#fbf6ea"), Color("#e9dcc4"), 0.3, true)
		"kid":
			_belt(s, 0.1, trim)
			for x: float in [-0.075, 0.075]:
				s.loft([Vector3(x, 0.12, 0.118), Vector3(x, 0.28, 0.14), Vector3(x, 0.41, 0.07)], [Vector2(0.018, 0.012), Vector2(0.018, 0.012), Vector2(0.018, 0.012)], trim, 8)
		"king": _king(s, trim)
		"wraith": _wraith(s, top, trim)


func _belt(s: Sculpt, y: float, c: Color, w: float = 1.0) -> void:
	s.kind = Sculpt.LEATHER
	s.loft([Vector3(0, y - 0.028, 0), Vector3(0, y - 0.02, 0), Vector3(0, y + 0.02, 0), Vector3(0, y + 0.028, 0)], [Vector2(0.152 * w, 0.127 * w), Vector2(0.16 * w, 0.135 * w), Vector2(0.157 * w, 0.133 * w), Vector2(0.149 * w, 0.125 * w)], c, 24)
	s.kind = Sculpt.METAL
	var ring: Array = []
	var rr: Array = []
	for i: int in 13:
		var a: float = TAU * i / 12.0
		ring.append(Vector3(0.032 * signf(cos(a)) * pow(absf(cos(a)), 0.6), y + 0.027 * signf(sin(a)) * pow(absf(sin(a)), 0.6), 0.14 * w))
		rr.append(0.007)
	s.loft(ring, rr, Color("#e2bd62"), 8, false, false)
	s.loft([Vector3(-0.002, y, 0.142 * w), Vector3(0.03, y, 0.144 * w)], [0.005, 0.005], Color("#e2bd62"), 6)
	s.kind = Sculpt.CLOTH


## 沿著胸口曲面的斜背帶
func _strap(s: Sculpt, a: Vector2, b: Vector2, r: float, c: Color, out: float = 0.0, w: float = 1.0) -> void:
	var path: Array = []
	var rad: Array = []
	for i: int in 11:
		var p: Vector2 = a.lerp(b, i / 10.0)
		var deep: float = lerpf(0.115, 0.14, sin(clampf(p.y / 0.42, 0.0, 1.0) * PI)) * w
		path.append(Vector3(p.x, p.y, deep * sqrt(maxf(0.05, 1.0 - pow(p.x / (0.19 * w), 2.0))) + 0.006 + out))
		rad.append(Vector2(r, 0.011))
	s.kind = Sculpt.LEATHER
	s.loft(path, rad, c, 8)
	s.kind = Sculpt.CLOTH


## 圍裙。上半身固定，腰以下交給布料物理；part 為 true 時只畫上半
func _apron(s: Sculpt, c: Color, edge: Color, len_: float, upper: bool) -> void:
	for k: int in 2:     # 外圈是鑲邊，內圈是圍裙本體
		var g: float = 0.0 if k == 0 else 0.011
		var rows: Array = []
		var n: int = 9
		for i: int in n:
			var q: float = i / (n - 1.0)
			var y: float = lerpf(0.36 - g, 0.075, q) if upper else lerpf(0.1, -len_ + g, q)
			var hw: float = lerpf(0.082, 0.128, smoothstep(0.24, 0.12, y)) + maxf(0.0, 0.1 - y) * 0.16 - g
			if not upper:
				hw -= 0.05 * smoothstep(0.75, 1.0, q) * smoothstep(0.75, 1.0, q)      # 下角收圓
			var z: float = 0.148 + 0.012 * sin(clampf(y / 0.4, 0, 1) * PI) + maxf(0.0, 0.1 - y) * 0.34 + 0.004 * k
			var row: PackedVector3Array = PackedVector3Array()
			for j: int in 13:
				var u: float = j / 6.0 - 1.0
				var x: float = u * hw
				var fold: float = 0.006 * sin(u * 8.0 + 0.6) * clampf(0.1 - y, 0.0, 0.3) / 0.3
				row.append(Vector3(x, y, z - x * x * 2.3 + fold))
			rows.append(row)
		for i: int in n:      # 加厚背面，描邊才完整
			var b: PackedVector3Array = PackedVector3Array()
			for v: Vector3 in rows[n - 1 - i]:
				b.append(v - Vector3(0, 0, 0.009))
			rows.append(b)
		s.grid(rows, [edge if k == 0 else c], false)
	if not upper:
		return
	for x: float in [-1.0, 1.0]:
		s.loft([Vector3(0.07 * x, 0.35, 0.148), Vector3(0.078 * x, 0.385, 0.115), Vector3(0.076 * x, 0.42, 0.045), Vector3(0.06 * x, 0.425, -0.03), Vector3(0.05 * x, 0.39, -0.1)], [Vector2(0.015, 0.008), Vector2(0.015, 0.009), Vector2(0.015, 0.009), Vector2(0.015, 0.009), Vector2(0.015, 0.009)], edge, 8)


func _smith(s: Sculpt, top: Color, trim: Color) -> void:
	# 皮圍裙、領巾、工具腰帶
	s.kind = Sculpt.LEATHER
	_apron(s, _c("apron", "#8a5230"), Color("#5c3420"), 0.24, true)
	_belt(s, 0.1, Color("#4a2c1c"))
	s.kind = Sculpt.LEATHER
	s.ball(Vector3(-0.168, 0.03, 0.05), Vector3(0.036, 0.055, 0.045), Color("#6b3f24"), Vector3.ZERO, 0.65, 16)
	s.ball(Vector3(-0.173, 0.062, 0.05), Vector3(0.039, 0.026, 0.048), Color("#8a5632"), Vector3.ZERO, 0.65, 16)
	s.loft([Vector3(0.172, 0.12, 0.02), Vector3(0.2, -0.12, 0.03)], [0.012, 0.015], Color("#b0825a"), 10)
	s.kind = Sculpt.METAL
	s.ball(Vector3(-0.21, 0.052, 0.05), Vector3(0.006, 0.01, 0.01), Color("#e2bd62"), Vector3.ZERO, 1.0, 8)
	s.ball(Vector3(0.172, 0.13, 0.02), Vector3(0.024, 0.026, 0.06), Color("#8f98a8"), Vector3.ZERO, 0.55, 14)
	s.kind = Sculpt.CLOTH
	for i: int in 3:      # 領巾：三圈鬆鬆的皺褶
		s.loft(_ring(0.098 - i * 0.012, 0.09 - i * 0.01, 0.395 + i * 0.021, 0.012 * (1 - i), 20), _same(0.0175, 21), trim.darkened(0.05 * (i % 2)), 8, false, false)
	s.ball(Vector3(0, 0.388, 0.103), Vector3(0.026, 0.021, 0.019), trim)
	s.loft([Vector3(-0.05, 0.42, 0.05), Vector3(0, 0.375, 0.112)], [0.01, 0.01], top.lightened(0.3), 8)


func _ring(rx: float, rz: float, y: float, dip: float, n: int) -> Array:
	var p: Array = []
	for i: int in n + 1:
		var a: float = TAU * i / n
		p.append(Vector3(cos(a) * rx, y - dip * sin(a), sin(a) * rz))
	return p


func _same(v: Variant, n: int) -> Array:
	var r: Array = []
	r.resize(n)
	r.fill(v)
	return r


func _dress(s: Sculpt, _top: Color, _bottom: Color, trim: Color) -> void:
	_apron(s, Color("#efe3d0"), Color("#d9c6a8"), 0.3, true)
	_belt(s, 0.12, trim)
	s.skirt([[0.445, 0.075, 0.07], [0.42, 0.13, 0.105], [0.385, 0.2, 0.145], [0.33, 0.242, 0.17], [0.27, 0.25, 0.182]], _c("shawl", "#b98a9c"), 0.9, 15, 0.035, 44, Color("#e8cbd2"))
	s.kind = Sculpt.METAL
	s.ball(Vector3(0, 0.36, 0.16), Vector3(0.022, 0.022, 0.012), Color("#e2bd62"))


func _knight(s: Sculpt, trim: Color, w: float) -> void:
	var m: Color = _c("metal", "#a9b4c6")
	s.kind = Sculpt.METAL
	s.loft([Vector3(0, 0.12, 0.004), Vector3(0, 0.2, 0.006), Vector3(0, 0.3, 0.014), Vector3(0, 0.38, 0.004), Vector3(0, 0.425, 0)],
		[Vector2(0.155 * w, 0.126 * w), Vector2(0.168 * w, 0.135 * w), Vector2(0.198 * w, 0.156 * w), Vector2(0.18 * w, 0.128 * w), Vector2(0.1, 0.09)], [m.darkened(0.1), m, m.lightened(0.08), m, m], 20)
	s.loft([Vector3(0, 0.41, 0), Vector3(0, 0.47, 0.004)], [Vector2(0.1, 0.094), Vector2(0.086, 0.084)], trim, 16, false, false)
	s.lock(Vector3(0, 0.4, 0.13), Vector3(0, 0.3, 0.185), Vector3(0, 0.15, 0.15), 0.014, 0.01, trim)
	_belt(s, 0.1, Color("#4a3326"), 1.02 * w)


func _hunter(s: Sculpt, trim: Color) -> void:
	_belt(s, 0.1, Color("#4a3020"))
	s.kind = Sculpt.HAIR
	# 毛領、斜背帶、箭袋
	for i: int in 34:      # 兩層蓬鬆的毛領
		var a: float = TAU * i / 17.0 + (0.18 if i >= 17 else 0.0)
		var d: Vector3 = Vector3(cos(a), 0, sin(a))
		var o: float = 0.0 if i < 17 else 0.028
		s.lock(Vector3(0, 0.43 + o, 0) + d * 0.055, Vector3(0, 0.46 + o, 0) + d * (0.13 - o), Vector3(0, 0.375 + o + 0.012 * sin(i * 2.7), 0) + d * Vector3(0.185 - o, 0, 0.155 - o), 0.034, 0.024, Color("#d2bb94").lightened(0.06 * (i % 3)), Color("#f2e8d2"), 7, 0.35, 6)
	s.kind = Sculpt.CLOTH
	_strap(s, Vector2(-0.12, 0.4), Vector2(0.13, 0.12), 0.022, Color("#5a3823"))
	s.kind = Sculpt.LEATHER
	s.loft([Vector3(0.082, 0.075, -0.15), Vector3(0.075, 0.09, -0.151), Vector3(-0.1, 0.44, -0.19)], [0.035, 0.052, 0.06], Color("#7a4b2c"), 16)
	s.loft([Vector3(-0.09, 0.42, -0.188), Vector3(-0.103, 0.45, -0.19)], [0.066, 0.066], trim, 12)
	for i: int in 4:
		var o: Vector3 = Vector3(0.026 * cos(i * 1.6), 0, 0.026 * sin(i * 1.6))
		s.loft([Vector3(-0.1, 0.44, -0.19) + o, Vector3(-0.145, 0.54, -0.2) + o], [0.006, 0.006], Color("#d9c49a"), 5)
		s.ball(Vector3(-0.142, 0.535, -0.2) + o, Vector3(0.018, 0.036, 0.006), [Color("#e2593c"), Color("#f2efe4")][i % 2], Vector3(0, i * 60, 26))


func _coat(s: Sculpt, top: Color, trim: Color) -> void:
	s.loft([Vector3(0, 0.13, 0.03), Vector3(0, 0.3, 0.05), Vector3(0, 0.42, 0.02)], [Vector2(0.1, 0.1), Vector2(0.1, 0.112), Vector2(0.06, 0.06)], Color("#f0e8d6"), 14)
	s.skirt([[0.437, 0.072, 0.07], [0.415, 0.13, 0.1], [0.375, 0.19, 0.138], [0.31, 0.196, 0.156], [0.22, 0.18, 0.155], [0.14, 0.166, 0.143], [0.06, 0.182, 0.158]], top, 0.87, 0, 0.0, 40)
	for x: float in [-1.0, 1.0]:
		s.lock(Vector3(0.05 * x, 0.45, 0.055), Vector3(0.1 * x, 0.37, 0.16), Vector3(0.055 * x, 0.25, 0.165), 0.035, 0.012, top.lightened(0.14))
	s.ball(Vector3(0, 0.405, 0.088), Vector3(0.03, 0.022, 0.02), trim)
	s.lock(Vector3(0, 0.395, 0.09), Vector3(0.01, 0.33, 0.165), Vector3(0, 0.25, 0.165), 0.024, 0.01, trim)
	_strap(s, Vector2(0.12, 0.4), Vector2(-0.16, 0.06), 0.017, Color("#6b4428"), 0.03)
	s.ball(Vector3(-0.215, -0.03, 0.05), Vector3(0.05, 0.085, 0.1), Color("#8a5a34"), Vector3.ZERO, 0.45)
	s.ball(Vector3(-0.225, 0.015, 0.05), Vector3(0.05, 0.045, 0.105), Color("#a5713f"), Vector3.ZERO, 0.45)
	s.crystal(Vector3(-0.2, 0.05, 0.09), Vector3(-0.2, 1, 0.3), 0.09, 0.022, Color("#6fb6d8"), Color("#d8f2ff"))


func _noble(s: Sculpt, top: Color, trim: Color) -> void:
	s.loft([Vector3(0, 0.13, 0), Vector3(0, 0.16, 0)], [Vector2(0.137, 0.122), Vector2(0.137, 0.122)], trim, 18)
	s.skirt([[0.445, 0.075, 0.07], [0.42, 0.13, 0.105], [0.38, 0.2, 0.148], [0.335, 0.225, 0.168], [0.3, 0.228, 0.174]], Color("#f4ecf4"), 1.0, 16, 0.05, 48, trim)
	s.ball(Vector3(0, 0.37, 0.145), Vector3(0.024, 0.028, 0.014), Color("#7fd0ef"))


func _robe(s: Sculpt, top: Color, trim: Color) -> void:
	s.skirt([[0.437, 0.075, 0.07], [0.41, 0.135, 0.105], [0.36, 0.183, 0.14], [0.28, 0.178, 0.148], [0.2, 0.158, 0.136], [0.14, 0.152, 0.13], [0.08, 0.165, 0.142]], top, 1.0, 0, 0.0, 40)
	for i: int in 3:      # 腰帶的皺褶
		s.loft(_ring(0.163, 0.142, 0.105 + i * 0.02, 0.004, 24), _same(0.0125, 25), _c("sash", "#5f7fb8").lightened(0.06 * (i % 2)), 8, false, false)
	s.ball(Vector3(0.05, 0.12, 0.148), Vector3(0.03, 0.026, 0.02), _c("sash", "#5f7fb8"))
	for x: float in [-1.0, 1.0]:      # 垂在胸前的聖帶
		var path: Array = []
		for i: int in 8:
			var y: float = lerpf(0.43, 0.13, i / 7.0)
			path.append(Vector3((0.075 if y < 0.4 else 0.085) * x, y, 0.158 * sin(clampf((0.47 - y) * 9.0, 0.0, 1.0) * PI / 2.0) - 0.022 * smoothstep(0.25, 0.13, y)))
		s.loft(path, _same(Vector2(0.026, 0.007), 8), _c("sash", "#5f7fb8"), 8)
	s.kind = Sculpt.METAL
	s.ball(Vector3(0, 0.33, 0.158), Vector3(0.03, 0.03, 0.012), trim)
	s.glow().ball(Vector3(0, 0.33, 0.168), Vector3(0.015, 0.015, 0.01), Color("#bfe8ff"))


func _fighter(s: Sculpt, trim: Color, w: float) -> void:
	_strap(s, Vector2(-0.13 * w, 0.4), Vector2(0.15 * w, 0.12), 0.034, Color("#4a2f20"), 0.0, w)
	s.ball(Vector3(0.0, 0.27, 0.15 * w), Vector3(0.036, 0.036, 0.014), Color("#c9a24e"))
	_belt(s, 0.09, Color("#3b2519"), 1.03 * w)


func _messenger(s: Sculpt, top: Color, trim: Color) -> void:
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
	s.glow().ball(Vector3(0, 0.3, 0.19), Vector3(0.035, 0.045, 0.014), Color("#c050ff"))


func _wraith(s: Sculpt, top: Color, trim: Color) -> void:
	# 沒有腳的漂浮長袍，下襬破碎
	s.skirt([[0.44, 0.09, 0.09], [0.4, 0.15, 0.13], [0.35, 0.19, 0.16], [0.2, 0.155, 0.145], [0.1, 0.16, 0.15]], top, 1.0, 7, 0.05, 34)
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


# ---- 會飄動的布 ----
## 腰以下的裙襬。prof 每列 [高度, 左右半徑, 前後半徑]；arc 小於 1 時前面開口
func _cloth(d: ClothRig.Def, prof: Array, c: Color, arc: float, folds: int, depth: float, hem: Variant, cols: int, links: int, hold: Vector2, weight: float = 1.0) -> int:
	var at: Callable = func(y: float) -> Vector2:
		for i: int in prof.size() - 1:
			if y >= float(prof[i + 1][0]) or i == prof.size() - 2:
				var t: float = clampf((float(prof[i][0]) - y) / (float(prof[i][0]) - float(prof[i + 1][0])), 0.0, 1.0)
				t = t if i > 0 else sin(t * PI / 2.0)      # 腰際先圓圓地鼓起，再往下垂
				return Vector2(lerpf(prof[i][1], prof[i + 1][1], t), lerpf(prof[i][2], prof[i + 1][2], t))
		return Vector2.ZERO
	var y0: float = prof[0][0]
	var y1: float = prof[-1][0]
	var chains: Array = []
	for k: int in cols:
		var a: float = TAU * k / cols if arc >= 1.0 else -PI / 2.0 + (float(k) / (cols - 1) - 0.5) * TAU * arc
		var p: PackedVector3Array = PackedVector3Array()
		for i: int in links + 1:
			var y: float = lerpf(y0, y1, float(i) / links)
			var r: Vector2 = at.call(y)
			p.append(Vector3(cos(a) * r.x, y, sin(a) * r.y))
		chains.append(p)
	var last: Vector2 = at.call(y1)
	var ratio: float = last.x / last.y
	var g: int = d.group(chains, arc >= 1.0, hold, weight, func(v: Vector3) -> float:
		var a: float = atan2(v.z * ratio, v.x)
		if arc >= 1.0:
			return a / TAU * cols
		return (wrapf(a + PI / 2.0, -PI, PI) / (TAU * arc) + 0.5) * (cols - 1))
	var fine: Array = []
	for i: int in 11:
		var y: float = lerpf(y0, y1, i / 10.0)
		var r: Vector2 = at.call(y)
		fine.append([y, r.x, r.y])
	d.bind(g, func() -> void: d.s.skirt(fine, c, arc, folds, depth, 60 if folds > 0 else 40, hem))
	return g


func _garment(d: ClothRig.Def) -> void:
	var s: Sculpt = d.s
	var top: Color = _c("top", "#888888")
	var bottom: Color = _c("bottom", "#444444")
	var trim: Color = _c("trim", "#d8b25a")
	var w: float = float(_d.get("wide", 1.0))
	s.kind = Sculpt.CLOTH
	match String(_d.get("outfit", "")):
		"smith":
			var g: int = _cloth(d, [[0.115, 0.148, 0.128], [-0.02, 0.198, 0.172], [-0.17, 0.24, 0.212]], _c("skirt", "#7c4a3a"), 1.0, 13, 0.075, null, 10, 3, Vector2(0.24, 0.1))
			s.kind = Sculpt.LEATHER
			d.bind(g, func() -> void:
				_apron(s, _c("apron", "#8a5230"), Color("#5c3420"), 0.24, false)
				s.ball(Vector3(0.0, -0.05, 0.2), Vector3(0.048, 0.04, 0.012), Color("#6f4024"), Vector3(-16, 0, 0), 0.5, 16))
			s.kind = Sculpt.CLOTH
			for x: float in [-1.0, 1.0]:      # 領巾尾端
				d.lock(Vector3(0.008 * x, 0.385, 0.112), Vector3(0.035 * x, 0.36, 0.19), Vector3(0.05 * x, 0.262, 0.186), 0.027, 0.008, trim, trim.lightened(0.08), 3, Vector2(0.2, 0.08))
		"dress":
			var g: int = _cloth(d, [[0.13, 0.135, 0.12], [-0.04, 0.205, 0.185], [-0.28, 0.265, 0.24], [-0.5, 0.3, 0.27]], bottom, 1.0, 14, 0.07, trim, 10, 4, Vector2(0.2, 0.05))
			d.bind(g, func() -> void: _apron(s, Color("#efe3d0"), Color("#d9c6a8"), 0.3, false))
		"baker":
			var g: int = _cloth(d, [[0.12, 0.14, 0.125], [-0.06, 0.21, 0.185], [-0.34, 0.27, 0.24]], bottom, 1.0, 13, 0.07, null, 10, 3, Vector2(0.2, 0.06))
			d.bind(g, func() -> void: _apron(s, Color("#fbf6ea"), Color("#e9dcc4"), 0.3, false))
		"knight", "guard": _plates(d, trim, w)
		"king":
			_plates(d, trim, 1.12)
			_cloth(d, [[0.1, 0.18, 0.155], [-0.1, 0.24, 0.22], [-0.48, 0.32, 0.3]], _c("metal", "#2b2230").lightened(0.08), 0.8, 12, 0.05, trim, 9, 4, Vector2(0.16, 0.04))
		"hunter":
			_cloth(d, [[0.115, 0.152, 0.13], [-0.03, 0.192, 0.17], [-0.15, 0.22, 0.198]], top.darkened(0.15), 0.86, 11, 0.045, trim, 9, 3, Vector2(0.24, 0.09))
		"coat":
			_cloth(d, [[0.085, 0.178, 0.154], [-0.1, 0.215, 0.19], [-0.38, 0.262, 0.236]], top, 0.87, 11, 0.05, trim, 9, 4, Vector2(0.18, 0.05))
		"noble":
			_cloth(d, [[0.14, 0.135, 0.12], [-0.04, 0.225, 0.205], [-0.27, 0.29, 0.265], [-0.5, 0.33, 0.3]], bottom, 1.0, 17, 0.075, trim, 10, 4, Vector2(0.2, 0.05))
			_cloth(d, [[0.13, 0.145, 0.13], [-0.02, 0.24, 0.215], [-0.22, 0.315, 0.285]], top.lightened(0.12), 0.8, 13, 0.05, trim, 9, 3, Vector2(0.26, 0.1))
		"robe":
			var g: int = _cloth(d, [[0.1, 0.162, 0.14], [-0.1, 0.215, 0.195], [-0.52, 0.29, 0.27]], top, 1.0, 13, 0.07, trim, 10, 4, Vector2(0.18, 0.04))
			d.bind(g, func() -> void:
				for x: float in [-0.055, 0.055]:
					var path: Array = []
					for i: int in 9:
						var y: float = lerpf(0.1, -0.4, i / 8.0)
						path.append(Vector3(x * (1.0 + 0.5 * (0.1 - y)), y, 0.16 + (0.1 - y) * 0.225 + 0.004))
					s.loft(path, _same(Vector2(0.027, 0.007), 9), _c("sash", "#5f7fb8"), 8))
			for x: float in [0.035, 0.07]:
				d.lock(Vector3(x, 0.11, 0.155), Vector3(x + 0.02, 0.0, 0.2), Vector3(x + 0.015, -0.16, 0.225), 0.02, 0.007, _c("sash", "#5f7fb8").lightened(0.1), null, 4, Vector2(0.14, 0.04), 8, 0.9)
		"messenger":
			_cloth(d, [[0.115, 0.155, 0.135], [-0.02, 0.2, 0.175], [-0.2, 0.232, 0.206]], top, 0.88, 11, 0.045, trim, 9, 3, Vector2(0.24, 0.08))
		"fighter":
			_cloth(d, [[0.085, 0.162 * w, 0.137 * w], [-0.05, 0.2 * w, 0.17 * w], [-0.2, 0.225 * w, 0.195 * w]], trim.darkened(0.1), 1.0, 13, 0.1, null, 10, 3, Vector2(0.26, 0.1))
		"wraith":
			var g: int = _cloth(d, [[0.12, 0.158, 0.148], [-0.12, 0.215, 0.205], [-0.38, 0.262, 0.25]], top, 1.0, 9, 0.09, null, 10, 4, Vector2(0.1, 0.02), 0.45)
			d.bind(g, func() -> void:
				for i: int in 12:      # 破碎的下襬
					var a: float = TAU * i / 12.0
					var v: Vector3 = Vector3(cos(a), 0, sin(a))
					s.lock(Vector3(0, -0.3, 0) + v * 0.235, Vector3(0, -0.42, 0) + v * 0.27, Vector3(0, -0.56 - 0.06 * (i % 3), 0) + v * 0.23, 0.075, 0.02, top, top.darkened(0.3), 8, 0.2))


## 騎士的裙甲與布片
func _plates(d: ClothRig.Def, trim: Color, w: float) -> void:
	var s: Sculpt = d.s
	var m: Color = _c("metal", "#a9b4c6")
	s.kind = Sculpt.METAL
	for i: int in 6:
		var a: float = TAU * (i + 0.5) / 6.0
		if absf(a - PI / 2.0) < 0.1 or _d.has("cape") and sin(a) < -0.1:      # 前方是布片；背後有披風就不需要
			continue
		var o: Vector3 = Vector3(cos(a) * 0.158 * w, 0.075, sin(a) * 0.134 * w)
		var e: Vector3 = Vector3(cos(a) * 0.205 * w, -0.13, sin(a) * 0.18 * w)
		var yaw: float = rad_to_deg(atan2(cos(a), sin(a)))
		d.bind(d.group([PackedVector3Array([o, o.lerp(e, 0.5), e])], false, Vector2(0.35, 0.3), 1.6), func() -> void:
			for k: int in 3:      # 一片片相疊的甲片
				var q: float = 0.18 + k * 0.33
				s.ball(o.lerp(e, q), Vector3(0.082, 0.05, 0.017) * Vector3(w, 1, 1), m.darkened(0.05 * k), Vector3(-13, yaw, 0), 0.75, 16))
	s.kind = Sculpt.CLOTH
	var tab: Color = _c("cape", "#34509a")
	var p: PackedVector3Array = PackedVector3Array()
	for i: int in 5:
		var y: float = lerpf(0.09, -0.32, i / 4.0)
		p.append(Vector3(0, y, 0.15 * w + (0.1 - y) * 0.27))
	d.bind(d.group([p], false, Vector2(0.16, 0.05)), func() -> void:
		var rows: Array = []
		var cols: Array = []
		for i: int in 22:
			var q: float = (i if i < 11 else 21 - i) / 10.0
			var y: float = lerpf(0.09, -0.32, q)
			var row: PackedVector3Array = PackedVector3Array()
			for j: int in 9:
				var u: float = j / 4.0 - 1.0
				row.append(Vector3(u * (0.068 + 0.02 * q), y - 0.045 * (1.0 - absf(u)) * smoothstep(0.7, 1.0, q), 0.15 * w + (0.1 - y) * 0.27 - u * u * 0.008 + 0.005 * sin(u * 7.0) * q - (0.008 if i > 10 else 0.0)))
			rows.append(row)
			cols.append(trim if q > 0.88 else tab.darkened(0.25 if i > 10 else 0.0))
		s.grid(rows, cols, false))


func _cape(d: ClothRig.Def) -> void:
	var s: Sculpt = d.s
	var c: Color = _c("cape", "#334466")
	var trim: Color = _c("cape_trim", _d.get("trim", "#d8b25a"))
	var len_: float = float(_d.get("cape_len", 0.78))
	var w: float = float(_d.get("wide", 1.0))
	# 披在肩上，再沿著背垂下；u 是左右 -1 到 1，q 是上到下
	var surf: Callable = func(u: float, q: float) -> Vector3:
		var hw: float = lerpf(0.17 * w, 0.3 * w, pow(q, 0.7))
		return Vector3(sin(u * 1.25) / sin(1.25) * hw, 0.43 - 0.035 * u * u - q * len_, -0.1 * w - 0.05 * smoothstep(0.0, 0.25, q) - 0.05 * q + 0.1 * u * u * (1.0 - 0.45 * q))
	var chains: Array = []
	var cols: int = 7
	for k: int in cols:
		var p: PackedVector3Array = PackedVector3Array()
		for i: int in 6:
			p.append(surf.call(k / 3.0 - 1.0, i / 5.0))
		chains.append(p)
	var g: int = d.group(chains, false, Vector2(0.1, 0.012), 1.5, func(v: Vector3) -> float:
		var q: float = clampf((0.43 - v.y) / len_, 0.0, 1.0)
		var hw: float = lerpf(0.17 * w, 0.3 * w, pow(q, 0.7))
		return (asin(clampf(v.x / hw * sin(1.25), -1.0, 1.0)) / 1.25 + 1.0) * 3.0)
	s.kind = Sculpt.CLOTH
	d.bind(g, func() -> void:
		var rows: Array = []
		var cc: Array = []
		var n: int = 19
		for i: int in n * 2:
			var q: float = (i if i < n else n * 2 - 1 - i) / (n - 1.0)
			var row: PackedVector3Array = PackedVector3Array()
			for j: int in 29:
				var u: float = j / 14.0 - 1.0
				var v: Vector3 = surf.call(u, q)
				v.z += 0.016 * sin(u * 13.0 + 0.4) * smoothstep(0.02, 0.6, q) - (0.0 if i < n else -0.009)
				v.y -= 0.012 * sin(u * 13.0) * q
				row.append(v)
			rows.append(row)
			cc.append(trim if q > 0.95 else (c if i < n else c.darkened(0.35)))
		s.grid(rows, cc, false))
	s.kind = Sculpt.METAL
	for x: float in [-1.0, 1.0]:
		s.ball(Vector3(0.125 * x * w, 0.415, 0.085), Vector3(0.03, 0.03, 0.016), trim, Vector3(-20, 20 * x, 0))
	s.loft([Vector3(-0.125 * w, 0.41, 0.09), Vector3(-0.05, 0.385, 0.14 * w), Vector3(0.05, 0.385, 0.14 * w), Vector3(0.125 * w, 0.41, 0.09)], _same(0.008, 4), trim, 8)
	s.kind = Sculpt.CLOTH
	for x: float in [-1.0, 1.0]:      # 繞過肩膀的布
		s.loft([Vector3(0.125 * x * w, 0.41, 0.075), Vector3(0.155 * x * w, 0.435, 0.02), Vector3(0.165 * x * w, 0.42, -0.05), Vector3(0.15 * x * w, 0.38, -0.1 * w)], [Vector2(0.03, 0.012), Vector2(0.05, 0.014), Vector2(0.06, 0.014), Vector2(0.05, 0.012)], c, 10)


# ---- 頭 ----
const HC: Vector3 = Vector3(0, 0.235, 0.01)
const HR: Vector3 = Vector3(0.23, 0.228, 0.215)

func _taper(y: float) -> float:
	return 1.0 - 0.4 * pow(maxf(0.0, -y - 0.12), 1.5) - 0.03 * maxf(0.0, y)


## 臉部座標 (x, y) 對應到頭部表面的點
func _surf(p: Vector2, off: float) -> Vector3:
	var y: float = clampf(p.y / HR.y, -0.98, 0.98)
	var tp: float = _taper(y)
	var r2: float = 1.0 - y * y
	var x: float = p.x / (HR.x * tp)
	var z: float = sqrt(maxf(0.02, r2 - x * x)) * tp
	return HC + Vector3(p.x, p.y, z * HR.z + off + 0.004)


func _head(s: Sculpt) -> void:
	s.kind = Sculpt.SKIN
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
			s.patch(_surf, Vector2(0.132 * x, -0.1), Vector2(0.034, 0.016), skin.lerp(Color("#ff7f74"), 0.42), 0.0015)
	s.patch(_surf, Vector2(0.004, -0.088), Vector2(0.007, 0.005), skin.lerp(Color("#c4705a"), 0.6), 0.003)      # 鼻子只點一下
	for i: int in 7:      # 微笑的嘴角
		var u: float = i / 3.0 - 1.0
		s.patch(_surf, Vector2(u * 0.026, -0.134 + 0.009 * u * u * (-1.0 if _d.has("stern") else 1.0)), Vector2(0.0075, 0.0042), Color("#94433c"), 0.003)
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
	var h: float = 0.05 if male else 0.066
	var ew: float = 0.043 if male else 0.05
	var brow: Color = _c("hair", "#553322").darkened(0.2)
	var ink: Color = _c("hair", "#553322").darkened(0.62).lerp(Color("#2c1a1c"), 0.6)
	for x: float in [-1.0, 1.0]:
		var e: Vector2 = Vector2(0.092 * x, -0.034)
		var g: Vector2 = e + Vector2(-0.006 * x, -0.002)      # 瞳孔略靠中間，眼神才有焦點
		s.patch(_surf, e, Vector2(ew, h), Color("#fffaf6"), 0.002, 0.0, -h * 0.86, h * 0.8)
		s.patch(_surf, e + Vector2(0, h * 0.6), Vector2(ew * 0.96, h * 0.2), Color("#d9c8d6"), 0.003)      # 睫毛落在眼白上的影子
		s.patch(_surf, g, Vector2(ew * 0.72, h * 0.92), iris.darkened(0.5), 0.0045, 0.0, -h * 0.86, h * 0.8)
		s.patch(_surf, g + Vector2(0, -h * 0.14), Vector2(ew * 0.62, h * 0.7), iris, 0.006)
		s.patch(_surf, g + Vector2(0, -h * 0.46), Vector2(ew * 0.46, h * 0.32), iris.lightened(0.38), 0.0075)
		s.patch(_surf, g + Vector2(0, h * 0.02), Vector2(ew * 0.27, h * 0.38), iris.darkened(0.78), 0.0088)
		s.patch(_surf, g + Vector2(-0.012, h * 0.44), Vector2(0.0125, 0.0155), Color.WHITE, 0.0102)
		s.patch(_surf, g + Vector2(0.014, -h * 0.42), Vector2(0.0065, 0.0075), Color.WHITE, 0.0102)
		# 上睫毛：中間厚、往外側揚起
		s.patch(_surf, e + Vector2(0.0, h * 0.84), Vector2(ew * 1.08, 0.0125 if not male else 0.0095), ink, 0.0088, -0.1 * x)
		s.patch(_surf, e + Vector2(ew * 0.92 * x, h * 0.62), Vector2(0.02 if not male else 0.012, 0.0075), ink, 0.0088, (-0.95 if male else 0.75) * x)
		s.patch(_surf, e + Vector2(0, -h * 0.9), Vector2(ew * 0.42, 0.0032), ink.lightened(0.25), 0.004)
		s.patch(_surf, e + Vector2(0.004 * x, h + 0.036), Vector2(0.036, 0.0085 if male else 0.0055), brow, 0.004, (0.42 if _d.has("stern") else (0.14 if male else -0.12)) * x)


## 閉眼
func _lids(s: Sculpt) -> void:
	if _d.get("helm", "") == "full" or _d.get("outfit", "") == "wraith":
		_eyes(s)
		return
	for x: float in [-1.0, 1.0]:
		for i: int in 7:
			var u: float = i / 3.0 - 1.0
			s.patch(_surf, Vector2(0.092 * x + u * 0.042, -0.056 + 0.016 * u * u), Vector2(0.01, 0.007), Color("#2c1a1c"), 0.004)
		s.patch(_surf, Vector2(0.088 * x, 0.075), Vector2(0.036, 0.008), _c("hair", "#553322").darkened(0.25), 0.004, 0.22 * x)


## 貼著頭皮的髮底。front、side、back 是髮際往下到多低（-1 到 1）
func _scalp(s: Sculpt, c: Color, front: float, side: float, back: float, fat: float = 1.07) -> void:
	var rows: Array = []
	var cols: Array = []
	var groove: float = 0.014 if s.kind == Sculpt.HAIR else 0.0      # 髮流的起伏
	for i: int in 11:
		var row: PackedVector3Array = PackedVector3Array()
		for k: int in 60:
			var a: float = TAU * k / 60.0
			var f: float = sin(a)      # 1 在正面
			var low: float = lerpf(side, front, smoothstep(0.25, 0.8, f)) if f > 0.0 else lerpf(side, back, -f)
			var u: float = lerpf(PI / 2.0, asin(low), i / 10.0)
			var g: float = fat * (1.0 + groove * sin(a * 15.0 + sin(a * 4.0)) * smoothstep(0.0, 0.5, i / 10.0))
			row.append(HC + Vector3(cos(u) * cos(a) * HR.x * g, sin(u) * HR.y * g, (cos(u) * sin(a) * HR.z) * g - 0.006))
		rows.append(row)
		cols.append(c.lightened(0.1) if groove > 0.0 and i in [3, 4] else c)     # 頭頂光澤環
	s.grid(rows, cols)


func _fringe(s: Sculpt, c: Color, xs: Array, len_: float, sweep: float = 0.0, w: float = 0.05) -> void:
	for i: int in xs.size():      # 大而少的髮束互相交疊，尾端收尖、略往內彎
		var x: float = xs[i]
		var big: float = [1.0, 0.76, 0.92, 0.7, 1.05, 0.82][i % 6]
		var a: Vector3 = HC + Vector3(x * 0.4, 0.222, 0.06)
		var b: Vector3 = _surf(Vector2(x * 1.0 + sweep * 0.25, 0.165), 0.05 + 0.006 * (i % 2))
		var d: Vector3 = _surf(Vector2(clampf(x + sweep - 0.012 * signf(x), -0.195, 0.195), 0.108 - len_ * big), 0.016 + 0.005 * (i % 2))
		s.lock(a, b, d, w * 1.32, 0.019, c.lightened(0.03 * (i % 2)), c.lightened(0.09), 9, 0.4, 9)


func _hair(s: Sculpt, c: Color) -> void:
	s.kind = Sculpt.HAIR
	match String(_d.get("style", "short")):
		"tail":
			_scalp(s, c, 0.62, 0.05, -0.35)
			_fringe(s, c, [-0.16, -0.095, -0.03, 0.04, 0.11, 0.165], 0.085, 0.03)
			s.loft([HC + Vector3(0, 0.14, -0.17), HC + Vector3(0, 0.18, -0.225), HC + Vector3(0, 0.2, -0.26)], [0.09, 0.056, 0.066], c, 14)
			s.kind = Sculpt.CLOTH
			s.loft([HC + Vector3(0, 0.172, -0.212), HC + Vector3(0, 0.192, -0.244)], [0.063, 0.063], _c("ribbon", "#f0a63c"), 14)
		"short":
			_scalp(s, c, 0.55, 0.1, -0.5)
			_fringe(s, c, [-0.15, -0.08, -0.01, 0.06, 0.13], 0.055, 0.055, 0.052)
			for t: int in 3:      # 由下往上三層，每層從頭頂方向順下來，蓋住下一層的根部
				var cnt: int = [7, 6, 5][t]
				for i: int in cnt:
					var a: float = PI + (i - (cnt - 1) / 2.0) * [0.44, 0.47, 0.5][t]
					var d: Vector3 = Vector3(sin(a), 0, cos(a))
					var top: float = [0.06, 0.13, 0.19][t]
					var end: float = [-0.17, -0.09, 0.0][t] - 0.03 * (i % 2)
					var r0: float = [0.2, 0.17, 0.1][t]
					s.lock(HC + d * r0 + Vector3(0, top, 0), HC + d * (0.262 + 0.008 * t) + Vector3(0, lerpf(top, end, 0.42), 0), HC + d * (0.226 + 0.012 * t) + Vector3(0.018 * sin(i * 2.0), end, 0), 0.07, 0.02, c.lightened(0.02 * t + 0.02 * (i % 2)), c.lightened(0.08), 8, 0.42, 7)
		"messy":
			_scalp(s, c, 0.6, 0.0, -0.5)
			_fringe(s, c, [-0.17, -0.11, -0.05, 0.02, 0.09, 0.15], 0.075, -0.02, 0.046)
			for t: int in 4:      # 四層微捲的髮束，尾端往左右翹
				var cnt: int = [8, 8, 7, 5][t]
				for i: int in cnt:
					var a: float = PI + (i - (cnt - 1) / 2.0) * [0.42, 0.44, 0.48, 0.62][t] + 0.1 * (t % 2)
					var d: Vector3 = Vector3(sin(a), 0, cos(a))
					var q: Vector3 = Vector3(cos(a), 0, -sin(a)) * (0.045 if (i + t) % 2 == 0 else -0.045)
					var top: float = [0.05, 0.11, 0.17, 0.215][t]
					var end: float = [-0.16, -0.1, -0.02, 0.09][t] - 0.025 * (i % 2)
					var r0: float = [0.2, 0.18, 0.13, 0.05][t]
					s.lock(HC + d * r0 + Vector3(0, top, 0), HC + d * (0.272 + 0.006 * t) - q * 0.5 + Vector3(0, lerpf(top, end, 0.45) + 0.02, 0), HC + d * (0.25 + 0.01 * t) + q + Vector3(0, end, 0), 0.062, 0.021, c.lightened(0.02 * t), c.lightened(0.07), 8, 0.4, 7)
		"long":
			_scalp(s, c, 0.6, -0.1, -0.7)
			_fringe(s, c, [-0.165, -0.105, -0.04, 0.03, 0.1, 0.16], 0.075, 0.0)
		"bun":
			_scalp(s, c, 0.55, -0.02, -0.45)
			_fringe(s, c, [-0.16, -0.08, 0.09, 0.16], 0.06, 0.0, 0.05)
			s.ball(HC + Vector3(0, 0.19, -0.19), Vector3(0.1, 0.09, 0.095), c, Vector3.ZERO, 1.0, 18)
			for i: int in 7:      # 盤起的髮束
				var a: float = TAU * i / 7.0
				var b: Vector3 = HC + Vector3(0, 0.19, -0.19)
				s.lock(b + Vector3(cos(a) * 0.035, sin(a) * 0.035, -0.075), b + Vector3(cos(a + 0.7) * 0.12, sin(a + 0.7) * 0.11, -0.07), b + Vector3(cos(a + 1.5) * 0.09, sin(a + 1.5) * 0.085, 0.03), 0.034, 0.018, c.lightened(0.05 * (i % 3)), c, 8, 0.8, 7)
			s.kind = Sculpt.LEATHER
			s.loft([HC + Vector3(-0.14, 0.25, -0.2), HC + Vector3(0.14, 0.15, -0.2)], [0.008, 0.008], Color("#c98a4a"), 8)
		"braid":
			_scalp(s, c, 0.55, 0.0, -0.5)
			_fringe(s, c, [-0.16, -0.1, -0.03, 0.05, 0.13], 0.08, 0.07, 0.05)
		"bald":
			for x: float in [-1.0, 1.0]:
				for i: int in 4:
					s.lock(HC + Vector3(0.2 * x, 0.06 - i * 0.03, -0.02 - i * 0.02), HC + Vector3(0.235 * x, 0.0 - i * 0.03, -0.06), HC + Vector3(0.205 * x, -0.06 - i * 0.025, -0.1), 0.035, 0.018, c, c.lightened(0.1), 7, 0.5, 6)
	if _d.has("beard"):
		for i: int in 15:
			var x: float = (i - 7) * 0.024
			s.lock(_surf(Vector2(x, -0.14 + absf(x) * 0.62), -0.012), HC + Vector3(x * 1.2, -0.23, 0.2 - absf(x) * 0.5), HC + Vector3(x * 0.75, -0.34 + absf(x) * 0.8 - 0.02 * (i % 2), 0.155 + 0.008 * (i % 3)), 0.026, 0.024, c.lightened(0.03 * (i % 3)), c.lightened(0.16), 8, 0.45, 7)
		for x: float in [-1.0, 1.0]:
			for i: int in 2:
				s.lock(_surf(Vector2(0.005 * x, -0.088 - i * 0.012), 0.012), _surf(Vector2(0.07 * x, -0.08 - i * 0.014), 0.03), _surf(Vector2((0.125 - i * 0.02) * x, -0.135), 0.02), 0.017, 0.016, c.lightened(0.06), null, 8, 0.4, 7)


## 會飄動的頭髮、頭紗、飄帶、羽飾
func _loose_hair(d: ClothRig.Def) -> void:
	var c: Color = _c("hair", "#553322")
	var s: Sculpt = d.s
	s.kind = Sculpt.HAIR
	var full: bool = _d.get("helm", "") == "full"
	var tip: Color = c.lightened(0.1)
	var side: Callable = func(len_: float, w: float, n: int) -> void:
		for x: float in [-1.0, 1.0]:
			for i: int in 2:
				d.lock(HC + Vector3((0.175 + 0.008 * i) * x, 0.13 - 0.02 * i, 0.105 - 0.05 * i), HC + Vector3((0.262 - 0.012 * i) * x, 0.02, 0.1 - 0.05 * i), HC + Vector3((0.205 + 0.012 * i) * x, -len_ * (1.0 - 0.25 * i), 0.12 - 0.06 * i), w * (1.0 - 0.25 * i), 0.018, c.lightened(0.04 * i), tip, n, Vector2(0.4, 0.12), 9, 0.4)
	if not full:
		match String(_d.get("style", "short")):
			"tail":
				side.call(0.17, 0.034, 3)
				var o: Vector3 = HC + Vector3(0, 0.19, -0.245)
				d.lock(o, o + Vector3(0, 0.06, -0.24), o + Vector3(0.0, -0.52, -0.2), 0.084, 0.07, c, tip, 6, Vector2(0.2, 0.012), 14, 0.5)
				for i: int in 4:
					var x: float = [-1.0, 1.0, -0.55, 0.55][i]
					d.lock(o + Vector3(0.025 * x, 0, 0), o + Vector3(0.13 * x, 0.03, -0.2 + 0.03 * i), o + Vector3(0.11 * x, -0.36 - 0.05 * i, -0.17 - 0.02 * i), 0.046, 0.036, c.lightened(0.03 + 0.03 * (i % 2)), c.lightened(0.15), 5, Vector2(0.18, 0.015), 10, 0.45)
				s.kind = Sculpt.CLOTH
				for x: float in [-1.0, 1.0]:      # 髮帶
					d.lock(o + Vector3(0.03 * x, 0.02, 0.01), o + Vector3(0.12 * x, 0.09, -0.02), o + Vector3(0.17 * x, -0.13, -0.04), 0.026, 0.006, _c("ribbon", "#f0a63c"), _c("ribbon", "#f0a63c").lightened(0.15), 4, Vector2(0.16, 0.02), 8, 0.85)
			"short":
				d.lock(HC + Vector3(-0.04, 0.225, -0.04), HC + Vector3(0.05, 0.33, 0.0), HC + Vector3(0.15, 0.25, 0.06), 0.032, 0.018, c, tip, 3, Vector2(0.5, 0.25), 8, 0.3)
			"messy": side.call(0.1, 0.034, 3)
			"long":
				side.call(0.34, 0.04, 4)
				_curtain(d, float(_d.get("hair_len", 0.62)), 0.2, c, tip, 11, 0.066, Vector2(0.14, 0.012))
			"bun": side.call(0.13, 0.026, 3)
			"braid":
				side.call(0.11, 0.032, 3)
				var o: Vector3 = HC + Vector3(0.12, -0.08, -0.14)
				var p: PackedVector3Array = PackedVector3Array()
				for i: int in 7:
					p.append(o + Vector3(0.05 * sin(i * 0.5), -0.075 * i, -0.02 + 0.012 * i))
				d.bind(d.group([p], false, Vector2(0.14, 0.02), 1.3), func() -> void:
					for i: int in 13:      # 左右交錯的麻花辮
						var a: Vector3 = p[mini(i / 2, 6)].lerp(p[mini(i / 2 + 1, 6)], 0.5 * (i % 2))
						var x: float = 1.0 if i % 2 == 0 else -1.0
						var z: float = 1.0 - i * 0.035
						s.lock(a + Vector3(0.03 * x, 0.03, 0) * z, a + Vector3(0.05 * x, -0.015, 0.012) * z, a + Vector3(-0.024 * x, -0.065, 0.008) * z, 0.031 * z, 0.031 * z, c.lightened(0.05 * (i % 3)), null, 9, 0.75, 6)
					s.kind = Sculpt.CLOTH
					s.loft([p[6] + Vector3(0, 0.02, 0), p[6] + Vector3(0, -0.01, 0)], [0.026, 0.026], _c("trim", "#c8563a"), 10)
					s.kind = Sculpt.HAIR
					s.lock(p[6], p[6] + Vector3(0.0, -0.05, 0.02), p[6] + Vector3(0.01, -0.1, 0.0), 0.028, 0.024, c, tip, 8, 0.2))
	s.kind = Sculpt.CLOTH
	match String(_d.get("hat", "")):
		"bandana":
			for i: int in 2:
				var x: float = [-1.0, 1.0][i]
				d.lock(HC + Vector3(0, 0.055, -0.25), HC + Vector3(0.07 * x, 0.08, -0.31), HC + Vector3(0.1 * x, -0.2 - 0.05 * i, -0.3), 0.036, 0.008, _c("trim", "#c8563a"), _c("trim", "#c8563a").lightened(0.12), 4, Vector2(0.16, 0.02), 8, 0.7)
		"veil":
			var v: Color = Color("#f7f5f0")
			_curtain(d, 0.6, 0.285, v, v.darkened(0.04), 0, 0.0, Vector2(0.12, 0.01))
		"feather":
			var o: Vector3 = HC + Vector3(0.17, 0.25, 0.0)
			d.bind(d.group([PackedVector3Array([o, o + Vector3(0.05, 0.15, -0.08), o + Vector3(0.05, 0.22, -0.24), o + Vector3(0.0, 0.17, -0.4)])], false, Vector2(0.45, 0.12), 0.35), func() -> void:
				s.lock(o, o + Vector3(0.09, 0.36, -0.14), o + Vector3(0.0, 0.17, -0.42), 0.012, 0.008, Color("#e8dcc0"), null, 6)
				for i: int in 16:      # 羽枝
					var t: float = 0.18 + 0.05 * i
					var m: Vector3 = o.lerp(o + Vector3(0.09, 0.36, -0.14), t).lerp((o + Vector3(0.09, 0.36, -0.14)).lerp(o + Vector3(0.0, 0.17, -0.42), t), t)
					var l: float = 0.13 * sin(clampf(t * 1.1, 0.0, 1.0) * PI * 0.85 + 0.25)
					for x: float in [-1.0, 1.0]:
						s.lock(m, m + Vector3(l * 0.6 * x, 0.0, -0.02), m + Vector3(l * x, -0.02, -0.075), 0.024, 0.005, Color("#fbf5e4"), Color("#e8c872"), 5, 0.3, 5))
	if _d.has("plume"):
		s.kind = Sculpt.HAIR
		var pc: Color = _c("plume", "#8a2a34")
		var p: PackedVector3Array = PackedVector3Array([HC + Vector3(0, 0.29, 0.02), HC + Vector3(0, 0.4, -0.1), HC + Vector3(0, 0.38, -0.27), HC + Vector3(0, 0.22, -0.4), HC + Vector3(0, 0.02, -0.46)])
		d.bind(d.group([p], false, Vector2(0.5, 0.06), 0.8), func() -> void:
			for i: int in 18:
				var x: float = ((i % 3) - 1) * 0.022
				var t: float = i / 18.0
				var a: Vector3 = HC + Vector3(x, 0.26 - 0.07 * t * t, 0.07 - t * 0.26)
				s.lock(a, a + Vector3(x, 0.17 - 0.04 * t, -0.1), a + Vector3(x * 1.6, -0.1 - 0.16 * t, -0.36), 0.026, 0.024, pc.lightened(0.05 * (i % 3)), pc.lightened(0.2), 7, 0.45, 8))


## 後腦垂下的一整片：n 大於 0 是髮束，0 是頭紗
func _curtain(d: ClothRig.Def, len_: float, r: float, c: Color, tip: Color, n: int, w: float, hold: Vector2) -> void:
	var s: Sculpt = d.s
	var span: float = 2.7 if n > 0 else 3.5
	var at: Callable = func(u: float, q: float) -> Vector3:      # u 左 -1 到右 1，q 上到下
		var a: float = PI + u * span / 2.0
		if n == 0:      # 頭紗從頭頂順著頭形滑下
			var e: float = 0.245 + 0.06 * sin(minf(q * 1.5, 1.0) * PI / 2.0) - 0.035 * q
			return HC + Vector3(sin(a) * e, 0.15 - q * len_ * (1.0 - 0.32 * u * u), cos(a) * e - 0.02 - 0.05 * q)
		var k: float = r * (1.0 + 0.32 * sin(clampf(q * 1.6, 0.0, 1.0) * PI * 0.55) - 0.2 * q)
		return HC + Vector3(sin(a) * k * 1.02, 0.1 - q * (len_ + 0.1) * (1.0 - 0.14 * absf(u)), cos(a) * k - 0.02 - 0.03 * q)
	var chains: Array = []
	for k: int in 6:
		var p: PackedVector3Array = PackedVector3Array()
		for i: int in 5:
			p.append(at.call(k / 2.5 - 1.0, i / 4.0))
		chains.append(p)
	var g: int = d.group(chains, false, hold, 0.9, func(v: Vector3) -> float:
		var e: Vector3 = v - HC + Vector3(0, 0, 0.03)
		return (wrapf(atan2(e.x, e.z) - PI, -PI, PI) / (span / 2.0) + 1.0) * 2.5)
	d.bind(g, func() -> void:
		if n == 0:
			var rows: Array = []
			var cc: Array = []
			var m: int = 14
			for i: int in m * 2:
				var q: float = (i if i < m else m * 2 - 1 - i) / (m - 1.0)
				var row: PackedVector3Array = PackedVector3Array()
				for j: int in 37:
					var u: float = j / 18.0 - 1.0
					var v: Vector3 = at.call(u, q)
					var o: Vector3 = (v - HC) * Vector3(1, 0, 1)
					row.append(v + o * (0.1 * sin(u * 17.0 + 0.5) * smoothstep(0.05, 0.9, q) - (0.0 if i < m else 0.035)))
				rows.append(row)
				cc.append(c if i < m else c.darkened(0.12))
			s.grid(rows, cc, false)
			return
		for i: int in n * 2:
			var u: float = lerpf(-0.95, 0.95, (i % n) / (n - 1.0)) + (0.09 if i >= n else 0.0)
			var a: Vector3 = at.call(u, 0.0)
			var e: Vector3 = at.call(u, 1.0 - 0.09 * (i % 3))
			var b: Vector3 = (at.call(u, 0.5) as Vector3) * 2.0 - (a + e) * 0.5
			if i >= n:      # 外層較短
				e = at.call(u, 0.72 - 0.07 * (i % 2))
				b = (at.call(u, 0.36) as Vector3) * 2.0 - (a + e) * 0.5 + (a - HC) * Vector3(0.12, 0, 0.12)
			a = HC + (a - HC) * Vector3(0.78, 1.0, 0.78) + Vector3(0, 0.03, 0)
			s.lock(a, b, e, w, 0.026, c.lightened(0.035 * (i % 3)), tip, 8, 0.6, 11))


func _headgear(s: Sculpt) -> void:
	match String(_d.get("hat", "")):
		"goggles":
			s.kind = Sculpt.LEATHER
			var path: Array = []
			for i: int in 33:      # 皮帶貼著頭髮繞一圈
				var a: float = TAU * i / 32.0
				var y: float = 0.1 + 0.045 * sin(a)
				var k: float = sqrt(1.0 - pow(y / (HR.y * 1.13), 2.0)) * 1.13
				path.append(HC + Vector3(cos(a) * HR.x * k, y, sin(a) * HR.z * k + 0.02 * maxf(0.0, sin(a))))
			s.loft(path, _same(Vector2(0.021, 0.008), 33), Color("#5a3724"), 8, false, false)
			for x: float in [-1.0, 1.0]:
				var o: Vector3 = HC + Vector3(0.071 * x, 0.158, 0.232)
				var b: Basis = Basis.from_euler(Vector3(-0.5, 0.3 * x, 0))
				var out: Vector3 = b * Vector3.BACK
				s.kind = Sculpt.LEATHER
				s.loft([o - out * 0.03, o - out * 0.005, o + out * 0.01], [0.054, 0.058, 0.053], Color("#6b4229"), 22)
				s.kind = Sculpt.METAL
				var ring: Array = []
				for i: int in 25:
					var a: float = TAU * i / 24.0
					ring.append(o + out * 0.016 + b * Vector3(cos(a) * 0.047, sin(a) * 0.047, 0))
				s.loft(ring, _same(0.0105, 25), Color("#d2a04a"), 10, false, false)
				for i: int in 6:
					var a: float = TAU * i / 6.0 + 0.3
					s.ball(o + out * 0.028 + b * Vector3(cos(a) * 0.055, sin(a) * 0.055, 0), Vector3(0.005, 0.005, 0.005), Color("#f0cf80"), Vector3.ZERO, 1.0, 6)
				s.kind = Sculpt.WET
				s.ball(o + out * 0.014, Vector3(0.05, 0.05, 0.016), Color("#6fc3dc"), Vector3(-28.6, 17.2 * x, 0), 1.0, 18, Color("#c4f0fa"))
			s.kind = Sculpt.METAL
			s.loft([HC + Vector3(-0.022, 0.165, 0.262), HC + Vector3(0, 0.172, 0.268), HC + Vector3(0.022, 0.165, 0.262)], [0.008, 0.009, 0.008], Color("#d2a04a"), 8)
		"bandana":
			s.kind = Sculpt.CLOTH
			var c: Color = _c("trim", "#c8563a")
			_scalp(s, c, 0.7, 0.4, 0.2, 1.125)
			for q: int in 3:      # 綁緊時的皺褶與捲邊
				var path: Array = []
				for i: int in 33:
					var a: float = TAU * i / 32.0
					var low: float = lerpf(0.4, 0.7, smoothstep(0.25, 0.8, sin(a))) if sin(a) > 0.0 else lerpf(0.4, 0.2, -sin(a))
					var y: float = (low + 0.03 + q * 0.055 + 0.012 * sin(a * 5.0 + q)) * HR.y * 1.125
					var k: float = sqrt(maxf(0.05, 1.0 - pow(y / (HR.y * 1.14), 2.0))) * 1.14
					path.append(HC + Vector3(cos(a) * HR.x * k, y, sin(a) * HR.z * k - 0.006))
				s.loft(path, _same(Vector2(0.012, 0.009), 33), c.darkened(0.12 - 0.05 * q), 7, false, false)
			s.ball(HC + Vector3(0, 0.05, -0.248), Vector3(0.036, 0.03, 0.026), c.darkened(0.1), Vector3.ZERO, 1.0, 14)
		"glasses":
			s.kind = Sculpt.METAL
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
			s.kind = Sculpt.METAL
			for i: int in 9:
				var x: float = (i - 4) * 0.04
				s.ball(HC + Vector3(x, 0.165 - absf(x) * 0.12, 0.232 - x * x * 2.4), Vector3(0.024, 0.01, 0.01), Color("#f0cd6e"))
			s.lock(HC + Vector3(0, 0.16, 0.24), HC + Vector3(0, 0.2, 0.25), HC + Vector3(0, 0.245, 0.235), 0.022, 0.01, Color("#f0cd6e"))
			s.ball(HC + Vector3(0, 0.178, 0.253), Vector3(0.014, 0.018, 0.01), Color("#7fd0ef"))
		"veil":
			s.kind = Sculpt.CLOTH
			var v: Color = Color("#f7f5f0")
			_scalp(s, v, 0.75, 0.15, -0.6, 1.16)
			s.kind = Sculpt.METAL
			s.ball(HC + Vector3(0, 0.21, 0.2), Vector3(0.036, 0.036, 0.014), Color("#e6c25e"), Vector3(-35, 0, 0))
			s.glow().ball(HC + Vector3(0, 0.215, 0.213), Vector3(0.018, 0.018, 0.01), Color("#bfe8ff"))
		"feather":
			var r: Color = _c("top", "#a83a3a")
			s.kind = Sculpt.CLOTH
			var rows: Array = []
			for i: int in 6:      # 帽簷自然起伏，帽身微微塌向一側
				var q: float = [0.72, 0.9, 1.0, 1.0, 0.9, 0.72][i]
				var row: PackedVector3Array = PackedVector3Array()
				for k: int in 40:
					var a: float = TAU * k / 40.0
					row.append(HC + Vector3(cos(a) * 0.32 * q, 0.165 + 0.035 * q * sin(a * 2.0 + 0.8) - 0.03 * cos(a) + (0.007 if i > 2 else -0.007), sin(a) * 0.32 * q + 0.01))
				rows.append(row)
			s.grid(rows, [r.darkened(0.2)])
			s.loft([HC + Vector3(0, 0.14, 0), HC + Vector3(0, 0.2, 0), HC + Vector3(-0.005, 0.27, -0.01), HC + Vector3(-0.02, 0.33, -0.025), HC + Vector3(-0.035, 0.36, -0.035)], [Vector2(0.238, 0.23), Vector2(0.246, 0.236), Vector2(0.235, 0.226), Vector2(0.17, 0.165), Vector2(0.07, 0.07)], r, 26)
			s.kind = Sculpt.LEATHER
			s.loft([HC + Vector3(0, 0.18, 0), HC + Vector3(0, 0.215, 0)], [Vector2(0.25, 0.241), Vector2(0.249, 0.239)], Color("#4a2c20"), 26)
			s.kind = Sculpt.METAL
			s.ball(HC + Vector3(0.17, 0.2, 0.17), Vector3(0.022, 0.022, 0.014), Color("#e8c25a"), Vector3(0, 45, 0))
		"chef":
			s.kind = Sculpt.CLOTH
			var c: Color = Color("#fffaf0")
			var rows: Array = []
			var prof: Array = [[0.14, 0.252], [0.18, 0.26], [0.235, 0.252], [0.26, 0.262], [0.31, 0.315], [0.365, 0.32], [0.41, 0.26], [0.43, 0.15], [0.425, 0.0]]
			for i: int in prof.size():      # 有垂褶、蓬鬆微塌的廚師帽
				var y: float = prof[i][0]
				var row: PackedVector3Array = PackedVector3Array()
				for k: int in 60:
					var a: float = TAU * k / 60.0
					var f: float = prof[i][1] * (1.0 + 0.055 * sin(a * 12.0) * smoothstep(0.24, 0.32, y) * (1.0 if i < 8 else 0.0))
					row.append(HC + Vector3(cos(a) * f + 0.12 * maxf(0.0, y - 0.26), y + 0.02 * sin(a * 3.0) * smoothstep(0.3, 0.4, y) * float(prof[i][1]) * 3.0, sin(a) * 0.95 * f - 0.015))
				rows.append(row)
			s.grid(rows, [c.darkened(0.07), c.darkened(0.07), c.darkened(0.07), c])
		"kettle":
			var m: Color = _c("metal", "#a9b4c6")
			s.kind = Sculpt.METAL
			s.loft([HC + Vector3(0, 0.09, 0), HC + Vector3(0, 0.082, 0), HC + Vector3(0, 0.094, 0), HC + Vector3(0, 0.14, 0), HC + Vector3(0, 0.22, 0), HC + Vector3(0, 0.29, 0), HC + Vector3(0, 0.33, 0)], [0.3, 0.375, 0.37, 0.29, 0.265, 0.19, 0.07], m, 32)
			s.loft([HC + Vector3(0, 0.125, 0), HC + Vector3(0, 0.15, 0)], [0.3, 0.292], _c("trim", "#d8b25a"), 32)
			s.spike(HC + Vector3(0, 0.32, 0), HC + Vector3(0, 0.41, 0), 0.03, _c("trim", "#d8b25a"))
		"horns":
			s.kind = Sculpt.LEATHER
			for x: float in [-1.0, 1.0]:
				var h: Vector3 = HC + Vector3(0.16 * x, 0.17, 0.03)
				s.lock(h, h + Vector3(0.28 * x, 0.06, -0.04), h + Vector3(0.2 * x, 0.42, 0.06), 0.062, 0.062, Color("#3a2a30"), Color("#e8d4b0"), 10, 0.1)
			for i: int in 5:
				var x: float = (i - 2) * 0.06
				s.spike(HC + Vector3(x, 0.16, 0.22 - x * x * 2.0), HC + Vector3(x * 1.15, 0.29 - absf(x) * 0.6, 0.235 - x * x * 2.0), 0.026, _c("trim", "#d8b25a"))


func _helm(s: Sculpt) -> void:
	s.kind = Sculpt.METAL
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


func _wraith_head(s: Sculpt) -> void:
	s.kind = Sculpt.CLOTH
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
func hold(recipe: String, w: Dictionary = {}) -> void:
	if held:
		held.queue_free()
		held = null
	if recipe != "":
		held = Kit.weapon(recipe, w)
		held.set_meta("len", {"dagger": 0.62, "sword": 0.95, "spear": 1.6, "axe": 0.95, "pickaxe": 0.95, "hammer": 1.1}.get(recipe, 1.0) * float(w.get("reach_k", 1.0)))
		hand.add_child(held)


func set_flash(on: bool) -> void:
	fuse.material_overlay = Sculpt.flash_mat() if on else null
	if anime:
		for m: MeshInstance3D in anime.meshes: m.material_overlay = fuse.material_overlay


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
	body.position = Vector3.ZERO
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
			if heavy:      # 雙手舉過頭，身體後仰蓄力
				ar = -3.05
				al = -2.85
				er = -0.75
				el = -0.95
				az = -0.12
				twist = 0.12
				lean = -0.26
				nod = -0.2
				lr = 0.42
				ll = -0.34
				kl = 0.3
				body.position.y = -0.02
				k = 1.0 - exp(-9.0 * dt)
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
			if heavy:      # 全身壓下去
				ar = lerpf(-3.05, -0.55, e)
				al = lerpf(-2.85, -0.62, e)
				er = lerpf(-0.75, -0.05, e)
				el = lerpf(-0.95, -0.3, e)
				az = -0.1
				twist = lerpf(0.12, -0.18, e)
				lean = lerpf(-0.26, 0.62, e)
				nod = -0.25 * e
				ll = -0.95
				kl = 0.85
				lr = 0.62
				kr = 0.35
				body.position.y = -0.1 * e
			k = 1.0 - exp(-45.0 * dt)
		"stab":
			ar = lerpf(-1.0, -1.5, progress)
			er = lerpf(-1.0, -0.05, progress)
			twist = lerpf(0.7, -0.5, progress)
			lean = 0.25
			ll = -0.6
			kl = 0.55
			lr = 0.5
			k = 1.0 - exp(-45.0 * dt)
		"roll":
			# 抱膝繞著身體中心翻，前後各留一點起身的時間
			var e: float = smoothstep(0.0, 1.0, progress)
			var mid: Vector3 = Vector3(0, 0.62, 0) * body.scale.x
			body.rotation.x = e * TAU
			body.position = Vector3(0, mid.y + 0.15 * sin(progress * PI) - 0.3 * exp(-pow((progress - 0.72) / 0.13, 2.0)), 0) - body.basis.orthonormalized() * mid
			lean = 1.05
			nod = 0.95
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
	if not mode in ["roll", "dead", "kneel"] and not (heavy and mode in ["windup", "swing"]):
		body.position.y = bob
	var rim: float = 0.27 if anime and not _d.get("male", false) else 0.14      # 裙子比較寬，手要張開一點
	arm_l.rotation.x = lerp_angle(arm_l.rotation.x, al, k)
	arm_r.rotation.x = lerpf(arm_r.rotation.x, ar, k)
	arm_l.rotation.z = lerpf(arm_l.rotation.z, -rim, k)
	arm_r.rotation.z = lerpf(arm_r.rotation.z, maxf(az, rim) if az > 0.0 else az, k)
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
	# 轉彎時身體自然傾斜
	var yaw: float = global_rotation.y if is_inside_tree() else 0.0
	var spin: float = clampf(wrapf(yaw - _yaw, -PI, PI) / maxf(dt, 0.001), -9.0, 9.0) if mode in ["walk", "run"] else 0.0
	_yaw = yaw
	_tilt = lerpf(_tilt, -spin * 0.022, 1.0 - exp(-8.0 * dt))
	body.rotation.z = _tilt
	_simulate(dt)
	_trail(dt)
	if eyes:
		_blink -= dt
		if _blink < -0.12:
			_blink = randf_range(1.8, 4.5)
		var shut: bool = _blink < 0.0 or mode in ["hurt", "dead", "drink"]
		eyes.visible = not shut
		lids.visible = shut
	if anime:
		_blink -= dt
		if _blink < -0.12:
			_blink = randf_range(1.8, 4.5)
		var close: bool = _blink < 0.0 or mode in ["hurt", "dead", "drink"]
		anime.emote(1.0 if close else 0.0, 0.35 + 0.35 * sin(t * 14.0) if mode == "talk" else 0.0, 0.0 if _d.get("stern", false) or calm else 0.18, calm or mode in ["hurt", "dead"])
		anime.pose(dt)
	fuse.pose()

## 揮擊時的刀光
func _trail(dt: float) -> void:
	var on: bool = held != null and mode in ["swing", "stab"] and progress < 0.98 and is_inside_tree()
	if trail == null:
		if not on:
			return
		trail = BladeTrail.new()
		add_child(trail)
	if on or not trail.pts.is_empty():
		var x: Transform3D = held.global_transform if held else global_transform
		var l: float = float(held.get_meta("len", 1.0)) if held else 1.0
		trail.tint = glint
		trail.step(dt, on, x * Vector3(0, 0, l * 0.42), x * Vector3(0, 0, l))


## 布料與頭髮。離鏡頭太遠就停，低畫質時配角隔幀計算
func _simulate(dt: float) -> void:
	if rigs.is_empty() or not is_inside_tree() or dt <= 0.0:
		return
	owed += dt
	var cam: Camera3D = get_viewport().get_camera_3d()
	if cam and (cam.global_position.distance_squared_to(global_position) > (400.0 if Settings.low else 900.0) or not cam.is_position_in_frustum(global_position + Vector3(0, 0.8, 0)) and not get_parent() is Player):
		owed = 0.0
		return
	_beat += 1
	# 主角每格算；其他人隔格算，站著不動的再少一些，低畫質減半
	var gap: int = 1 if get_parent() is Player else (2 if mode != "idle" else 3) * (2 if Settings.low else 1)
	if fine or owed > 0.09: gap = 1
	if _beat % gap != 0:
		return
	var sc: float = body.scale.x
	var w: float = float(_d.get("wide", 1.0))
	var tt: Transform3D = torso.global_transform
	var chest: Array = [tt * Vector3(0, 0.1, 0), tt * Vector3(0, 0.3, 0), 0.15 * w * sc]
	var shoulders: Array = [tt * Vector3(-0.17 * w, 0.36, 0), tt * Vector3(0.17 * w, 0.36, 0), 0.08 * w * sc]
	var hc: Vector3 = head.global_transform * HC
	var legs: Array = []
	for s: Array in [[leg_l, shin_l], [leg_r, shin_r]]:
		var knee: Vector3 = (s[1] as Node3D).global_position
		legs.append([(s[0] as Node3D).global_position, knee, 0.108 * sc])
		legs.append([knee, (s[1] as Node3D).global_transform * Vector3(0, -0.4 if anime else -0.25, 0.01), 0.096 * sc])
	for r: ClothRig in rigs:
		var solids: Array = legs
		if r.get_parent() == head:
			solids = [[hc + Vector3(0, -0.01, 0), hc + Vector3(0, 0.01, 0), 0.226 * sc], chest, shoulders]
		elif r.def.groups[0]["n"] == 7:      # 披風
			var armor: float = 1.0 if _d.get("armor", false) else 0.85
			solids = [[tt * Vector3(0, 0.12, 0), tt * Vector3(0, 0.32, 0), 0.19 * w * sc * armor], [tt * Vector3(0, -0.12, 0), tt * Vector3(0, 0.05, 0), 0.232 * w * sc * armor], shoulders, legs[0], legs[2]]
		r.simulate(owed, solids, global_position.y + 0.015)
	owed = 0.0
