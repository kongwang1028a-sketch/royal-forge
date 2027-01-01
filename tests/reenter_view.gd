extends Node
## 角色離開場景再回來（打鐵後回店），裝備要留在身上：-- 輸出.png；左邊離開前，右邊回來後。會印出差異像素數
func _ready() -> void:
	var out: Image = Image.create(900, 560, false, Image.FORMAT_RGBA8)
	var v: SubViewport = SubViewport.new()
	v.size = Vector2i(450, 560)
	v.own_world_3d = true
	v.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	add_child(v)
	var env: Environment = Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color("#8a7a70")
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color.WHITE
	var we: WorldEnvironment = WorldEnvironment.new()
	we.environment = env
	v.add_child(we)
	var cam: Camera3D = Camera3D.new()
	cam.fov = 30.0
	v.add_child(cam)
	cam.look_at_from_position(Vector3(0, 1.1, 4.4), Vector3(0, 0.9, 0))
	var stage: Node3D = Node3D.new()
	v.add_child(stage)
	var h: Humanoid = Humanoid.create(Story.PEOPLE["lien"], true)
	stage.add_child(h)
	var shots: Array[Image] = []
	for k: int in 2:
		if k == 1:
			v.remove_child(stage)
			for i: int in 5: await get_tree().process_frame
			v.add_child(stage)
			cam.current = true
		for i: int in 6:
			h.animate(1.0 / 30.0)
			h._blink = 9.0
			await get_tree().process_frame
		await RenderingServer.frame_post_draw
		var img: Image = v.get_texture().get_image()
		img.convert(Image.FORMAT_RGBA8)
		shots.append(img)
		out.blit_rect(img, Rect2i(0, 0, 450, 560), Vector2i(k * 450, 0))
	var bad: int = 0
	for y: int in 560:
		for x: int in 450:
			var a: Color = shots[0].get_pixel(x, y)
			var b: Color = shots[1].get_pixel(x, y)
			if absf(a.r - b.r) + absf(a.g - b.g) + absf(a.b - b.b) > 0.3: bad += 1
	print("離開再回來 差異像素 ", bad, "  ", "合格" if bad < 3000 else "不合格")
	out.save_png(OS.get_cmdline_user_args()[0])
	get_tree().quit()
