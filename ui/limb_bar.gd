class_name LimbBar
extends Control
## 頭目部位的狀態：名稱與剩餘耐力。亮起的是玩家現在的位置打得到的部位。

var boss: Enemy
var aim: int = -1


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	size_flags_horizontal = Control.SIZE_SHRINK_CENTER


func show_for(b: Enemy, from: Vector3) -> void:
	boss = b
	aim = b.limb_at(from)
	visible = not b.limbs.is_empty()
	custom_minimum_size = Vector2((112.0 if Settings.touch else 150.0) * b.limbs.size(), 34 if Settings.touch else 40)
	queue_redraw()


func _draw() -> void:
	if boss == null or not is_instance_valid(boss):
		return
	var f: Font = UiKit.bold()
	var n: int = boss.limbs.size()
	var w: float = size.x / n
	var fs: int = 17 if Settings.touch else 20
	for i: int in n:
		var l: Dictionary = boss.limbs[i]
		var x: float = i * w + 5.0
		var on: bool = i == aim
		var c: Color = Color("#8a7f78") if l["broken"] else (Color("#ffd27a") if on else Color("#e8dcc4"))
		var t: String = l["cfg"]["name"]
		draw_string_outline(f, Vector2(x, fs), t, HORIZONTAL_ALIGNMENT_CENTER, w - 10.0, fs, 6, Color(0, 0, 0, 0.8))
		draw_string(f, Vector2(x, fs), t, HORIZONTAL_ALIGNMENT_CENTER, w - 10.0, fs, c)
		var r: Rect2 = Rect2(x + 4.0, fs + 7.0, w - 18.0, 6.0)
		draw_rect(r.grow(1.5), Color(0, 0, 0, 0.7))
		if l["broken"]:
			draw_line(Vector2(x + 8.0, fs * 0.62), Vector2(x + w - 18.0, fs * 0.62), Color("#e0573e"), 3.0)
		else:
			draw_rect(Rect2(r.position, Vector2(r.size.x * clampf(float(l["hp"]) / float(l["max"]), 0.0, 1.0), r.size.y)), Color("#ffb04a") if on else Color("#b08a58"))
