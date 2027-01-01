class_name Portrait
extends Node
## 對話立繪：用同一套人物模型在旁邊的小場景拍一張半身立繪，之後重複使用。

static var _done: Dictionary = {}
static var _busy: Dictionary = {}


## 還沒拍好時回傳 null，拍好後呼叫 ready_cb
static func of(host: Node, key: String, look: Dictionary, ready_cb: Callable) -> Texture2D:
	if _done.has(key):
		return _done[key]
	if DisplayServer.get_name() == "headless" or _busy.has(key):
		return null
	_busy[key] = true
	_shoot(host, key, look, ready_cb)
	return null


static func _shoot(host: Node, key: String, look: Dictionary, ready_cb: Callable) -> void:
	var v: SubViewport = SubViewport.new()
	v.size = Vector2i(600, 800)
	v.own_world_3d = true
	v.transparent_bg = true
	v.msaa_3d = Viewport.MSAA_4X
	v.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	host.add_child(v)
	var env: Environment = Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0, 0, 0, 0)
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
	var h: Humanoid = Humanoid.create(look, true)
	h.rotation.y = -0.34 if look.get("lead", false) else 0.34      # 主角站左邊、其他人站右邊，都朝向畫面中間
	v.add_child(h)
	h.calm = look.get("calm", false)
	var s: float = float(look.get("scale", 1.0))
	var cam: Camera3D = Camera3D.new()
	cam.fov = 30.4
	v.add_child(cam)
	var near: float = 1.95 if h.anime else 2.4      # 日系模型的頭比較小，靠近一點拍
	var at: Vector3 = h.head.global_position + Vector3(0, (-0.17 if h.anime else -0.13) * s, 0)
	cam.position = at + Vector3(0, 0.1, near * s)
	cam.look_at(at)
	cam.current = true
	for i: int in 8:      # 讓頭髮和布料先垂好
		h.animate(1.0 / 30.0)
		await host.get_tree().process_frame
	if not is_instance_valid(v):
		_busy.erase(key)
		return
	h._blink = 9.0
	h.animate(0.01)
	await host.get_tree().process_frame
	await host.get_tree().process_frame
	if is_instance_valid(v):
		var img: Image = v.get_texture().get_image()
		if img and img.get_used_rect().has_area():      # 拍到空白（例如畫面暫停繪製）就不留，下次再拍
			_done[key] = ImageTexture.create_from_image(img)
			if ready_cb.is_valid():
				ready_cb.call()
		v.queue_free()
	_busy.erase(key)
