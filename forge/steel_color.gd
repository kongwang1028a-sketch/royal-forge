class_name SteelColor
extends RefCounted
## 溫度與回火氧化膜的顏色、名稱。

const HEAT: Array = [[500.0, Color("#1b1310")], [600.0, Color("#3d0f07")], [700.0, Color("#7d1a08")], [800.0, Color("#c22d0a")],
	[900.0, Color("#e34a0c")], [1000.0, Color("#fb7413")], [1100.0, Color("#ffa52b")], [1200.0, Color("#ffd46e")], [1300.0, Color("#fff4d0")]]
const TEMPER: Array = [[150.0, Color("#b9bcc0")], [205.0, Color("#cfc48f")], [225.0, Color("#d8b451")], [245.0, Color("#c48a2c")],
	[260.0, Color("#96552a")], [272.0, Color("#7c3f56")], [283.0, Color("#5b3a86")], [298.0, Color("#2f50a6")], [320.0, Color("#5f86b4")], [360.0, Color("#7d878c")]]


static func _ramp(table: Array, t: float) -> Color:
	if t <= float(table[0][0]):
		return table[0][1]
	for i: int in range(1, table.size()):
		if t <= float(table[i][0]):
			var a: Array = table[i - 1]
			return (a[1] as Color).lerp(table[i][1], (t - float(a[0])) / (float(table[i][0]) - float(a[0])))
	return table[-1][1]


static func heat(t: float) -> Color:
	return _ramp(HEAT, t)


static func temper(t: float) -> Color:
	return _ramp(TEMPER, t)


static func heat_name(t: float) -> String:
	if t < 600.0: return "灰黑：不能敲"
	if t < 750.0: return "暗紅：太冷"
	if t < 850.0: return "亮紅：偏冷"
	if t < 1000.0: return "橘紅：勉強可敲"
	if t < 1090.0: return "亮橘：最適合敲打"
	if t < 1150.0: return "黃：最適合敲打"
	return "淡黃到白：快燒起來了"


static func temper_name(t: float) -> String:
	if t < 205.0: return "鋼灰"
	if t < 230.0: return "淡黃"
	if t < 248.0: return "深黃"
	if t < 265.0: return "褐"
	if t < 276.0: return "帶紫"
	if t < 290.0: return "紫"
	if t < 312.0: return "藍"
	return "灰藍"
