class_name BladeTrail
extends MeshInstance3D
## 刀光：記住刀身最近幾格的位置，補成平滑的彎帶，很快淡出。

const LIFE: float = 0.17
var pts: Array[Array] = []      # [刀根, 刀尖, 時間]
var clock: float = 0.0
var tint: Color = Color("#eaf2ff")
var im: ImmediateMesh = ImmediateMesh.new()
static var _mat: StandardMaterial3D


func _init() -> void:
	mesh = im
	top_level = true
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	if _mat == null:
		_mat = StandardMaterial3D.new()
		_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		_mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
		_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
		_mat.vertex_color_use_as_albedo = true
	material_override = _mat


func step(dt: float, on: bool, root: Vector3, tip: Vector3) -> void:
	clock += dt
	if on and (pts.is_empty() or (pts[-1][1] as Vector3).distance_squared_to(tip) > 0.0004):
		if not pts.is_empty() and (pts[-1][1] as Vector3).distance_to(tip) > 3.0:
			pts.clear()
		pts.append([root, tip, clock])
	while not pts.is_empty() and clock - float(pts[0][2]) > LIFE:
		pts.pop_front()
	im.clear_surfaces()
	if pts.size() < 2:
		return
	global_transform = Transform3D.IDENTITY
	im.surface_begin(Mesh.PRIMITIVE_TRIANGLE_STRIP)
	var n: int = pts.size()
	for i: int in n - 1:
		for k: int in 4 if i < n - 2 else 5:
			var t: float = k / 4.0
			var a: float = 1.0 - (clock - lerpf(pts[i][2], pts[i + 1][2], t)) / LIFE
			var c: Color = Color(tint, clampf(a, 0.0, 1.0) * 0.75)
			var p: Array = [pts[maxi(i - 1, 0)], pts[i], pts[i + 1], pts[mini(i + 2, n - 1)]]
			im.surface_set_color(Color(c, c.a * 0.1))
			im.surface_add_vertex((p[1][0] as Vector3).cubic_interpolate(p[2][0], p[0][0], p[3][0], t))
			im.surface_set_color(c)
			im.surface_add_vertex((p[1][1] as Vector3).cubic_interpolate(p[2][1], p[0][1], p[3][1], t))
	im.surface_end()
