class_name ForgeGauge
extends Control
## 自繪指示器：敲打節奏環、回火色帶、研磨角度盤。

var mode: String = ""
var phase: float = 0.0        # 0 到 1，1 是該落鎚的瞬間
var hit_flash: float = 0.0
var hit_color: Color = Color.WHITE
var angle: float = 20.0
var target: float = 20.0
var band: float = 3.5
var time_left: float = 1.0
var center: Vector2 = Vector2.ZERO


func _process(dt: float) -> void:
	hit_flash = maxf(0.0, hit_flash - dt * 3.2)
	queue_redraw()


func _draw() -> void:
	match mode:
		"ring":
			var base: float = 54.0
			draw_arc(center, base, 0, TAU, 64, Color(1, 0.93, 0.8, 0.9), 5.0, true)
			draw_arc(center, base + (1.0 - phase) * 135.0, 0, TAU, 72, Color(1, 0.72, 0.3, 0.25 + 0.75 * phase), 4.0, true)
			if hit_flash > 0.0:
				draw_circle(center, base * (1.0 + 0.5 * (1.0 - hit_flash)), Color(hit_color, 0.42 * hit_flash))
		"grind":
			var c: Vector2 = Vector2(size.x / 2.0, size.y * 0.80)
			var r: float = 300.0
			draw_arc(c, r, _a(0), _a(40), 60, Color(0, 0, 0, 0.62), 42.0, true)
			var ok: bool = absf(angle - target) <= band
			draw_arc(c, r, _a(target - band), _a(target + band), 24, Color("#7fc98a") if ok else Color("#4e7d56"), 34.0, true)
			var d: Vector2 = Vector2.from_angle(_a(angle))
			draw_line(c + d * (r - 70.0), c + d * (r + 34.0), Color("#fff3df"), 7.0, true)
			draw_arc(c, r - 48.0, _a(0), _a(40.0 * time_left), 40, Color("#ffb75a"), 5.0, true)


func _a(deg: float) -> float:
	return deg_to_rad(-90.0 + (deg - 20.0) * 2.4)
