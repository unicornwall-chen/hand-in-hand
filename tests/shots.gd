extends Node
# 截圖檢查（不影響發佈）：在虛擬螢幕上畫出遊戲畫面存成 PNG

var out_dir := ""

func _frames(n: int) -> void:
	for i in range(n):
		await get_tree().process_frame

func _shot(name: String) -> void:
	await RenderingServer.frame_post_draw
	var img := get_viewport().get_texture().get_image()
	img.save_png(out_dir.path_join(name + ".png"))
	var small := img.duplicate()
	small.resize(360, 640, Image.INTERPOLATE_BILINEAR)
	small.save_jpg(out_dir.path_join(name + ".jpg"), 0.8)
	print("SHOT ", name, " ", img.get_size())

func _ready() -> void:
	out_dir = OS.get_environment("SHOT_DIR")
	if out_dir == "":
		out_dir = "user://shots"
	DirAccess.make_dir_recursive_absolute(out_dir)
	var main: Node = load("res://scenes/Main.tscn").instantiate()
	get_tree().root.add_child.call_deferred(main)
	await _frames(10)

	# 1. 第 9 關開場：鏡頭在最上面的島＋動物求救橫幅
	main.start_level(9, 20202)
	await _frames(20)
	await _shot("01_開場_最上面的島")
	var lvl = main.active_level
	await get_tree().create_timer(3.8).timeout
	await _shot("02_鏡頭移到姊弟")

	# 2. 第一座島完成 → 彩虹橋出現，兩人牽手走在橋上
	for c in lvl.crates:
		if int(c["zone"]) == 0:
			c["pos"] = c["target"]
			c["locked"] = true
	for s in lvl.switches:
		if int(s["zone"]) == 0:
			s["active"] = true
	lvl._recompute_mechanisms()
	lvl.sky_bridges[0]["anim"] = 1.0
	var sb: Dictionary = lvl.sky_bridges[0]
	var mid_y := (float(sb["y_bottom"]) + float(sb["y_top"])) * 0.5
	lvl.holding_hands = true
	lvl.char_pos[0] = Vector2(700, mid_y + 140)
	lvl.char_pos[1] = Vector2(745, mid_y + 230)
	lvl.overview_mode = false
	lvl.cam.position = Vector2(720, mid_y + 120)
	await _frames(30)
	await _shot("03_牽手走彩虹橋")

	# 3. 全景：兩座島之間
	lvl.overview_mode = true
	lvl.cam.zoom = Vector2(0.32, 0.32)
	lvl.cam.position = Vector2(720, mid_y)
	lvl.set_process(false)
	await _frames(5)
	await _shot("04_兩座島與彩虹橋")
	lvl.set_process(true)

	# 4. 最後一座島：動物籠、踏板、碎片
	lvl.overview_mode = false
	var fz: int = lvl.zones - 1
	lvl.char_pos[0] = lvl.layout["pink_plate_pos"] + Vector2(0, 160)
	lvl.char_pos[1] = lvl.layout["blue_plate_pos"] + Vector2(0, 160)
	lvl.cam.position = lvl.zone_centers[fz]
	lvl.cam.zoom = Vector2(0.6, 0.6)
	lvl.set_process(false)
	lvl._update_visuals(0.016)
	lvl.ground_fx_layer.queue_redraw()
	await _frames(5)
	await _shot("05_最後一座島")
	lvl.set_process(true)

	# 5. 過關畫面
	lvl.state = "playing"
	lvl.play_time = 200.0
	for x in lvl.shards:
		x["got"] = true
	lvl.shards[2]["got"] = false
	lvl._trigger_clear()
	await get_tree().create_timer(1.6).timeout
	await _shot("06_過關畫面")

	# 6. 選關畫面
	main.show_level_select()
	await _frames(10)
	await _shot("07_選關畫面")

	# 7. 第 20 關：第一座島的木箱、開關、彩虹拉桿特寫
	main.start_level(20, 3030303)
	await _frames(10)
	lvl = main.active_level
	lvl.intro_overview_timer = 0.0
	lvl.overview_mode = false
	if lvl.banner_panel:
		lvl.banner_panel.visible = false
	var zc0: Vector2 = lvl.zone_centers[0]
	lvl.char_pos[0] = zc0 + Vector2(-120, 260)
	lvl.char_pos[1] = zc0 + Vector2(60, 300)
	lvl.set_process(false)
	lvl.cam.position = zc0 + Vector2(0, 120)
	lvl.cam.zoom = Vector2(0.62, 0.62)
	lvl._update_visuals(0.016)
	lvl.ground_fx_layer.queue_redraw()
	for n in lvl.crate_nodes + lvl.switch_nodes + lvl.beacon_nodes:
		n.queue_redraw()
	await _frames(5)
	await _shot("08_第一座島機關特寫")

	# 8. 最後一座島：木柵、順序板（2 個亮）、星柱（1 個亮）、碎片
	var fz2: int = lvl.zones - 1
	lvl.seq_pads[lvl.seq_order[0]]["lit"] = true
	lvl.seq_pads[lvl.seq_order[1]]["lit"] = true
	lvl.beacons[0]["lit"] = true
	lvl.switches[0]["active"] = true
	lvl.char_pos[0] = lvl.zone_centers[fz2] + Vector2(-200, 330)
	lvl.char_pos[1] = lvl.zone_centers[fz2] + Vector2(220, 330)
	lvl.cam.position = lvl.zone_centers[fz2] + Vector2(0, -60)
	lvl.cam.zoom = Vector2(0.5, 0.5)
	lvl._update_visuals(0.016)
	lvl.ground_fx_layer.queue_redraw()
	for n in lvl.crate_nodes + lvl.switch_nodes + lvl.beacon_nodes:
		n.queue_redraw()
	await _frames(5)
	await _shot("09_最後一座島機關")

	# 9. 走路姿勢特寫（兩個相位）
	for k in range(2):
		var ph := PI * 0.5 + PI * float(k)
		for i in range(2):
			lvl.char_walk_phase[i] = ph
			lvl.char_vel[i] = Vector2(200, 0)
			lvl.char_facing_left[i] = false
			var rig: Node2D = lvl.xinxin_sprite if i == 0 else lvl.xingxing_sprite
			rig.set_meta("walk_k", 1.0)
		lvl.char_pos[0] = lvl.zone_centers[fz2] + Vector2(-90, 380)
		lvl.char_pos[1] = lvl.zone_centers[fz2] + Vector2(90, 380)
		lvl.cam.position = lvl.zone_centers[fz2] + Vector2(0, 290)
		lvl.cam.zoom = Vector2(1.5, 1.5)
		lvl._update_visuals(0.0)
		await _frames(3)
		await _shot("1%d_走路姿勢%d" % [k, k + 1])
	get_tree().quit()
