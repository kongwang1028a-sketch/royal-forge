extends Node
var OLD: bool = OS.has_environment("OLD")      # 對照組：舊的直線追擊
## 追擊測試：障礙物兩側各放敵人與玩家，確認敵人繞得過去。
func _reach(st: Stage, a: Vector3, b: Vector3, r: float, near: float) -> bool:
	var q: Array = [Vector2i.ZERO]
	var seen: Dictionary = {Vector2i.ZERO: true}
	while not q.is_empty():
		var c: Vector2i = q.pop_front()
		var p: Vector3 = a + Vector3(c.x, 0, c.y) * 0.2
		if p.distance_to(b) < near: return true
		for d: Vector2i in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
			var n: Vector2i = c + d
			if seen.has(n) or absi(n.x) > 60 or absi(n.y) > 60: continue
			var w: Vector3 = a + Vector3(n.x, 0, n.y) * 0.2
			if st.resolve(w, r).distance_to(w) < 0.02:
				seen[n] = true
				q.append(n)
	return false


func _ready() -> void:
	Game.new_game()
	var tries: int = 0
	var bad: int = 0
	for id: String in Game.load_json("stages"):
		var st: Stage = Stage.create(id, "")
		add_child(st)
		if st.enemies.is_empty() or st.player == null:
			st.free()
			continue
		for e: Enemy in st.enemies:
			if e.boss: continue
			var near: Array = st.circles.duplicate()
			near.sort_custom(func(a: Vector3, b: Vector3) -> bool: return Vector2(a.x - e.home.x, a.y - e.home.z).length() < Vector2(b.x - e.home.x, b.y - e.home.z).length())
			for c: Vector3 in near.slice(0, 4):
				for a: float in [0.0, PI / 2]:
					var d: Vector3 = Vector3(cos(a), 0, sin(a)) * (c.z + 1.6)
					var at: Vector3 = Vector3(c.x, 0, c.y)
					var goal: Vector3 = st.resolve(at + d, 0.4)
					e.position = st.resolve(at - d, e.radius)
					if goal.distance_to(at + d) > 0.5: continue
					st.player.position = goal
					e.home = goal
					tries += 1
					var ok: bool = false
					for i: int in 900:
						if OLD: e.shift(e.flat_to(goal).normalized() * float(e.data["speed"]) / 60.0)
						else: e._walk(e.flat_to(goal).normalized(), float(e.data["speed"]), 1.0 / 60)
						if e.flat_to(goal).length() < 1.6 + e.radius:
							ok = true
							break
					if not ok and not _reach(st, st.resolve(at - d, e.radius), goal, e.radius, 1.6 + e.radius):
						tries -= 1      # 本來就沒有路
					elif not ok:
						bad += 1
						print("卡住 ", id, " ", e.id, " 石頭 ", c)
		st.free()
	print("追擊 %d 次，卡住 %d 次" % [tries, bad])
	get_tree().quit(1 if bad else 0)
