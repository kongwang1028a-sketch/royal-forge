extends Node
## 無障礙、畫質與偏好設定，存於 user://settings.cfg。

signal changed
const PATH: String = "user://settings.cfg"
## quality：auto（手機低、內建顯示中、獨立顯卡高，變慢時自動再降一級）、high、mid、low
var values: Dictionary = {"quality": "auto", "color_label": false, "wide_timing": false, "shake": true, "near": true, "vibrate": true, "haze": true,
	"f_counter": true, "f_skill": true, "f_infuse": true, "f_shop": true, "f_bounty": true, "f_elite": true, "f_map": true, "f_trial": true, "f_feats": true, "f_face": true, "f_parts": true, "f_lab": true, "f_lore": true, "f_free": true, "f_anime": true, "f_green": true, "f_pbr": true, "f_dof": true, "f_water": true, "auto_drop": 0, "forge_taught": 0, "volume": 0.8, "music": 0.6, "half_damage": false, "text_scale": 1.0, "keys": {}}
var mobile: bool = false      # 手機或平板
var touch: bool = false       # 正在用觸控操作：顯示虛擬按鍵，介面放大
var low: bool = false         # 目前是否為低畫質
var rich: bool = false        # 高畫質才有的水面反射、景深、4 倍柔邊
var weak: bool = false        # 內建顯示晶片
var gpu: String = ""
var _shrink: String = ""


func _ready() -> void:
	var c: ConfigFile = ConfigFile.new()
	if c.load(PATH) == OK:
		for k: String in values:
			values[k] = c.get_value("settings", k, values[k])
	mobile = OS.has_environment("FORGE_TOUCH") or OS.has_feature("mobile")
	if OS.has_feature("web"):
		mobile = bool(JavaScriptBridge.eval("matchMedia('(hover: none) and (pointer: coarse)').matches", true))
		gpu = str(JavaScriptBridge.eval("(()=>{try{const g=document.createElement('canvas').getContext('webgl2'),x=g.getExtension('WEBGL_debug_renderer_info');const r=g.getParameter(x?x.UNMASKED_RENDERER_WEBGL:g.RENDERER);const l=g.getExtension('WEBGL_lose_context');l&&l.loseContext();return r}catch(e){return ''}})()", true))
		weak = _weak(gpu)
		var ask: String = str(JavaScriptBridge.eval("new URLSearchParams(location.search).get('q')||''", true))      # 網址加 ?q=mid 可以指定畫質，測試用
		if ask in ["low", "mid", "high"]:
			values["quality"] = ask
	else:
		gpu = RenderingServer.get_video_adapter_name()
		weak = _weak(gpu)
	touch = mobile
	get_window().size_changed.connect(_view)
	_apply()
	Controls.setup()


func _weak(chip: String) -> bool:
	var g: String = chip.to_lower()
	if "nvidia" in g or "geforce" in g or "arc(tm) a" in g or "radeon rx" in g or "radeon pro" in g or "apple" in g:
		return false
	return "intel" in g or "radeon(tm) graphics" in g or "vega" in g or "swiftshader" in g or "llvmpipe" in g or "basic render" in g


## 0 低、1 中、2 高
func level() -> int:
	match String(values["quality"]):
		"low": return 0
		"mid": return 1
		"high": return 2
	return maxi(0, (0 if mobile else (1 if weak else 2)) - int(values["auto_drop"]))


func level_name() -> String:
	return ["低", "中", "高"][level()]


func next_quality() -> void:
	put("quality", {"auto": "high", "high": "mid", "mid": "low", "low": "auto"}[values["quality"]])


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
	low = level() == 0
	rich = level() == 2
	RenderingServer.directional_shadow_atlas_set_size(4096 if rich else 2048, true)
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
	var k: float = clampf([600.0, 760.0, 1300.0][level()] / size.y, 0.35, 1.0)
	if OS.has_feature("web"):
		if _shrink == "": _shrink = "1" if str(JavaScriptBridge.eval("new URLSearchParams(location.search).get('shrink')||''", true)) == "1" else "0"
		if _shrink == "1": k = minf(k, 0.9)      # 錄製光影清單用：小視窗也走「縮小再放大」的畫法
		# 告訴網頁目前的畫質：沒編過的光影程式先在背景編，下次開啟也照這個準備（tools/web/forge-gpu.js）
		var name: String = ["low", "mid", "high"][level()] + ("_s" if k < 1.0 else "")
		JavaScriptBridge.eval("window.ForgeGpu&&ForgeGpu.level('%s')" % name, true)
	w.scaling_3d_scale = k
	w.msaa_3d = Viewport.MSAA_4X if rich else Viewport.MSAA_DISABLED      # 柔邊佔掉一半以上的時間
