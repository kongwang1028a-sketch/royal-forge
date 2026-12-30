class_name TouchPad
extends CanvasLayer
## 手機操作：左手浮動搖桿（推到底就奔跑），右手動作鍵。只送出與鍵盤相同的動作，不碰遊戲規則。

const STICK: float = 92.0
var pad: Control
var active: bool = false
var safe: bool = true
var prompt: String = ""
var stick_id: int = -1
var origin: Vector2
var knob: Vector2
var fingers: Dictionary = {}      # 手指 → 動作
var potions: int = 0
var locked: bool = false
var charge: float = 0.0


func _ready() -> void:
	layer = 6
	pad = Control.new()
	pad.set_anchors_preset(Control.PRESET_FULL_RECT)
	pad.mouse_filter = Control.MOUSE_FILTER_IGNORE
	pad.theme = UiKit.theme()
	pad.draw.connect(_draw_pad)
	add_child(pad)


func refresh(on: bool, stage: Stage, text: String) -> void:
	on = on and Settings.touch
	if active and not on:
		release()
	active = on
	visible = on
	if on:
		safe = stage.safe
		prompt = text
		potions = int(Game.st["potions"])
		locked = stage.player.lock != null
		charge = clampf(stage.player.charge / stage.player.charge_need(), 0.0, 1.0) if stage.player.state == "attack" and stage.player.held else 0.0
		pad.queue_redraw()


func release() -> void:
	_move(Vector2.ZERO, false)
	stick_id = -1
	for f: int in fingers:
		_send(fingers[f], false)
	fingers.clear()


## [動作, 中心, 半徑, 字]
func _buttons() -> Array:
	var s: Vector2 = pad.size
	var out: Array = [["menu", Vector2(s.x - 58, 56), 40.0, "選單"]]
	if not safe:
		out.append_array([["light", s - Vector2(140, 135), 78.0, "攻擊"], ["heavy", s - Vector2(308, 88), 54.0, "重擊"], ["roll", s - Vector2(282, 226), 56.0, "翻滾"],
			["potion", s - Vector2(152, 300), 44.0, "藥 %d" % potions], ["lock", s - Vector2(52, 268), 40.0, "鎖定"]])
	return out


func _pill() -> Rect2:
	var s: Vector2 = pad.size
	return Rect2(s.x - 400, s.y - 190, 360, 104) if safe else Rect2(s.x - 370, s.y - 446, 330, 80)


func _input(e: InputEvent) -> void:
	if not active:
		return
	if e is InputEventScreenTouch:
		if e.pressed:
			if prompt != "" and _pill().grow(12).has_point(e.position):
				fingers[e.index] = "interact"
				_send("interact", true)
				return
			for b: Array in _buttons():
				if (b[1] as Vector2).distance_to(e.position) < float(b[2]) + 14.0:
					fingers[e.index] = b[0]
					_send(b[0], true)
					return
			if stick_id < 0 and e.position.x < pad.size.x * 0.5 and e.position.y > pad.size.y * 0.25:
				stick_id = e.index
				origin = e.position
				knob = e.position
		elif e.index == stick_id:
			stick_id = -1
			_move(Vector2.ZERO, false)
		elif fingers.has(e.index):
			var a: String = fingers[e.index]
			fingers.erase(e.index)
			_send(a, false)
	elif e is InputEventScreenDrag and e.index == stick_id:
		knob = e.position
		var d: Vector2 = knob - origin
		if d.length() > STICK * 1.6:      # 手指滑太遠時，搖桿跟著走
			origin = knob - d.normalized() * STICK * 1.6
			d = knob - origin
		_move(d / STICK, d.length() > STICK * 1.3)


func _move(v: Vector2, run: bool) -> void:
	v = v.limit_length(1.0)
	for a: Array in [["move_right", v.x], ["move_left", -v.x], ["move_down", v.y], ["move_up", -v.y]]:
		if float(a[1]) > 0.0:
			Input.action_press(a[0], a[1])
		else:
			Input.action_release(a[0])
	if run:
		Input.action_press("run")
	else:
		Input.action_release("run")


func _send(a: String, down: bool) -> void:
	var e: InputEventAction = InputEventAction.new()
	e.action = a
	e.pressed = down
	Input.parse_input_event(e)


func _text(at: Vector2, t: String, size: int, c: Color = UiKit.INK) -> void:
	var f: Font = UiKit.bold()
	var w: Vector2 = f.get_string_size(t, HORIZONTAL_ALIGNMENT_LEFT, -1, size)
	var p: Vector2 = at + Vector2(-w.x / 2.0, size * 0.36)
	pad.draw_string_outline(f, p, t, HORIZONTAL_ALIGNMENT_LEFT, -1, size, 8, Color(0.05, 0.03, 0.04, 0.8))
	pad.draw_string(f, p, t, HORIZONTAL_ALIGNMENT_LEFT, -1, size, c)


func _draw_pad() -> void:
	var o: Vector2 = origin if stick_id >= 0 else Vector2(175, pad.size.y - 165)
	var a: float = 1.0 if stick_id >= 0 else 0.55
	pad.draw_circle(o, STICK, Color(0.08, 0.06, 0.07, 0.34 * a))
	pad.draw_arc(o, STICK, 0, TAU, 48, Color(1, 0.93, 0.82, 0.55 * a), 3.0, true)
	pad.draw_circle(o + ((knob - origin).limit_length(STICK * 1.3) if stick_id >= 0 else Vector2.ZERO), 40.0, Color(1, 0.9, 0.75, 0.5 * a))
	for b: Array in _buttons():
		var down: bool = b[0] in fingers.values()
		var on: bool = down or b[0] == "lock" and locked
		pad.draw_circle(b[1], b[2], Color(0.72, 0.32, 0.11, 0.85) if on else Color(0.1, 0.075, 0.085, 0.55))
		pad.draw_arc(b[1], b[2], 0, TAU, 40, Color(1, 0.69, 0.32, 0.95 if b[0] == "light" or on else 0.5), 3.0, true)
		if b[0] == "heavy" and charge > 0.0:      # 蓄力進度
			pad.draw_arc(b[1], float(b[2]) + 8.0, -PI / 2.0, -PI / 2.0 + TAU * charge, 40, Color("#fff0b0") if charge >= 1.0 else UiKit.HOT, 8.0, true)
		_text(b[1], b[3], 30 if b[0] == "light" else 23)
	if prompt != "":
		var r: Rect2 = _pill()
		pad.draw_style_box(UiKit.flat(Color("#b8521d") if not "interact" in fingers.values() else Color("#8c3c14"), 18, 0, UiKit.HOT, 3), r)
		var size: int = 30
		while size > 18 and UiKit.bold().get_string_size(prompt, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x > r.size.x - 30:
			size -= 2
		_text(r.get_center(), prompt, size)
