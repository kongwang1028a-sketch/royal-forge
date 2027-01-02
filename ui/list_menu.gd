class_name ListMenu
extends CanvasLayer
## 所有選單共用的清單視窗。左邊是選項，右邊是說明。支援滑鼠、鍵盤、手把。
## 每一列：{text, right, desc, off, cb, head}

signal closed

var root: ColorRect
var title: Label
var info: Label
var list: VBoxContainer
var desc: Label
var scroll: ScrollContainer
var on_close: Callable
var is_open: bool = false
var custom: Control
var last_index: int = 0
var confirm: Button
var closer: Button         # 觸控：固定在右上角的返回鍵
var cross: Button          # 滑鼠：視窗右上角的關閉鍵
var sel: int = -1          # 觸控：目前選到的列，再點一次才執行
var sel_btn: Button


func _ready() -> void:
	layer = 10
	root = ColorRect.new()
	root.color = Color(0.02, 0.01, 0.02, 0.62)
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.theme = UiKit.theme()
	root.visible = false
	add_child(root)
	var p: PanelContainer = PanelContainer.new()
	UiKit.dock(root, p, Control.SIZE_SHRINK_CENTER, Control.SIZE_SHRINK_CENTER, [0, 0, 0, 0])
	var v: VBoxContainer = VBoxContainer.new()
	v.add_theme_constant_override("separation", 12)
	p.add_child(v)
	title = UiKit.label("", 42, UiKit.INK, UiKit.serif())
	var head: HBoxContainer = HBoxContainer.new()
	v.add_child(head)
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(title)
	closer = Button.new()
	closer.custom_minimum_size = Vector2(190, 70)
	closer.focus_mode = Control.FOCUS_NONE
	closer.pressed.connect(func() -> void:
		Audio.play("click")
		close())
	head.add_child(closer)
	cross = UiKit.cross(func() -> void:
		Audio.play("click")
		close())
	head.add_child(cross)
	info = UiKit.label("", 23, UiKit.HOT, UiKit.bold())
	info.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	info.custom_minimum_size.x = 1190
	v.add_child(info)
	var h: HBoxContainer = HBoxContainer.new()
	h.add_theme_constant_override("separation", 26)
	v.add_child(h)
	scroll = ScrollContainer.new()
	scroll.custom_minimum_size = Vector2(690, 520)
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.follow_focus = true
	h.add_child(scroll)
	list = VBoxContainer.new()
	list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	list.add_theme_constant_override("separation", 7)
	scroll.add_child(list)
	desc = UiKit.label("", 24, Color("#e6d6c0"))
	desc.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	desc.custom_minimum_size = Vector2(470, 0)
	desc.add_theme_constant_override("line_spacing", 9)
	var side: VBoxContainer = VBoxContainer.new()
	side.add_theme_constant_override("separation", 16)
	h.add_child(side)
	desc.size_flags_vertical = Control.SIZE_EXPAND_FILL
	side.add_child(desc)
	confirm = Button.new()
	confirm.custom_minimum_size.y = 84
	confirm.focus_mode = Control.FOCUS_NONE
	confirm.add_theme_font_override("font", UiKit.bold())
	confirm.add_theme_stylebox_override("normal", UiKit.flat(Color("#b8521d"), 8, 16, UiKit.HOT, 2))
	confirm.clip_text = true
	confirm.pressed.connect(func() -> void:
		if is_instance_valid(sel_btn) and not sel_btn.disabled:
			sel_btn.pressed.emit())
	side.add_child(confirm)


func open(t: String, i: String, rows: Array, close_text: String = "關閉", after: Callable = Callable()) -> void:
	var same: bool = is_open and title.text == t
	is_open = true
	root.visible = true
	title.text = t
	info.text = i
	info.visible = i != ""
	desc.text = ""
	on_close = after
	confirm.visible = false
	sel = -1
	scroll.custom_minimum_size.y = 450 if Settings.touch else 520
	scroll.scroll_deadzone = 14 if Settings.touch else 0
	for c: Node in list.get_children():
		list.remove_child(c)
		c.queue_free()
	var first: Button = null
	closer.visible = Settings.touch and close_text != ""
	closer.text = close_text
	cross.visible = not Settings.touch and close_text != ""
	cross.tooltip_text = close_text
	if close_text != "" and not Settings.touch:
		rows = rows + [{"text": close_text, "cb": close}]
	var n: int = 0
	for r: Dictionary in rows:
		if r.has("head"):
			list.add_child(UiKit.label(r["head"], 22, UiKit.MUTED, UiKit.bold()))
			continue
		var b: Button = Button.new()
		b.text = r["text"]
		b.alignment = HORIZONTAL_ALIGNMENT_LEFT
		b.disabled = r.get("off", false)
		b.focus_mode = Control.FOCUS_ALL
		b.custom_minimum_size.y = 74 if Settings.touch else 50
		b.mouse_filter = Control.MOUSE_FILTER_PASS      # 讓手指可以拖動清單
		if r.has("right"):
			var l: Label = UiKit.label(r["right"], 23, UiKit.HOT if not b.disabled else UiKit.MUTED, UiKit.bold())
			l.set_anchors_preset(Control.PRESET_FULL_RECT)
			l.offset_right = -20
			l.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
			l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
			b.add_child(l)
		var d: String = r.get("desc", "")
		b.focus_entered.connect(func() -> void: desc.text = d)
		b.mouse_entered.connect(func() -> void:
			desc.text = d
			if b.disabled:
				confirm.visible = false)
		b.set_meta("go", r.has("cb"))
		var idx: int = n
		b.pressed.connect(func() -> void:
			if Settings.touch and d != "" and sel != idx:      # 手指沒有「滑過」：先看說明，再點一次執行
				_select(idx, b, d)
				Audio.play("click", -8.0)
				return
			last_index = idx
			Audio.play("click")
			if r.has("cb"):
				(r["cb"] as Callable).call())
		list.add_child(b)
		if first == null and not b.disabled and (not same or n >= last_index):
			first = b
			_select(idx, b, d)
		n += 1
	if first == null:
		first = list.get_child(list.get_child_count() - 1) as Button if list.get_child_count() > 0 else null
	if first:
		first.grab_focus.call_deferred()


func _select(i: int, b: Button, d: String) -> void:
	sel = i
	sel_btn = b
	desc.text = d
	confirm.visible = Settings.touch and d != "" and b.get_meta("go", true)
	confirm.text = "確定：" + b.text


func close() -> void:
	if not is_open:
		return
	is_open = false
	root.visible = false
	last_index = 0
	for b: Node in list.get_children():
		if b is Button:
			(b as Button).disabled = true
	var c: Callable = on_close
	on_close = Callable()
	closed.emit()
	if c.is_valid():
		c.call()


func ask(t: String, i: String, yes: String, cb: Callable) -> void:
	open(t, i, [{"text": yes, "cb": func() -> void:
		close()
		cb.call()}], "取消")
