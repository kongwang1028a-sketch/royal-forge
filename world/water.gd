class_name Water
extends Node3D
## 水窪與平面反射（Planar Reflections）。鏡射攝影機只在高畫質、而且畫面裡看得到水時才繪製。

const GROUND_LAYER: int = 2      # 地面、霧、名牌在這一層，反射時不畫

var stage: Stage
var m: ShaderMaterial
var view: SubViewport
var eye: Camera3D
var boxes: Array[AABB] = []
var last: Vector3


static func create(s: Stage) -> Water:
	var w: Water = Water.new()
	w.stage = s
	var st: SurfaceTool = SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i: int in s.data["ponds"].size():
		var p: Array = s.data["ponds"][i]
		var c: Vector3 = Vector3(p[0], 0, p[1])
		w.boxes.append(AABB(c - Vector3(p[2], 0, p[3]) * 1.2, Vector3(p[2], 0.05, p[3]) * 2.4))
		for j: int in 40:
			var tri: Array = [c]
			for q: int in [j, j + 1]:
				var a: float = TAU * q / 40.0
				var r: float = 1.0 + 0.12 * sin(a * 3.0 + i * 2.0) + 0.06 * sin(a * 7.0 + i)
				tri.append(c + Vector3(cos(a) * p[2] * r, 0, sin(a) * p[3] * r))
			for v: int in 3:
				st.set_color(Color(1.0 if v == 0 else 0.0, 0, 0))      # 到岸邊的距離
				st.set_normal(Vector3.UP)
				st.add_vertex(tri[v])
	w.m = ShaderMaterial.new()
	w.m.shader = load("res://world/water.gdshader")
	if s.data.has("water"):
		w.m.set_shader_parameter("tint", Color(s.data["water"]))
	w.m.render_priority = -10
	var mi: MeshInstance3D = Kit.add(w, st.commit(), w.m, Vector3(0, 0.022, 0), Vector3.ZERO, false)
	mi.layers = GROUND_LAYER
	return w


var beat: int = 0

func apply_quality() -> void:
	var on: bool = Settings.rich and Plus.on("water")
	m.set_shader_parameter("real", 1.0 if on else 0.0)
	if on and view == null:
		view = SubViewport.new()
		view.render_target_update_mode = SubViewport.UPDATE_DISABLED
		view.positional_shadow_atlas_size = 0
		add_child(view)
		eye = Camera3D.new()
		eye.cull_mask = 1
		eye.far = 34.0
		var e: Environment = Environment.new()
		e.background_mode = Environment.BG_COLOR
		e.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
		eye.environment = e
		view.add_child(eye)
		eye.current = true
		m.set_shader_parameter("mirror", view.get_texture())
	elif not on and view:
		m.set_shader_parameter("mirror", null)
		view.queue_free()
		view = null


## 攝影機以水面為鏡，翻到地面下往上看；上下顛倒由材質翻回來
func step(dt: float) -> void:
	var p: Vector3 = stage.player.position
	var moving: float = clampf(last.distance_to(p) / maxf(dt, 0.001) / 4.0, 0.0, 1.0)
	last = p
	m.set_shader_parameter("hero", p)
	var w: Variant = m.get_shader_parameter("wake")
	m.set_shader_parameter("wake", lerpf(float(w) if w != null else 0.0, moving, 1.0 - exp(-5.0 * dt)))
	m.set_shader_parameter("sky", stage.env.background_color.lerp(Color("#a9b8b0"), 0.6) * lerpf(0.35, 1.0, stage.daylight))
	if view == null:
		return
	var c: Camera3D = stage.cam
	var seen: bool = boxes.any(func(b: AABB) -> bool: return c.is_position_behind(b.get_center()) == false and _in_view(c, b))
	beat += 1      # 倒影隔格更新，看不出差別，負擔減半
	view.render_target_update_mode = SubViewport.UPDATE_ONCE if seen and beat % 2 == 0 else SubViewport.UPDATE_DISABLED
	if not seen or beat % 2 == 1:
		return
	var win: Vector2 = Vector2(c.get_viewport().get_visible_rect().size)
	var size: Vector2i = Vector2i(win * minf(1.0, 420.0 / win.y))
	if view.size != size:
		view.size = size
	var b: Basis = c.global_basis
	var f: Callable = func(v: Vector3) -> Vector3: return Vector3(v.x, -v.y, v.z)
	eye.global_transform = Transform3D(Basis(f.call(b.x), -f.call(b.y), f.call(b.z)), f.call(c.global_position))
	eye.fov = c.fov
	eye.h_offset = c.h_offset
	eye.v_offset = -c.v_offset
	var e: Environment = eye.environment
	e.background_color = stage.env.background_color.lerp(Color("#b4c4c0"), 0.42) * lerpf(0.35, 1.0, stage.daylight)
	e.ambient_light_color = stage.env.ambient_light_color
	e.ambient_light_energy = stage.env.ambient_light_energy


func _in_view(c: Camera3D, b: AABB) -> bool:
	var r: Rect2 = c.get_viewport().get_visible_rect()
	var s: Rect2 = Rect2(c.unproject_position(b.position), Vector2.ZERO)
	for i: int in [1, 4, 5]:
		s = s.expand(c.unproject_position(b.get_endpoint(i)))
	return r.intersects(s)
