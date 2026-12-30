extends Node
## 無障礙、畫質與偏好設定，存於 user://settings.cfg。

signal changed
const PATH: String = "user://settings.cfg"
## quality：auto（手機用低畫質，電腦用高畫質）、high、low
var values: Dictionary = {"quality": "auto", "color_label": false, "wide_timing": false, "shake": true, "near": true, "vibrate": true, "haze": true,
	"f_counter": true, "f_skill": true, "f_infuse": true, "f_shop": true, "f_bounty": true, "f_elite": true, "f_map": true, "f_trial": true, "f_feats": true, "f_face": true, "f_parts": true, "f_pbr": true, "f_dof": true, "f_water": true, "volume": 0.8, "music": 0.6, "half_damage": false, "text_scale": 1.0, "keys": {}}
var mobile: bool = false      # 手機或平板
var touch: bool = false       # 正在用觸控操作：顯示虛擬按鍵，介面放大
var low: bool = false         # 目前是否為低畫質


func _ready() -> void:
	var c: ConfigFile = ConfigFile.new()
	if c.load(PATH) == OK:
		for k: String in values:
			values[k] = c.get_value("settings", k, values[k])
	mobile = OS.has_environment("FORGE_TOUCH") or OS.has_feature("mobile")
	if OS.has_feature("web"):
		mobile = bool(JavaScriptBridge.eval("matchMedia('(hover: none) and (pointer: coarse)').matches", true))
	touch = mobile
	get_window().size_changed.connect(_view)
	_apply()
	Controls.setup()


func put(key: String, value: Variant) -> void:
	values[key] = value
	var c: ConfigFile = ConfigFile.new()
	for k: String in values:
		c.set_value("settings", k, values[k])
	c.save(PATH)
	_apply()


## 摸到螢幕就切成觸控介面，按鍵盤或手把就切回來
func _input(e: InputEvent) -> void:
	if e is InputEventScreenTouch and not touch:
		_set_touch(true)
	elif touch and (e is InputEventKey or e is InputEventJoypadButton) and e.is_pressed():
		_set_touch(false)


## 手機震動；瀏覽器不支援時沒有作用
func buzz(ms: int) -> void:
	if not touch or not values["vibrate"]:
		return
	if OS.has_feature("web"):
		JavaScriptBridge.eval("try{navigator.vibrate&&navigator.vibrate(%d)}catch(e){}" % ms, true)
	else:
		Input.vibrate_handheld(ms)


func _set_touch(on: bool) -> void:
	touch = on
	_apply()


func _apply() -> void:
	AudioServer.set_bus_volume_db(0, linear_to_db(maxf(float(values["volume"]), 0.0001)))
	low = values["quality"] == "low" or (values["quality"] == "auto" and mobile)
	Sculpt.set_outline(not low)
	_view()
	get_tree().set_group("blob", "visible", low)
	changed.emit()


## 介面縮放與 3D 解析度。手機螢幕小、像素密，介面要放大，3D 則不必畫滿全部像素
func _view() -> void:
	var w: Window = get_window()
	var size: Vector2 = Vector2(w.size)
	if size.x < 1.0 or size.y < 1.0:
		return
	var f: float = float(values["text_scale"])
	if touch:
		var base: float = minf(size.x / 1920.0, size.y / 1080.0)
		var dpr: float = maxf(1.0, DisplayServer.screen_get_scale())
		if OS.has_feature("web"):
			dpr = float(JavaScriptBridge.eval("devicePixelRatio || 1", true))
		elif OS.has_environment("FORGE_TOUCH"):      # 桌面測試：FORGE_TOUCH 的值就是像素密度
			dpr = float(OS.get_environment("FORGE_TOUCH"))
		f = minf(1.5, f * clampf(13.0 / 24.0 * dpr / base, 1.0, 1.5))
	w.content_scale_factor = f
	w.scaling_3d_scale = clampf((600.0 if low else 1300.0) / size.y, 0.35, 1.0)
	w.msaa_3d = Viewport.MSAA_DISABLED if low else Viewport.MSAA_4X
