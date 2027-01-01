extends Node
## 所有角色的脖子近照（背景用亮色，破洞一眼就看得出來）：-- 輸出.png 角色...
func _ready() -> void:
	var a: PackedStringArray = OS.get_cmdline_user_args()
	var n: int = a.size() - 1
	var out: Image = Image.create(7 * 230, ceili(n * 2 / 7.0) * 230, false, Image.FORMAT_RGBA8)
	for k: int in n * 2:
		var v: SubViewport = SubViewport.new()
		v.size = Vector2i(230, 230)
		v.own_world_3d = true
		v.render_target_update_mode = SubViewport.UPDATE_ALWAYS
		add_child(v)
		var env: Environment = Environment.new()
		env.background_mode = Environment.BG_COLOR
		env.background_color = Color("#00ff40")
		env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
		env.ambient_light_color = Color.WHITE
		env.ambient_light_energy = 0.9
		var we: WorldEnvironment = WorldEnvironment.new()
		we.environment = env
		v.add_child(we)
		var h: Humanoid = Humanoid.create({"model": a[1 + k / 2]}, true)
		h.rotation.y = -0.45 if k % 2 == 0 else 1.5
		v.add_child(h)
		var cam: Camera3D = Camera3D.new()
		cam.fov = 20.0
		v.add_child(cam)
		for i: int in 3:
			h.animate(1.0 / 30.0)
			await get_tree().process_frame
		var at: Vector3 = h.head.global_position + Vector3(0, -0.02, 0)
		cam.position = at + Vector3(0, 0.0, 1.0)
		cam.look_at(at)
		for i: int in 3: await get_tree().process_frame
		var img: Image = v.get_texture().get_image()
		img.convert(Image.FORMAT_RGBA8)
		out.blit_rect(img, Rect2i(0, 0, 230, 230), Vector2i(k % 7 * 230, k / 7 * 230))
		v.queue_free()
	out.save_png(a[0])
	get_tree().quit()
