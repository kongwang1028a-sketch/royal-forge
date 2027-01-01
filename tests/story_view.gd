extends Node
## 1.3 故事畫面檢視：-- 輸出資料夾。需 --fixed-fps 60
var m: Main
var out: String


func snap(n: String) -> void:
	RenderingServer.render_loop_enabled = true
	for i: int in 3: await get_tree().process_frame
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png("%s/%s.png" % [out, n])
	RenderingServer.render_loop_enabled = false


func talk(who: String, text: String, n: String) -> void:
	RenderingServer.render_loop_enabled = true
	m.hud.show_line(who, text)
	for i: int in 24: await get_tree().process_frame
	m.hud.d_text.visible_ratio = 1.0
	await snap(n)


func _ready() -> void:
	out = OS.get_cmdline_user_args()[0]
	if not Settings.touch: Settings.values["quality"] = OS.get_environment("QUALITY") if OS.has_environment("QUALITY") else "high"
	if OS.has_environment("OLD"):      # 外觀開關全關，確認舊版畫面還能用
		for k: Array in Plus.LOOKS: Settings.values["f_" + k[0]] = false
	Settings._apply()
	RenderingServer.render_loop_enabled = false
	m = Main.new()
	add_child(m)
	for i: int in 5: await get_tree().process_frame
	Game.new_game()
	for e: Dictionary in Story.data["events"]: Game.st["flags"]["ev_" + String(e["id"])] = 1
	for f: String in ["golem_open", "lake_open", "ending", "ready", "med_done"]: Game.st["flags"][f] = 1
	for id: String in Game.st["affinity"]: Game.st["affinity"][id] = 60
	Game.st["equipped"] = Game.add_weapon("sword", {"carbon": 0.7, "purity": 0.9, "hrc": 57.0, "tough": 60.0, "sharp": 90.0, "quality": 93.0, "grade": "S", "price": 150})["uid"]
	Game.st["endings"] = ["temper"]
	Game.st["party"] = ["kai", "ada", "noa", "baro", "mila"]
	m.go("shop", "door", true)
	for i: int in 60: await get_tree().process_frame
	if OS.has_environment("STAGES"):      # STAGES=town:0:3,field:5:2 只拍這些場景
		for e: String in OS.get_environment("STAGES").split(","):
			var p: PackedStringArray = e.split(":")
			Game.st["minutes"] = 780.0
			Game.st["companion"] = "ada"
			Game.st["companion2"] = "noa"
			m.go(p[0], "", true)
			for i: int in 3: await get_tree().process_frame
			m.stage.player.position = Vector3(float(p[1]), 0, float(p[2]))
			for i: int in 110:
				if is_instance_valid(m.stage): m.stage.player.mercy = 9.0
				await get_tree().process_frame
			await snap(p[0])
		get_tree().quit()
		return
	if OS.has_environment("LIEN"):      # 主角的兩種神情
		await talk("莉恩", "歡迎光臨。你要的那把，是切什麼用的？", "lien1")
		await talk("莉恩", "師伯公。我祖父過世了。", "lien2")
		get_tree().quit()
		return
	for w: Array in [] if OS.has_environment("SHORT") else [["莉恩", "爺爺，今天的爐火很聽話。"], ["凱爾", "那把劍，可以再讓我看一眼嗎？"], ["米菈", "願火照著妳。"]]:
		await talk(w[0], w[1], "talk_" + w[0] + ("2" if Story.heavy(w[1]) else ""))
	m.hud.show_line("莉恩", "……")
	m.hud.choose(Story.endings.map(func(x: Dictionary) -> String: return x["option"]))
	for i: int in 5: await get_tree().process_frame
	await snap("ending_choice")
	(m.hud.d_choices.get_child(0) as Button).pressed.emit()
	for i: int in 3: await get_tree().process_frame
	m.hud.close_dialog()
	m.tales.endings_menu()
	await snap("endings_menu")
	m.menu.on_close = Callable()
	m.menu.close()
	for i: int in 5: await get_tree().process_frame
	Game.st["companion"] = "kai"
	Game.st["companion2"] = "mila"
	Game.st["minutes"] = 780.0
	Game.set_flag("lake_clear")
	for s: Array in [["lake", "gate"], ["swamp", "camp"]]:
		m.go(s[0], s[1], true)
		for i: int in 90: await get_tree().process_frame
		await snap(s[0])
		if s[0] == "lake":
			m.stage.player.position = Vector3(3, 0, 6)
			for i: int in 90:
				m.stage.player.mercy = 9.0
				await get_tree().process_frame
			await snap("lake_mini")
	get_tree().quit()
