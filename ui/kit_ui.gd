class_name UiKit
extends RefCounted
## 介面樣式與小工具，和鍛造室共用同一套外觀。

const INK: Color = Color("#f6ead8")
const MUTED: Color = Color("#bfae9c")
const HOT: Color = Color("#ffb052")
const GOOD: Color = Color("#8fd49a")
const BAD: Color = Color("#ff8067")
const PANEL: Color = Color(0.085, 0.066, 0.075, 0.94)


static func serif() -> Font: return load("res://assets/fonts/NotoSerifTC-Bold.otf")
static func bold() -> Font: return load("res://assets/fonts/NotoSansTC-Bold.otf")


static func flat(c: Color, radius: int = 10, pad: int = 22, border: Color = Color.TRANSPARENT, bw: int = 0) -> StyleBoxFlat:
	var s: StyleBoxFlat = StyleBoxFlat.new()
	s.bg_color = c
	s.set_corner_radius_all(radius)
	s.set_content_margin_all(pad)
	s.border_color = border
	s.set_border_width_all(bw)
	return s


static func theme() -> Theme:
	var t: Theme = Theme.new()
	t.default_font = load("res://assets/fonts/NotoSansTC-Regular.otf")
	t.default_font_size = 24
	t.set_color("font_color", "Label", INK)
	for k: Array in [["normal", "#2c2124", "#4a3a36"], ["hover", "#4b332e", "#a87a50"], ["pressed", "#7a4a30", "#ffb052"], ["disabled", "#1e181b", "#2e2628"], ["hover_pressed", "#7a4a30", "#ffb052"]]:
		var s: StyleBoxFlat = flat(Color(k[1]), 7, 10, Color(k[2]), 2)
		s.content_margin_left = 20
		s.content_margin_right = 20
		t.set_stylebox(k[0], "Button", s)
	t.set_stylebox("focus", "Button", flat(Color(1, 0.69, 0.32, 0.16), 7, 10, HOT, 3))
	for k: String in ["font_color", "font_hover_color", "font_pressed_color", "font_focus_color", "font_hover_pressed_color"]:
		t.set_color(k, "Button", INK)
	t.set_color("font_disabled_color", "Button", Color("#7d6f68"))
	t.set_stylebox("panel", "PanelContainer", flat(PANEL, 12, 24, Color("#5b4338"), 2))
	t.set_stylebox("background", "ProgressBar", flat(Color(0.12, 0.09, 0.1, 0.85), 5, 0, Color("#54423c"), 1))
	t.set_stylebox("fill", "ProgressBar", flat(HOT, 5, 0))
	var g: StyleBoxFlat = flat(Color("#2d2224"), 6, 0)
	g.content_margin_top = 6
	g.content_margin_bottom = 6
	t.set_stylebox("slider", "HSlider", g)
	t.set_stylebox("grabber_area", "HSlider", flat(HOT.darkened(0.2), 6, 0))
	t.set_stylebox("grabber_area_highlight", "HSlider", flat(HOT, 6, 0))
	return t


static func label(text: String, size: int = 24, c: Color = INK, font: Font = null, outline: bool = false) -> Label:
	var l: Label = Label.new()
	l.text = text
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", c)
	if font:
		l.add_theme_font_override("font", font)
	if outline:
		l.add_theme_constant_override("outline_size", 9)
		l.add_theme_color_override("font_outline_color", Color(0.05, 0.03, 0.04, 0.9))
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return l


## 視窗右上角的關閉鍵
static func cross(cb: Callable) -> Button:
	var b: Button = Button.new()
	b.focus_mode = Control.FOCUS_NONE
	b.custom_minimum_size = Vector2.ONE * (74 if Settings.touch else 56)
	b.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	b.tooltip_text = "關閉"
	b.pressed.connect(cb)
	b.draw.connect(func() -> void:
		var m: Vector2 = b.size * 0.5
		var r: float = b.size.y * 0.17
		for d: Vector2 in [Vector2(r, r), Vector2(r, -r)]:
			b.draw_line(m - d, m + d, HOT if b.is_hovered() else INK, 4.0, true))
	return b


static func dock(parent: Control, c: Control, h: int, v: int, m: Array) -> MarginContainer:
	var box: MarginContainer = MarginContainer.new()
	box.set_anchors_preset(Control.PRESET_FULL_RECT)
	box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	for i: int in 4:
		box.add_theme_constant_override(["margin_left", "margin_top", "margin_right", "margin_bottom"][i], m[i])
	c.size_flags_horizontal = h
	c.size_flags_vertical = v
	parent.add_child(box)
	box.add_child(c)
	return box
