class_name ForgeUI
extends CanvasLayer
## 全部介面。只發出訊號，不直接改遊戲狀態。

signal weapon_chosen(id: String)
signal smelt_pressed(charcoal: int, air: float)
signal action(name: String)

const STEPS: Array[String] = ["冶煉", "加熱", "敲打", "正火", "淬火", "回火", "研磨"]
const INK: Color = Color("#f6ead8")
const MUTED: Color = Color("#bfae9c")
const HOT: Color = Color("#ffb052")
const GOOD: Color = Color("#8fd49a")
const BAD: Color = Color("#ff8067")
const PANEL: Color = Color(0.085, 0.066, 0.075, 0.93)

var serif: Font = preload("res://assets/fonts/NotoSerifTC-Bold.otf")
var bold: Font = preload("res://assets/fonts/NotoSansTC-Bold.otf")
var root: Control
var steps_box: HBoxContainer
var step_labels: Array[Label] = []
var note_panel: PanelContainer
var note_title: Label
var note_head: Label
var note_body: Label
var note_swatches: VBoxContainer
var status_panel: PanelContainer
var status: Dictionary = {}
var swatch: Panel
var swatch_style: StyleBoxFlat
var swatch_text: Label
var bottom: PanelContainer
var bottom_box: VBoxContainer
var gauge: ForgeGauge
var toast_label: Label
var warning: Label
var overlay: Control
var settings_panel: Control
var _toast_tween: Tween
var hold_button: Button
var story: bool = false
var terse: bool = false          # 教學時收起長篇筆記，只留色票
var show_temp: float = -1.0


func _ready() -> void:
	root = Control.new()
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.theme = _theme()
	add_child(root)
	gauge = ForgeGauge.new()
	gauge.set_anchors_preset(Control.PRESET_FULL_RECT)
	gauge.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(gauge)
	_build_steps()
	_build_note()
	_build_status()
	_build_bottom()
	toast_label = _label("", 58, INK, serif)
	_outline(toast_label)
	_dock(toast_label, Control.SIZE_SHRINK_CENTER, Control.SIZE_SHRINK_BEGIN, [0, 205, 0, 0])
	warning = _label("", 32, BAD, bold)
	_outline(warning)
	_dock(warning, Control.SIZE_SHRINK_CENTER, Control.SIZE_SHRINK_BEGIN, [0, 140, 0, 0])


## 用全畫面的 MarginContainer 停靠，內容變大時會自動往正確方向長
func _dock(c: Control, h: int, v: int, m: Array = [36, 28, 36, 34], parent: Control = null) -> MarginContainer:
	var box: MarginContainer = MarginContainer.new()
	box.set_anchors_preset(Control.PRESET_FULL_RECT)
	box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	for i: int in 4:
		box.add_theme_constant_override(["margin_left", "margin_top", "margin_right", "margin_bottom"][i], m[i])
	c.size_flags_horizontal = h
	c.size_flags_vertical = v
	(parent if parent else root).add_child(box)
	box.add_child(c)
	return box


func _outline(l: Label) -> void:
	l.add_theme_constant_override("outline_size", 14)
	l.add_theme_color_override("font_outline_color", Color(0.05, 0.03, 0.04, 0.9))


func _flat(c: Color, radius: int = 10, pad: int = 24, border: Color = Color.TRANSPARENT, bw: int = 0) -> StyleBoxFlat:
	var s: StyleBoxFlat = StyleBoxFlat.new()
	s.bg_color = c
	s.set_corner_radius_all(radius)
	s.set_content_margin_all(pad)
	s.border_color = border
	s.set_border_width_all(bw)
	return s


func _theme() -> Theme:
	var t: Theme = Theme.new()
	t.default_font = preload("res://assets/fonts/NotoSansTC-Regular.otf")
	t.default_font_size = 24
	t.set_color("font_color", "Label", INK)
	var states: Dictionary = {"normal": Color("#3b2a2a"), "hover": Color("#553a34"), "pressed": Color("#7a4a30"), "disabled": Color("#2a2224"), "hover_pressed": Color("#7a4a30")}
	for k: String in states:
		var s: StyleBoxFlat = _flat(states[k], 8, 14, Color("#8a6446") if k != "disabled" else Color("#3d3233"), 2)
		s.content_margin_left = 26
		s.content_margin_right = 26
		t.set_stylebox(k, "Button", s)
	t.set_stylebox("focus", "Button", _flat(Color.TRANSPARENT, 8, 14, HOT, 3))
	for k: String in ["font_color", "font_hover_color", "font_pressed_color", "font_focus_color", "font_hover_pressed_color"]:
		t.set_color(k, "Button", INK)
	t.set_color("font_disabled_color", "Button", Color("#85766d"))
	t.set_stylebox("panel", "PanelContainer", _flat(PANEL, 12, 26, Color("#5b4338"), 2))
	t.set_stylebox("background", "ProgressBar", _flat(Color("#2d2224"), 6, 0))
	t.set_stylebox("fill", "ProgressBar", _flat(HOT, 6, 0))
	for k: String in ["font_color", "font_hover_color", "font_pressed_color", "font_hover_pressed_color", "font_focus_color"]:
		t.set_color(k, "CheckButton", INK)
	var groove: StyleBoxFlat = _flat(Color("#2d2224"), 6, 0)
	groove.content_margin_top = 6
	groove.content_margin_bottom = 6
	t.set_stylebox("slider", "HSlider", groove)
	t.set_stylebox("grabber_area", "HSlider", _flat(HOT.darkened(0.2), 6, 0))
	t.set_stylebox("grabber_area_highlight", "HSlider", _flat(HOT, 6, 0))
	return t


func _label(text: String, size: int = 24, color: Color = INK, font: Font = null) -> Label:
	var l: Label = Label.new()
	l.text = text
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", color)
	if font:
		l.add_theme_font_override("font", font)
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return l


func _wrap(l: Label, width: float) -> Label:
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.custom_minimum_size.x = width
	l.add_theme_constant_override("line_spacing", 7)
	return l


func button(text: String, act: String, primary: bool = false) -> Button:
	var b: Button = Button.new()
	b.text = text
	if Settings.touch:
		for k: String in ["　空白鍵", "　E", "　M", "　Tab"]:
			b.text = b.text.trim_suffix(k)
		b.custom_minimum_size = Vector2(150, 84)
	b.focus_mode = Control.FOCUS_NONE
	b.set_meta("act", act)
	if act == "strike":
		b.action_mode = BaseButton.ACTION_MODE_BUTTON_PRESS  # 按下就算，不等放開，節奏才準
	b.add_theme_font_override("font", bold)
	b.add_theme_font_size_override("font_size", 28 if Settings.touch else 25)
	if primary:
		b.add_theme_stylebox_override("normal", _flat(Color("#b8521d"), 8, 16, Color("#ffb052"), 2))
		b.add_theme_stylebox_override("hover", _flat(Color("#d2662a"), 8, 16, Color("#ffcf8d"), 2))
		b.add_theme_stylebox_override("pressed", _flat(Color("#8c3c14"), 8, 16, Color("#ffb052"), 2))
	if act != "":
		b.pressed.connect(func() -> void:
			if act != "strike":
				Audio.play("click")
			action.emit(act))
	return b


func _build_steps() -> void:
	var p: PanelContainer = PanelContainer.new()
	p.add_theme_stylebox_override("panel", _flat(PANEL, 12, 16))
	_dock(p, Control.SIZE_SHRINK_CENTER, Control.SIZE_SHRINK_BEGIN)
	steps_box = HBoxContainer.new()
	steps_box.add_theme_constant_override("separation", 34)
	p.add_child(steps_box)
	for s: String in STEPS:
		var l: Label = _label(s, 26, MUTED, bold)
		steps_box.add_child(l)
		step_labels.append(l)
	var gear: Button = button("設定", "settings")
	_dock(gear, Control.SIZE_SHRINK_END, Control.SIZE_SHRINK_BEGIN)


func set_step(i: int) -> void:
	steps_box.get_parent().visible = i >= 0
	for k: int in step_labels.size():
		step_labels[k].add_theme_color_override("font_color", HOT if k == i else (INK if k < i else Color("#7f7069")))
		step_labels[k].text = ("● " if k == i else ("✓ " if k < i else "")) + STEPS[k]


func _build_note() -> void:
	note_panel = PanelContainer.new()
	var paper: StyleBoxFlat = _flat(Color("#e6d3ae"), 6, 26, Color("#a98958"), 2)
	note_panel.add_theme_stylebox_override("panel", paper)
	_dock(note_panel, Control.SIZE_SHRINK_BEGIN, Control.SIZE_SHRINK_BEGIN, [36, 100 if Settings.touch else 116, 0, 0])
	note_panel.gui_input.connect(func(e: InputEvent) -> void:
		if Settings.touch and e is InputEventMouseButton and e.pressed:
			fold_note(note_body.visible))
	var v: VBoxContainer = VBoxContainer.new()
	v.add_theme_constant_override("separation", 12)
	note_panel.add_child(v)
	note_head = _label("祖父的筆記", 21, Color("#7d5a30"), bold)
	v.add_child(note_head)
	note_title = _label("", 32, Color("#35200f"), serif)
	v.add_child(note_title)
	note_body = _wrap(_label("", 23, Color("#3d2a18")), 350)
	v.add_child(note_body)
	note_swatches = VBoxContainer.new()
	note_swatches.add_theme_constant_override("separation", 6)
	v.add_child(note_swatches)


## 觸控時筆記可以點一下收起，開始操作後也會自動收起，色票會留著
func fold_note(fold: bool) -> void:
	if note_body.visible == fold:
		note_body.visible = not fold
	note_head.text = "祖父的筆記" + ("" if not Settings.touch else ("　＋ 點開說明" if fold else "　－ 點一下收起"))


func set_note(title: String, body: String, colors: Array = []) -> void:
	note_panel.visible = title != ""
	note_title.text = title
	note_body.text = body
	fold_note(terse)
	for c: Node in note_swatches.get_children():
		note_swatches.remove_child(c)
		c.queue_free()
	for row: Array in colors:
		var h: HBoxContainer = HBoxContainer.new()
		h.add_theme_constant_override("separation", 12)
		var chip: Panel = Panel.new()
		chip.custom_minimum_size = Vector2(46, 28)
		chip.add_theme_stylebox_override("panel", _flat(row[0], 4, 0, Color("#4d3a22"), 1))
		h.add_child(chip)
		h.add_child(_label(row[1], 21, Color("#3d2a18"), bold if row.size() > 2 else null))
		note_swatches.add_child(h)


func _build_status() -> void:
	status_panel = PanelContainer.new()
	_dock(status_panel, Control.SIZE_SHRINK_END, Control.SIZE_SHRINK_BEGIN, [0, 128 if Settings.touch else 116, 36, 0])
	var v: VBoxContainer = VBoxContainer.new()
	v.custom_minimum_size.x = 290
	v.add_theme_constant_override("separation", 10)
	status_panel.add_child(v)
	status["title"] = _label("", 32, INK, serif)
	v.add_child(status["title"])
	status["carbon"] = _label("", 22, MUTED)
	v.add_child(status["carbon"])
	for k: Array in [["shape", "成形進度"], ["purity", "純度"], ["integrity", "完整度"]]:
		var h: HBoxContainer = HBoxContainer.new()
		var name_l: Label = _label(k[1], 22, INK)
		name_l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		h.add_child(name_l)
		var val: Label = _label("", 22, INK, bold)
		h.add_child(val)
		v.add_child(h)
		var bar: ProgressBar = ProgressBar.new()
		bar.show_percentage = false
		bar.custom_minimum_size.y = 12
		v.add_child(bar)
		status[k[0]] = bar
		status[k[0] + "_v"] = val
	(status["integrity"] as ProgressBar).add_theme_stylebox_override("fill", _flat(GOOD, 6, 0))
	(status["purity"] as ProgressBar).add_theme_stylebox_override("fill", _flat(Color("#8db7df"), 6, 0))
	var gap: Control = Control.new()
	gap.custom_minimum_size.y = 4
	v.add_child(gap)
	status["swatch_title"] = _label("鋼的顏色", 22, INK)
	v.add_child(status["swatch_title"])
	swatch = Panel.new()
	swatch.custom_minimum_size.y = 64
	swatch_style = _flat(Color.BLACK, 6, 0, Color("#8a6446"), 2)
	swatch.add_theme_stylebox_override("panel", swatch_style)
	v.add_child(swatch)
	swatch_text = _label("", 21, INK, bold)
	v.add_child(swatch_text)
	if Settings.touch:      # 色塊最重要，放到最上面，才不會被下方按鈕擋住
		for i: int in 3:
			v.move_child([status["swatch_title"], swatch, swatch_text][i], 1 + i)
		status["carbon"].visible = false
		status["purity"].visible = false
		(status["purity_v"] as Label).get_parent().visible = false


func update_status(s: ForgeSession, color: Color, color_name: String, show_swatch: bool) -> void:
	(status["title"] as Label).text = s.recipe["name"]
	(status["carbon"] as Label).text = "含碳量 %.2f%%" % s.carbon
	for k: Array in [["shape", s.progress], ["purity", s.purity * 100.0], ["integrity", s.integrity]]:
		(status[k[0]] as ProgressBar).value = k[1]
		(status[k[0] + "_v"] as Label).text = "%d" % roundi(k[1])
	(status["swatch_title"] as Label).visible = show_swatch
	swatch.visible = show_swatch
	swatch_style.bg_color = color
	swatch_text.visible = show_swatch and (Settings.values["color_label"] or show_temp >= 0.0)
	swatch_text.text = (color_name if Settings.values["color_label"] else "") + ("　%d°C" % roundi(show_temp) if show_temp >= 0.0 else "")


func _build_bottom() -> void:
	bottom = PanelContainer.new()
	_dock(bottom, Control.SIZE_SHRINK_END if Settings.touch else Control.SIZE_SHRINK_CENTER, Control.SIZE_SHRINK_END, [20, 28, 20, 20] if Settings.touch else [36, 28, 36, 34])
	bottom_box = VBoxContainer.new()
	bottom_box.add_theme_constant_override("separation", 16)
	bottom.add_child(bottom_box)


func clear_bottom() -> void:
	hold_button = null
	for c: Node in bottom_box.get_children():
		bottom_box.remove_child(c)
		c.queue_free()


func row() -> HBoxContainer:
	var h: HBoxContainer = HBoxContainer.new()
	h.alignment = BoxContainer.ALIGNMENT_CENTER
	h.add_theme_constant_override("separation", 18)
	bottom_box.add_child(h)
	return h


func find_button(act: String) -> Button:
	for h: Node in bottom_box.get_children():
		for b: Node in h.get_children():
			if b is Button and b.get_meta("act", "") == act:
				return b
	return null


func hint(text: String) -> Label:
	var l: Label = _label(text, 23, MUTED)
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	bottom_box.add_child(l)
	return l


## 按住型按鈕，和空白鍵相同
func add_hold(h: HBoxContainer, text: String) -> void:
	hold_button = button(text, "", true)
	hold_button.set_meta("act", "hold")
	if Settings.touch:
		hold_button.custom_minimum_size = Vector2(230, 104)
	h.add_child(hold_button)


func _process(_dt: float) -> void:
	bottom.modulate.a = 1.0 if bottom_box.get_child_count() > 0 else 0.0


func hold_pressed() -> bool:
	return hold_button != null and is_instance_valid(hold_button) and hold_button.button_pressed


func toast(text: String, color: Color = INK, time: float = 0.7) -> void:
	toast_label.text = text
	toast_label.modulate = Color(1, 1, 1, 1)
	toast_label.add_theme_color_override("font_color", color)
	if _toast_tween:
		_toast_tween.kill()
	_toast_tween = create_tween()
	_toast_tween.tween_interval(time)
	_toast_tween.tween_property(toast_label, "modulate:a", 0.0, 0.3)


# ---- 冶煉 ----
func show_smelt(sm: Dictionary) -> void:
	clear_bottom()
	var charcoal: HSlider = _slider(float(sm["charcoal_min"]), float(sm["charcoal_max"]), 1.0, 5.0)
	var air: HSlider = _slider(0.0, 1.0, 0.05, 0.55)
	charcoal.name = "Charcoal"
	air.name = "Air"
	var grid: GridContainer = GridContainer.new()
	grid.columns = 3
	grid.add_theme_constant_override("h_separation", 22)
	grid.add_theme_constant_override("v_separation", 14)
	bottom_box.add_child(grid)
	var cv: Label = _label("5 份", 26, HOT, bold)
	var av: Label = _label("0.55", 26, HOT, bold)
	cv.custom_minimum_size.x = 80
	av.custom_minimum_size.x = 80
	grid.add_child(_label("木炭", 26, INK, bold))
	grid.add_child(charcoal)
	grid.add_child(cv)
	grid.add_child(_label("風量", 26, INK, bold))
	grid.add_child(air)
	grid.add_child(av)
	charcoal.value_changed.connect(func(v: float) -> void: cv.text = "%d 份" % int(v))
	air.value_changed.connect(func(v: float) -> void: av.text = "%.2f" % v)
	var h: HBoxContainer = row()
	h.add_child(_label("鐵礦石固定 %d 份" % int(sm["ore"]), 23, MUTED))
	var b: Button = button("封爐冶煉", "", true)
	b.set_meta("act", "smelt")
	b.pressed.connect(func() -> void:
		Audio.play("click")
		smelt_pressed.emit(int(charcoal.value), air.value))
	h.add_child(b)


func _slider(lo: float, hi: float, step: float, v: float) -> HSlider:
	var s: HSlider = HSlider.new()
	s.min_value = lo
	s.max_value = hi
	s.step = step
	s.value = v
	s.custom_minimum_size = Vector2(520, 44)
	s.focus_mode = Control.FOCUS_NONE
	return s


# ---- 全畫面頁 ----
func close_overlay() -> void:
	if overlay:
		overlay.queue_free()
		overlay = null


func _overlay(dim: float, h: int, vert: int, m: Array) -> VBoxContainer:
	close_overlay()
	overlay = ColorRect.new()
	(overlay as ColorRect).color = Color(0.03, 0.02, 0.03, dim)
	overlay.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.add_child(overlay)
	var v: VBoxContainer = VBoxContainer.new()
	v.add_theme_constant_override("separation", 18)
	if dim > 0.0:
		_dock(v, h, vert, m, overlay)
	return v


func show_title(weapons: Dictionary, history: Array) -> void:
	var v: VBoxContainer = _overlay(0.28, Control.SIZE_SHRINK_BEGIN, Control.SIZE_SHRINK_CENTER, [120, 0, 0, 0])
	var t: Label = _label("鍛造練習", 92, INK, serif)
	_outline(t)
	v.add_child(t)
	var sub: Label = _label("祖父留下一間武器店，和一座還溫著的爐子。", 30, INK)
	_outline(sub)
	v.add_child(sub)
	var h: HBoxContainer = HBoxContainer.new()
	h.add_theme_constant_override("separation", 22)
	v.add_child(h)
	for id: String in ["dagger", "sword", "spear"]:
		var w: Dictionary = weapons[id]
		var b: Button = button("", "", id == "dagger")
		b.name = "Pick_" + id
		b.custom_minimum_size = Vector2(340 if Settings.touch else 390, 150)
		b.pressed.connect(func() -> void:
			Audio.play("click")
			weapon_chosen.emit(id))
		h.add_child(b)
		var bv: VBoxContainer = VBoxContainer.new()
		bv.set_anchors_preset(Control.PRESET_FULL_RECT)
		bv.alignment = BoxContainer.ALIGNMENT_CENTER
		bv.mouse_filter = Control.MOUSE_FILTER_IGNORE
		b.add_child(bv)
		for a: Array in [["打一把" + String(w["name"]), 38, INK, serif], [w["wish"], 23, Color("#f3dcc0"), null]]:
			var l: Label = _label(a[0], a[1], a[2], a[3])
			l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
			bv.add_child(l)
	if not history.is_empty():
		var line: Array[String] = []
		for r: Dictionary in history.slice(-5):
			line.append("%s %s" % [r["name"], r["grade"]])
		var hl: Label = _label("最近的作品：" + "　".join(line), 24, HOT)
		_outline(hl)
		v.add_child(hl)
	var back: Button = button("回主選單", "back_to_menu")
	back.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	v.add_child(back)
	var d: Label = _label("本遊戲簡化了鍛造過程，請勿據此實際操作。", 21, MUTED)
	_outline(d)
	v.add_child(d)


func show_result(s: ForgeSession, note: Dictionary, spare: int, redo: bool = false) -> void:
	var v: VBoxContainer = _overlay(0.0, 0, 0, [])
	overlay.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var p: PanelContainer = PanelContainer.new()
	p.add_child(v)
	_dock(p, Control.SIZE_SHRINK_CENTER, Control.SIZE_SHRINK_END, [36, 0, 36, 34], overlay)
	var r: Dictionary = s.result
	var top: HBoxContainer = HBoxContainer.new()
	top.add_theme_constant_override("separation", 34)
	v.add_child(top)
	var gc: Color = HOT if r["grade"] in ["S", "A"] else (INK if r["grade"] in ["B", "C"] else BAD)
	top.add_child(_label(r["grade"], 124, gc, serif))
	var mid: VBoxContainer = VBoxContainer.new()
	mid.alignment = BoxContainer.ALIGNMENT_CENTER
	mid.add_theme_constant_override("separation", 8)
	top.add_child(mid)
	if s is CraftSession:      # 這把武器獨有的長相
		mid.add_child(_label(String(r["trait"]) + String(s.recipe["name"]), 30, HOT, serif))
	var fine: bool = r["grade"] in ["S", "A"] and note["id"] != "fine"      # 打得好就先稱讚，再說還能怎麼進步
	mid.add_child(_label("打得漂亮" if fine else String(note["title"]), 38, INK, serif))
	mid.add_child(_wrap(_label(("還能更好：" if fine else "") + String(note["tip"]), 25, Color("#e2cfb8")), 780))
	mid.add_child(_label("品質 %.1f　　可賣 %d G" % [r["quality"], r["price"]], 27, HOT, bold))
	var g: HBoxContainer = HBoxContainer.new()
	g.add_theme_constant_override("separation", 40)
	v.add_child(g)
	var w: Dictionary = s.recipe
	var in_hrc: bool = float(r["hrc"]) >= float(w["hrc_min"]) and float(r["hrc"]) <= float(w["hrc_max"])
	for a: Array in [["硬度 HRC", r["hrc"], "目標 %d–%d" % [w["hrc_min"], w["hrc_max"]], in_hrc],
			["韌性", r["tough"], "至少 %d" % w["min_tough"], float(r["tough"]) >= float(w["min_tough"])],
			["鋒利度", r["sharp"], "滿分 100", true], ["形狀", s.shape_score(), "滿分 100", true],
			["純度", s.purity * 100.0, "滿分 100", true], ["完整度", s.integrity, "滿分 100", s.integrity > 80.0]]:
		var c: VBoxContainer = VBoxContainer.new()
		c.custom_minimum_size.x = 142
		c.add_child(_label(a[0], 22, MUTED))
		c.add_child(_label("%.1f" % a[1], 36, INK if a[3] else BAD, bold))
		c.add_child(_label(a[2], 20, MUTED))
		g.add_child(c)
	_result_buttons(v, spare, redo)


func show_scrap(reason: String, spare: int, redo: bool = false) -> void:
	var v: VBoxContainer = _overlay(0.55, Control.SIZE_SHRINK_CENTER, Control.SIZE_SHRINK_CENTER, [0, 0, 0, 0])
	for a: Array in [["這塊鋼報廢了", 76, BAD, serif], [reason, 30, INK, null]]:
		var l: Label = _label(a[0], a[1], a[2], a[3])
		l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		v.add_child(l)
	_result_buttons(v, spare, redo)


func _result_buttons(v: VBoxContainer, spare: int, redo: bool = false) -> void:
	var h: HBoxContainer = HBoxContainer.new()
	h.alignment = BoxContainer.ALIGNMENT_CENTER
	h.add_theme_constant_override("separation", 18)
	v.add_child(h)
	if redo:
		h.add_child(button("重打這一把　不花鋼錠和時間", "redo"))
	if story:
		h.add_child(button("完成　回到店裡" if not Game.away() else "完成　回到營地", "finish_story", true))
		return
	if spare > 0:
		h.add_child(button("用剩下的鋼錠再打一把", "again_ingot", true))
	h.add_child(button("重新冶煉", "again", spare == 0))
	h.add_child(button("換一種武器", "title"))


func toggle_settings() -> void:
	if settings_panel:
		settings_panel.queue_free()
		settings_panel = null
		return
	settings_panel = ColorRect.new()
	(settings_panel as ColorRect).color = Color(0.02, 0.01, 0.02, 0.66)
	settings_panel.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.add_child(settings_panel)
	var p: PanelContainer = PanelContainer.new()
	_dock(p, Control.SIZE_SHRINK_CENTER, Control.SIZE_SHRINK_CENTER, [0, 0, 0, 0], settings_panel)
	var v: VBoxContainer = VBoxContainer.new()
	v.custom_minimum_size.x = 640
	v.add_theme_constant_override("separation", 16)
	p.add_child(v)
	var head: HBoxContainer = HBoxContainer.new()
	var name_label: Label = _label("設定", 44, INK, serif)
	name_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(name_label)
	head.add_child(UiKit.cross(toggle_settings))
	v.add_child(head)
	var lv: Button = button("畫質：%s" % Settings.level_name(), "")
	lv.pressed.connect(func() -> void:
		Settings.put("quality", ["high", "low", "mid"][Settings.level()])      # 低→高→中→低
		lv.text = "畫質：%s" % Settings.level_name())
	v.add_child(lv)
	var teach: CheckButton = CheckButton.new()
	teach.text = "鍛造教學（下一把從頭帶一次）"
	teach.focus_mode = Control.FOCUS_NONE
	teach.button_pressed = int(Settings.values["forge_taught"]) < 3
	teach.toggled.connect(func(yes: bool) -> void: Settings.put("forge_taught", 0 if yes else 3))
	v.add_child(teach)
	for a: Array in [["color_label", "用文字標示鋼的顏色"], ["wide_timing", "放寬敲打與研磨判定"], ["shake", "畫面震動"]]:
		var c: CheckButton = CheckButton.new()
		c.text = a[1]
		c.focus_mode = Control.FOCUS_NONE
		c.button_pressed = Settings.values[a[0]]
		var key: String = a[0]
		c.toggled.connect(func(on: bool) -> void: Settings.put(key, on))
		v.add_child(c)
	var h: HBoxContainer = HBoxContainer.new()
	h.add_child(_label("音量　", 24))
	var s: HSlider = _slider(0.0, 1.0, 0.05, float(Settings.values["volume"]))
	s.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	s.custom_minimum_size.x = 300
	s.value_changed.connect(func(x: float) -> void: Settings.put("volume", x))
	h.add_child(s)
	v.add_child(h)
	var hb: HBoxContainer = HBoxContainer.new()
	hb.add_theme_constant_override("separation", 18)
	hb.add_child(button("繼續", "settings", true))
	if not story:
		hb.add_child(button("回到標題", "title_from_settings"))
	v.add_child(hb)
