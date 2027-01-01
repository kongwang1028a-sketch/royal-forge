class_name Hud
extends CanvasLayer
## 走動時的常駐資訊、互動提示、訊息、王的血條，以及對話框。

signal advanced

var root: Control
var bars: Dictionary = {}
var clock: Label
var gold: Label
var potion: Label
var weapon: Label
var objective: Label
var prompt: PanelContainer
var prompt_l: Label
var log_box: VBoxContainer
var boss_box: VBoxContainer
var boss_name: Label
var boss_bar: ProgressBar
var limb_bar: LimbBar
var place: Label
var dialog: PanelContainer
var d_name: Label
var d_text: Label
var d_choices: VBoxContainer
var fade: ColorRect
var combat_only: Array[Control] = []
var typing: float = -1.0
var talking: bool = false
var docks: Dictionary = {}
var map: MiniMap
var busts: Array[TextureRect] = []      # 左：主角，右：說話的對象
var face_key: String = ""


func _ready() -> void:
	layer = 5
	root = Control.new()
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.theme = UiKit.theme()
	add_child(root)
	var B: int = Control.SIZE_SHRINK_BEGIN
	var C: int = Control.SIZE_SHRINK_CENTER
	var E: int = Control.SIZE_SHRINK_END
	var left: VBoxContainer = VBoxContainer.new()
	left.add_theme_constant_override("separation", 7)
	UiKit.dock(root, left, B, B, [34, 28, 0, 0])
	for a: Array in [["hp", "生命", "#e0573e", 330, 22, true], ["stamina", "體力", "#8fd07a", 290, 16, true], ["fatigue", "疲勞", "#9a8ad0", 220, 12, false], ["food", "飽足", "#e0a94e", 220, 12, false]]:
		var h: HBoxContainer = HBoxContainer.new()
		h.add_theme_constant_override("separation", 10)
		var n: Label = UiKit.label(a[1], 20, UiKit.INK, UiKit.bold(), true)
		n.custom_minimum_size.x = 46
		h.add_child(n)
		var p: ProgressBar = ProgressBar.new()
		p.show_percentage = false
		p.custom_minimum_size = Vector2(a[3], a[4])
		p.size_flags_vertical = C
		p.add_theme_stylebox_override("fill", UiKit.flat(Color(a[2]), 5, 0))
		p.mouse_filter = Control.MOUSE_FILTER_IGNORE
		h.add_child(p)
		var v: Label = UiKit.label("", 19, UiKit.INK, null, true)
		h.add_child(v)
		left.add_child(h)
		bars[a[0]] = [p, v]
		if a[5]:
			combat_only.append(h)
	weapon = UiKit.label("", 20, UiKit.INK, null, true)
	left.add_child(weapon)
	combat_only.append(weapon)
	potion = UiKit.label("", 20, UiKit.INK, null, true)
	left.add_child(potion)
	combat_only.append(potion)
	var right: VBoxContainer = VBoxContainer.new()
	right.add_theme_constant_override("separation", 2)
	docks["right"] = UiKit.dock(root, right, E, B, [0, 24, 34, 0])
	clock = UiKit.label("", 34, UiKit.INK, UiKit.serif(), true)
	gold = UiKit.label("", 27, UiKit.HOT, UiKit.bold(), true)
	objective = UiKit.label("", 21, Color("#efe0c8"), null, true)
	objective.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	objective.custom_minimum_size.x = 470
	for l: Label in [clock, gold, objective]:
		l.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		right.add_child(l)
	map = MiniMap.new()
	right.add_child(map)
	place = UiKit.label("", 66, UiKit.INK, UiKit.serif(), true)
	place.modulate.a = 0.0
	UiKit.dock(root, place, C, B, [0, 250, 0, 0])
	boss_box = VBoxContainer.new()
	boss_box.visible = false
	docks["boss"] = UiKit.dock(root, boss_box, C, E, [0, 0, 0, 46])
	boss_name = UiKit.label("", 30, UiKit.INK, UiKit.serif(), true)
	boss_name.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	boss_box.add_child(boss_name)
	limb_bar = LimbBar.new()
	boss_box.add_child(limb_bar)
	boss_bar = ProgressBar.new()
	boss_bar.show_percentage = false
	boss_bar.custom_minimum_size = Vector2(1000, 20)
	boss_bar.add_theme_stylebox_override("fill", UiKit.flat(Color("#d1452f"), 5, 0))
	boss_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	boss_box.add_child(boss_bar)
	prompt = PanelContainer.new()
	prompt.add_theme_stylebox_override("panel", UiKit.flat(UiKit.PANEL, 8, 14, UiKit.HOT, 2))
	prompt.mouse_filter = Control.MOUSE_FILTER_IGNORE
	prompt_l = UiKit.label("", 25, UiKit.INK, UiKit.bold())
	prompt.add_child(prompt_l)
	UiKit.dock(root, prompt, C, E, [0, 0, 0, 120])
	log_box = VBoxContainer.new()
	log_box.add_theme_constant_override("separation", 4)
	docks["log"] = UiKit.dock(root, log_box, B, E, [34, 0, 0, 40])
	for i: int in 2:      # 對話立繪，畫在對話框後面
		var t: TextureRect = TextureRect.new()
		t.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		t.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		t.mouse_filter = Control.MOUSE_FILTER_IGNORE
		t.anchor_left = float(i)
		t.anchor_right = float(i)
		t.anchor_top = 1.0
		t.anchor_bottom = 1.0
		t.offset_left = 40.0 if i == 0 else -720.0
		t.offset_right = t.offset_left + 680.0
		t.offset_top = -906.0
		t.offset_bottom = 0.0
		t.visible = false
		root.add_child(t)
		busts.append(t)
	dialog = PanelContainer.new()
	dialog.custom_minimum_size = Vector2(1180, 210)
	dialog.visible = false
	UiKit.dock(root, dialog, C, E, [0, 0, 0, 44])
	var dh: HBoxContainer = HBoxContainer.new()
	dh.add_theme_constant_override("separation", 22)
	dialog.add_child(dh)
	var dv: VBoxContainer = VBoxContainer.new()
	dv.add_theme_constant_override("separation", 10)
	dv.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	dh.add_child(dv)
	d_name = UiKit.label("", 30, UiKit.HOT, UiKit.serif())
	dv.add_child(d_name)
	d_text = UiKit.label("", 28, UiKit.INK)
	d_text.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	d_text.custom_minimum_size = Vector2(1130, 84)
	d_text.add_theme_constant_override("line_spacing", 9)
	dv.add_child(d_text)
	d_choices = VBoxContainer.new()
	d_choices.add_theme_constant_override("separation", 8)
	dv.add_child(d_choices)
	fade = ColorRect.new()
	fade.color = Color(0.02, 0.01, 0.02, 0.0)
	fade.set_anchors_preset(Control.PRESET_FULL_RECT)
	fade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(fade)
	Game.message.connect(note)
	Game.feat.connect(show_feat)
	relayout()
	Settings.changed.connect(relayout)


## 觸控時讓出兩手拇指的位置：王的血條移到上方，訊息移到搖桿上面
func relayout() -> void:
	var t: bool = Settings.touch
	(docks["right"] as MarginContainer).add_theme_constant_override("margin_right", 116 if t else 34)
	(docks["boss"] as MarginContainer).add_theme_constant_override("margin_bottom", 0 if t else 46)
	(docks["boss"] as MarginContainer).add_theme_constant_override("margin_top", 86 if t else 0)
	boss_box.size_flags_vertical = Control.SIZE_SHRINK_BEGIN if t else Control.SIZE_SHRINK_END
	boss_bar.custom_minimum_size.x = 430 if t else 1000
	objective.custom_minimum_size.x = 330 if t else 470
	(docks["log"] as MarginContainer).add_theme_constant_override("margin_bottom", 280 if t else 40)
	(bars["hp"][0] as ProgressBar).custom_minimum_size.x = 240 if t else 330
	(bars["stamina"][0] as ProgressBar).custom_minimum_size.x = 215 if t else 290
	for k: String in ["fatigue", "food"]:
		(bars[k][0] as ProgressBar).custom_minimum_size.x = 160 if t else 220


func note(text: String) -> void:
	var l: Label = UiKit.label(text, 23, UiKit.INK, UiKit.bold(), true)
	log_box.add_child(l)
	if log_box.get_child_count() > (4 if Settings.touch else 6):
		log_box.get_child(0).free()
	var tw: Tween = l.create_tween()
	tw.tween_interval(3.6)
	tw.tween_property(l, "modulate:a", 0.0, 0.6)
	tw.tween_callback(l.queue_free)


func show_place(n: String) -> void:
	place.text = n
	var tw: Tween = create_tween()
	tw.tween_property(place, "modulate:a", 1.0, 0.5)
	tw.tween_interval(1.3)
	tw.tween_property(place, "modulate:a", 0.0, 0.8)


## 魂系的大字：中央一條暗帶，字慢慢放大後淡出
func show_feat(text: String, kind: String) -> void:
	var c: Color = {"boss": Color("#e8dcc4"), "win": Color("#f2cf7a"), "lose": Color("#b3261e")}[kind]
	var box: Control = Control.new()
	box.set_anchors_preset(Control.PRESET_FULL_RECT)
	box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	box.modulate.a = 0.0
	root.add_child(box)
	var g: Gradient = Gradient.new()
	g.offsets = PackedFloat32Array([0.0, 0.3, 0.7, 1.0])
	g.colors = PackedColorArray([Color(0, 0, 0, 0), Color(0, 0, 0, 0.72), Color(0, 0, 0, 0.72), Color(0, 0, 0, 0)])
	var t: GradientTexture2D = GradientTexture2D.new()
	t.gradient = g
	t.fill_to = Vector2(0, 1)
	t.width = 4
	t.height = 128
	var band: TextureRect = TextureRect.new()
	band.texture = t
	band.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	band.set_anchors_preset(Control.PRESET_HCENTER_WIDE)
	band.anchor_top = 0.36 if kind != "boss" else 0.68
	band.anchor_bottom = band.anchor_top + 0.24
	band.offset_top = 0
	band.offset_bottom = 0
	band.mouse_filter = Control.MOUSE_FILTER_IGNORE
	box.add_child(band)
	var l: Label = Label.new()
	l.text = " ".join(text.split("")) if kind != "boss" else text
	l.add_theme_font_override("font", UiKit.serif())
	l.add_theme_font_size_override("font_size", 84 if kind != "boss" else 58)
	l.add_theme_color_override("font_color", c)
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	l.set_anchors_preset(Control.PRESET_FULL_RECT)
	band.add_child(l)
	var stay: float = {"boss": 1.0, "win": 1.5, "lose": 1.1}[kind]
	var tw: Tween = box.create_tween()
	tw.tween_interval(0.35 if kind != "boss" else 0.0)
	tw.tween_property(box, "modulate:a", 1.0, 0.45)
	tw.tween_interval(stay)
	tw.tween_property(box, "modulate:a", 0.0, 0.6)
	tw.tween_callback(box.queue_free)
	var tz: Tween = box.create_tween()
	tz.tween_callback(func() -> void: l.pivot_offset = l.size / 2.0).set_delay(0.03)
	tz.tween_property(l, "scale", Vector2(1.12, 1.12), 2.6).from(Vector2.ONE)


func fade_to(a: float, time: float = 0.35) -> void:
	var tw: Tween = create_tween()
	tw.tween_property(fade, "color:a", a, time)
	await tw.finished


func refresh(stage: Stage) -> void:
	var s: Dictionary = Game.st
	map.show_for(stage)
	if dialog.visible:
		map.visible = false
	clock.text = "第 %d 天　%s%s" % [s["day"], Game.clock_text(), "　夜" if Game.is_night() else ""]
	gold.text = "%d G" % s["gold"]
	objective.text = Story.objective()
	for c: Control in combat_only:
		c.visible = not stage.safe
	_bar("hp", stage.player.hp, stage.player.max_hp)
	_bar("stamina", maxf(0, stage.player.stamina), Game.max_stamina())
	_bar("fatigue", s["fatigue"], 100.0)
	_bar("food", s["food"], 100.0)
	var w: Dictionary = Game.equipped()
	weapon.text = "武器　空手" if w.is_empty() else "武器　%s　耐久 %d" % [Game.weapon_name(w), w["durability"]]
	potion.text = "藥水　%d%s%s" % [s["potions"], "" if Settings.touch else "（%s）" % Controls.key_name("potion"), ("　舉盾中" if stage.player.shield else "") + ("　看破！" if stage.player.see_t > 0.0 else "")]
	log_box.visible = not dialog.visible
	var b: Variant = stage.boss
	boss_box.visible = b != null and is_instance_valid(b) and not b.dead and b.state != "idle" and not dialog.visible
	(docks["log"] as MarginContainer).add_theme_constant_override("margin_bottom", 280 if Settings.touch else (190 if boss_box.visible else 40))
	if boss_box.visible:
		boss_name.text = b.data["name"]
		boss_bar.max_value = b.max_hp
		boss_bar.value = b.hp
		limb_bar.show_for(b, stage.player.position)


func _bar(k: String, v: float, m: float) -> void:
	(bars[k][0] as ProgressBar).max_value = m
	(bars[k][0] as ProgressBar).value = v
	(bars[k][1] as Label).text = "%d" % ceili(v)


func set_prompt(text: String) -> void:
	prompt.visible = text != "" and not dialog.visible and not Settings.touch      # 觸控時改由右下的按鈕顯示
	prompt_l.text = "%s　%s" % [Controls.key_name("interact"), text]


# ---- 對話 ----
func say(speaker: String, text: String, look: Dictionary = {}) -> void:
	show_line(speaker, text, look)
	Audio.play("page", -14.0, randf_range(0.95, 1.1))
	await advanced


## 只顯示一句話，不等待（後面接選項時用）
func show_line(speaker: String, text: String, look: Dictionary = {}) -> void:
	dialog.visible = true
	talking = true
	heavy = speaker == "莉恩" and Story.heavy(text)
	_face(speaker, look)
	d_name.text = speaker
	d_name.visible = speaker != ""
	d_name.add_theme_color_override("font_color", Story.speaker_color(speaker))
	d_text.text = text
	d_text.add_theme_color_override("font_color", UiKit.INK if speaker != "" else Color("#d8c8b4"))
	d_text.visible_ratio = 0.0
	typing = 0.0


var heavy: bool = false      # 這句台詞要不要收起笑容


func _face(speaker: String, look: Dictionary) -> void:
	if look.is_empty():
		for id: String in Story.PEOPLE:
			if Story.PEOPLE[id]["name"] == speaker:
				look = Story.PEOPLE[id]
	if speaker == "莉恩" and not look.is_empty():
		look = look.merged({"lead": true, "calm": heavy}, true)
	var key: String = speaker + ("-calm" if heavy else "")
	face_key = key
	var t: Texture2D = null
	if Plus.on("face") and not look.is_empty():
		t = Portrait.of(self, key, look, func() -> void:
			if face_key == key and dialog.visible:
				_face(speaker, look))
	# 日系 RPG 的站法：主角在左、對方在右，說話的人亮、另一邊稍暗
	var side: int = 0 if speaker == "莉恩" else 1
	if speaker == "":
		side = -1
	elif t:
		busts[side].texture = t
		busts[side].visible = true
	else:
		busts[side].visible = false
	if not Plus.on("face"):
		busts[0].visible = false
		busts[1].visible = false
	var tall: float = minf(906.0, root.size.y * 0.86)      # 手機畫面較矮，縮小才不會切到頭
	for i: int in 2:
		busts[i].offset_top = -tall
		busts[i].offset_left = 20.0 if i == 0 else -20.0 - tall * 0.75
		busts[i].offset_right = busts[i].offset_left + tall * 0.75
		busts[i].modulate = Color.WHITE if i == side else Color(0.5, 0.47, 0.52)


func choose(options: Array) -> int:
	dialog.visible = true
	var picked: Array[int] = [-1]
	for i: int in options.size():
		var b: Button = Button.new()
		b.text = options[i]
		b.alignment = HORIZONTAL_ALIGNMENT_LEFT
		b.custom_minimum_size.y = 72 if Settings.touch else 0
		b.pressed.connect(func() -> void:
			picked[0] = i
			Audio.play("click"))
		d_choices.add_child(b)
	(d_choices.get_child(0) as Button).grab_focus()
	while picked[0] < 0:
		await get_tree().process_frame
	for c: Node in d_choices.get_children():
		c.queue_free()
	return picked[0]


func close_dialog() -> void:
	dialog.visible = false
	for b: TextureRect in busts:
		b.visible = false
	talking = false


func press_advance() -> void:
	if not dialog.visible or d_choices.get_child_count() > 0:
		return
	if d_text.visible_ratio < 1.0:
		d_text.visible_ratio = 1.0
		typing = -1.0
	else:
		advanced.emit()


func _process(dt: float) -> void:
	if typing >= 0.0:
		typing += dt
		d_text.visible_ratio = clampf(typing * 46.0 / maxf(1.0, d_text.text.length()), 0.0, 1.0)
		if d_text.visible_ratio >= 1.0:
			typing = -1.0
