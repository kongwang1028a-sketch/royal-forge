class_name Warmup
extends RefCounted
## 開場前先把各種材質畫過一次。瀏覽器第一次用到某種材質時要當場編譯，會讓畫面頓住，所以集中在載入畫面做完。


## 引擎會把沒人在用的材質連同編譯結果一起丟掉，特效下次出現就得重新編譯、畫面頓住。
## 所以每一種都留一份在這裡，直到遊戲結束。
static var _alive: Array = []
const SHADERS: Array = [preload("res://world/steel.gdshader"), preload("res://world/anime.gdshader"), preload("res://world/anime_line.gdshader"), preload("res://world/foliage.gdshader"), preload("res://world/ground.gdshader"), preload("res://world/pbr.gdshader"), preload("res://world/figure.gdshader"), preload("res://world/shaft.gdshader"), preload("res://world/water.gdshader"), preload("res://world/mist.gdshader"), preload("res://ui/screen.gdshader"), preload("res://ui/dof.gdshader")]


static func _hold(root: Node) -> void:
	for n: Node in root.find_children("*", "", true, false):
		if n is GeometryInstance3D:
			for t: Material in _mats(n):
				if t and not t in _alive:
					_alive.append(t)
		elif n is CanvasItem and (n as CanvasItem).material and not (n as CanvasItem).material in _alive:
			_alive.append((n as CanvasItem).material)


static func _mats(n: GeometryInstance3D) -> Array:
	var mats: Array = [n.material_override, n.material_overlay]
	var mesh: Mesh = null
	if n is MeshInstance3D: mesh = (n as MeshInstance3D).mesh
	elif n is CPUParticles3D: mesh = (n as CPUParticles3D).mesh
	if mesh:
		for i: int in mesh.get_surface_count(): mats.append(mesh.surface_get_material(i))
	return mats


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
	var at: int = Time.get_ticks_msec()
	await tree.process_frame
	await tree.process_frame
	while _gpu_left() > 0 and Time.get_ticks_msec() - at < 60000:      # 網頁正在同時編譯所有光影程式，等它編完才不會卡住畫面
		await tree.create_timer(0.1).timeout
	_log("gpu", at)
	_step(1)
	await Audio.prepare()
	_log("audio", at)
	_step(2)
	var seen: Dictionary = {}
	Game.new_game()
	Game.st["companion"] = "kai"
	var list: Array = [["shop", "door"], ["field", "gate"]]
	# 網頁版的其他場景由網頁在背景預先編譯（tools/web/forge-gpu.js），這裡只準備一開始會用到的。
	# 錄製清單時（?record=1）和 Windows 版則全部跑過一遍
	var full: bool = not OS.has_feature("web") or str(JavaScriptBridge.eval("new URLSearchParams(location.search).get('record')||''", true)) == "1"
	if full: list += [["swamp", "camp"], ["golem", ""]]
	AudioServer.set_bus_mute(0, true)
	for a: Array in list:
		var s: Stage = Stage.create(a[0], a[1] if a[1] != "" else String(Game.load_json("stages")[a[0]]["spawns"].keys()[0]))
		m.add_child(s)
		seen.clear()      # 每個場景的燈光不同，材質要各準備一份
		_show_all(s, seen)
		_effects(s)
		s.dof.rect.visible = Settings.rich
		m.hud.root.visible = true      # 頭目登場的橫幅、血條、對話框
		if s.boss:
			s.boss.wake()
		m.hud.refresh(s)
		m.hud.show_line("", "……")
		for i: int in 3: await tree.process_frame
		m.hud.close_dialog()
		m.hud.refresh(s)
		_hold(m)
		await tree.process_frame
		_effects(s)
		if full:
			s.env.fog_enabled = not s.env.fog_enabled      # 有霧和沒霧是兩套材質
			for i: int in 3: await tree.process_frame
		s.queue_free()
		await tree.process_frame
		_log(a[0], at)
		_step(mini(3 + list.find(a), 5))
	Portrait.of(m.hud, "莉恩", (Story.PEOPLE["lien"] as Dictionary).merged({"lead": true}), Callable())
	Portrait.of(m.hud, "莉恩-calm", (Story.PEOPLE["lien"] as Dictionary).merged({"lead": true, "calm": true}), Callable())
	if full or not Plus.on("free"):      # 舊的打鐵流程，關掉「自由打鐵」才會用到
		var f: Node3D = load("res://forge/forge_scene.tscn").instantiate()
		m.add_child(f)
		_show_all(f, seen)
		for i: int in 6: await tree.process_frame
		_hold(m)
		f.queue_free()
	_log("old", at)
	_step(6)
	var shop: Node3D = load("res://forge/workshop.tscn").instantiate()
	m.add_child(shop)
	shop.take()
	shop.go("anvil")
	_show_all(shop, seen)
	for i: int in 10: await tree.process_frame      # 立繪也在這段時間拍好
	_hold(m)
	shop.queue_free()
	_log("workshop", at)
	_step(7)
	m._silence_forge()
	await tree.process_frame
	m.hud.root.visible = false
	AudioServer.set_bus_mute(0, false)
	cover.queue_free()


static func _gpu_left() -> int:
	if not OS.has_feature("web"): return 0
	return int(JavaScriptBridge.eval("window.ForgeGpu?ForgeGpu.left():0", true))


static func _step(i: int) -> void:
	if OS.has_feature("web"): JavaScriptBridge.eval("window.forgeStep&&window.forgeStep(%d,7)" % i, true)


static func _log(what: String, at: int) -> void:
	if OS.has_feature("web"): print("WARM %s %d" % [what, Time.get_ticks_msec() - at])


## 把場上用到的每種材質貼在鏡頭前的小方片上，連目前看不到的特效也一起準備
static func _show_all(root: Node, seen: Dictionary) -> void:
	var cam: Camera3D = root.get_viewport().get_camera_3d()
	if cam == null:
		return
	var k: int = 0
	for n: Node in root.find_children("*", "GeometryInstance3D", true, false):
		var mats: Array = _mats(n)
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


## 戰鬥特效平常不在場上，第一次出現才編譯會頓住，所以各放一次
static func _effects(s: Stage) -> void:
	var p: Vector3 = s.player.position
	var h: Humanoid = s.player.h
	s.number(p + Vector3.UP, "9", Color.WHITE)
	s.slam(p, 1.0)
	s.charged(p)
	s.wave(p, Vector3.BACK, 0.0, Color.WHITE)
	s.shoot(p, Vector3.BACK, 0.3, 0.0, Color.WHITE)
	h.set_flash(true)
	h.hold("sword")
	h.mode = "swing"
	for i: int in 4:      # 刀光
		h.progress = i / 4.0
		h.rotation.y += 0.3
		h.animate(0.03)
	if s.water and s.water.view:      # 水面倒影是另一個小畫面
		s.water.view.size = Vector2i(320, 180)
		s.water.eye.global_transform = Transform3D(Basis(Vector3.RIGHT, 0.5), s.cam.global_position + Vector3(0, -12, 0))
		s.water.view.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	for e: Enemy in s.enemies:
		e._warn(Kit.fan(1.0, 90), p, true)
		s.burst(e, Vector3.BACK, true)
		for m: MeshInstance3D in e.meshes: m.material_overlay = Sculpt.flash_mat()
		e.position = p + Vector3(1.5, 0, 0)
		break
