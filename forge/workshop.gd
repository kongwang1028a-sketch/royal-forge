class_name Workshop
extends Node3D
## 自由鍛造工坊：六個工作站隨時走動，沒有固定順序。這裡管鏡頭、手、鋼材位置與輸入；規則在 CraftSession 與 Billet。

signal done(session: CraftSession, extra_minutes: int, ingot: int, recipe: String)
signal back_to_menu

const STATIONS: Array = [["shelf", "材料桌"], ["fire", "爐火"], ["anvil", "鐵砧"], ["quench", "淬火桶"], ["wheel", "磨刀輪"], ["bench", "組裝台"]]
const CAMS: Dictionary = {      # [鏡頭位置, 看向]
	"shelf": [Vector3(-9.9, 2.75, 3.1), Vector3(-9.9, 1.15, -0.2)], "fire": [Vector3(-3.95, 3.15, 3.0), Vector3(-3.95, 1.05, -0.05)],
	"anvil": [Vector3(0.1, 3.35, 2.15), Vector3(0.1, 1.05, 0.3)], "quench": [Vector3(3.1, 2.75, 4.3), Vector3(3.1, 1.6, 0.3)],
	"wheel": [Vector3(6.1, 3.15, 2.1), Vector3(6.25, 1.3, 0.35)], "bench": [Vector3(10.1, 2.7, 2.3), Vector3(10.1, 1.1, 0.1)]}
const ANVIL_TOP: float = 1.126
const FACES: Array = ["正面朝上", "左側立起", "背面朝上", "右側立起"]
const GUARDS: Array = ["黃銅直鍔", "銀灰圓鍔", "赤銅翼鍔", "黑鐵短鍔"]
const GRIPS: Array = ["紅皮革", "胡桃木", "藍布白繩", "黑皮金線"]
const POMMELS: Array = ["圓球", "圓盤", "藍石"]

## ingots、thermo、bellows、anvil、tired；空的代表練習模式
var ctx: Dictionary = {}
var weapons: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/weapons.json"))
var bal: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/balance.json"))
var ui: ForgeUI
var world: ForgeWorld
var s: CraftSession
var station: String = "shelf"
var recipe: String = "sword"
var pick: int = 0
var busy: bool = false
var over: bool = false

var piece: Node3D
var body: MeshInstance3D
var hilt_node: Node3D
var tongs: Node3D
var mat: ShaderMaterial
var state: Image = Image.create(Billet.N, 2, false, Image.FORMAT_RGBA8)
var state_tex: ImageTexture
var light: OmniLight3D
var ring: MeshInstance3D
var ring_mat: StandardMaterial3D
var plan_line: MeshInstance3D
var bars: Array[Node3D] = []
var look: Vector3 = Vector3(-9.9, 1.15, -0.2)
var dirty: bool = true

var mp: Vector2
var press: bool = false
var grab: String = ""
var last_p: Vector3
# 爐火
var fire_at: Vector2 = Vector2(-4.28, 0.85)
var high: bool = false
var pump: float = 0.0
# 鐵砧
var face: int = 0
var tool: int = 0                # 0 平頭、1 尖頭、2 鑿子
var target: Dictionary = {}
var charge: float = -1.0
var slide: float = 0.0
var guide: bool = true
var swing_t: float = 1.0
# 淬火
var dip_at: Vector2 = Vector2(3.75, 0.0)
var tilt: float = 0.0
var was_wet: bool = false
# 磨刀輪
var side: int = -1
var angle: float = 20.0
var at_x: float = 0.3
var gdir: float = 0.0
var gmove: float = 0.0
var grinding: bool = false

var tools_row: Array[HBoxContainer] = []
var station_row: HBoxContainer
var info: Label
var tip: Label
var tip_on: bool = true
var hold_btn: Button
var notes: ListMenu
var card: PanelContainer
var card_text: Label
var card_t: float = 0.0
var queue: Array = []
var _seen_hot: bool = false
var _adv: float = 0.0
var _mesh_wait: float = 0.0
var _time: float = 0.0


func _ready() -> void:
	world = ForgeWorld.new()
	world.free = true
	add_child(world)
	world.steel.visible = false
	world.cam.fov = 46.0
	ui = ForgeUI.new()
	add_child(ui)
	ui.steps_box.get_parent().visible = false
	ui.status_panel.hide()
	ui.note_panel.hide()
	ui.story = not ctx.is_empty()
	ui.action.connect(_on_action)
	_build()
	_build_ui()
	if ctx.is_empty():
		ctx = {"ingots": [{"carbon": 0.6, "purity": 0.9, "name": "練習用軟鋼"}, {"carbon": 0.72, "purity": 0.9, "name": "練習用鋼"}, {"carbon": 0.86, "purity": 0.9, "name": "練習用硬鋼"}], "practice": true, "thermo": true}
	restart()


func restart() -> void:
	ui.close_overlay()
	ui.bottom.show()
	over = false
	busy = false
	s = null
	piece.visible = false
	for c: Node in hilt_node.get_children(): c.queue_free()
	world.burn_sparks.emitting = false
	ui.warning.text = ""
	_build_bars()
	go("shelf")


# ---- 佈置 ----
func _build() -> void:
	piece = Node3D.new()
	add_child(piece)
	body = MeshInstance3D.new()
	piece.add_child(body)
	mat = ShaderMaterial.new()
	mat.shader = load("res://world/steel.gdshader")
	mat.set_shader_parameter("surface", load("res://assets/pbr/surface.png"))
	mat.set_shader_parameter("env_map", load("res://assets/pbr/room.png"))
	state_tex = ImageTexture.create_from_image(state)
	mat.set_shader_parameter("state", state_tex)
	body.material_override = mat
	hilt_node = Node3D.new()
	piece.add_child(hilt_node)
	light = OmniLight3D.new()
	light.omni_range = 2.6
	light.light_energy = 0.0
	piece.add_child(light)
	tongs = Node3D.new()
	piece.add_child(tongs)
	var iron: StandardMaterial3D = world._mat(Color("#4d515c"), 0.5, 0.5)
	for z: float in [-1.0, 1.0]:
		world._add(tongs, Kit.box(0.34, 0.02, 0.03), iron, Vector3(-0.12, 0.05 * z, 0.0), Vector3(0, 0, -6 * z))
		world._add(tongs, Kit.cyl(0.014, 0.016, 1.1, 8), iron, Vector3(-0.8, 0.055 * z, 0.0), Vector3(0, 0, 90 + 5 * z))
	ring_mat = StandardMaterial3D.new()
	ring_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	ring_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	ring_mat.no_depth_test = true
	ring = MeshInstance3D.new()
	ring.mesh = _torus()
	ring.material_override = ring_mat
	ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(ring)
	plan_line = MeshInstance3D.new()
	var lm: StandardMaterial3D = StandardMaterial3D.new()
	lm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	lm.albedo_color = Color("#7fd0ff")
	lm.no_depth_test = true
	plan_line.material_override = lm
	plan_line.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(plan_line)


func _torus() -> Mesh:
	var t: TorusMesh = TorusMesh.new()
	t.inner_radius = 0.085
	t.outer_radius = 0.1
	t.rings = 28
	t.ring_segments = 4
	return t


func _build_bars() -> void:
	for b: Node3D in bars: b.queue_free()
	bars.clear()
	var g: Array = ctx["ingots"]
	pick = clampi(pick, 0, maxi(0, g.size() - 1))
	for i: int in mini(8, g.size()):
		var n: Node3D = Node3D.new()
		n.position = Vector3(-11.0 + (i % 4) * 0.72, 1.06, 0.42 - (i / 4) * 0.42)
		var c: float = clampf((float(g[i]["carbon"]) - 0.4) / 0.7, 0.0, 1.0)
		world._add(n, Kit.box(0.5, 0.12, 0.15), world._mat(Color("#9aa0ac").lerp(Color("#55596a"), c), 0.45, 0.6), Vector3.ZERO)
		add_child(n)
		bars.append(n)


func _make_plan() -> void:
	var v: PackedVector3Array = PackedVector3Array()
	var l: float = Billet.LENGTH[recipe]
	for q: float in [-1.0, 1.0]:
		for i: int in 40:
			if i % 2 == 1 and i < 37: continue      # 虛線
			for k: int in 2:
				var t: float = minf(1.0, (i + k) / 40.0)
				v.append(Vector3(t * l, 0, q * Billet.plan(recipe, t).x))
	for t: float in [0.0, 1.0]:
		for q: float in [-1.0, 1.0]: v.append(Vector3(t * l, 0, q * Billet.plan(recipe, t).x))
	var a: Array = []
	a.resize(Mesh.ARRAY_MAX)
	a[Mesh.ARRAY_VERTEX] = v
	var m: ArrayMesh = ArrayMesh.new()
	m.add_surface_from_arrays(Mesh.PRIMITIVE_LINES, a)
	plan_line.mesh = m


# ---- 介面 ----
func _build_ui() -> void:
	info = ui._label("", 25)
	info.add_theme_constant_override("line_spacing", 8)
	var p: PanelContainer = PanelContainer.new()
	p.mouse_filter = Control.MOUSE_FILTER_IGNORE
	p.add_child(info)
	ui._dock(p, Control.SIZE_SHRINK_END, Control.SIZE_SHRINK_BEGIN, [36, 112, 36, 34])
	tip = ui._wrap(ui._label("", 26), 560)
	var q: PanelContainer = PanelContainer.new()
	q.mouse_filter = Control.MOUSE_FILTER_IGNORE
	q.add_child(tip)
	ui._dock(q, Control.SIZE_SHRINK_BEGIN, Control.SIZE_SHRINK_BEGIN)


	notes = ListMenu.new()      # 鍛造筆記
	add_child(notes)
	card_text = ui._wrap(ui._label("", 25), 560)
	card = PanelContainer.new()
	card.mouse_filter = Control.MOUSE_FILTER_IGNORE
	card.add_theme_stylebox_override("panel", UiKit.flat(Color(0.09, 0.13, 0.17, 0.94), 8, 18, Color("#7fd0ff"), 2))
	card.add_child(card_text)
	card.visible = false
	ui._dock(card, Control.SIZE_SHRINK_CENTER, Control.SIZE_SHRINK_BEGIN, [60, 28, 36, 34])


## 學到一則小知識：排隊一張一張顯示，不打斷操作
func learn(id: String) -> void:
	var e: Dictionary = Lore.find(id)
	if e.is_empty(): return
	queue.append(e)
	if queue.size() > 3: queue.pop_front()      # 太舊的不再跳出來，筆記本裡還是有


func _learn_step(dt: float) -> void:
	card_t -= dt
	if card.visible and card_t <= 0.0:
		card.visible = false
		card_t = 2.5
	elif not card.visible and card_t <= 0.0 and not queue.is_empty() and not over:
		var e: Dictionary = queue.pop_back()
		card_text.text = "新筆記%s\n%s\n%s" % ["" if Settings.touch else "　N 打開", e["title"], e["short"]]
		card.visible = true
		card_t = 9.0
		Audio.play("click", -4.0, 1.5)
	if s == null or over: return
	var b: Billet = s.b
	var hot: float = s.hottest()
	if hot > 620.0: learn("glow")
	match station:
		"fire":
			if float(b.coldest()[0]) < hot - 330.0 and hot > 700.0: learn("conduct")
			if hot > 950.0 and s.hits > 3: learn("scale")
			if s.is_burning: learn("burn")
			if float(b.coldest()[0]) > ForgeMath.critical_temp(s.carbon) + 15.0: learn("austenite")
			if s.hard_mean() > 0.4:
				if s.temper_mean() > 205.0: learn("film")
				if s.temper_mean() > 245.0: learn("temper")
		"anvil":
			var a: float = s.avg()
			if a > 980.0: _seen_hot = true
			elif _seen_hot and a < 900.0: learn("radiate")
			if s.hits > 14 and b.mean("th") < 0.032: learn("thin")
			if s.hits > 6 and _adv <= 0.0 and absf(float(b.measure()["bend"])) > 0.035: learn("curve")
		"wheel":
			if grinding:
				learn("sparks")
				if b.mean("gl") + b.mean("gr") > 0.5: learn("friction")
				if b.mean("pol") > 0.35: learn("mirror")


func open_notes() -> void:
	if busy or over: return
	_up_all()
	Lore.menu(notes, Callable(), "回到工坊", [{"text": "實驗儀表", "right": "開" if Plus.on("lab") else "關",
		"desc": "在右上角即時顯示這塊鋼的物理量：絕對溫度、輻射散熱功率、最強波長、相變溫度、麻田散鐵比例、真應變。\n\n看著數字做，比較容易理解公式。", "cb": func() -> void:
			Settings.put("f_lab", not Plus.on("lab"))
			open_notes()}])


## 實驗儀表：用真實公式，從目前的鋼算出來
func lab_text() -> String:
	var b: Billet = s.b
	var k: float = s.avg() + 273.0
	var t: String = "\n\n實驗儀表　L"
	t += "\n平均溫度　%d K（%d°C）" % [k, k - 273.0]
	t += "\n輻射散熱　%.1f kW/m²" % (0.8 * 5.67e-8 * (pow(k, 4.0) - pow(298.0, 4.0)) / 1000.0)
	t += "\n最強波長　%.1f 微米" % (2898.0 / k)
	var ms: float = 539.0 - 423.0 * s.carbon
	match station:
		"fire", "quench":
			t += "\n含碳量　%.2f%%" % s.carbon
			t += "\n沃斯田鐵化　%d°C 以上" % ForgeMath.critical_temp(s.carbon)
			if s.hard_mean() > 0.05:
				t += "\n淬硬比例　%d%%" % roundi(s.hard_mean() * 100.0)
				t += "\n回火最高溫　%d°C" % s.temper_mean()
			else:
				t += "\nMs（估計）　%d°C" % ms
				t += "\n冷到 25°C 可得\n麻田散鐵約 %d%%" % roundi((1.0 - exp(-0.011 * (ms - 25.0))) * 100.0)
		"anvil":
			var o: Billet = Billet.stock(recipe)
			var l: float = log(b.length() / o.length())
			var h: float = 0.0
			for i: int in Billet.N: h += log(b.th[i] / o.th[i]) / Billet.N
			var w: float = 0.0
			for i: int in Billet.N: w += log(maxf(0.01, b.zr[i] - b.zl[i]) / (o.zr[i] - o.zl[i])) / Billet.N
			t += "\n真應變　長 %+.2f\n　寬 %+.2f　厚 %+.2f\n體積　%d%%" % [l, w, h, roundi(b.volume() / o.volume() * 100.0)]
		"wheel":
			if side != 0: t += "\n楔形機械利益　%.1f 倍" % (1.0 / (2.0 * tan(deg_to_rad(angle))))
		"bench":
			t += "\n含碳量　%.2f%%" % s.carbon
	return t


func _up_all() -> void:
	press = false
	grab = ""
	grinding = false
	charge = -1.0


func _btn(row: HBoxContainer, text: String, cb: Callable, on: bool = false, off: bool = false) -> Button:
	var b: Button = ui.button(text, "", on)
	b.disabled = off
	if Settings.touch: b.custom_minimum_size = Vector2(130, 78)
	b.pressed.connect(func() -> void:
		Audio.play("click")
		cb.call())
	row.add_child(b)
	return b


func refresh_ui() -> void:
	ui.clear_bottom()
	hold_btn = null
	if over: return
	var r: HBoxContainer = ui.row()
	match station:
		"shelf":
			if s == null:
				var g: Array = ctx["ingots"]
				for i: int in mini(8, g.size()):
					_btn(r, "%s\n碳 %.2f　純 %d" % [g[i]["name"], g[i]["carbon"], roundi(float(g[i]["purity"]) * 100)], func() -> void:
						pick = i
						refresh_ui(), i == pick)
				r = ui.row()
				for id: String in weapons:
					_btn(r, weapons[id]["name"], func() -> void:
						recipe = id
						refresh_ui(), id == recipe, g[pick]["name"] == "核心鋼錠" and id != "sword")
				_btn(r, "拿起這塊鋼　▶", take, true)
			else:
				_btn(r, "換一塊鋼" if not s.touched else "放棄這塊鋼，重新來", func() -> void:
					if s.touched and not ctx.has("practice"): _on_action("give_up")
					else: restart())
		"fire":
			hold_btn = _btn(r, "按住鼓風　空白鍵", func() -> void: pass, true)
			_btn(r, "加木炭", func() -> void:
				s_fuel(), false)
			_btn(r, "架高慢烤：%s　T" % ("開" if high else "關"), toggle_high, high)
			_btn(r, "磁鐵　M", magnet)
			_btn(r, "掛起來自然冷卻", rack)
		"anvil":
			for i: int in 3:
				_btn(r, ["平頭鎚", "尖頭鎚", "鑿子"][i], func() -> void:
					tool = i
					refresh_ui(), tool == i)
			_btn(r, "翻轉　R", turn)
			_btn(r, "圖紙：%s　G" % ("開" if guide else "關"), func() -> void:
				guide = not guide
				refresh_ui(), guide)
			_btn(r, "掛起來自然冷卻", rack)
		"quench":
			_btn(r, "磁鐵　M", magnet)
			_btn(r, "掛起來自然冷卻", rack)
		"wheel":
			for a: Array in [[-1, "左刃"], [1, "右刃"], [0, "刀面"]]:
				if recipe in Billet.ENDS and a[0] == 1: continue
				_btn(r, "刃口" if recipe in Billet.ENDS and a[0] == -1 else a[1], func() -> void:
					side = a[0]
					refresh_ui(), side == a[0])
			_btn(r, "角度 −", func() -> void: _angle(-4.0), false, side == 0)
			_btn(r, "角度 ＋", func() -> void: _angle(4.0), false, side == 0)
		"bench":
			if s:
				_btn(r, "護手：" + GUARDS[s.parts["guard"]], func() -> void: _part("guard", 4))
				_btn(r, "握把：" + GRIPS[s.parts["grip"]], func() -> void: _part("grip", 4))
				if recipe in ["sword", "dagger"]: _btn(r, "柄頭：" + POMMELS[s.parts["pommel"]], func() -> void: _part("pommel", 3))
				_btn(r, "完成這把武器", finish, true)
	station_row = ui.row()
	for i: int in STATIONS.size():
		var id: String = STATIONS[i][0]
		_btn(station_row, STATIONS[i][1] if Settings.touch else "%d %s" % [i + 1, STATIONS[i][1]], func() -> void: go(id), id == station, s == null and i > 0)
	if Plus.on("lore"): _btn(station_row, "筆記" if Settings.touch else "筆記　N", open_notes)
	if not ui.story: _btn(station_row, "離開", func() -> void: back_to_menu.emit())
	if ui.story and (s == null or not s.touched):
		_btn(station_row, "先不打了", func() -> void: done.emit(null, 0, -1, ""))


func advice() -> String:
	if s == null:
		var w: Dictionary = weapons[recipe]
		return "挑一塊鋼，再決定要打什麼。\n\n%s：%s\n適合含碳量 %s" % [w["name"], w["wish"], w["carbon_hint"]]
	var b: Billet = s.b
	var a: float = s.avg()
	var crit: float = ForgeMath.critical_temp(s.carbon)
	var m: Dictionary = b.measure()
	var p: Dictionary = m["parts"]
	if s.hard_mean() > 0.4:
		if s.temper_mean() < 150.0:
			if station == "fire":
				return "鋼現在又硬又脆。按「架高慢烤」，把它放到火的上方，慢慢烤到%s色。" % weapons[recipe]["temper_hint"]
			return "淬硬了，但是很脆，一碰就斷。先回爐火那邊，用「架高慢烤」回火。"
		if station == "fire": return "現在是%s色。目標是%s色，到了就拿開。" % [SteelColor.temper_name(s.temper_mean()), weapons[recipe]["temper_hint"]]
		if m["edge"] < 0.7:
			if station == "wheel": return "按住畫面就會開始磨，左右拖曳移動。要一直動，停在同一處會磨出缺口。\n\n往左拖和往右拖，磨痕的方向不一樣。"
			return "可以去磨刀輪開鋒了。"
		if station == "bench": return "挑喜歡的護手和握把，就完成了。"
		return "刃口磨好了。想讓刀面發亮就選「刀面」再磨，不磨會留下黑皮。好了就去組裝台。"
	if station == "fire" and a < 950.0 and fire_at.y > 0.4: return "拖曳鋼材，把要加熱的部分推進炭火裡。上下拖曳風箱或按住空白鍵，火會更旺。"
	if station == "fire" and a < 950.0: return "只有埋在炭火裡的部分會變熱。拖曳鋼材，可以選擇要加熱哪一段。"
	var ready: bool = p["thick"] > 0.75 and p["wide"] > 0.7 and p["len"] > 0.6
	if not ready:
		if a < 800.0: return "鋼太冷了，回爐火加熱到亮橘色再敲。"
		if station != "anvil": return "顏色正好，趁熱到鐵砧上敲！"
		if tool == 2: return "鑿子：點刀身中間會切短；點兩側會斜斜切掉一角。兩側各切一刀就有尖端。"
		if m["thick"] > 1.25: return "點鋼材就會敲下去，按久一點力道更大。\n\n平頭鎚：變寬。尖頭鎚：變長。敲靠邊的地方，刀身會往另一側彎。"
		if m["width"] > 1.15: return "太寬了。按「翻轉」讓它立起來，從側面敲窄。"
		return "照著藍色虛線，把還太厚、太窄的地方敲開。"
	if p["tip"] < 0.6 and a > 760.0: return "形狀差不多了。換成鑿子，在前端兩側各切一刀，做出尖端。"
	var c: Array = b.coldest()
	if a > crit and float(c[0]) < crit + 15.0: return "%s還不夠熱，現在淬火那一段不會變硬。拖曳鋼材，把它推到火的中央。" % ("刀尖那端" if int(c[1]) > 26 else ("靠近握把那端" if int(c[1]) < 13 else "中間"))
	if a > crit + 15.0: return "形狀好了。現在可以淬火：到淬火桶，筆直往下放。油比較安全，水比較硬但容易裂。\n\n先「掛起來自然冷卻」一兩次，更不容易裂。"
	return "形狀好了。再燒到磁鐵吸不住（大約櫻桃紅），就可以淬火。"


func _update_labels() -> void:
	tip.text = ("祖父的提示　H\n" + advice()) if tip_on else "提示　H"
	if Settings.touch: tip.text = tip.text.replace("　H", "")
	var t: String = "爐火　%s" % ["快熄了", "小火", "中火", "大火", "烈火"][clampi(int(s_furnace() / 250.0) - 2, 0, 4)]
	if s:
		if s.fuel < 0.3: t += "（炭快燒完了）"
		var hot: float = s.hottest()
		if s.hard_mean() > 0.4 and hot < 600.0: t += "\n鋼色　%s" % (SteelColor.temper_name(s.temper_mean()) if s.temper_mean() > 150.0 else "淬火後的灰白")
		else: t += "\n鋼色　%s" % SteelColor.heat_name(hot).replace("：", "　")
		if ctx.get("thermo", false): t += "\n溫度　%d°C（最熱 %d°C）" % [s.avg(), hot]
		t += "\n完整度　%d" % roundi(s.integrity)
		if s.normalize_count > 0: t += "　正火 %d 次" % s.normalize_count
		if station == "anvil": t += "\n" + FACES[face]
		elif station == "wheel" and side != 0: t += "\n刃口角度　%d 度（%s）" % [angle, "薄，銳利但容易崩" if angle < 14 else ("標準" if angle <= 26 else "厚，耐用但不利")]
		if Plus.on("lab"): t += lab_text() if not Settings.touch else lab_text().replace("　L", "")
	info.text = t


func s_furnace() -> float:
	return s.furnace if s else 900.0


func s_fuel() -> void:
	if s:
		s.fuel = minf(1.0, s.fuel + 0.4)
		learn("charcoal")
		Audio.play("mine", -8.0, 0.8)


# ---- 走動 ----
func go(to: String) -> void:
	if busy or (s == null and to != "shelf"): return
	if station == "quench" and was_wet: _lift()
	station = to
	press = false
	grab = ""
	charge = -1.0
	grinding = false
	if to == "fire": fire_at = Vector2(-4.28, 0.85)
	if to == "quench": dip_at = Vector2(3.1, 0.0)
	if to == "wheel":
		at_x = s.b.length() * (0.9 if recipe in Billet.ENDS else 0.15)
		if recipe in Billet.ENDS and side == 1: side = -1
	if to == "anvil" and face % 2 == 1: face = 0
	_hilt(to == "bench")
	refresh_ui()


func take() -> void:
	var g: Dictionary = ctx["ingots"][pick]
	s = CraftSession.new(bal, recipe, weapons[recipe])
	s.safe = bool(ctx.get("practice", false)) or int(Settings.values["forge_taught"]) < 2
	s.begin(g["carbon"], g["purity"])
	s.burning.connect(func(on: bool) -> void:
		world.burn_sparks.emitting = on
		ui.warning.text = "鋼在燃燒！快拿離火" if on else "")
	s.scrapped.connect(_on_scrapped)
	s.note.connect(func(t: String, good: bool) -> void: ui.toast(t, ForgeUI.GOOD if good else ForgeUI.BAD, 1.8))
	bars[mini(pick, bars.size() - 1)].visible = false
	piece.visible = true
	piece.position = Vector3(-10.5, 1.3, 0.3)
	_make_plan()
	dirty = true
	face = 0
	tool = 0
	side = -1
	angle = 20.0
	Audio.play("hit_good", -8.0, 1.3)
	_seen_hot = false
	learn("carbon")
	go("fire")


func rack() -> void:
	if s == null or busy: return
	busy = true
	Audio.play("quench", -16.0, 0.5)
	ui.toast("掛在架上，等它慢慢冷……", ForgeUI.INK, 1.0)
	await get_tree().create_timer(0.9).timeout
	if s.avg() > ForgeMath.critical_temp(s.carbon) + 15.0: learn("normal")
	if s.hottest() > 300.0: learn("expand")
	s.rack()
	s.tick(0.02, PackedFloat32Array(), 0.0)
	busy = false


func toggle_high() -> void:
	high = not high
	refresh_ui()


func turn() -> void:
	face = (face + 1) % 4
	Audio.play("click", 0.0, 0.7)
	_update_labels()


func _angle(d: float) -> void:
	angle = clampf(angle + d, 8.0, 44.0)
	learn("edge")


func magnet() -> void:
	if s == null: return
	var lim: float = minf(770.0, ForgeMath.critical_temp(s.carbon))
	var cold: int = 0      # 沿著刀身吸一遍，找出還不夠熱的段落
	var last: int = 0
	for i: int in Billet.N:
		if s.b.is_edge(i) and s.b.temp[i] < lim:
			cold += 1
			last = i
	if cold > 2 and cold < 30:
		Audio.play("magnet", -4.0, 1.2)
		ui.toast("%s還吸得住，把那一段推進火裡" % ("前端" if last > 30 and s.b.temp[2] > lim else ("根部" if last < 15 else "有些地方")), ForgeUI.HOT, 1.8)
		return
	var stick: bool = cold > 2
	if not stick: learn("curie")
	Audio.play("magnet" if stick else "click", 0.0, 1.0 if stick else 0.6)
	ui.toast("吸住了：還不夠熱" if stick else "吸不住了：再熱一點點就能淬火", ForgeUI.BAD if stick else ForgeUI.GOOD, 1.4)


func _part(k: String, n: int) -> void:
	s.parts[k] = (int(s.parts[k]) + 1) % n
	_hilt(true)
	if k == "grip": learn("handle")
	if k == "pommel": learn("balance")
	refresh_ui()


func _hilt(on: bool) -> void:
	for c: Node in hilt_node.get_children(): c.queue_free()
	tongs.visible = not on
	if on and s: Kit.hilt(hilt_node, recipe, s.parts)


# ---- 完成 ----
func finish() -> void:
	if busy or s == null: return
	busy = true
	over = true
	s.complete()
	ui.clear_bottom()
	ui.bottom.hide()
	(info.get_parent() as Control).hide()
	(tip.get_parent() as Control).hide()
	Audio.play("finish")
	Settings.put("forge_taught", mini(9, int(Settings.values["forge_taught"]) + 1))
	learn("hrc")
	card.visible = false
	ui.show_result(s, ForgeReport.diagnose(s), 0)


func _on_scrapped(reason: String) -> void:
	busy = true
	over = true
	Audio.play("fail")
	ui.warning.text = ""
	world.burn_sparks.emitting = false
	ui.clear_bottom()
	ui.bottom.hide()
	(info.get_parent() as Control).hide()
	(tip.get_parent() as Control).hide()
	ui.show_scrap(reason, 0)


func _on_action(a: String) -> void:
	match a:
		"finish_story": done.emit(s if s and s.step == ForgeSession.Step.DONE else null, s.extra_minutes if s else 0, pick, recipe)
		"give_up": done.emit(null, s.extra_minutes, pick, recipe)
		"settings": ui.toggle_settings()
		"again", "title", "again_ingot", "title_from_settings":
			if ui.settings_panel: ui.toggle_settings()
			(info.get_parent() as Control).show()
			(tip.get_parent() as Control).show()
			restart()
		"back_to_menu": back_to_menu.emit()


# ---- 輸入 ----
func _ray(y: float) -> Vector3:
	var o: Vector3 = world.cam.project_ray_origin(mp)
	var d: Vector3 = world.cam.project_ray_normal(mp)
	return o + d * ((y - o.y) / d.y) if absf(d.y) > 0.001 else o


func _ray_z(z: float) -> Vector3:
	var o: Vector3 = world.cam.project_ray_origin(mp)
	var d: Vector3 = world.cam.project_ray_normal(mp)
	return o + d * ((z - o.z) / d.z)


func _unhandled_input(e: InputEvent) -> void:
	if notes.is_open:
		if e.is_action_pressed("menu") or e.is_action_pressed("ui_cancel"): notes.close()
		return
	if over or ui.settings_panel:
		if e.is_action_pressed("menu"): ui.toggle_settings() if ui.settings_panel else null
		return
	if e is InputEventMouseMotion:
		mp = e.position
		_drag()
	elif e is InputEventMouseButton:
		mp = e.position
		if e.button_index == MOUSE_BUTTON_LEFT:
			if e.pressed: _down()
			else: _up()
		elif e.pressed and e.button_index == MOUSE_BUTTON_RIGHT and station == "anvil": turn()
		elif e.pressed and station == "wheel" and e.button_index == MOUSE_BUTTON_WHEEL_UP: _angle(2.0)
		elif e.pressed and station == "wheel" and e.button_index == MOUSE_BUTTON_WHEEL_DOWN: _angle(-2.0)
	elif e is InputEventKey and e.pressed and not e.echo:
		var k: int = e.physical_keycode
		if k >= KEY_1 and k <= KEY_6: go(STATIONS[k - KEY_1][0])
		elif k == KEY_ESCAPE: ui.toggle_settings()
		elif k == KEY_N and Plus.on("lore"): open_notes()
		elif k == KEY_L: Settings.put("f_lab", not Plus.on("lab"))
		elif k == KEY_H: tip_on = not tip_on
		elif k == KEY_R and station == "anvil": turn()
		elif k == KEY_F and station == "anvil":
			tool = (tool + 1) % 3
			refresh_ui()
		elif k == KEY_G and station == "anvil":
			guide = not guide
			refresh_ui()
		elif k == KEY_T and station == "fire": toggle_high()
		elif k == KEY_M: magnet()
		elif station == "wheel" and k in [KEY_W, KEY_UP]: _angle(2.0)
		elif station == "wheel" and k in [KEY_S, KEY_DOWN]: _angle(-2.0)


func _down() -> void:
	if busy: return
	press = true
	grab = ""
	match station:
		"shelf":
			if s == null:
				for i: int in bars.size():
					if world.cam.unproject_position(bars[i].position).distance_to(mp) < 70.0:
						pick = i
						Audio.play("click")
						refresh_ui()
		"fire":
			if world.cam.unproject_position(Vector3(-2.3, 0.8, -0.4)).distance_to(mp) < 150.0: grab = "bellows"
			else:
				grab = "piece"
				last_p = _ray(1.2)
		"anvil":
			_aim()
			if not target.is_empty(): charge = 0.0
		"quench":
			grab = "piece"
			last_p = _ray_z(0.3)
		"wheel":
			grinding = true
			last_p = _ray(1.6)


func _up() -> void:
	press = false
	grab = ""
	grinding = false
	if station == "anvil" and charge >= 0.0: _strike(clampf(0.55 + charge * 0.9, 0.55, 1.0))
	charge = -1.0


func _drag() -> void:
	if s == null or busy: return
	match station:
		"fire":
			if grab == "piece":
				var p: Vector3 = _ray(1.2)
				fire_at = Vector2(clampf(fire_at.x + p.x - last_p.x, -5.5, -3.1), clampf(fire_at.y + p.z - last_p.z, -0.45, 1.0))
				last_p = p
			elif grab == "bellows": pass
		"anvil":
			if charge < 0.0: _aim()
		"quench":
			if grab == "piece":
				var p: Vector3 = _ray_z(0.3)
				dip_at += Vector2(p.x - last_p.x, p.y - last_p.y)
				dip_at = Vector2(clampf(dip_at.x, 2.0, 4.3), clampf(dip_at.y, -1.25 - s.b.length(), 0.3))
				tilt = clampf(tilt + (p.x - last_p.x) * 2.2, -1.0, 1.0)
				last_p = p
		"wheel":
			if press:
				var p: Vector3 = _ray(1.6)
				var d: float = p.x - last_p.x
				_slide_wheel(d)
				last_p = p


func _slide_wheel(d: float) -> void:
	var l: float = s.b.length()
	at_x = clampf(at_x - d, l * 0.72 if recipe == "axe" else 0.0, l + 0.05)
	gmove = minf(1.0, gmove + absf(d) * 14.0)
	if absf(d) > 0.001: gdir = lerpf(gdir, signf(d), 0.3)


## 游標指著鋼材的哪裡
func _aim() -> void:
	target = {}
	if s == null or station != "anvil": return
	var b: Billet = s.b
	var p: Vector3 = _ray(piece.position.y + (b.th[20] if face % 2 == 0 else 0.07))
	var x: float = p.x - piece.position.x
	if x < -0.05 or x > b.length() + 0.05: return
	var i: int = b.ring_at(x)
	var mid: float = (b.zl[i] + b.zr[i]) / 2.0 + (b.spine()[i][0] as Vector3).z
	var half: float = (b.zr[i] - b.zl[i]) / 2.0
	var z: float = p.z - 0.25
	if face % 2 == 1:
		if absf(z) > 0.2: return
		target = {"x": clampf(x, 0.0, b.length()), "u": 0.0, "z": 0.0}
		return
	if face == 2: mid = -mid
	var u: float = (z - mid) / maxf(half, 0.02)
	if absf(u) > 2.1: return
	u = clampf(u, -1.0, 1.0)
	target = {"x": clampf(x, 0.0, b.length()), "u": u, "z": mid + u * half}


func _strike(power: float) -> void:
	if target.is_empty() or s == null or busy: return
	var b: Billet = s.b
	swing_t = 0.0
	if tool == 2:
		if face % 2 == 1:
			ui.toast("先翻成平放，才能下鑿子", ForgeUI.BAD, 1.2)
			return
		if b.cut(target["x"], target["u"] * (1.0 if face == 0 else -1.0)):
			Audio.play("hit_heavy", -2.0, 1.1)
			s.touched = true
			learn("chisel")
			_sparks(1000.0, 30)
			dirty = true
		else:
			Audio.play("hit_cold")
			ui.toast("太冷，或是太靠近根部，切不下去", ForgeUI.BAD, 1.2)
		return
	power *= (1.12 if ctx.get("anvil", false) else 1.0) * (0.88 if ctx.get("tired", false) else 1.0)
	var r: String = s.hammer(target["x"], target["u"], power, face, tool == 1)
	dirty = true
	Audio.play({"good": "hit_perfect", "soft": "hit_good", "cold": "hit_cold"}[r], lerpf(-7.0, 0.0, power), randf_range(0.93, 1.07) * (1.12 if tool == 1 else 1.0))
	if r == "cold": learn("cold")
	elif s.hits >= 3: learn("slip")
	if s.hits >= 8: learn("anvil")
	if s.hits >= 16: learn("volume")
	if tool == 1 and r != "cold": learn("peen")
	if power > 0.9 and s.hits > 4: learn("energy")
	var t: float = b.temp[b.ring_at(target["x"])]
	if r != "cold": _sparks(t, int(lerpf(16, 60, power)))
	else: ui.toast("太冷了！再敲會裂", ForgeUI.BAD, 0.8)
	world.shake = 0.05 * power
	Settings.buzz(18)


func _sparks(t: float, n: int) -> void:
	world.sparks.position = ring.position
	world.sparks.amount = n
	(world.sparks.material_override as StandardMaterial3D).albedo_color = SteelColor.heat(maxf(t, 900.0)).lightened(0.2)
	world.sparks.restart()


func _lift() -> void:
	was_wet = false
	match s.lift():
		"crack":
			Audio.play("crack")
			learn("crack")
			ui.toast("啪！裂開了", ForgeUI.BAD, 1.8)
		"warp":
			ui.toast("淬硬了，但是放歪了，有點翹", ForgeUI.HOT, 1.8)
			learn("martensite")
			learn("crack")
		"ok":
			ui.toast("淬火成功，變硬了", ForgeUI.GOOD, 1.6)
			learn("martensite")
			learn("oil")
	dirty = true


# ---- 每幀 ----
func _process(dt: float) -> void:
	dt = minf(dt, 0.05)
	_time += dt
	var paused: bool = ui.settings_panel != null or notes.is_open
	if not paused: _learn_step(dt)
	var blow: bool = false
	if s and not paused and not over and not busy:
		blow = _work(dt)
	_pose(dt)
	_present(dt)
	var fire: float = clampf(inverse_lerp(650.0, 1350.0, s_furnace()), 0.0, 1.0)
	world.animate(dt, fire, blow, grinding and not paused)
	_camera(dt)
	Audio.loop_level("fire_loop", 0.0 if paused else (0.25 + 0.4 * fire) * (1.0 if station in ["fire", "anvil", "shelf"] else 0.5), dt)
	Audio.loop_level("bellows_loop", 0.5 if blow else 0.0, dt)
	Audio.loop_level("grind_loop", 0.45 if grinding and not paused else 0.0, dt)


func _work(dt: float) -> bool:
	var b: Billet = s.b
	var k: PackedFloat32Array = PackedFloat32Array()
	var blow: bool = false
	pump = 0.0
	if station == "fire":
		if grab == "bellows" or Input.is_action_pressed("forge_main") or (hold_btn and is_instance_valid(hold_btn) and hold_btn.button_pressed):
			blow = true
			learn("bellows")
			pump = (0.42 if ctx.get("bellows", false) else 0.33) * dt
		k.resize(Billet.N)
		var depth: float = smoothstep(0.62, 0.05, fire_at.y)
		var sp: Array = b.spine()
		for i: int in Billet.N:
			var x: float = fire_at.x + b.length() / 2.0 - (sp[i][0] as Vector3).x
			k[i] = exp(-pow(absf(x + 4.28) / 1.2, 6.0)) * depth * (0.36 if high else 1.0)
	s.tick(dt, k, pump)
	if over: return false
	if station == "anvil" and charge >= 0.0: charge += dt
	if station == "quench":
		var x: float = move_toward(tilt, 0.0, dt * 1.8)
		tilt = x
		var wet: PackedByteArray = PackedByteArray()
		wet.resize(Billet.N)
		var n: int = 0
		var barrel: String = "water" if dip_at.x < 3.1 else "oil"
		if absf(dip_at.x - (2.5 if barrel == "water" else 3.75)) < 0.4:
			var sp: Array = b.spine()
			for i: int in Billet.N:
				if (piece.transform * (sp[i][0] as Vector3)).y < 0.95:
					wet[i] = 1
					n += 1
		if n > 0:
			if not was_wet and s.hottest() > 250.0:
				Audio.play("quench")
				learn("steam")
				world.splash(barrel)
			was_wet = true
			s.dip(dt, wet, barrel, tilt)
		elif was_wet: _lift()
		if s.hottest() < 130.0 or n == 0: world.steam.emitting = false
	else: world.steam.emitting = false
	if station == "wheel":
		var key: float = Input.get_axis("move_left", "move_right")
		if absf(key) > 0.1:
			grinding = true
			_slide_wheel(-key * 0.55 * dt)
		elif not press: grinding = false
		gmove = move_toward(gmove, 0.0, dt * 2.5)
		if grinding:
			b.grind(dt, at_x, side, angle, gdir * (0.35 + 0.65 * gmove), gmove)
			s.touched = true
			_mesh_wait -= dt
			if _mesh_wait <= 0.0:
				dirty = true
				_mesh_wait = 0.1
			if s.hottest() > 400.0 and s.hard_mean() > 0.4: ui.toast("磨太燙了，刃口變藍！換個地方", ForgeUI.BAD, 0.6)
	return blow


## 鋼材在各個工作站該擺在哪裡
func _pose(dt: float) -> void:
	if s == null: return
	var b: Billet = s.b
	var l: float = b.length()
	var bs: Basis = Basis.IDENTITY
	var o: Vector3
	var fast: float = 14.0
	match station:
		"shelf": o = Vector3(-9.9 - l / 2.0, 1.2, 0.5)
		"fire":
			bs = Basis(Vector3.UP, PI)
			o = Vector3(fire_at.x + l / 2.0, (1.66 if high else lerpf(1.24, 1.45, smoothstep(0.0, 0.8, fire_at.y))), fire_at.y)
		"anvil":
			if target.is_empty(): slide = clampf(slide, 0.0, l)
			elif charge >= 0.0 or swing_t < 0.3: slide = clampf(slide, float(target["x"]) - 0.34, float(target["x"]) + 0.34)
			bs = Basis(Vector3.RIGHT, face * PI / 2.0)
			var i: int = b.ring_at(slide)
			o = Vector3(0.06 - slide, ANVIL_TOP + (b.th[i] if face % 2 == 0 else (b.zr[i] - b.zl[i]) / 2.0), 0.25)
		"quench":
			bs = Basis(Vector3.BACK, -PI / 2.0 + tilt * 0.35) * Basis(Vector3.RIGHT, PI / 2.0)
			o = Vector3(dip_at.x, 1.25 + l + dip_at.y, 0.3)
			fast = 30.0
		"wheel":
			var i: int = b.ring_at(at_x)
			if side == 0 or recipe in Billet.ENDS:
				bs = Basis(Vector3.RIGHT, 0.0) * Basis(Vector3.BACK, -0.1 if side != 0 else 0.0)
				o = Vector3(6.3, 1.56 + b.th[i], 0.25) - bs * Vector3(at_x, 0, 0)
			else:
				var a: float = deg_to_rad(angle)
				bs = Basis(Vector3.RIGHT, -a) * Basis(Vector3.RIGHT, PI if side == 1 else 0.0)
				o = Vector3(6.3 - at_x, 1.555, 0.25) - bs * Vector3(0, 0, b.zr[i] if side == 1 else b.zl[i])
		"bench":
			bs = Basis(Vector3.RIGHT, deg_to_rad(28.0 + (10.0 * sin(_time * 0.9) if over else 0.0)))
			o = Vector3(10.1 - l / 2.0 + (0.15 if Billet.TANG[recipe] > 0.0 else 0.0), 1.25 + (0.25 if over else 0.0), 0.25)
	var w: float = 1.0 - exp(-fast * dt)
	piece.position = piece.position.lerp(o, w)
	piece.quaternion = piece.quaternion.slerp(bs.get_rotation_quaternion(), w)


func _present(dt: float) -> void:
	_adv -= dt
	if _adv <= 0.0:
		_adv = 0.25
		_update_labels()
	for i: int in bars.size(): bars[i].position.y = lerpf(bars[i].position.y, 1.2 if i == pick and s == null else 1.06, 0.2)
	ring.visible = false
	plan_line.visible = false
	if s == null: return
	var b: Billet = s.b
	if dirty:
		dirty = false
		body.mesh = b.mesh(true)
		hilt_node.position = Vector3.ZERO
	var avg: float = s.avg()
	for i: int in Billet.N:
		var t: float = b.temp[i]
		var h: float = clampf((t - 520.0) / 200.0, 0.0, 1.0)
		var c: Color = SteelColor.heat(t)
		if h <= 0.0 and b.tmp[i] > 150.0 and b.hard[i] > 0.3:      # 回火色自己帶一點光，火候才看得清楚
			c = SteelColor.temper(b.tmp[i])
			h = 0.5 if station == "fire" else 0.12
		c.a = h
		state.set_pixel(i, 0, c)
		var skin: Color = Color("#c9ced6").lerp(SteelColor.temper(b.tmp[i]), 0.28) if b.hard[i] > 0.3 and b.tmp[i] > 150.0 else Color("#c9ced6")
		skin.a = b.pol[i]
		state.set_pixel(i, 1, skin)
	state_tex.update(state)
	mat.set_shader_parameter("fire", 0.5 + 1.1 * world._fire)
	light.position = Vector3(b.length() / 2.0, 0.4, 0.2)
	light.light_color = SteelColor.heat(avg).lightened(0.15)
	light.light_energy = clampf((avg - 600.0) / 300.0, 0.0, 2.0)
	world.burn_sparks.position = piece.transform * Vector3(b.length() / 2.0, 0.1, 0)
	# 鐵鎚
	swing_t += dt
	if station == "anvil" and not over:
		var show: Dictionary = target
		if not show.is_empty():
			ring.visible = true
			ring.position = Vector3(piece.position.x + float(show["x"]), ANVIL_TOP + 2.0 * (piece.position.y - ANVIL_TOP) + 0.01, 0.25 + float(show["z"]))
			ring.scale = Vector3(0.75 if tool == 1 else (0.35 if tool == 2 else 1.1), 1, 1.0) * (1.0 - 0.25 * clampf(charge * 2.0, 0.0, 1.0))
			var t: float = b.temp[b.ring_at(show["x"])]
			ring_mat.albedo_color = Color("#ffffff") if t > 930.0 else (Color("#ffcf6a") if t > 790.0 else Color("#ff5a48"))
		plan_line.visible = guide and face % 2 == 0
		plan_line.position = Vector3(piece.position.x, ANVIL_TOP + 2.0 * (piece.position.y - ANVIL_TOP) + 0.012, 0.25)
		var to: Vector3 = ring.position if ring.visible else Vector3(0.7, 1.5, 0.7)
		var up: float = 0.35 + 0.9 * clampf(charge * 2.2, 0.0, 1.0) if charge >= 0.0 else 0.3
		if swing_t < 0.07: up = 0.0
		elif swing_t < 0.3: up = lerpf(0.0, 0.3, (swing_t - 0.07) / 0.23)
		var n: Node3D = world.hammer      # 鎚頭在 (-0.9,0,0)，握柄往右前方
		n.rotation = Vector3(0, -0.5, -up * 1.1)
		var head: Vector3 = n.basis * Vector3(-0.9, -0.2, 0)
		n.position = n.position.lerp(to + Vector3(0, up * 0.25, 0) - head, 1.0 - exp(-(60.0 if swing_t < 0.1 else 22.0) * dt))
	else:
		world.hammer.position = Vector3(0.95, 1.2, 0.95)
		world.hammer.rotation_degrees = Vector3(0, 32, 62)


func _camera(dt: float) -> void:
	var c: Array = CAMS[station]
	var w: float = 1.0 - exp(-5.0 * dt)
	var p: Vector3 = c[0]
	var q: Vector3 = c[1]
	if station == "anvil" and s:      # 跟著要敲的地方
		var x: float = clampf(piece.position.x + s.b.length() / 2.0, -0.6, 0.6)
		p.x += x
		q.x += x
	if over:
		p = Vector3(10.1, 2.3, 2.15)
		q = Vector3(10.1, 1.05, 0.25)
	look = look.lerp(q, w)
	world.cam.position = world.cam.position.lerp(p, w)
	if Settings.values["shake"]: world.cam.position += Vector3(randf_range(-1, 1), randf_range(-1, 1), 0) * world.shake * 0.4
	world.cam.look_at(look)
	world.dof.step(dt, not Settings.low, world.cam, look, Vector2(0.5, 0.35), 0.6)
