extends Node
## 布料物理：跑、急轉、翻滾、揮擊、瞬移後，布不能爆開、不能長時間插進腿裡；並量每人每幀耗時
func _ready() -> void:
	var bad: int = 0
	var cam: Camera3D = Camera3D.new()
	add_child(cam)
	Settings.low = false
	for id: String in Story.PEOPLE:
		var h: Humanoid = Humanoid.create(Story.PEOPLE[id])
		add_child(h)
		var worst: float = 0.0
		var inside: int = 0
		var total: int = 0
		var us: int = 0
		var n: int = 0
		for i: int in 600:
			h.mode = ["run", "walk", "idle", "swing", "roll", "run"][i / 100]
			h.progress = fmod(i / 32.0, 1.0)
			h.rotation.y = 2.6 * sin(i * 0.05)
			h.position += h.global_basis.z * ({"run": 5.4, "walk": 3.6, "roll": 6.0}.get(h.mode, 0.0) as float) / 60.0
			if i == 350: h.position += Vector3(30, 0, 0)
			cam.look_at_from_position(h.position + Vector3(0, 8, 8), h.position)
			var t0: int = Time.get_ticks_usec()
			h.animate(1.0 / 60.0)
			us += Time.get_ticks_usec() - t0
			n += 1
			if h.owed > 0.0: continue      # 配角隔格計算，沒算的那格布料整塊跟著身體，不必量
			for r: ClothRig in h.rigs:
				for k: int in r.p.size():
					var d: float = r.p[k].distance_to(r.global_transform * r.def.rest[k])
					if not is_finite(d): d = 99.0
					worst = maxf(worst, d)
				if r.def.groups[0]["wrap"]:
					var a: Vector3 = h.leg_l.global_position
					var ab: Vector3 = h.shin_l.global_position - a
					for k: int in r.p.size():
						total += 1
						var m: Vector3 = r.p[k] - a - ab * clampf((r.p[k] - a).dot(ab) / ab.length_squared(), 0, 1)
						if m.length() < 0.085 * h.body.scale.x: inside += 1
		print("%s 質點 %d　最大位移 %.2f　插入腿 %.1f%%　每幀 %.0f µs" % [id, h.rigs.reduce(func(x: int, r: ClothRig) -> int: return x + r.p.size(), 0), worst, 100.0 * inside / maxi(total, 1), us / float(n)])
		if (total + int(worst * 1000) == 0 and not (h.anime and h.rigs.is_empty())) or worst > 1.8 or inside > total * 0.05: bad += 1
		h.free()
	print("不合格 %d" % bad)
	get_tree().quit(bad)
