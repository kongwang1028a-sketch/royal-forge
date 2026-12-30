class_name ForgeCoach
extends Control
## 鍛造教學。第一把：每一步先停下來說明，不會報廢；前三把：上方一直顯示「現在該做什麼」，並框出要按的按鈕。

const CARDS: Dictionary = {
	"intro": ["第一把，慢慢來", "打一把武器有六步。每一步開始前都會停下來說明。\n\n這次不會報廢，放心試。"],
	"smelt": ["先煉出鋼", "木炭越多，鋼越硬，也越脆。\n\n第一次用預設的份量就好，直接按「封爐冶煉」。"],
	"heat": ["第一步　加熱", "按住「鼓風」，爐火會變旺，鋼也會變熱。\n\n看右邊的顏色。變成亮橘色，就夾到鐵砧上。"],
	"hit": ["第二步　敲打", "外圈會一直縮小。碰到白圈的那一刻，按「落鎚」。\n\n先試敲五下，不算分。"],
	"rest": ["第三步　正火", "敲過的鋼很緊繃，直接急冷容易裂。\n\n加熱再放涼，讓它放鬆。做兩次就夠。"],
	"quench": ["第四步　淬火", "燒熱的鋼急速冷卻，會變得很硬。\n\n夠不夠熱，用磁鐵判斷：吸不住了，再加熱一點點就浸入油中。"],
	"temper": ["第五步　回火", "現在的刀很硬，但像玻璃一樣脆。小火加熱，換回一點韌性。\n\n看刀面顏色，變成「%s」就停。放手後顏色還會再走一點。"],
	"grind": ["第六步　開鋒", "指針會自己亂跑。用左右按鈕，把它留在綠色範圍裡。\n\n先試一下，抓到感覺才開始計時。"]}

var ui: ForgeUI
var full: bool = false           # 第一把：停下來說明、不會報廢
var on: bool = false             # 顯示上方提示
var seen: Dictionary = {}
var card: Control
var tip_box: PanelContainer
var tip: Label
var tested: bool = false         # 淬火時測過磁鐵
var target: String = ""
var clock: float = 0.0


func _init(u: ForgeUI) -> void:
	ui = u
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	ui.root.add_child(self)
	tip_box = PanelContainer.new()
	tip_box.add_theme_stylebox_override("panel", ui._flat(Color(0.36, 0.15, 0.05, 0.95), 10, 16, ForgeUI.HOT, 2))
	tip_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	tip = ui._label("", 29, Color("#fff1dc"), ui.bold)
	tip.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	tip_box.add_child(tip)
	ui._dock(tip_box, Control.SIZE_SHRINK_CENTER, Control.SIZE_SHRINK_BEGIN, [0, 116, 0, 0], self)
	tip_box.visible = false


func start() -> void:
	var n: int = int(Settings.values["forge_taught"])
	full = n == 0
	on = n < 3
	seen = {}
	tested = false


## 說明卡片開著時，火爐、節拍、指針全部停住
func holding() -> bool:
	return card != null


func close_card() -> void:
	if card == null:
		return
	Audio.play("click")
	card.queue_free()
	card = null


func show_card(id: String, s: ForgeSession) -> void:
	seen[id] = true
	var t: Array = CARDS[id]
	var dim: ColorRect = ColorRect.new()
	dim.color = Color(0.03, 0.02, 0.03, 0.5)
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(dim)
	card = dim
	var p: PanelContainer = PanelContainer.new()
	p.add_theme_stylebox_override("panel", ui._flat(Color("#e6d3ae"), 8, 36, Color("#a98958"), 3))
	ui._dock(p, Control.SIZE_SHRINK_CENTER, Control.SIZE_SHRINK_CENTER, [0, 0, 0, 0], dim)
	var v: VBoxContainer = VBoxContainer.new()
	v.add_theme_constant_override("separation", 20)
	p.add_child(v)
	v.add_child(ui._label(t[0], 46, Color("#35200f"), ui.serif))
	var body: String = t[1]
	if id == "temper":
		body = body % "或".join(s.recipe["temper_colors"])
	v.add_child(ui._wrap(ui._label(body, 29, Color("#3d2a18")), 680))
	if id == "temper":      # 目標顏色直接給看
		var h: HBoxContainer = HBoxContainer.new()
		h.add_theme_constant_override("separation", 14)
		var r: Vector2 = temper_range(s)
		for q: Array in [[180.0, "現在"], [(r.x + r.y) / 2.0, "這個顏色就停"], [r.y + 28.0, "過頭"]]:
			var chip: PanelContainer = PanelContainer.new()
			chip.add_theme_stylebox_override("panel", ui._flat(SteelColor.temper(q[0]), 6, 14, Color("#35200f"), 3 if q[1] == "這個顏色就停" else 1))
			var l: Label = ui._label(q[1], 24, Color.WHITE, ui.bold)
			ui._outline(l)
			chip.add_child(l)
			h.add_child(chip)
		v.add_child(h)
	var b: Button = ui.button("知道了" if Settings.touch else "知道了　空白鍵", "", true)
	b.custom_minimum_size = Vector2(260, 84 if Settings.touch else 64)
	b.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	b.pressed.connect(close_card)
	v.add_child(b)


static func temper_range(s: ForgeSession) -> Vector2:
	var lo: float = 0.0
	var hi: float = 0.0
	for t: int in range(200, 330):
		if SteelColor.temper_name(t) in s.recipe["temper_colors"]:
			lo = float(t) if lo == 0.0 else lo
			hi = float(t)
	return Vector2(lo, hi)


## 目前在哪一步。演出中回傳空字串
func phase(s: ForgeSession, busy: bool) -> String:
	if s == null or busy:
		return ""
	match s.step:
		ForgeSession.Step.SMELT: return "smelt"
		ForgeSession.Step.FORGE: return "heat" if s.in_furnace else "hit"
		ForgeSession.Step.NORMALIZE: return "rest"
		ForgeSession.Step.QUENCH: return "quench"
		ForgeSession.Step.TEMPER: return "temper"
		ForgeSession.Step.GRIND: return "grind"
	return ""


func step(dt: float, s: ForgeSession, busy: bool, normalized: int) -> void:
	clock += dt
	var ph: String = phase(s, busy)
	target = ""
	if not on or ph == "":
		tip_box.visible = false
		queue_redraw()
		return
	if full and card == null:
		if not seen.has("intro"):
			show_card("intro", s)
		elif not seen.has(ph):
			if ph == "hit":
				s.warmup = 5
				s.beat_clock = 0.0
				s.last_beat = 0
			elif ph == "grind":
				s.grind_warm = 1.5
			show_card(ph, s)
	var a: Array = advice(ph, s, normalized)
	tip.text = a[0]
	target = a[1] if card == null else ""
	tip_box.visible = card == null and a[0] != "" and ui.warning.text == "" and ui.settings_panel == null
	queue_redraw()


## [現在該做什麼, 要按的按鈕]
func advice(ph: String, s: ForgeSession, normalized: int) -> Array:
	match ph:
		"smelt":
			return ["用預設份量就好，按「封爐冶煉」", "smelt"]
		"heat":
			if s.temp < 900.0: return ["按住「鼓風」，把鋼燒熱", "hold"]
			if s.temp < 1040.0: return ["快好了，等鋼變成亮橘色", "hold"]
			return ["夠熱了！按「夾到鐵砧」", "toggle"]
		"hit":
			if s.warmup > 0: return ["試敲：外圈碰到白圈時按「落鎚」　還有 %d 下%s" % [s.warmup, _feel(s)], "strike"]
			if s.temp < 880.0: return ["鋼變暗了，太冷會敲裂。按「送回爐中」", "toggle"]
			return ["外圈碰到白圈就落鎚%s" % _feel(s), "strike"]
		"rest":
			if normalized < 2: return ["按「正火一次」　%d／2" % normalized, "normalize"]
			return ["鋼放鬆了，按「進入淬火」", "to_quench"]
		"quench":
			var goal: float = ForgeMath.critical_temp(s.carbon)
			if s.magnet_sticks(): return ["還不夠熱，按住「鼓風」", "hold"]
			if not tested: return ["按「用磁鐵測試」，看還吸不吸得住", "magnet"]
			if s.temp < goal + 22.0: return ["磁鐵吸不住了！再鼓風一下下", "hold"]
			if s.temp < goal + 100.0: return ["就是現在！按「浸入%s中」" % ("油" if s.medium == "oil" else "水"), "quench"]
			return ["有點太熱，先放手，等它降溫", ""]
		"temper":
			var r: Vector2 = temper_range(s)
			var rest: float = s.temper_rate * s.temper_rate / (2.0 * float(s.bal["temper"]["decel"]))      # 放手後還會再走多少
			if s.temper_peak > r.y: return ["過了一點，沒關係，按「取出」", "temper_done"]
			if s.temper_peak >= r.x and s.temper_rate < 1.0: return ["顏色到了！按「取出」", "temper_done"]
			if s.temper_now + rest >= r.x + 4.0: return ["放手！顏色還會自己再走一點", ""]
			return ["按住「加熱」，等刀面變成%s" % "或".join(s.recipe["temper_colors"]), "hold"]
		"grind":
			if s.grind_warm > 0.0: return ["先試試看，把指針移進綠色範圍", ""]
			return ["留在綠色裡！　剩 %d 秒" % ceili(float(s.bal["grind"]["seconds"]) - s.grind_time), ""]
	return ["", ""]


func _feel(s: ForgeSession) -> String:
	if s.last_beat == 0 or s.last_judgement == "":
		return ""
	if s.last_judgement == "perfect": return "　（剛剛好！）"
	return "　（剛才太早）" if s.last_err < 0.0 else "　（剛才太晚）"


## 框出要按的按鈕，上面加一個跳動的箭頭
func _draw() -> void:
	if target == "":
		return
	var b: Control = ui.find_button(target)
	if b == null or not b.is_visible_in_tree():
		return
	var r: Rect2 = Rect2(b.global_position - global_position, b.size).grow(7.0 + 3.0 * sin(clock * 5.0))
	draw_rect(r, Color("#ffe08a"), false, 5.0)
	var tip_at: Vector2 = Vector2(r.position.x + r.size.x / 2.0, r.position.y - 10.0 - 8.0 * absf(sin(clock * 4.0)))
	draw_colored_polygon(PackedVector2Array([tip_at, tip_at + Vector2(-20, -28), tip_at + Vector2(20, -28)]), Color("#ffe08a"))
