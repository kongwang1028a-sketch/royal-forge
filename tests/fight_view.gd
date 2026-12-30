extends Node
## 打擊畫面檢視：-- 輸出資料夾。需 --fixed-fps 60
var m: Main
var out: String

func shot(n: String) -> void:
	RenderingServer.render_loop_enabled = true
	for i: int in 2: await get_tree().process_frame
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png("%s/%s.png" % [out, n])
	RenderingServer.render_loop_enabled = false      # 需搭配 --fixed-fps 60

func frames(n: int) -> void:
	for i: int in n: await get_tree().process_frame

func enter(id: String, spawn: String) -> void:
	m.go(id, spawn, true)
	for i: int in 260:
		await get_tree().process_frame
		if m.hud.dialog.visible:
			m.hud.press_advance()

func _ready() -> void:
	out = OS.get_cmdline_user_args()[0]
	Settings.values["quality"] = "low" if OS.has_environment("LOW") else "high"
	Settings._apply()
	m = Main.new()
	add_child(m)
	RenderingServer.render_loop_enabled = false
	await frames(3)
	Game.new_game()
	Game.add_weapon("sword", {"grade": "S", "quality": 95.0, "hrc": 57.0, "tough": 60.0, "sharp": 90.0, "price": 140, "carbon": 0.7, "purity": 0.9, "integrity": 100.0}, "測試鋼")
	Game.st["equipped"] = Game.st["weapons"][0]["uid"]
	await enter("field", "gate")
	var p: Player = m.stage.player
	var e: Enemy = null
	for x: Enemy in m.stage.enemies:
		if x.id == "wolf": e = x
	Game.st["minutes"] = 600.0
	m.stage._light(1.0)
	for x: Enemy in m.stage.enemies:
		if x != e: x.position = Vector3(26, 0, 18)
	p.position = m.stage.resolve(e.position + Vector3(1.6, 0, 1.2), 0.4)
	e.max_hp = 900.0
	e.hp = 900.0
	m.stage._cam(1.0)
	RenderingServer.render_loop_enabled = true
	for a: String in ["light", "heavy"]:
		for r: int in 200:
			p.mercy = 99.0
			p.position = m.stage.resolve(e.position + (p.position - e.position).normalized() * 1.7, 0.4)
			if p.state == "free" and e.state != "active": break
			await get_tree().process_frame
		p.stamina = 100.0
		e._go("rec")
		e.atk = {"rec": 200, "wind": 30, "shape": "circle"}
		p.press(a)
		var seen: bool = false
		for r: int in 90:
			await get_tree().process_frame
			if a == "heavy" and r == 22: await shot("2蓄力"); RenderingServer.render_loop_enabled = true
			if p.hit_done and not seen:
				seen = true
				await frames(2); await shot("%s命中" % ["1", "3"][int(a == "heavy")]); RenderingServer.render_loop_enabled = true
				await frames(7); await shot("%s命中後" % ["1", "4"][int(a == "heavy")]); RenderingServer.render_loop_enabled = true
				break
	e.take(9999, p.position, true)
	await frames(45); await shot("5倒下")
	p.hp = 18.0
	p.flash = 0.0
	await frames(40); await shot("6瀕死")
	Game.st["max_hp"] = 160
	await enter("golem", "door")
	m.stage.player.hp = 160
	m.stage.player.position = Vector3(0, 0, 2.5)
	m.stage.boss.alert = false
	m.stage.boss.state = "idle"
	m.stage.boss.wake()
	m.stage.player.mercy = 99
	await frames(35); await shot("7頭目現身")
	for i: int in 900:
		await get_tree().process_frame
		if m.stage.boss.state == "active" and m.stage.boss.atk["shape"] in ["circle", "cone"]: break
	await frames(3); await shot("8砸地")
	m.stage.boss.take(99999, Vector3.ZERO, true)
	await frames(75); await shot("9討伐")
	get_tree().quit()
