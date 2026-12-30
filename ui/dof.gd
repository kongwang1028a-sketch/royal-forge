class_name Dof
extends CanvasLayer
## 電影景深。用在對話、頭目登場、鍛造特寫；沒有作用時完全不繪製。

var rect: ColorRect
var m: ShaderMaterial
var k: float = 0.0


func _init() -> void:
	layer = 0
	m = ShaderMaterial.new()
	m.shader = load("res://ui/dof.gdshader")
	rect = ColorRect.new()
	rect.material = m
	rect.set_anchors_preset(Control.PRESET_FULL_RECT)
	rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	rect.visible = false
	add_child(rect)


## on：要不要模糊；at：對焦的世界座標；inner：清楚範圍；power：模糊強度
func step(dt: float, on: bool, cam: Camera3D, at: Vector3, inner: Vector2, power: float = 1.0) -> void:
	k = move_toward(k, 1.0 if on and Settings.rich and Plus.on("dof") else 0.0, dt * 2.6)
	rect.visible = k > 0.01
	if not rect.visible:
		return
	if on:
		m.set_shader_parameter("center", cam.unproject_position(at) / cam.get_viewport().get_visible_rect().size)
		m.set_shader_parameter("inner", inner)
	m.set_shader_parameter("amount", smoothstep(0.0, 1.0, k) * power)
	m.set_shader_parameter("taps", 7 if Settings.low else 16)
