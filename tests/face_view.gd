extends Node
## 臉部近照：-- 輸出.png 角色；正面、側一點、說話、眨眼
func _ready() -> void:
	var a: PackedStringArray = OS.get_cmdline_user_args()
	var out: Image = Image.create(1600, 560, false, Image.FORMAT_RGBA8)
	for k: int in 4:
		var v: SubViewport = SubViewport.new()
		v.size = Vector2i(400, 560)
		v.own_world_3d = true
		v.msaa_3d = Viewport.MSAA_4X
		v.render_target_update_mode = SubViewport.UPDATE_ALWAYS
		add_child(v)
		var env: Environment = Environment.new()
		env.background_mode = Environment.BG_COLOR
		env.background_color = Color("#8a7a70")
		env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
		env.ambient_light_color = Color("#c8b8c0")
		env.ambient_light_energy = 0.62
		var we: WorldEnvironment = WorldEnvironment.new()
		we.environment = env
		v.add_child(we)
		var sun: DirectionalLight3D = DirectionalLight3D.new()
		sun.rotation_degrees = Vector3(-32, 38, 0)
		sun.light_color = Color("#ffe6c4")
		sun.light_energy = 0.95
		v.add_child(sun)
		var h: Humanoid = Humanoid.create(Story.PEOPLE[a[1]], true)
		h.rotation.y = [0.0, -0.45, -0.34, 0.0][k]
		v.add_child(h)
		var cam: Camera3D = Camera3D.new()
		cam.fov = 20.0
		v.add_child(cam)
		var at: Vector3 = h.head.global_position + Vector3(0, 0.1, 0)
		cam.position = at + Vector3(0, 0.05, 1.45)
		cam.look_at(at)
		for i: int in 8:
			h.animate(1.0 / 30.0)
			await get_tree().process_frame
		h._blink = 9.0
		if k == 2:
			h.mode = "talk"
			h.t = 0.11
		if k == 1: h.calm = true
		if k == 3: h._blink = 0.0
		h.animate(0.01)
		for i: int in 3: await get_tree().process_frame
		var img: Image = v.get_texture().get_image()
		img.convert(Image.FORMAT_RGBA8)
		out.blit_rect(img, Rect2i(0, 0, 400, 560), Vector2i(k * 400, 0))
		v.queue_free()
	out.save_png(a[0])
	get_tree().quit()
