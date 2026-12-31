extends Node
## 進場與最慢一格的時間，再列出人物的面數。--headless --fixed-fps 60
func _ready() -> void:
	var m: Main = Main.new()
	add_child(m)
	for i: int in 5: await get_tree().process_frame
	Game.new_game()
	for e: Dictionary in Story.data["events"]: Game.st["flags"]["ev_" + String(e["id"])] = 1
	Game.st["companion"] = "kai"
	for a: Array in [["shop", "door"], ["town", "gate"], ["field", "gate"], ["swamp", "camp"], ["golem", ""]]:
		var sp: String = a[1] if a[1] != "" else String(Game.load_json("stages")[a[0]]["spawns"].keys()[0])
		var t0: int = Time.get_ticks_usec()
		var s: Stage = Stage.create(a[0], sp)
		var t1: int = Time.get_ticks_usec()
		m.add_child(s)
		print("%s 建立 %.0f ＋ 加入 %.0f ms" % [a[0], (t1 - t0) / 1000.0, (Time.get_ticks_usec() - t1) / 1000.0])
		s.queue_free()
		await get_tree().process_frame
		m.go(a[0], sp, true)
		var slow: Array = []
		for i: int in 200:
			var u: int = Time.get_ticks_usec()
			await get_tree().process_frame
			var ms: float = (Time.get_ticks_usec() - u) / 1000.0
			if ms > 8.0: slow.append([i, snappedf(ms, 0.1)])
		print("   慢格 ", slow)
	for id: String in ["lien", "kai", "mother", "king"]:
		if not Story.PEOPLE.has(id): continue
		var h: Humanoid = Humanoid.create(Story.PEOPLE[id])
		var n: int = 0
		var parts: String = ""
		for p: MeshInstance3D in h.parts:
			var k: int = 0
			for i: int in p.mesh.get_surface_count(): k += p.mesh.surface_get_array_index_len(i) / 3
			n += k
			parts += " %d" % k
		print(id, " 三角形 ", n, " 部件 ", h.parts.size(), "：", parts)
		h.free()
	get_tree().quit()
