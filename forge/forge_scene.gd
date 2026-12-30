extends Node3D

signal done(session: ForgeSession, extra_minutes: int)
signal back_to_menu
## M0 主流程：接收輸入、推動 ForgeSession、更新畫面與聲音。

var weapons: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/weapons.json"))
var bal: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/balance.json"))
var world: ForgeWorld
var ui: ForgeUI
var s: ForgeSession
var weapon_id: String = "sword"
var spare_ingots: int = 0
var ingot_purity: float = 0.0
var history: Array = []
var busy: bool = true            # 演出中，不接受操作
var normalize_n: int = 0
var last_tick: int = 0
var mouse_held: bool = false
var risk_label: Label
var magnet_label: Label
## 故事模式由 Main 填入：recipe、carbon、purity、name、thermo、bellows、anvil、tired。空的代表練習模式。
var ctx: Dictionary = {}
var coach: ForgeCoach
var _run: int = 0                # 每次重開 +1，讓舊的等待流程失效


func _ready() -> void:
	world = ForgeWorld.new()
	add_child(world)
	ui = ForgeUI.new()
	add_child(ui)
	coach = ForgeCoach.new(ui)
	ui.weapon_chosen.connect(func(id: String) -> void:
		weapon_id = id
		spare_ingots = 0
		begin_smelt())
	ui.smelt_pressed.connect(_on_smelt)
	ui.action.connect(_on_action)
	if ctx.is_empty():
		show_title()
		return
	ui.story = true
	weapon_id = ctx["recipe"]
	spare_ingots = 1
	ingot_purity = ctx["purity"]
	if ctx["bellows"]:
		bal["furnace"]["rise"] = float(bal["furnace"]["rise"]) * 1.25
	if ctx["anvil"]:
		bal["strike"]["good"] = 0.17
	if ctx["tired"]:
		for k: String in ["perfect", "perfect_wide"]:
			bal["strike"][k] = float(bal["strike"][k]) * 0.75
	_new_session()
	s.carbon = ctx["carbon"]
	begin_forge()


func show_title() -> void:
	_run += 1
	s = null
	busy = true
	_clear_view()
	ui.set_step(-1)
	ui.set_note("", "")
	ui.status_panel.hide()
	ui.bottom.hide()
	world.steel.visible = false
	world.spot = "anvil"
	ui.show_title(weapons, history)


func _clear_view() -> void:
	ui.close_overlay()
	ui.clear_bottom()
	ui.gauge.mode = ""
	ui.warning.text = ""
	world.burn_sparks.emitting = false
	world.steam.emitting = false
	world.assemble(weapon_id, false)
	risk_label = null
	magnet_label = null


func _new_session() -> void:
	_run += 1
	s = ForgeSession.new(bal, weapon_id, weapons[weapon_id])
	coach.start()
	s.safe = coach.full
	ui.terse = coach.full
	s.wide_timing = Settings.values["wide_timing"] or coach.full
	s.struck.connect(_on_struck)
	s.scrapped.connect(_on_scrapped)
	s.shaped.connect(_on_shaped)
	s.burning.connect(func(on: bool) -> void:
		world.burn_sparks.emitting = on
		ui.warning.text = "鋼在燃燒！快夾離火爐" if on else "")
	s.quenched.connect(_on_quenched)


# ---- 1. 冶煉 ----
func begin_smelt() -> void:
	_clear_view()
	_new_session()
	busy = false
	ui.set_step(0)
	ui.status_panel.hide()
	ui.bottom.show()
	world.steel.visible = false
	world.spot = "smelt"
	var w: Dictionary = weapons[weapon_id]
	ui.set_note("礦石變成鋼", "木炭是燃料，也會把碳帶進鐵裡。\n\n木炭多、風小，碳就高：硬但脆。木炭少、風大，碳就低：軟。\n\n風量離 0.55 太遠，雜質會變多。\n\n%s適合 %s。" % [w["name"], w["carbon_hint"]])
	ui.show_smelt(bal["smelt"])


func _on_smelt(charcoal: int, air: float) -> void:
	if busy:
		return
	busy = true
	var run: int = _run
	s.do_smelt(charcoal, air)
	ui.clear_bottom()
	ui.hint("爐火燒了一整夜……")
	Audio.play("quench", -12.0, 0.6)
	await get_tree().create_timer(1.8).timeout
	if run != _run:
		return
	spare_ingots = s.ingots
	ingot_purity = s.purity
	var kind: String = "低碳鐵，偏軟" if s.carbon < 0.3 else ("中碳鋼" if s.carbon < 0.6 else ("高碳鋼" if s.carbon < 1.0 else "極高碳鋼，很脆"))
	ui.clear_bottom()
	var l: Label = ui.hint("得到 %d 塊鋼錠：含碳量 %.2f%%（%s），純度 %d" % [s.ingots, s.carbon, kind, roundi(s.purity * 100.0)])
	l.add_theme_color_override("font_color", ForgeUI.INK)
	l.add_theme_font_size_override("font_size", 29)
	var h: HBoxContainer = ui.row()
	h.add_child(ui.button("開始鍛打", "forge", true))
	h.add_child(ui.button("重新冶煉", "again"))
	busy = false


# ---- 2、3. 加熱、敲打 ----
func begin_forge() -> void:
	spare_ingots -= 1
	var c: float = s.carbon
	_clear_view()
	if s.step != ForgeSession.Step.SMELT:
		_new_session()
	s.start_forging(c, ingot_purity)
	busy = false
	world.steel.visible = true
	world.set_shape(weapon_id, 0.0)
	world.steel.position = ForgeWorld.SPOTS["furnace"]["steel"] + Vector3(0, 0.5, 1.2)
	ui.status_panel.show()
	ui.bottom.show()
	_enter_furnace()


func _heat_swatches() -> Array:
	return [[SteelColor.heat(700), "暗紅：太冷，會敲裂"], [SteelColor.heat(900), "橘紅：勉強可敲"], [SteelColor.heat(1050), "亮橘：現在就敲", true],
		[SteelColor.heat(1130), "黃：很好敲", true], [SteelColor.heat(1290), "白、冒火花：正在燒毀"]]


func _enter_furnace() -> void:
	world.go("furnace")
	ui.gauge.mode = ""
	ui.set_step(1)
	ui.set_note("看火色", "鼓風讓爐子變熱。等鋼變成亮橘到黃色，再夾到鐵砧上。", _heat_swatches())
	ui.clear_bottom()
	var h: HBoxContainer = ui.row()
	ui.add_hold(h, "按住鼓風　空白鍵")
	h.add_child(ui.button("夾到鐵砧　E", "toggle"))


func _enter_anvil() -> void:
	world.go("anvil", 0.32)
	last_tick = 0
	ui.set_step(2)
	ui.set_note("跟著節奏", "外圈縮到和白圈重合時落鎚。\n\n鋼越熱，每一下的效果越大。變成橘紅色就準備回爐。", _heat_swatches())
	ui.clear_bottom()
	var h: HBoxContainer = ui.row()
	h.add_child(ui.button("落鎚　空白鍵", "strike", true))
	h.add_child(ui.button("送回爐中　E", "toggle"))


func _strike() -> void:
	if Settings.touch:
		ui.fold_note(true)
	if busy or coach.holding() or s == null or s.step != ForgeSession.Step.FORGE or s.in_furnace:
		return
	if s.strike() == "cold":
		Audio.play("hit_cold", -4.0)
		ui.toast("太冷了，送回爐中", ForgeUI.BAD)


func _on_struck(judgement: String, damage: float) -> void:
	var t: float = s.temp
	world.swing(judgement, t)
	world.set_shape(weapon_id, s.progress / 100.0)
	if damage > 0.0:
		Audio.play("hit_cold", 0.0, randf_range(0.95, 1.05))
		ui.toast("太冷！鋼材受損", ForgeUI.BAD)
		ui.gauge.hit_color = ForgeUI.BAD
	else:
		Audio.play("hit_" + judgement, 0.0, lerpf(1.06, 0.94, s.progress / 100.0) * randf_range(0.985, 1.015))
		var info: Array = {"perfect": ["完美", ForgeUI.HOT], "good": ["良好", ForgeUI.GOOD], "miss": ["太早" if s.last_err < 0.0 else "太晚", ForgeUI.MUTED]}[judgement]
		ui.toast(info[0], info[1], 0.35)
		ui.gauge.hit_color = info[1]
	ui.gauge.hit_flash = 1.0


func _on_shaped() -> void:
	busy = true
	var run: int = _run
	ui.gauge.mode = ""
	ui.clear_bottom()
	ui.toast("成形了", ForgeUI.HOT, 0.9)
	await get_tree().create_timer(1.1).timeout
	if run == _run:
		begin_normalize()


# ---- 4. 正火 ----
func begin_normalize() -> void:
	busy = false
	normalize_n = 0
	ui.set_step(3)
	ui.set_note("讓鋼喘口氣", "敲打會在鋼裡留下應力。加熱後放在空氣中慢慢冷，組織會變均勻，淬火時比較不會裂。\n\n每做一次，基礎淬裂率減少四分之一，最多三次。")
	_normalize_menu()


func _normalize_menu() -> void:
	ui.clear_bottom()
	var goal: float = ForgeMath.critical_temp(s.carbon) + 40.0
	var l: Label = ui.hint("已正火 %d 次　　預估淬裂率：油 %.1f%%，水 %.1f%%" % [normalize_n,
			100.0 * ForgeMath.crack_risk(s.carbon, "oil", normalize_n, goal), 100.0 * ForgeMath.crack_risk(s.carbon, "water", normalize_n, goal)])
	l.add_theme_color_override("font_color", ForgeUI.INK)
	var h: HBoxContainer = ui.row()
	if normalize_n < 3:
		h.add_child(ui.button("正火一次　空白鍵", "normalize", normalize_n == 0))
	h.add_child(ui.button("進入淬火　E", "to_quench", normalize_n > 0))


func _normalize_once() -> void:
	if busy or normalize_n >= 3:
		return
	busy = true
	var run: int = _run
	ui.clear_bottom()
	ui.hint("加熱，再放著慢慢冷卻……")
	world.go("furnace", 0.4)
	var tw: Tween = create_tween()
	tw.tween_method(func(v: float) -> void: s.temp = v, minf(s.temp, 500.0), 840.0, 1.1)
	tw.tween_callback(func() -> void: world.go("anvil", 0.4))
	tw.tween_method(func(v: float) -> void: s.temp = v, 840.0, 420.0, 1.1)
	await tw.finished
	if run != _run:
		return
	normalize_n += 1
	busy = false
	_normalize_menu()


# ---- 5. 淬火 ----
func begin_quench() -> void:
	if busy:
		return
	s.finish_normalize(normalize_n)
	world.go("furnace", 0.5)
	ui.set_step(4)
	ui.set_note("磁鐵不會騙人", "鋼熱到約 750°C，內部結構會改變，也不再吸磁鐵。這時急速冷卻，就會變得非常硬。\n\n磁鐵吸不住後，再稍微加熱一點才下去。燒得太熱反而容易裂。\n\n水冷得快，更硬，但容易裂。油比較溫和。")
	_quench_menu()


func _quench_menu() -> void:
	ui.clear_bottom()
	risk_label = ui.hint("")
	magnet_label = ui.hint("磁鐵：還沒測試")
	var h: HBoxContainer = ui.row()
	ui.add_hold(h, "按住鼓風　空白鍵")
	h.add_child(ui.button("用磁鐵測試　M", "magnet"))
	h.add_child(ui.button("換成水　Tab" if s.medium == "oil" else "換成油　Tab", "medium"))
	h.add_child(ui.button("浸入%s中　E" % ("油" if s.medium == "oil" else "水"), "quench"))


func _magnet() -> void:
	if s == null or s.step != ForgeSession.Step.QUENCH:
		return
	var sticks: bool = s.magnet_sticks()
	coach.tested = coach.tested or not sticks
	if sticks:
		Audio.play("magnet")
	else:
		Audio.play("click", 0.0, 1.4)
	magnet_label.text = "磁鐵：吸得住，溫度還不夠" if sticks else ("磁鐵：吸不住了，再加熱一點" if s.temp < ForgeMath.critical_temp(s.carbon) + 20.0 else "磁鐵：吸不住了，可以淬火")
	magnet_label.add_theme_color_override("font_color", ForgeUI.BAD if sticks else ForgeUI.GOOD)


func _quench() -> void:
	if busy or s.step != ForgeSession.Step.QUENCH:
		return
	busy = true
	ui.clear_bottom()
	risk_label = null
	magnet_label = null
	var run: int = _run
	world.go("quench", 0.4, Vector3(0, 0, -90), s.medium)
	await get_tree().create_timer(0.4).timeout
	if run != _run or s.step != ForgeSession.Step.QUENCH:
		return
	s.quench()


func _on_quenched(cracked: bool) -> void:
	var run: int = _run
	var tw: Tween = create_tween()
	tw.tween_property(world.steel, "position:y", 0.95, 0.18)
	world.splash(s.medium)
	Audio.play("quench", 0.0, 1.0 if s.medium == "water" else 0.72)
	await get_tree().create_timer(1.0).timeout
	if run != _run:
		return
	if cracked:
		Audio.play("crack")
		ui.toast("啪！刀身裂了一道", ForgeUI.BAD, 1.4)
	else:
		ui.toast("沒有裂，淬火完成", ForgeUI.GOOD, 1.0)
	await get_tree().create_timer(1.1).timeout
	world.steam.emitting = false
	if run == _run and s.step == ForgeSession.Step.TEMPER:
		begin_temper()


# ---- 6. 回火 ----
func begin_temper() -> void:
	busy = false
	world.go("temper", 0.6)
	ui.set_step(5)
	var w: Dictionary = weapons[weapon_id]
	var rows: Array = []
	for a: Array in [[215.0, "淡黃"], [240.0, "深黃"], [257.0, "褐"], [271.0, "帶紫"], [283.0, "紫"], [299.0, "藍"]]:
		if a[1] in w["temper_colors"]:
			rows.append([SteelColor.temper(a[0]), a[1] + "　← " + String(w["name"]), true])
		else:
			rows.append([SteelColor.temper(a[0]), a[1]])
	ui.set_note("用硬度換韌性", "剛淬火的鋼像玻璃一樣脆。低溫再加熱，刀面會浮出顏色。\n\n顏色只會往前走，不會退回去。放手後餘溫還會讓它再走一點。", rows)
	ui.clear_bottom()
	var h: HBoxContainer = ui.row()
	ui.add_hold(h, "按住加熱　空白鍵")
	h.add_child(ui.button("取出　E", "temper_done"))


# ---- 7. 研磨 ----
func begin_grind() -> void:
	s.finish_temper()
	busy = true
	var run: int = _run
	world.go("grind", 0.6, Vector3(0, 0, -6))
	ui.set_step(6)
	ui.set_note("開鋒", "刃口角度要穩。用%s，把指針留在綠色範圍內十秒。" % ("下方的左右按鈕" if Settings.touch else "下方按鈕，或 A、D、左右方向鍵"))
	ui.clear_bottom()
	ui.hint("準備……")
	ui.gauge.mode = "grind"
	ui.gauge.angle = 20.0
	ui.gauge.time_left = 1.0
	await get_tree().create_timer(1.4).timeout
	if run != _run:
		return
	ui.clear_bottom()
	var h: HBoxContainer = ui.row()
	var a: Button = ui.button("◀　往左" if Settings.touch else "◀　A", "")
	var d: Button = ui.button("往右　▶" if Settings.touch else "D　▶", "")
	a.name = "GrindLeft"
	d.name = "GrindRight"
	if Settings.touch:
		a.custom_minimum_size = Vector2(260, 120)
		d.custom_minimum_size = Vector2(260, 120)
	h.add_child(a)
	h.add_child(d)
	grind_buttons = [a, d]
	busy = false


var grind_buttons: Array = []


func _steer() -> float:
	var v: float = 0.0
	if Input.is_action_pressed("move_left"):
		v -= 1.0
	if Input.is_action_pressed("move_right"):
		v += 1.0
	if s.step == ForgeSession.Step.GRIND and grind_buttons.size() == 2 and is_instance_valid(grind_buttons[0]):
		v += (-1.0 if grind_buttons[0].button_pressed else 0.0) + (1.0 if grind_buttons[1].button_pressed else 0.0)
	return clampf(v, -1.0, 1.0)


func finish_weapon() -> void:
	busy = true
	ui.gauge.mode = ""
	ui.clear_bottom()
	ui.bottom.hide()
	ui.status_panel.hide()
	ui.set_step(7)
	ui.set_note("", "")
	history.append({"name": s.recipe["name"], "grade": s.result["grade"]})
	world.assemble(weapon_id, true)
	world.polish()
	world.go("show", 0.8, Vector3(58, 0, 6))
	Audio.play("finish")
	var first: bool = coach.full
	Settings.put("forge_taught", mini(9, int(Settings.values["forge_taught"]) + 1))
	ui.show_result(s, ForgeReport.diagnose(s), spare_ingots, first and not ctx.is_empty())


func _on_scrapped(reason: String) -> void:
	busy = true
	_run += 1
	history.append({"name": s.recipe["name"], "grade": "報廢"})
	Audio.play("fail")
	_clear_view()
	ui.bottom.hide()
	ui.status_panel.hide()
	ui.set_note("", "")
	ui.show_scrap(reason, spare_ingots, coach.on and not ctx.is_empty())


# ---- 輸入 ----
func _on_action(a: String) -> void:
	match a:
		"finish_story":
			done.emit(s if s.step == ForgeSession.Step.DONE else null, normalize_n * 15)
		"back_to_menu":
			back_to_menu.emit()
		"settings":
			ui.toggle_settings()
			if s:
				s.wide_timing = Settings.values["wide_timing"] or coach.full
		"title_from_settings":
			ui.toggle_settings()
			show_title()
		"title": show_title()
		"again": begin_smelt()
		"redo":
			_new_session()
			s.carbon = ctx["carbon"]
			ingot_purity = ctx["purity"]
			begin_forge()
		"again_ingot", "forge": begin_forge()
		"toggle": _toggle()
		"strike": _strike()
		"normalize": _normalize_once()
		"to_quench": begin_quench()
		"magnet": _magnet()
		"medium":
			if s.step == ForgeSession.Step.QUENCH and not busy:
				s.medium = "water" if s.medium == "oil" else "oil"
				_quench_menu()
		"quench": _quench()
		"temper_done":
			if not busy and s.step == ForgeSession.Step.TEMPER:
				begin_grind()


func _toggle() -> void:
	if busy or s.step != ForgeSession.Step.FORGE:
		return
	s.toggle_furnace()
	Audio.play("click", 0.0, 0.7)
	if s.in_furnace:
		_enter_furnace()
	else:
		_enter_anvil()


func _unhandled_input(e: InputEvent) -> void:
	if e is InputEventMouseButton and e.button_index == MOUSE_BUTTON_LEFT:
		mouse_held = e.pressed
		if e.pressed and not ui.settings_panel:
			_strike()
		return
	if not (e is InputEventKey or e is InputEventJoypadButton) or not e.is_pressed() or e.is_echo():
		return
	if e.is_action_pressed("menu") and not (e is InputEventKey and e.physical_keycode == KEY_I):
		_on_action("settings")
		return
	if coach.holding():
		if e.is_action_pressed("forge_main") or e.is_action_pressed("forge_next"):
			coach.close_card()
		return
	if ui.settings_panel or s == null or busy:
		return
	if e.is_action_pressed("forge_main"):
		if s.step == ForgeSession.Step.FORGE:
			_strike()
		elif s.step == ForgeSession.Step.NORMALIZE:
			_normalize_once()
	elif e.is_action_pressed("forge_next"):
		match s.step:
			ForgeSession.Step.FORGE: _toggle()
			ForgeSession.Step.NORMALIZE: begin_quench()
			ForgeSession.Step.QUENCH: _quench()
			ForgeSession.Step.TEMPER: _on_action("temper_done")
	elif e.is_action_pressed("forge_magnet"):
		_magnet()
	elif e.is_action_pressed("forge_switch"):
		_on_action("medium")


func _primary_held() -> bool:
	return Input.is_action_pressed("forge_main") or (mouse_held and Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT)) or ui.hold_pressed()


# ---- 每幀 ----
func _process(dt: float) -> void:
	dt = minf(dt, 0.1)
	var paused: bool = ui.settings_panel != null
	var blowing: bool = false
	var grinding: bool = false
	var fire: float = 0.35
	if s and not paused:
		coach.step(dt, s, busy, normalize_n)
		if not busy and not coach.holding():
			s.update(dt, _primary_held(), _steer())
		if s.step == ForgeSession.Step.DONE and not busy:
			finish_weapon()
		_present()
		blowing = s.bellows and not busy and not coach.holding()
		if Settings.touch and blowing:
			ui.fold_note(true)
		grinding = s.step == ForgeSession.Step.GRIND and not busy
		if s.step in [ForgeSession.Step.FORGE, ForgeSession.Step.QUENCH]:
			fire = inverse_lerp(600.0, 1350.0, s.furnace)
	if not paused:
		world.animate(dt, fire, blowing, grinding)
	Audio.loop_level("fire_loop", 0.0 if paused else 0.25 + 0.4 * fire, dt)
	Audio.loop_level("bellows_loop", 0.5 if blowing else 0.0, dt)
	Audio.loop_level("grind_loop", 0.45 if grinding else 0.0, dt)


func _present() -> void:
	ui.show_temp = -1.0 if not ctx.get("thermo", false) or s.step == ForgeSession.Step.GRIND else (s.temper_now if s.step == ForgeSession.Step.TEMPER else s.temp)
	match s.step:
		ForgeSession.Step.FORGE, ForgeSession.Step.NORMALIZE, ForgeSession.Step.QUENCH:
			world.paint_heat(s.temp)
			ui.update_status(s, SteelColor.heat(s.temp), SteelColor.heat_name(s.temp), true)
			if s.step == ForgeSession.Step.FORGE and not s.in_furnace:
				var beat: float = bal["strike"]["beat"]
				ui.gauge.mode = "ring"
				ui.gauge.center = world.screen_pos_of(Vector3(0.1, 1.24, 0.3))
				ui.gauge.phase = fmod(s.beat_clock, beat) / beat
				var k: int = int(s.beat_clock / beat)
				if k > last_tick:
					last_tick = k
					Audio.play("tick", -6.0)
			if risk_label:
				risk_label.text = "現在浸入%s中，淬裂率 %.1f%%" % ["油" if s.medium == "oil" else "水", 100.0 * s.risk()]
		ForgeSession.Step.TEMPER:
			if busy:
				world.paint_heat(25.0)
			else:
				world.paint_temper(s.temper_peak)
			ui.update_status(s, SteelColor.temper(s.temper_peak), SteelColor.temper_name(s.temper_peak), not busy)
		ForgeSession.Step.GRIND:
			ui.update_status(s, Color.BLACK, "", false)
			ui.gauge.angle = s.grind_angle
			ui.gauge.band = s.grind_band()
			ui.gauge.time_left = 1.0 - s.grind_time / float(bal["grind"]["seconds"])
			if not busy:
				world.steel.position.x = 5.25 + 0.32 * sin(s.grind_time * 2.2)
