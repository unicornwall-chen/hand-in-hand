extends Node
# 截圖檢查：挑戰版新機關的樣子

var out_dir := ""

func _frames(n: int) -> void:
	for i in range(n):
		await get_tree().process_frame

func _shot(name: String) -> void:
	await RenderingServer.frame_post_draw
	var img := get_viewport().get_texture().get_image()
	img.resize(360, 640, Image.INTERPOLATE_BILINEAR)
	img.save_jpg(out_dir.path_join(name + ".jpg"), 0.82)
	print("SHOT ", name)

func _prep(main: Node, lid: int, sd: int, z: int, cam_off: Vector2, zoom: float):
	main.start_level(lid, sd, true)
	await _frames(8)
	var lvl = main.active_level
	lvl.intro_overview_timer = 0.0
	lvl.overview_mode = false
	if lvl.banner_panel:
		lvl.banner_panel.visible = false
	var zc: Vector2 = lvl.zone_centers[z]
	lvl.char_pos[0] = zc + Vector2(-90, 240)
	lvl.char_pos[1] = zc + Vector2(60, 260)
	lvl.cam.position = zc + cam_off
	lvl.cam.zoom = Vector2(zoom, zoom)
	return lvl

func _freeze(lvl) -> void:
	lvl.set_process(false)
	lvl._update_visuals(0.016)
	lvl.ground_fx_layer.queue_redraw()
	for n in lvl.crate_nodes + lvl.switch_nodes + lvl.beacon_nodes + lvl.log_nodes + lvl.hazard_nodes + lvl.mirror_nodes:
		n.queue_redraw()

func _ready() -> void:
	out_dir = OS.get_environment("SHOT_DIR")
	if out_dir == "":
		out_dir = "user://shots"
	DirAccess.make_dir_recursive_absolute(out_dir)
	var main: Node = load("res://scenes/Main.tscn").instantiate()
	get_tree().root.add_child.call_deferred(main)
	await _frames(10)

	# 1. 第 1 章：重木箱＋壓板門
	var lvl = await _prep(main, 3, 4242, 0, Vector2(0, -40), 0.56)
	lvl.char_pos[1] = lvl.door["plate"]
	lvl.char_pos[0] = Vector2(GameData.ISLAND_CENTER.x, float(lvl.door["y"]) + 80.0)
	lvl.door_pressed = true
	lvl.door_anim = 1.0
	_freeze(lvl)
	await _frames(4)
	await _shot("C1_重木箱與壓板門")

	# 2. 第 2 章：同步拉桿（拉了一支，倒數圈）＋滾木頭
	lvl = await _prep(main, 6, 777777, 0, Vector2(0, -140), 0.56)
	lvl.play_time = 3.0
	for s in lvl.switches:
		if int(s["sync"]) > 0:
			s["active"] = true
			s["pulled_at"] = lvl.elapsed - 1.2
			lvl.char_pos[0] = Vector2(s["pos"]) + Vector2(0, 60)
			break
	_freeze(lvl)
	await _frames(4)
	await _shot("C2_同步拉桿與滾木頭")

	# 3. 第 3 章第二座島：調皮蜜蜂
	lvl = await _prep(main, 10, 4242, 1, Vector2(0, -60), 0.6)
	lvl.play_time = 1.0
	_freeze(lvl)
	await _frames(4)
	await _shot("C3_調皮蜜蜂")

	# 4. 第 5 章最後一座島：反射鏡（光走到第 2 面）＋小螃蟹＋長密碼
	lvl = await _prep(main, 20, 4242, 2, Vector2(0, 120), 0.56)
	lvl.mirror["rot"][0] = lvl.mirror["correct"][0]
	lvl.play_time = 2.0
	lvl.char_pos[0] = lvl._mirror_point(2) + Vector2(-40, 70)
	lvl.code_show_t = 5.0
	lvl.status_lbl.text = lvl._build_objective_text()
	_freeze(lvl)
	await _frames(4)
	await _shot("C4_反射鏡與小螃蟹")
	lvl.mirror["rot"][1] = lvl.mirror["correct"][1]
	lvl.mirror["rot"][2] = lvl.mirror["correct"][2]
	lvl._recompute_mechanisms()
	if lvl.banner_panel:
		lvl.banner_panel.visible = false
	_freeze(lvl)
	await _frames(4)
	await _shot("C5_光照到星柱")

	# 5. 選關畫面：挑戰版按鈕
	var slot: Dictionary = SaveManager.get_current_slot()
	slot["cleared_levels"] = [1, 2, 3, 4]
	slot["best_times"] = {"1": 50, "2": 80, "3": 100}
	slot["challenge_best"] = {"1": 70}
	main.current_chapter_tab = 1
	main.show_level_select()
	await _frames(10)
	await _shot("C6_選關挑戰版")
	get_tree().quit()
