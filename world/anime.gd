class_name Anime
extends Node3D
## 日系角色外觀：VRoid 官方 CC0 範例組裝成的模型（tools/people）。
## 動作仍由 Humanoid 的關節節點決定，這裡每格把角度抄到模型的骨架，並帶動裙襬與髮束。

const DIR: String = "res://assets/people/%s.glb"
const TURN: Basis = Basis(Vector3(-1, 0, 0), Vector3.UP, Vector3(0, 0, -1))      # 模型面向 -Z，遊戲人物面向 +Z
const BIG: float = 1.2      # 頭稍微放大，遠看才認得出表情

static var _mats: Dictionary = {}
var h: Humanoid
var sk: Skeleton3D
var meshes: Array[MeshInstance3D] = []
var face: MeshInstance3D
var id: Dictionary = {}          # 骨頭名稱 → 編號
var basis_of: Dictionary = {}    # 這一格各骨頭的方向（骨架座標）
var skirt: Array = []            # [編號, 左右, 前後]
var hair: Array = []             # 每束頭髮的骨頭編號
var sway: Vector3
var vel: Vector3
var last: Vector3
var was_calm: bool = false
var puff: float = 0.0            # 裙子因移動而揚起


static func has(d: Dictionary) -> bool:
	return d.has("model") and Plus.on("anime") and ResourceLoader.exists(DIR % d["model"])


static func make(owner_: Humanoid, model: String) -> Anime:
	var a: Anime = Anime.new()
	a.h = owner_
	var g: Node = (load(DIR % model) as PackedScene).instantiate()
	a.sk = g.find_children("*", "Skeleton3D", true, false)[0]
	a.sk.get_parent().remove_child(a.sk)
	a.sk.owner = null
	for m: Node in g.find_children("*", "MeshInstance3D", true, false):
		m.get_parent().remove_child(m)
		a.sk.add_child(m)
	g.free()
	a.add_child(a.sk)
	a.sk.transform = Transform3D(TURN, Vector3.ZERO)
	for m: Node in a.sk.find_children("*", "MeshInstance3D", true, false):
		var i: MeshInstance3D = m
		i.owner = null
		i.skeleton = i.get_path_to(a.sk)
		i.material_override = mat(model, i.mesh.surface_get_material(0))
		i.custom_aabb = AABB(Vector3(-1.2, -0.3, -1.2), Vector3(2.4, 2.6, 2.4))
		i.lod_bias = 2.0 if owner_.fine else 0.6
		a.meshes.append(i)
		if i.mesh.get_blend_shape_count() > 0:
			a.face = i
	for b: int in a.sk.get_bone_count():
		var n: String = a.sk.get_bone_name(b)
		a.id[n] = b
		if "Skirt" in n:
			a.skirt.append([b, 1.0 if n.begins_with("L_") else -1.0, 1.0 if "Front" in n else (-1.0 if "Back" in n else 0.0)])
		elif n.begins_with("Hair"):
			if not a.sk.get_bone_name(a.sk.get_bone_parent(b)).begins_with("Hair"):
				a.hair.append([])
			a.hair[-1].append(b)
	a.sk.set_bone_pose_scale(a.id["Head"], Vector3.ONE * BIG)
	return a


static func mat(model: String, src: Material) -> ShaderMaterial:
	if not _mats.has(model):
		var t: Texture2D = (src as BaseMaterial3D).albedo_texture
		var m: ShaderMaterial = ShaderMaterial.new()
		m.shader = load("res://world/anime.gdshader")
		m.set_shader_parameter("tex", t)
		var o: ShaderMaterial = ShaderMaterial.new()
		o.shader = load("res://world/anime_line.gdshader")
		o.set_shader_parameter("tex", t)
		m.set_meta("line", o)
		m.next_pass = o if Sculpt.outline_on else null
		_mats[model] = m
	return _mats[model]


static func set_outline(on: bool) -> void:
	for m: ShaderMaterial in _mats.values():
		m.next_pass = m.get_meta("line") if on else null


## 骨頭在骨架座標的靜止位置
func rest(n: String) -> Vector3:
	return sk.get_bone_global_rest(id[n]).origin


## 遊戲人物座標（面向 +Z）的靜止位置
func at(n: String) -> Vector3:
	return TURN * rest(n)


func _bone(n: String, b: Basis) -> void:
	basis_of[n] = b
	var i: int = id[n]
	var p: int = sk.get_bone_parent(i)
	var up: Basis = basis_of.get(sk.get_bone_name(p), Basis.IDENTITY) if p >= 0 else Basis.IDENTITY
	sk.set_bone_pose_rotation(i, (up.inverse() * b).orthonormalized().get_rotation_quaternion())


## 關節節點相對於人物的方向，換到骨架座標
func _from(n: Node3D, extra: Basis = Basis.IDENTITY) -> Basis:
	var b: Basis = n.basis
	var p: Node = n.get_parent()
	while p != h.body:
		b = (p as Node3D).basis * b
		p = p.get_parent()
	return TURN.inverse() * b.orthonormalized() * extra * TURN


func pose(dt: float) -> void:
	var chest: Basis = _from(h.torso)
	var q: Quaternion = chest.get_rotation_quaternion()
	sk.set_bone_pose_position(id["Hips"], TURN.inverse() * h.torso.position)
	_bone("Hips", Basis(Quaternion.IDENTITY.slerp(q, 0.55)))
	_bone("Spine", Basis(Quaternion.IDENTITY.slerp(q, 0.8)))
	for n: String in ["Chest", "UpperChest"]:
		if id.has(n): _bone(n, chest)
	var hd: Basis = _from(h.head)
	_bone("Neck", Basis(q.slerp(hd.get_rotation_quaternion(), 0.45)))
	_bone("Head", hd)
	for s: Array in [["L_", h.arm_r, h.fore_r, h.leg_r, h.shin_r, -PI / 2.0], ["R_", h.arm_l, h.fore_l, h.leg_l, h.shin_l, PI / 2.0]]:
		var k: String = s[0]
		var down: Basis = Basis(Vector3.BACK, s[5])      # 模型的手臂原本平舉，先轉到自然下垂
		var ua: Basis = _from(s[1], down)
		var la: Basis = _from(s[2], down)
		_bone(k + "Shoulder", Basis(q.slerp((chest * Basis(Vector3.BACK, -0.1 * signf(s[5]))).get_rotation_quaternion(), 1.0)))
		_bone(k + "UpperArm", ua)
		_bone(k + "LowerArm", la)
		_bone(k + "Hand", la)
		_bone(k + "UpperLeg", _from(s[3]))
		var shin: Basis = _from(s[4])
		_bone(k + "LowerLeg", shin)
		_bone(k + "Foot", Basis(shin.get_rotation_quaternion().slerp(Quaternion.IDENTITY, 0.35)))
	_cloth(dt)


func _cloth(dt: float) -> void:
	var g: Vector3 = h.head.global_position if h.is_inside_tree() else Vector3.ZERO
	var v: Vector3 = (g - last) / maxf(dt, 0.001)
	last = g
	if v.length() > 20.0 or dt <= 0.0: v = Vector3.ZERO
	dt = minf(dt, 0.05)
	# 一個彈簧帶動所有髮束：往移動的反方向甩，慢慢垂回來
	vel += ((-v * 0.16 - sway) * 70.0 - vel * 7.0) * dt
	sway = (sway + vel * dt).limit_length(1.5)
	puff = lerpf(puff, clampf(Vector2(v.x, v.z).length() * 0.05, 0.0, 0.3), 1.0 - exp(-6.0 * dt))
	var breeze: float = 0.05 * sin(h.t * 1.7)
	if not hair.is_empty() and h.is_inside_tree():
		var head_now: Basis = (sk.global_basis.orthonormalized() * (basis_of["Head"] as Basis)).orthonormalized()
		var want: Vector3 = (head_now.inverse() * (Vector3.DOWN + sway + Vector3(breeze, 0, 0))).normalized()
		want.z = maxf(want.z, -0.12)      # 不往臉的方向甩
		var full: Quaternion = Quaternion(Vector3.DOWN, want.normalized())
		for c: int in hair.size():
			var n: int = (hair[c] as Array).size()
			var wave: Quaternion = Quaternion(Vector3.RIGHT, 0.05 * sin(h.t * 2.1 + c * 1.3))
			for i: int in n:
				sk.set_bone_pose_rotation(hair[c][i], Quaternion.IDENTITY.slerp(full, 0.85 / n) * wave)
	# 裙襬：跟著大腿抬起，避免腿穿出來
	for s: Array in skirt:
		var near: float = (h.leg_r if s[1] > 0.0 else h.leg_l).rotation.x
		var far: float = (h.leg_l if s[1] > 0.0 else h.leg_r).rotation.x
		var a: float = 0.0
		if s[2] > 0.0: a = maxf(maxf(0.0, -near) * 0.85, maxf(0.0, -far) * 0.45)
		elif s[2] < 0.0: a = -maxf(maxf(0.0, near) * 0.85, maxf(0.0, far) * 0.45) - puff
		var side: float = (0.05 + 0.25 * puff if s[2] == 0.0 else 0.0) * s[1]
		sk.set_bone_pose_rotation(s[0], Quaternion(Vector3.RIGHT, a + 0.02 * sin(h.t * 2.0 + s[0])) * Quaternion(Vector3.BACK, -side))


func emote(shut: float, mouth: float, joy: float, calm: bool = false) -> void:
	if face:
		if calm != was_calm:
			was_calm = calm
			if face.find_blend_shape_by_name("MTH_Calm") >= 0: face.set("blend_shapes/MTH_Calm", 1.0 if calm else 0.0)
		face.set("blend_shapes/EYE_Close", shut)
		face.set("blend_shapes/MTH_A", mouth)
		face.set("blend_shapes/ALL_Joy", joy)
