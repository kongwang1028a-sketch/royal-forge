extends Node3D
## 模型檢視：xvfb-run godot --path . --rendering-driver opengl3 res://tests/model_view.tscn -- <people|foes|bosses> <輸出.png> [動作]

func _ready() -> void:
	Settings.values["quality"] = "high"
	Settings._apply()
	var a: PackedStringArray = OS.get_cmdline_user_args()
	var env: Environment = Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color("#8d9a86")
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color("#c4c6d6")
	env.ambient_light_energy = 0.55
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	env.tonemap_white = 1.6
	env.glow_enabled = true
	var we: WorldEnvironment = WorldEnvironment.new()
	we.environment = env
	add_child(we)
	var sun: DirectionalLight3D = DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-48, 32, 0)
	sun.light_energy = 0.75
	sun.light_color = Color("#fff2dc")
	sun.shadow_enabled = true
	add_child(sun)
	Kit.add(self, Kit.box(80, 0.1, 80), Kit.mat(Color("#7f8c78")), Vector3(0, -0.05, 0))
	var cam: Camera3D = Camera3D.new()
	add_child(cam)
	cam.current = true
	var hs: Array = []
	if a[0] == "hero":
		var modes: Array = ["idle", "run", "windup", "swing", "talk", "hurt", "drink", "kneel"]
		for i: int in 8:
			var h: Humanoid = Humanoid.create(Story.PEOPLE[["lien", "lien", "lien", "lien", "kai", "ada", "noa", "sia"][i]])
			h.position = Vector3((i % 4 - 1.5) * 1.5, 0, -1.0 if i < 4 else 1.0)
			h.rotation_degrees.y = [20, 75, 40, 40, 200, 160, -30, 190][i]
			h.mode = modes[i] if i < 5 else ["idle", "talk", "walk"][i - 5]
			h.progress = 0.75
			if i < 4: h.hold(["sword", "sword", "axe", "sword"][i])
			add_child(h)
			hs.append(h)
		cam.fov = 26
		cam.position = Vector3(0, 3.4, 8.0)
		cam.look_at(Vector3(0, 0.7, 0))
	elif a[0] == "close":      # 近照：-- close out.png 動作 人物...
		var ids: PackedStringArray = a.slice(3)
		for i: int in ids.size():
			var h: Humanoid = Humanoid.create(Story.PEOPLE[ids[i]])
			h.position = Vector3((i - (ids.size() - 1) / 2.0) * 1.15, 0, 0)
			h.rotation_degrees.y = 160.0 if i % 2 == 1 else 25.0
			h.mode = a[2]
			if a[2] == "run": h.position -= Basis(Vector3.UP, h.rotation.y).z * 5.4 * 70 / 60.0
			add_child(h)
			hs.append(h)
		cam.fov = 22
		cam.position = Vector3(0, 1.75, 5.9)
		cam.look_at(Vector3(0, 0.68, 0))
	elif a[0] == "roll":
		for i: int in 7:
			var h: Humanoid = Humanoid.create(Story.PEOPLE["lien"])
			h.position = Vector3((i - 3) * 1.1, 0, 0)
			h.rotation_degrees.y = 65
			h.mode = "roll"
			h.progress = i / 6.0
			add_child(h)
			hs.append(h)
		cam.fov = 24
		cam.position = Vector3(0, 2.4, 8.0)
		cam.look_at(Vector3(0, 0.6, 0))
	elif a[0] == "people":
		var n: int = 0
		for id: String in Story.PEOPLE:
			var h: Humanoid = Humanoid.create(Story.PEOPLE[id])
			h.position = Vector3((n % 6 - 2.5) * 1.15, 0, -1.9 if n < 6 else 0.6)
			h.rotation_degrees.y = [12.0, -14.0][n % 2]
			h.mode = a[2] if a.size() > 2 else "idle"
			h.progress = 0.6
			if id == "lien": h.hold("sword")
			if id == "kai": h.hold("sword")
			if id == "ada": h.hold("spear")
			if id == "baro": h.hold("axe")
			add_child(h)
			hs.append(h)
			n += 1
		cam.fov = 26
		cam.position = Vector3(0, 3.0, 9.6)
		cam.look_at(Vector3(0, 0.62, -0.5))
	else:
		var ids: Array = []
		for id: String in Game.enemies:
			if Game.enemies[id].has("boss") == (a[0] == "bosses"):
				ids.append(id)
		var gap: float = 5.6 if a[0] == "bosses" else 2.9
		var per: int = 3 if a[0] == "bosses" else 5
		for i: int in ids.size():
			var e: Enemy = Enemy.create(ids[i], false)
			e.position = Vector3((i % per - (per - 1) / 2.0) * gap + (gap / 2.0 if i >= per and ids.size() % per != 0 else 0.0), 0, -gap * 0.75 if i < per else gap * 0.45)
			e.rotation_degrees.y = 24.0
			add_child(e)
			if e.human: hs.append(e.human)
		cam.fov = 28
		cam.position = Vector3(0, 9.0, 24.0) if a[0] == "bosses" else Vector3(0, 5.2, 15.5)
		cam.look_at(Vector3(0, 1.4 if a[0] == "bosses" else 0.45, -0.5))
	for i: int in 70:
		for h: Humanoid in hs:
			h._blink = 2.0
			if h.mode == "run": h.position += Basis(Vector3.UP, h.rotation.y).z * 5.4 / 60.0      # 讓慣性看得出來
			h.animate(1.0 / 60.0)
		if i > 60: await get_tree().process_frame
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(a[1])
	get_tree().quit()
