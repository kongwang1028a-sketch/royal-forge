extends Node
## 觸控：搖桿推著走時按翻滾，每次都要翻得出來。需 FORGE_TOUCH=2
var m: Main


func finger(at: Vector2, i: int, down: bool) -> void:
	var e: InputEventScreenTouch = InputEventScreenTouch.new()
	e.position = get_viewport().get_screen_transform() * at
	e.index = i
	e.pressed = down
	Input.parse_input_event(e)
	await get_tree().process_frame
	await get_tree().process_frame


func _ready() -> void:
	m = Main.new()
	add_child(m)
	await get_tree().process_frame
	Game.new_game()
	Game.st["flags"]["intro"] = true
	Game.add_weapon("sword", {"grade": "A", "quality": 85.0, "hrc": 55.0, "tough": 50.0, "sharp": 90.0, "price": 140, "carbon": 0.7, "purity": 0.9, "integrity": 100.0}, "測試鋼")
	Game.st["equipped"] = Game.st["weapons"][0]["uid"]
	m.title.queue_free()
	m.title = null
	m.go("field", "gate")
	for i: int in 400:
		await get_tree().process_frame
		if m.hud.dialog.visible:
			m.hud.press_advance()
	var bad: int = 0
	for push: float in [85.0, 140.0]:      # 走路、推到底奔跑
		for run_s: float in [0.5, 3.0, 6.0, 12.0]:
			var p: Player = m.stage.player
			for e: Enemy in m.stage.enemies.duplicate(): e.position = Vector3(500, 0, 500)
			p.hp = p.max_hp
			p.stamina = 100.0
			p.position = Vector3(0, 0, 0)
			var o: Vector2 = Vector2(200, 520)
			await finger(o, 0, true)
			for i: int in int(run_s * 60):
				var d: InputEventScreenDrag = InputEventScreenDrag.new()
				d.index = 0
				d.position = get_viewport().get_screen_transform() * (o + Vector2(push * (1 if (i / 40) % 2 == 0 else -1), 0))
				Input.parse_input_event(d)
				await get_tree().process_frame
			var st: float = p.stamina
			var at: Vector2 = m.pad.pad.size - Vector2(282, 226)
			await finger(at, 1, true)
			var ok: bool = p.state == "roll"
			await finger(at, 1, false)
			await finger(o, 0, false)
			print("推 %d 移動 %.1f 秒　體力 %.0f　翻滾 %s" % [push, run_s, st, ok])
			if not ok: bad += 1
			for i: int in 60: await get_tree().process_frame
	print("翻滾失敗 %d 次" % bad)
	get_tree().quit(bad)
