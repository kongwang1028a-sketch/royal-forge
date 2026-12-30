class_name Mood
extends Node3D
## 氣氛：薄霧、光束、飄浮微粒、四周壓暗。城裡溫暖，野外陰冷，魔王城最重。

## mist 霧色與濃度、shaft 光束顏色與強度與數量、edge 四周壓暗、tint 全畫面染色、mote 微粒顏色與往上飄的速度
const LOOK: Dictionary = {
	"town": {"mist": ["#d8d0c4", 0.0], "shaft": ["#ffd9a0", 0.10, 5], "edge": 0.32, "tint": "#1a141000", "mote": ["#fff0c8", 0.1]},
	"field": {"mist": ["#c6d2cc", 0.34], "shaft": ["#ffe0a4", 0.15, 9], "edge": 0.6, "tint": "#0c141c1c", "mote": ["#fff2c0", 0.12]},
	"lake": {"mist": ["#cfe0e6", 0.14], "shaft": ["#ffe6b8", 0.14, 7], "edge": 0.58, "tint": "#0a161e1c", "mote": ["#e8f6ff", 0.12]},
	"golem": {"mist": ["#8c6c60", 0.42], "shaft": ["#a8b4e0", 0.13, 3], "edge": 0.85, "tint": "#10080818", "mote": ["#ff9a4a", 0.7]},
	"swamp": {"mist": ["#a4b48c", 0.6], "shaft": ["#c8d89a", 0.11, 7], "edge": 0.72, "tint": "#0a140c26", "mote": ["#c8f07a", 0.2]},
	"treant": {"mist": ["#a4b48c", 0.55], "shaft": ["#d8d89a", 0.15, 6], "edge": 0.8, "tint": "#0a140c26", "mote": ["#c8f07a", 0.25]},
	"snow": {"mist": ["#e4eef6", 0.62], "shaft": ["#dcecff", 0.09, 5], "edge": 0.58, "tint": "#0c182420", "mote": ["#ffffff", -0.2]},
	"beast": {"mist": ["#e4eef6", 0.62], "shaft": ["#dcecff", 0.12, 5], "edge": 0.72, "tint": "#0c182428", "mote": ["#ffffff", -0.2]},
	"waste": {"mist": ["#9a6a58", 0.5], "shaft": ["#ff9a5c", 0.11, 6], "edge": 0.78, "tint": "#1c0a0820", "mote": ["#ff8a3c", 0.9]},
	"blackknight": {"mist": ["#9a6a58", 0.5], "shaft": ["#ff8a50", 0.13, 5], "edge": 0.9, "tint": "#1c0a0828", "mote": ["#ff8a3c", 0.9]},
	"castle": {"mist": ["#7a6a9c", 0.5], "shaft": ["#a89cf0", 0.16, 6], "edge": 0.9, "tint": "#0a061420", "mote": ["#c0a8ff", 0.3]},
	"trial": {"mist": ["#6a78b0", 0.6], "shaft": ["#b0c4ff", 0.2, 8], "edge": 0.9, "tint": "#060a1c20", "mote": ["#c8d8ff", 0.35]},
	"king": {"mist": ["#8a5a8c", 0.55], "shaft": ["#c89cff", 0.18, 6], "edge": 0.95, "tint": "#10061620", "mote": ["#ff7a5c", 0.8]}}

static var _noise: ImageTexture
var look: Dictionary
var stage: Stage
var mists: Array[ShaderMaterial] = []
var layers: Array[MeshInstance3D] = []
var shaft: ShaderMaterial
var beams: MeshInstance3D
var motes: CPUParticles3D
var screen: ShaderMaterial
var rect: ColorRect


static func create(s: Stage) -> Mood:
	var m: Mood = Mood.new()
	m.stage = s
	m.look = LOOK.get(s.id, {"mist": ["#000000", 0.0], "shaft": ["#ffc890", 0.0, 0], "edge": 0.4, "tint": "#1a0e0800", "mote": ["#ffe0a8", 0.08]})
	m._build()
	return m


static func noise_tex() -> ImageTexture:
	if _noise == null:
		var n: FastNoiseLite = FastNoiseLite.new()
		n.frequency = 0.022
		n.fractal_octaves = 4
		var img: Image = n.get_seamless_image(192, 192)
		img.generate_mipmaps()
		_noise = ImageTexture.create_from_image(img)
	return _noise


func _build() -> void:
	if float(look["mist"][1]) > 0.0:
		for i: int in 2:
			var mt: ShaderMaterial = ShaderMaterial.new()
			mt.shader = load("res://world/mist.gdshader")
			mt.set_shader_parameter("noise", noise_tex())
			mt.set_shader_parameter("drift", Vector2(0.013, 0.007) * (1.0 + i * 0.6) * (2.4 if stage.data.get("snow", false) else 1.0))
			mt.render_priority = -1
			var pm: PlaneMesh = PlaneMesh.new()
			pm.size = Vector2(70, 60)
			var l: MeshInstance3D = MeshInstance3D.new()
			l.mesh = pm
			l.material_override = mt
			l.position.y = 0.3 + i * 0.75
			l.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			l.layers = 2
			add_child(l)
			mists.append(mt)
			layers.append(l)
	if int(look["shaft"][2]) > 0:
		_shafts()
	motes = CPUParticles3D.new()
	motes.amount = 26
	motes.lifetime = 6.0
	motes.preprocess = 6.0
	motes.mesh = Kit.ball(0.028, 5)
	motes.material_override = Kit.mat(Color(look["mote"][0]), 1, 0, 1.4)
	motes.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	motes.emission_box_extents = Vector3(11, 2.2, 8)
	motes.direction = Vector3(0.5, float(look["mote"][1]) * 1.6, 0.2)
	motes.spread = 50.0
	motes.gravity = Vector3(0.05, float(look["mote"][1]) * 0.35, 0)
	motes.initial_velocity_min = 0.1
	motes.initial_velocity_max = 0.45
	var cv: Curve = Curve.new()
	cv.add_point(Vector2(0, 0))
	cv.add_point(Vector2(0.3, 1))
	cv.add_point(Vector2(0.7, 1))
	cv.add_point(Vector2(1, 0))
	motes.scale_amount_curve = cv
	motes.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(motes)
	var cl: CanvasLayer = CanvasLayer.new()
	cl.layer = 1
	add_child(cl)
	rect = ColorRect.new()
	rect.set_anchors_preset(Control.PRESET_FULL_RECT)
	rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	screen = ShaderMaterial.new()
	screen.shader = load("res://ui/screen.gdshader")
	screen.set_shader_parameter("edge", look["edge"])
	screen.set_shader_parameter("tint", Color(look["tint"]))
	rect.material = screen
	cl.add_child(rect)


func _shafts() -> void:
	var rng: RandomNumberGenerator = RandomNumberGenerator.new()
	rng.seed = int(stage.data.get("seed", 1)) + 40
	var dir: Vector3 = Vector3(-0.5, 1.0, -0.38).normalized()      # 光從左後方斜射下來
	var side: Vector3 = dir.cross(Vector3(0, 0.7, 0.7)).normalized()
	var v: PackedVector3Array = PackedVector3Array()
	var uv: PackedVector2Array = PackedVector2Array()
	var c: PackedColorArray = PackedColorArray()
	var idx: PackedInt32Array = PackedInt32Array()
	for i: int in int(look["shaft"][2]):
		var o: Vector3 = Vector3(rng.randf_range(-0.85, 0.85) * stage.half.x, 0, rng.randf_range(-0.8, 0.6) * stage.half.y)
		for k: int in rng.randi_range(2, 3):      # 每處兩三道並排
			var q: Vector3 = o + side * (k * rng.randf_range(1.0, 1.7)) + Vector3(0, 0, rng.randf_range(-0.5, 0.5))
			var w: float = rng.randf_range(0.45, 1.15)
			var l: float = rng.randf_range(8.5, 12.0)
			var b: int = v.size()
			v.append_array([q - side * w, q + side * w, q + dir * l + side * w * 0.55, q + dir * l - side * w * 0.55])
			uv.append_array([Vector2(0, 0), Vector2(1, 0), Vector2(1, 1), Vector2(0, 1)])
			var ph: Color = Color(rng.randf(), 0, 0)
			c.append_array([ph, ph, ph, ph])
			idx.append_array([b, b + 1, b + 2, b, b + 2, b + 3])
	var arr: Array = []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = v
	arr[Mesh.ARRAY_TEX_UV] = uv
	arr[Mesh.ARRAY_COLOR] = c
	arr[Mesh.ARRAY_INDEX] = idx
	var m: ArrayMesh = ArrayMesh.new()
	m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	shaft = ShaderMaterial.new()
	shaft.shader = load("res://world/shaft.gdshader")
	var n: MeshInstance3D = MeshInstance3D.new()
	n.mesh = m
	n.material_override = shaft
	n.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	n.layers = 2
	add_child(n)
	beams = n


func apply_quality() -> void:
	motes.amount = 12 if Settings.low else 26
	for i: int in layers.size():
		layers[i].visible = Settings.values["haze"] and (i == 0 or not Settings.low)
	if beams:
		beams.visible = Settings.values["haze"]


## day 0 到 1 是天色亮度
func refresh(day: float) -> void:
	var p: Player = stage.player
	var dark: bool = stage.data.get("dark", false)
	for i: int in mists.size():
		layers[i].position.x = stage.cam.position.x
		layers[i].position.z = stage.cam.position.z - 11.0
		var c: Color = Color(look["mist"][0])
		mists[i].set_shader_parameter("tint", c.darkened(0.45) if dark else Color("#34406a").lerp(c, day))
		mists[i].set_shader_parameter("amount", float(look["mist"][1]) * (1.0 if i == 0 else 0.45) * (1.25 if day < 0.4 and not dark else 1.0))
		mists[i].set_shader_parameter("hero", p.position)
	if shaft:
		shaft.set_shader_parameter("tint", Color(look["shaft"][0]) if day > 0.45 or dark else Color("#8ea4f0"))
		shaft.set_shader_parameter("amount", float(look["shaft"][1]) * (1.0 if dark else lerpf(0.55, 1.0, day)))
	motes.position = p.position + Vector3(0, 1.8, 0)
	screen.set_shader_parameter("hurt", clampf(p.flash, 0.0, 1.0))
	var r: float = p.hp / maxf(1.0, p.max_hp)
	screen.set_shader_parameter("danger", 0.0 if stage.safe or p.dead else clampf((0.32 - r) / 0.2, 0.0, 1.0))
