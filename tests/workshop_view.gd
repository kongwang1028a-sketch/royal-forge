extends Node
## 用滑鼠事件從頭到尾打一把武器並截圖：-- 資料夾 武器 風格(0 正常、1 只敲一側＋單刃、2 亂敲)。需 --fixed-fps 60
var w: Workshop
var dir: String
var shots: bool = true

func snap(n: String) -> void:
	if not shots: return
	RenderingServer.render_loop_enabled = true
	for i: int in 5: await get_tree().process_frame
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png("%s/%s.png" % [dir, n])
	RenderingServer.render_loop_enabled = false

func wait(sec: float) -> void:
	for i: int in int(sec * 60): await get_tree().process_frame

func mouse(p: Vector2, kind: int) -> void:      # 0 移動、1 按下、2 放開
	var e: InputEvent
	if kind == 0: e = InputEventMouseMotion.new()
	else:
		e = InputEventMouseButton.new()
		e.button_index = MOUSE_BUTTON_LEFT
		e.pressed = kind == 1
	e.position = p
	w._unhandled_input(e)

func scr(p: Vector3) -> Vector2: return w.world.cam.unproject_position(p)

func drag(a: Vector2, b: Vector2, sec: float) -> void:
	mouse(a, 1)
	var n: int = maxi(2, int(sec * 60))
	for i: int in n:
		mouse(a.lerp(b, (i + 1.0) / n), 0)
		await get_tree().process_frame
	mouse(b, 2)

func heat(t: float, edge: bool = false) -> void:
	w.go("fire")
	await wait(0.7)
	await drag(scr(Vector3(-4.28, 1.2, 0.85)), scr(Vector3(-4.28, 1.2, -0.3)), 0.5)
	var n: int = 0
	while (w.s.b.coldest()[0] if edge else w.s.avg()) < t and n < 5000 and not w.over:
		if edge and n % 50 == 0:      # 把最冷的一段移到火中央
			w.fire_at.x = -4.28 + (float(w.s.b.coldest()[1]) / 39.0 - 0.5) * w.s.b.length() * 0.45
		if w.s.furnace < t + 160.0: Input.action_press("forge_main")
		else: Input.action_release("forge_main")
		if w.s.fuel < 0.3: w.s_fuel()
		await get_tree().process_frame
		n += 1
	Input.action_release("forge_main")

func _ready() -> void:
	RenderingServer.render_loop_enabled = false      # 需要 --fixed-fps；加入 GPU 粒子時要拿掉
	var a: PackedStringArray = OS.get_cmdline_user_args()
	dir = a[0]
	shots = not OS.has_environment("FAST")
	var style: int = int(a[2])
	seed(int(a[3]) if a.size() > 3 else 1)
	Settings.values["quality"] = OS.get_environment("QUALITY") if OS.has_environment("QUALITY") else "high"
	Settings.values["forge_taught"] = 5
	if OS.has_environment("TOUCH"): Settings.touch = true
	Settings._apply()
	w = load("res://forge/workshop.tscn").instantiate()
	w.ctx = {"ingots": [{"carbon": 0.72, "purity": 0.9, "name": "祖父留下的鋼錠"}, {"carbon": 0.6, "purity": 0.85, "name": "鋼錠"}]}
	add_child(w)
	w.recipe = a[1]
	w.refresh_ui()
	await wait(0.6)
	await snap("1材料")
	w.take()
	await heat(700.0)
	await snap("2爐火")
	await heat(1090.0)
	var n: int = 0
	var s: CraftSession = w.s
	while n < 90 and not w.over:
		if w.station != "anvil":
			w.go("anvil")
			await wait(0.7)
		if s.avg() < 860.0:
			await heat(1090.0)
			continue
		var b: Billet = s.b
		var l: float = b.length()
		var worst: int = -1
		var big: float = 0.12
		for i: int in Billet.N:
			var e: float = log(b.th[i] / Billet.plan(w.recipe, b.at(i) / l).y)
			if e > big:
				big = e
				worst = i
		if worst < 0: break
		var half: float = (b.zr[worst] - b.zl[worst]) / 2.0
		w.tool = 1 if half > Billet.plan(w.recipe, b.at(worst) / l).x * 1.05 else 0
		var u: float = randf_range(-0.25, 0.25)
		if style == 1: u = 0.75
		if style == 2: worst = clampi(worst + randi_range(-9, 9), 0, 39); u = randf_range(-1, 1)
		var c: Vector3 = b.spine()[worst][0]
		var p: Vector3 = w.piece.transform * (c + Vector3(0, 0, (b.zl[worst] + b.zr[worst]) / 2.0 + u * half)) + Vector3(0, b.th[20], 0)
		if absf(p.x) > 1.3: p.x = signf(p.x) * 1.3
		mouse(scr(p), 0)
		mouse(scr(p), 1)
		await wait(0.35)
		if n == 12: await snap("3舉鎚")
		mouse(scr(p), 2)
		n += 1
		await wait(0.16)
		if n == 24: await snap("4敲打中")
	print("敲了 ", n, " 下  長 ", s.b.length(), "  ", s.b.measure()["parts"])
	if not w.recipe in Billet.ENDS and style != 2:
		if s.avg() < 860.0:
			await heat(1000.0)
			w.go("anvil")
			await wait(0.7)
		w.tool = 2
		for q: float in ([0.8, -0.8] if style == 0 else [-0.8]):
			var b: Billet = s.b
			var i: int = b.ring_at(b.length() * {"sword": 0.84, "dagger": 0.62, "spear": 0.3}[w.recipe])
			w.slide = b.at(i)
			await wait(0.5)
			var p: Vector3 = w.piece.transform * ((b.spine()[i][0] as Vector3) + Vector3(0, 0, (b.zl[i] + b.zr[i]) / 2.0 + q * (b.zr[i] - b.zl[i]) / 2.0)) + Vector3(0, b.th[20], 0)
			mouse(scr(p), 0)
			mouse(scr(p), 1)
			await wait(0.1)
			mouse(scr(p), 2)
			await wait(0.4)
	w.target = {}
	w.slide = s.b.length() / 2.0
	await wait(0.4)
	await snap("5成形")
	await heat(ForgeMath.critical_temp(s.carbon) + 20.0)
	await w.rack()
	await heat(ForgeMath.critical_temp(s.carbon) + 40.0, true)
	w.go("quench")
	await wait(0.6)
	await drag(scr(Vector3(3.1, 2.3, 0.3)), scr(Vector3(3.75, 2.3, 0.3)), 0.3)
	await wait(0.5)
	await snap("6淬火前")
	for k: int in 3: await drag(scr(Vector3(3.75, 2.9, 0.3)), scr(Vector3(3.75, 1.9, 0.3)), 0.25)
	await snap("7淬火")
	await wait(1.5)
	print("硬化 ", s.hard_mean())
	w.go("fire")
	w.toggle_high()
	await wait(0.6)
	await drag(scr(Vector3(-4.28, 1.2, 0.85)), scr(Vector3(-4.28, 1.2, -0.3)), 0.5)
	n = 0
	while s.temper_mean() < {"sword": 272.0, "dagger": 225.0}.get(w.recipe, 285.0) and n < 4000:
		if s.furnace < 950.0: Input.action_press("forge_main")
		else: Input.action_release("forge_main")
		await get_tree().process_frame
		n += 1
	Input.action_release("forge_main")
	await snap("8回火")
	w.go("wheel")
	await wait(0.8)
	s.b.temp.fill(25.0)
	for sd: int in ([-1] if w.recipe in Billet.ENDS else ([-1, 1, 0] if style == 0 else [1] if style == 1 else [-1, 1])):
		w.side = sd
		w.at_x = 0.0
		await wait(0.3)
		for pass_: int in 4:
			var d: float = 1.0 if pass_ % 2 == 1 else -1.0
			var m: Vector2 = scr(Vector3(6.2, 1.6, 0.25))
			var far: Vector2 = scr(Vector3(7.2, 1.6, 0.25)) - m
			await drag(m, m + far * d * s.b.length(), s.b.length() * 2.2)
			if pass_ == 1 and sd == -1: await snap("9研磨")
	w.go("bench")
	if style > 0:
		for k: int in style: w._part("guard", 4); w._part("grip", 4); w._part("pommel", 3)
	await wait(0.8)
	await snap("A組裝")
	w.angle = 20.0
	w._angle(0.0)
	w._part("pommel", 3)
	print("筆記 ", Lore.book().size(), " ", Lore.book().keys())
	if style == 0:
		w.open_notes()
		await wait(0.3)
		await snap("C筆記")
		Lore.page(w.notes, Lore.entry("martensite"), Callable(), "回到工坊")
		await wait(0.3)
		await snap("D測驗")
		w.notes.on_close = Callable()
		w.notes.close()
	w.finish()
	await wait(1.2)
	await snap("B成品")
	print("成品 ", s.result["trait"], s.recipe["name"], " ", s.result["grade"], " 品質 ", s.result["quality"], " 形 %.0f 磨 %.0f 硬 %.1f 韌 %.1f 完整 %.0f" % [s.shape_score(), s.grind_score(), s.result["hrc"], s.result["tough"], s.integrity])
	var f: FileAccess = FileAccess.open(dir + "/geo.json", FileAccess.WRITE)
	f.store_string(JSON.stringify({"recipe": w.recipe, "geo": s.result["geo"], "parts": s.result["parts"]}))
	f.close()
	get_tree().quit()
