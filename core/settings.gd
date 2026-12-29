extends Node
## 無障礙與偏好設定，存於 user://settings.cfg。M0 不做遊戲存檔。

signal changed
const PATH: String = "user://settings.cfg"
var values: Dictionary = {"color_label": false, "wide_timing": false, "shake": true, "volume": 0.8, "music": 0.6, "half_damage": false, "text_scale": 1.0, "keys": {}}


func _ready() -> void:
	var c: ConfigFile = ConfigFile.new()
	if c.load(PATH) == OK:
		for k: String in values:
			values[k] = c.get_value("settings", k, values[k])
	_apply()
	Controls.setup()


func put(key: String, value: Variant) -> void:
	values[key] = value
	var c: ConfigFile = ConfigFile.new()
	for k: String in values:
		c.set_value("settings", k, values[k])
	c.save(PATH)
	_apply()


func _apply() -> void:
	AudioServer.set_bus_volume_db(0, linear_to_db(maxf(float(values["volume"]), 0.0001)))
	get_window().content_scale_factor = float(values["text_scale"])
	changed.emit()
