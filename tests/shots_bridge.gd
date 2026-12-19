extends Node
# 截圖檢查：五章的彩虹橋橋頭（橋要從島後方的房子／樹後面出去）

var out_dir := ""

func _frames(n: int) -> void:
	for i in range(n):
		await get_tree().process_frame

func _ready() -> void:
	out_dir = OS.get_environment("SHOT_DIR")
	if out_dir == "":
		out_dir = "user://shots"
	DirAccess.make_dir_recursive_absolute(out_dir)
	var main: Node = load("res://scenes/Main.tscn").instantiate()
	get_tree().root.add_child.call_deferred(main)
	await _frames(10)
	for lid in [1, 5, 9, 13, 17]:
		main.start_level(lid, 101)
		await _frames(8)
		var lvl = main.active_level
		lvl.intro_overview_timer = 0.0
		lvl.overview_mode = false
		if lvl.banner_panel:
			lvl.banner_panel.visible = false
		lvl.sky_bridges[0]["open"] = true
		lvl.sky_bridges[0]["anim"] = 1.0
		var zc: Vector2 = lvl.zone_centers[0]
		lvl.holding_hands = true
		lvl.char_pos[0] = Vector2(700, zc.y - 420)
		lvl.char_pos[1] = Vector2(760, zc.y - 360)
		lvl.set_process(false)
		lvl.cam.position = Vector2(720, zc.y - 560)
		lvl.cam.zoom = Vector2(0.62, 0.62)
		lvl._update_visuals(0.016)
		await _frames(5)
		await RenderingServer.frame_post_draw
		var img := get_viewport().get_texture().get_image()
		img.resize(360, 640, Image.INTERPOLATE_BILINEAR)
		img.save_jpg(out_dir.path_join("B%02d_橋頭.jpg" % lid), 0.82)
		print("SHOT B%02d" % lid)
	get_tree().quit()
