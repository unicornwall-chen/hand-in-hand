extends Node
# 截圖檢查：新動物在籠子裡的樣子＋圖鑑畫面

var out_dir := ""

func _frames(n: int) -> void:
	for i in range(n):
		await get_tree().process_frame

func _shot(name: String) -> void:
	await RenderingServer.frame_post_draw
	var img := get_viewport().get_texture().get_image()
	img.resize(360, 640, Image.INTERPOLATE_BILINEAR)
	img.save_jpg(out_dir.path_join(name + ".jpg"), 0.8)
	print("SHOT ", name)

func _ready() -> void:
	out_dir = OS.get_environment("SHOT_DIR")
	if out_dir == "":
		out_dir = "user://shots"
	DirAccess.make_dir_recursive_absolute(out_dir)
	var main: Node = load("res://scenes/Main.tscn").instantiate()
	get_tree().root.add_child.call_deferred(main)
	await _frames(10)
	for lid in [2, 7, 11, 13, 16, 20]:
		main.start_level(lid, 4040 + lid)
		await _frames(10)
		var lvl = main.active_level
		lvl.intro_overview_timer = 0.0
		lvl.overview_mode = false
		if lvl.banner_panel:
			lvl.banner_panel.visible = false
		var cp: Vector2 = lvl.layout["cage_pos"]
		lvl.char_pos[0] = cp + Vector2(-110, 240)
		lvl.char_pos[1] = cp + Vector2(90, 250)
		lvl.set_process(false)
		lvl.cam.position = cp + Vector2(0, 60)
		lvl.cam.zoom = Vector2(0.9, 0.9)
		lvl._update_visuals(0.016)
		await _frames(5)
		await _shot("A%02d_籠子" % lid)
		lvl.set_process(true)
	if SaveManager.slots.size() > 0:
		var arr: Array = []
		for i in range(1, 21):
			if i != 5 and i != 17:
				arr.append(i)
		SaveManager.slots[0]["rescued_animals"] = arr
	main.show_encyclopedia()
	await _frames(15)
	await _shot("B1_圖鑑上")
	var sc := _find_scroll(main)
	if sc:
		sc.scroll_vertical = 1400
		await _frames(5)
		await _shot("B2_圖鑑中")
		sc.scroll_vertical = 99999
		await _frames(5)
		await _shot("B3_圖鑑下")
	get_tree().quit()

func _find_scroll(n: Node) -> ScrollContainer:
	for c in n.get_children():
		if c is ScrollContainer and c.is_visible_in_tree():
			return c
		var r := _find_scroll(c)
		if r:
			return r
	return null
