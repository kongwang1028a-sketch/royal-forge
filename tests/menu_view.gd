extends Node
## 拍下有關閉鍵的各種視窗，並真的用滑鼠點關閉鍵，確認會關掉


func _ready() -> void:
	var out: String = OS.get_cmdline_user_args()[0]
	Game.new_game()
	var bad: int = 0
	var w: Node3D = load("res://forge/workshop.tscn").instantiate()
	add_child(w)
	for i: int in 20: await get_tree().process_frame
	for kind: String in ["notes", "settings"]:
		if kind == "notes": w.open_notes()
		else: w.ui.toggle_settings()
		for i: int in 6: await get_tree().process_frame
		get_viewport().get_texture().get_image().save_png(out + "/" + kind + ".png")
		var x: Button = w.notes.cross if kind == "notes" else w.ui.settings_panel.find_children("*", "Button", true, false).filter(func(b: Button) -> bool: return b.tooltip_text == "關閉")[0]
		if kind == "notes" and Settings.touch: x = w.notes.closer
		await _click(x)
		var still: bool = w.notes.is_open if kind == "notes" else w.ui.settings_panel != null
		print("%s 點右上角後：%s" % [kind, "沒有關掉 ✗" if still else "已關閉 ✓"])
		bad += int(still)
	w.queue_free()
	get_tree().quit(bad)


func _click(x: Button) -> void:
	for down: bool in [true, false]:
		var e: InputEventMouseButton = InputEventMouseButton.new()
		e.button_index = MOUSE_BUTTON_LEFT
		e.pressed = down
		e.position = x.get_global_transform_with_canvas() * (x.size * 0.5)
		e.global_position = e.position
		get_viewport().push_input(e, true)
		await get_tree().process_frame
	await get_tree().process_frame
