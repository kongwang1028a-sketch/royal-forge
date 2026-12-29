class_name Controls
extends RefCounted
## 所有按鍵集中在這裡；玩家改過的按鍵存在 Settings.values["keys"]。

const KEYS: Dictionary = {
	"move_up": [KEY_W, KEY_UP], "move_down": [KEY_S, KEY_DOWN], "move_left": [KEY_A, KEY_LEFT], "move_right": [KEY_D, KEY_RIGHT],
	"run": [KEY_SHIFT], "light": [KEY_J], "heavy": [KEY_K], "roll": [KEY_SPACE], "interact": [KEY_E], "potion": [KEY_Q],
	"lock": [KEY_TAB], "menu": [KEY_ESCAPE, KEY_I],
	"forge_main": [KEY_SPACE], "forge_next": [KEY_E], "forge_magnet": [KEY_M], "forge_switch": [KEY_TAB]}
const PADS: Dictionary = {
	"run": JOY_BUTTON_LEFT_STICK, "light": JOY_BUTTON_RIGHT_SHOULDER, "heavy": JOY_BUTTON_Y, "roll": JOY_BUTTON_B, "interact": JOY_BUTTON_A,
	"potion": JOY_BUTTON_X, "lock": JOY_BUTTON_RIGHT_STICK, "menu": JOY_BUTTON_START,
	"forge_main": JOY_BUTTON_A, "forge_next": JOY_BUTTON_X, "forge_magnet": JOY_BUTTON_Y, "forge_switch": JOY_BUTTON_LEFT_SHOULDER}
const NAMES: Dictionary = {"move_up": "往上", "move_down": "往下", "move_left": "往左", "move_right": "往右", "run": "奔跑", "light": "輕攻擊", "heavy": "重攻擊",
	"roll": "翻滾", "interact": "互動", "potion": "喝藥", "lock": "鎖定", "menu": "選單"}


static func setup() -> void:
	var custom: Dictionary = Settings.values["keys"]
	for a: String in KEYS:
		if InputMap.has_action(a):
			InputMap.erase_action(a)
		InputMap.add_action(a, 0.3)
		var list: Array = [int(custom[a])] if custom.has(a) else KEYS[a]
		if a.begins_with("move_"):
			list = list + [KEYS[a][1]]
		for k: int in list:
			var e: InputEventKey = InputEventKey.new()
			e.physical_keycode = k as Key
			InputMap.action_add_event(a, e)
		if PADS.has(a):
			var j: InputEventJoypadButton = InputEventJoypadButton.new()
			j.button_index = PADS[a]
			InputMap.action_add_event(a, j)
	for v: Array in [["move_left", JOY_AXIS_LEFT_X, -1.0], ["move_right", JOY_AXIS_LEFT_X, 1.0], ["move_up", JOY_AXIS_LEFT_Y, -1.0], ["move_down", JOY_AXIS_LEFT_Y, 1.0]]:
		var m: InputEventJoypadMotion = InputEventJoypadMotion.new()
		m.axis = v[1]
		m.axis_value = v[2]
		InputMap.action_add_event(v[0], m)
	for v: Array in [["light", MOUSE_BUTTON_LEFT], ["heavy", MOUSE_BUTTON_RIGHT]]:
		var b: InputEventMouseButton = InputEventMouseButton.new()
		b.button_index = v[1]
		InputMap.action_add_event(v[0], b)


static func key_name(a: String) -> String:
	var k: int = int(Settings.values["keys"].get(a, KEYS[a][0]))
	return OS.get_keycode_string(k as Key)
