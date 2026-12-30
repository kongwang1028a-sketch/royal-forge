class_name MiniMap
extends Control
## 小地圖。只畫附近醒著或靠近的敵人，保留一點未知。

var stage: Stage
var t: float = 0.0


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	size_flags_horizontal = Control.SIZE_SHRINK_END


func show_for(s: Stage) -> void:
	stage = s
	visible = Plus.on("map") and s != null and not s.data.get("indoor", false) and not s.data.has("parent") and s.id != "trial"
	if visible:
		var w: float = 176.0 if Settings.touch else 236.0
		custom_minimum_size = Vector2(w, w * s.half.y / s.half.x)
		if Engine.get_process_frames() % 3 == 0:      # 不需要每幀重畫
			queue_redraw()


func _at(p: Vector3) -> Vector2:
	return Vector2((p.x / stage.half.x + 1.0) * size.x / 2.0, (p.z / stage.half.y + 1.0) * size.y / 2.0)


func _draw() -> void:
	if stage == null or not is_instance_valid(stage) or stage.player == null:
		return
	draw_style_box(UiKit.flat(Color(0.06, 0.05, 0.06, 0.62), 8, 0, Color(1, 0.86, 0.62, 0.4), 2), Rect2(Vector2.ZERO, size))
	for r: Rect2 in stage.rects:
		var a: Vector2 = _at(Vector3(r.position.x, 0, r.position.y)).clamp(Vector2(2, 2), size - Vector2(2, 2))
		var b: Vector2 = _at(Vector3(r.end.x, 0, r.end.y)).clamp(Vector2(2, 2), size - Vector2(2, 2))
		draw_rect(Rect2(a, b - a), Color(0.75, 0.66, 0.54, 0.4))
	for it: Dictionary in stage.items:
		if it.get("off", false):
			continue
		var q: Vector2 = _at(it["pos"]).clamp(Vector2(6, 6), size - Vector2(6, 6))
		match String(it["t"]):
			"mine": draw_rect(Rect2(q - Vector2(2.5, 2.5), Vector2(5, 5)), Color("#c08a5a") if int(it["i"]) % 3 != 2 else Color("#8fb0f0"))
			"camp", "campfire": draw_circle(q, 5.0, Color("#ff9a3c"))
			"bossgate": draw_circle(q, 5.0, Color("#c070e8"))
			"drop": draw_circle(q, 5.0, Color("#7ad0ff"))
			"exit", "gate": draw_rect(Rect2(q - Vector2(3, 5), Vector2(6, 10)), Color("#f6ead8"))
			"npc": draw_circle(q, 3.5, Color("#9ae0a0"))
			"church", "restaurant", "merchant", "board": draw_circle(q, 4.0, Color("#ffd27a"))
	for e: Variant in stage.enemies:
		if is_instance_valid(e) and not e.dead and (e.state != "idle" or e.elite != "" or e.position.distance_to(stage.player.position) < 13.0):
			draw_circle(_at(e.position), 4.5 if e.elite != "" else 3.0, Color("#ffd257") if e.elite != "" else (Color("#ff5a44") if e.state != "idle" else Color("#c87a68")))
	var p: Vector2 = _at(stage.player.position)
	var f: Vector2 = Vector2(sin(stage.player.yaw), cos(stage.player.yaw))
	var s: Vector2 = Vector2(-f.y, f.x)
	draw_colored_polygon(PackedVector2Array([p + f * 8.0, p - f * 5.0 + s * 5.0, p - f * 5.0 - s * 5.0]), Color("#ffffff"))
