class_name Warmup
extends RefCounted
## 開場前先把各種材質畫過一次。瀏覽器第一次用到某種材質時要當場編譯，會讓畫面頓住，所以集中在載入畫面做完。


static func run(m: Main) -> void:
	var cover: CanvasLayer = CanvasLayer.new()
	cover.layer = 120
	m.add_child(cover)
	var bg: ColorRect = ColorRect.new()
	bg.color = Color("#0e0a0d")
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	cover.add_child(bg)
	UiKit.dock(bg, UiKit.label("正在暖爐……", 34, UiKit.INK, UiKit.serif()), Control.SIZE_SHRINK_CENTER, Control.SIZE_SHRINK_CENTER, [0, 0, 0, 0])
	m.hud.root.visible = false
	var tree: SceneTree = m.get_tree()
	await tree.process_frame
	await tree.process_frame
	var seen: Dictionary = {}
	Game.new_game()
	Game.st["companion"] = "kai"
	var list: Array = [["shop", "door"]]      # 手機只準備最少的，載入才不會太久
	if not Settings.low:
		list.append_array([["field", "gate"], ["lake", "gate"], ["golem", ""]])
	for a: Array in list:
		var s: Stage = Stage.create(a[0], a[1] if a[1] != "" else String(Game.load_json("stages")[a[0]]["spawns"].keys()[0]))
		m.add_child(s)
		_show_all(s, seen)
		for i: int in 3: await tree.process_frame
		s.queue_free()
		await tree.process_frame
	Portrait.of(m.hud, "莉恩", (Story.PEOPLE["lien"] as Dictionary).merged({"lead": true}), Callable())
	var f: Node3D = load("res://forge/forge_scene.tscn").instantiate()
	m.add_child(f)
	_show_all(f, seen)
	for i: int in 12: await tree.process_frame      # 立繪也在這段時間拍好
	f.queue_free()
	m._silence_forge()
	await tree.process_frame
	cover.queue_free()


## 把場上用到的每種材質貼在鏡頭前的小方片上，連目前看不到的特效也一起準備
static func _show_all(root: Node, seen: Dictionary) -> void:
	var cam: Camera3D = root.get_viewport().get_camera_3d()
	if cam == null:
		return
	var k: int = 0
	for n: Node in root.find_children("*", "GeometryInstance3D", true, false):
		var mats: Array = [(n as GeometryInstance3D).material_override, (n as GeometryInstance3D).material_overlay]
		var mesh: Mesh = null
		if n is MeshInstance3D: mesh = (n as MeshInstance3D).mesh
		elif n is CPUParticles3D: mesh = (n as CPUParticles3D).mesh
		elif n is MultiMeshInstance3D and (n as MultiMeshInstance3D).multimesh: mesh = (n as MultiMeshInstance3D).multimesh.mesh
		if mesh:
			for i: int in mesh.get_surface_count(): mats.append(mesh.surface_get_material(i))
		for t: Material in mats:
			if t == null:
				continue
			var key: String = _kind(t)
			if seen.has(key):
				continue
			seen[key] = true
			var q: MeshInstance3D = MeshInstance3D.new()
			var b: BoxMesh = BoxMesh.new()
			b.size = Vector3.ONE * 0.06
			q.mesh = b
			q.material_override = t
			cam.add_child(q)
			q.position = Vector3(-0.9 + 0.12 * (k % 16), 0.4 - 0.12 * (k / 16), -2.0)
			k += 1


## 同一種著色方式只需要準備一次
static func _kind(t: Material) -> String:
	if t is ShaderMaterial:
		return str((t as ShaderMaterial).shader.get_rid())
	var b: BaseMaterial3D = t as BaseMaterial3D
	return "std%d_%d_%d_%d_%d_%d_%s_%s_%s_%s" % [b.shading_mode, b.transparency, b.blend_mode, b.cull_mode, b.billboard_mode, b.depth_draw_mode, b.vertex_color_use_as_albedo, b.emission_enabled, b.no_depth_test, b.albedo_texture != null]
