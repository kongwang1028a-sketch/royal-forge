extends Node
## 手機畫面檢查：用真正的觸控事件操作。需環境變數 FORGE_TOUCH=1。-- 輸出資料夾
var m: Main
var out: String


func shot(n: String) -> void:
	RenderingServer.render_loop_enabled = true
	for i: int in 5: await get_tree().process_frame
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png("%s/%s.png" % [out, n])
	RenderingServer.render_loop_enabled = false      # 需搭配 --fixed-fps 60


func wait(t: float) -> void:
	await get_tree().create_timer(t).timeout


func touch(at: Vector2, down: bool, i: int = 0) -> void:
	var e: InputEventScreenTouch = InputEventScreenTouch.new()
	e.position = get_viewport().get_screen_transform() * at
	e.index = i
	e.pressed = down
	Input.parse_input_event(e)
	await get_tree().process_frame
	await get_tree().process_frame


func drag(at: Vector2, i: int = 0) -> void:
	var e: InputEventScreenDrag = InputEventScreenDrag.new()
	e.position = get_viewport().get_screen_transform() * at
	e.index = i
	Input.parse_input_event(e)
	await get_tree().process_frame


func tap(at: Vector2) -> void:
	await touch(at, true)
	await wait(0.08)
	await touch(at, false)


func press(text: String, root: Node = self) -> void:
	for b: Node in get_tree().root.find_children("*", "Button", true, false):
		if (b as Button).text.begins_with(text) and (b as Button).is_visible_in_tree() and not (b as Button).disabled:
			if m.menu.scroll.is_ancestor_of(b):
				m.menu.scroll.ensure_control_visible(b)
				await get_tree().process_frame
			var r: Rect2 = (b as Button).get_global_rect()
			var v: Vector2 = get_viewport().get_visible_rect().size
			if not Rect2(Vector2.ZERO, v).encloses(r):
				print("超出畫面：", text, r, v)
			await tap(r.get_center())
			await wait(0.2)
			return
	print("找不到按鈕：", text)


func _ready() -> void:
	Settings.values["forge_taught"] = 9      # 測試直接操作，不看教學
	out = OS.get_cmdline_user_args()[0]
	m = Main.new()
	add_child(m)
	RenderingServer.render_loop_enabled = false
	await wait(0.6)
	print("畫面 ", get_viewport().get_visible_rect().size, " 低畫質 ", Settings.low, " 觸控 ", Settings.touch)
	await shot("01標題")
	await press("設定")
	await shot("02設定")
	await press("返回")
	await press("新遊戲")
	await wait(1.5)
	await shot("03對話")
	for i: int in 60:
		if not m.hud.dialog.visible and not m.busy: break
		await tap(Vector2(500, 300))
		await wait(0.15)
	print("開場結束 ", not m.busy)
	await shot("04店內")
	if OS.get_cmdline_user_args().size() < 2:
		# 搖桿往左走，再按互動
		var x0: float = m.stage.player.position.x
		await touch(Vector2(200, 520), true, 0)
		await drag(Vector2(110, 520), 0)
		await wait(0.6)
		await drag(Vector2(20, 520), 0)
		await wait(0.3)
		print("搖桿移動 ", x0 - m.stage.player.position.x > 0.8, " 奔跑 ", m.stage.player.running)
		await touch(Vector2(20, 520), false, 0)
		await wait(0.2)
		print("放開後停止 ", Input.get_vector("move_left", "move_right", "move_up", "move_down") == Vector2.ZERO)
		m.stage.player.position = Vector3(1.6, 0, -1.6)
		await wait(0.2)
		await tap(m.pad._pill().get_center())
		await wait(0.3)
		print("互動開啟選單 ", m.menu.is_open)
		await shot("05鐵砧")
		await press("祖父留下的鋼錠")
		await wait(0.3)
		if m.menu.title.text == "鐵砧": await press("確定")
		await wait(0.3)
		await shot("06武器種類")
		await press("匕首")
		if m.menu.is_open: await press("確定")
		await wait(1.2)
		var f: Node = m.forge
		print("進入鍛造 ", f != null)
		await shot("07加熱")
		var hb: Vector2 = f.ui.hold_button.get_global_rect().get_center()
		await touch(hb, true)
		for i: int in 600:
			await get_tree().process_frame
			if f.s.temp > 1080.0: break
		await touch(hb, false)
		print("按住鼓風 溫度 ", f.s.temp)
		await press("夾到鐵砧")
		await wait(0.6)
		var beat: float = f.bal["strike"]["beat"]
		for i: int in 3000:
			await get_tree().process_frame
			if f.s.step != ForgeSession.Step.FORGE: break
			if f.s.in_furnace:
				if f.s.temp > 1120.0: await press("夾到鐵砧")
				elif not f.ui.hold_pressed(): await touch(f.ui.hold_button.get_global_rect().get_center(), true)
				continue
			if f.ui.gauge.phase > 0.96:
				await touch(Vector2(700, 300), true)
				await touch(Vector2(700, 300), false)
				if i < 300 and f.s.progress > 5.0: await shot("08敲打")
			if f.s.temp < 820.0:
				await press("送回爐中")
		print("成形 ", f.s.progress, " 完整 ", f.s.integrity)
		await wait(1.6)
		await shot("09正火")
		await press("正火一次")
		await wait(2.6)
		await press("進入淬火")
		await wait(0.5)
		await shot("10淬火")
		hb = f.ui.hold_button.get_global_rect().get_center()
		await touch(hb, true)
		for i: int in 900:
			await get_tree().process_frame
			if f.s.temp > ForgeMath.critical_temp(f.s.carbon) + 40.0: break
		await touch(hb, false)
		await press("用磁鐵測試")
		await press("浸入")
		await wait(4.0)
		await shot("11回火")
		hb = f.ui.hold_button.get_global_rect().get_center()
		await touch(hb, true)
		for i: int in 900:
			await get_tree().process_frame
			if f.s.temper_peak > 222.0: break
		await touch(hb, false)
		await press("取出")
		await wait(2.2)
		await shot("12研磨")
		for i: int in 1500:
			await get_tree().process_frame
			if f.s.step != ForgeSession.Step.GRIND: break
			var want: int = 0 if f.s.grind_angle > 20.6 else (1 if f.s.grind_angle < 19.4 else -1)
			for q: int in 2:
				var b: Button = f.grind_buttons[q]
				if q == want and not b.button_pressed: await touch(b.get_global_rect().get_center(), true)
				elif q != want and b.button_pressed: await touch(b.get_global_rect().get_center(), false)
		await wait(1.2)
		await shot("13成品")
		print("品質 ", f.s.result.get("quality"))
		await press("完成")
		await wait(1.0)
		for i: int in 40:
			if not m.hud.dialog.visible and not m.busy: break
			await tap(Vector2(500, 300))
			await wait(0.15)
	# 野外戰鬥
	if Game.st["weapons"].is_empty():
		Game.add_weapon("sword", {"grade": "A", "quality": 85.0, "hrc": 55.0, "tough": 50.0, "sharp": 90.0, "price": 140, "carbon": 0.7, "purity": 0.9, "integrity": 100.0}, "測試鋼")
	Game.st["equipped"] = Game.st["weapons"][0]["uid"]
	m.go("field", "gate", true)
	await wait(1.2)
	for i: int in 40:
		if not m.hud.dialog.visible and not m.busy: break
		await tap(Vector2(500, 300))
		await wait(0.15)
	var e: Enemy = m.stage.enemies[0]
	m.stage.player.position = e.position + Vector3(1.6, 0, 0.6)
	await wait(0.6)
	var v: Vector2 = m.pad.pad.size
	await touch(Vector2(200, 520), true, 0)      # 兩指同時：移動加攻擊
	await drag(Vector2(130, 500), 0)
	await touch(v - Vector2(140, 135), true, 1)
	await wait(0.15)
	print("兩指同時 攻擊 ", m.stage.player.state, " 搖桿 ", Input.get_vector("move_left", "move_right", "move_up", "move_down"))
	await shot("14戰鬥")
	await touch(v - Vector2(140, 135), false, 1)
	await touch(Vector2(130, 500), false, 0)
	await wait(0.7)
	await tap(v - Vector2(282, 226))
	print("翻滾 ", m.stage.player.state)
	await wait(0.8)
	m.go("town", "shop", true)
	await wait(1.2)
	await wait(1.0)
	for i: int in 40:
		if not m.hud.dialog.visible and not m.busy: break
		await tap(Vector2(500, 300))
		await wait(0.15)
	await shot("15王都")
	Settings.values["quality"] = "high"
	Settings._apply()
	await shot("16王都高畫質")
	await tap(Vector2(v.x - 58, 56))
	await wait(0.3)
	await shot("17選單")
	get_tree().quit()
