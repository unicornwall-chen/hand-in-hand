extends Node
# 挑戰版自動測試：20 關 × 2 組配置，實際操作每一個新機關，最後過關

const DT := 1.0 / 30.0
var fails: Array[String] = []
var tag := ""

func _fail(msg: String) -> void:
	fails.append(tag + " " + msg)
	print("CHTEST FAIL ", tag, " ", msg)

func _step(lvl, n: int) -> void:
	for i in range(n):
		lvl._process(DT)

func _walk_to(lvl, who: int, target: Vector2, max_steps: int) -> void:
	lvl.active_char = who
	for i in range(max_steps):
		lvl.tap_target = target
		lvl.has_tap_target = true
		lvl._process(DT)
		if lvl.char_pos[who].distance_to(target) < 16.0:
			break
	lvl.has_tap_target = false

func _ready() -> void:
	var main: Node = load("res://scenes/Main.tscn").instantiate()
	get_tree().root.add_child.call_deferred(main)
	await get_tree().process_frame
	await get_tree().process_frame
	var total := 0
	for lid in range(1, 21):
		for sd in [4242, 777777]:
			total += 1
			await _test_level(main, lid, sd)
	print("CHTEST 測了 %d 組挑戰版，失敗 %d 項" % [total, fails.size()])
	print("CHTEST PASS" if fails.is_empty() else "CHTEST FAIL 總結")
	get_tree().quit(0 if fails.is_empty() else 1)

func _test_level(main: Node, lid: int, sd: int) -> void:
	main.start_level(lid, sd, true)
	await get_tree().process_frame
	var lvl = main.active_level
	tag = "挑戰 %d（seed %d）" % [lid, sd]
	lvl.intro_overview_timer = 0.0
	lvl.overview_mode = false
	var feat := GameData.challenge_features(lid)
	var zones: int = lvl.zones
	var fz := zones - 1
	var used: Array[String] = []

	# 1. 位置檢查（含挑戰版新物件）
	var pts: Array = []
	for c in lvl.crates:
		pts.append(["木箱起點", c["pos"], 46.0 if c["heavy"] else 40.0])
		pts.append(["木箱目標", c["target"], 40.0])
	for s in lvl.switches:
		pts.append(["拉桿" if s["lever"] else "開關", s["pos"], 36.0])
	for sp in lvl.seq_pads:
		pts.append(["順序板", sp["pos"], 48.0])
	for b in lvl.beacons:
		pts.append(["星柱", b["pos"], 30.0])
	pts.append(["粉紅踏板", lvl.layout["pink_plate_pos"], 58.0])
	pts.append(["天藍踏板", lvl.layout["blue_plate_pos"], 58.0])
	pts.append(["動物籠", lvl.layout["cage_pos"], 60.0])
	if not lvl.door.is_empty():
		pts.append(["黃色壓板", lvl.door["plate"], 58.0])
	if not lvl.mirror.is_empty():
		for i in range(5):
			pts.append(["鏡子%d" % i, lvl._mirror_point(i), 40.0])
	for pt in pts:
		if lvl._zone_at(pt[1]) < 0:
			_fail("%s 不在島上 %s" % [pt[0], pt[1]])
	for i in range(pts.size()):
		for j in range(i + 1, pts.size()):
			if pts[i][0] == "木箱起點" and pts[j][0] == "木箱目標":
				continue
			var d: float = Vector2(pts[i][1]).distance_to(pts[j][1])
			if d < float(pts[i][2]) + float(pts[j][2]):
				_fail("%s 和 %s 太近（%.0f）" % [pts[i][0], pts[j][0], d])
	# 木頭跑道上不能有要站著操作的東西
	for lg in lvl.logs:
		for pt in pts:
			if lvl._zone_at(pt[1]) == int(lg["zone"]) and absf(Vector2(pt[1]).y - float(lg["y"])) < 30.0 + float(pt[2]):
				_fail("%s 在滾木頭跑道上" % pt[0])
	# 密碼長度
	if lvl.seq_order.size() != int(feat["code_len"]):
		_fail("密碼長度 %d 不對" % lvl.seq_order.size())
	for k in range(1, lvl.seq_order.size()):
		if lvl.seq_order[k] == lvl.seq_order[k - 1]:
			_fail("密碼連續兩次同一塊板")
	# 重木箱
	var heavy_i := -1
	for i in range(lvl.crates.size()):
		if lvl.crates[i]["heavy"]:
			heavy_i = i
	if heavy_i < 0 or int(lvl.crates[heavy_i]["zone"]) != 0:
		_fail("第一座島沒有重木箱")
	# 壓板門：木箱、壓板在門外；門開關、拉桿在門內，而且隔著門摸不到
	if not lvl.door.is_empty():
		var dz := int(lvl.door["zone"])
		var dy := float(lvl.door["y"])
		for c in lvl.crates:
			if int(c["zone"]) == dz and (Vector2(c["pos"]).y < dy + 40.0 or Vector2(c["target"]).y < dy + 40.0):
				_fail("木箱在壓板門裡面")
		if Vector2(lvl.door["plate"]).y < dy + 60.0:
			_fail("黃色壓板不在門外")
		for s in lvl.switches:
			if int(s["zone"]) == dz:
				var sy: float = Vector2(s["pos"]).y
				var inside: bool = s["lever"] or s["purpose"] == "door"
				if inside and dy - sy + 22.0 < lvl.INTERACT_DIST + 4.0:
					_fail("%s 隔著門就摸得到（%.0f）" % ["門開關" if s["purpose"] == "door" else "拉桿", dy - sy])
				if not inside and sy < dy:
					_fail("一般開關在門裡面")

	# 1c. 提示預設隱藏：上方只顯示島、密碼、碎片；按「提示」才看到要做什麼
	var hidden_txt: String = lvl._build_objective_text()
	if hidden_txt.find("推") >= 0 or hidden_txt.find("拉桿") >= 0 or hidden_txt.find("壓板") >= 0:
		_fail("提示沒有隱藏：%s" % hidden_txt)
	lvl._on_hint()
	var full_txt: String = lvl._build_objective_text()
	if full_txt == hidden_txt or full_txt.find("推") < 0:
		_fail("按提示後沒有顯示要做什麼：%s" % full_txt)
	lvl.hint_t = 0.0
	if lvl.banner_panel:
		lvl.banner_panel.visible = false

	# 2. 一座一座島：實際操作新機關
	for z in range(fz):
		var zc: Vector2 = lvl.zone_centers[z]
		# 2a. 重木箱
		if z == 0 and heavy_i >= 0:
			used.append("重木箱")
			var c: Dictionary = lvl.crates[heavy_i]
			var st: Vector2 = c["pos"]
			# 先試拉：一個人拉不動，牽手一起拉才拉得動
			var dirc: Vector2 = (Vector2(lvl.zone_centers[0]) - st).normalized()
			lvl.holding_hands = false
			lvl.char_pos[0] = st + dirc * 100.0
			lvl.char_pos[1] = st + dirc * 100.0 + Vector2(dirc.y, -dirc.x) * 150.0
			lvl.active_char = 0
			var sw_near := false
			for s in lvl.switches:
				if Vector2(lvl.char_pos[0]).distance_to(s["pos"]) <= lvl.INTERACT_DIST:
					sw_near = true
			if not sw_near:
				used.append("拉重木箱")
				lvl._on_interact()
				if lvl.grab[0] != heavy_i:
					_fail("抓不住重木箱")
				_walk_to(lvl, 0, st + dirc * 250.0, 40)
				if Vector2(c["pos"]).distance_to(st) > 3.0:
					_fail("重木箱一個人就拉動了")
				lvl.char_pos[0] = st + dirc * 100.0
				lvl.char_pos[1] = st + dirc * 170.0
				lvl.holding_hands = true
				_step(lvl, 2)
				_walk_to(lvl, 0, st + dirc * 300.0, 120)
				if Vector2(c["pos"]).distance_to(st) < 60.0 and not c["locked"]:
					_fail("牽手一起拉，重木箱還是不動（%.0f）" % Vector2(c["pos"]).distance_to(st))
				if lvl.grab[0] >= 0:
					lvl._on_interact()
				lvl.holding_hands = false
				c["pos"] = st
				c["locked"] = false
				lvl.heavy_pull_on.clear()
			var dir: Vector2 = (Vector2(c["target"]) - st).normalized()
			lvl.holding_hands = false
			lvl.char_pos[1] = st - dir * 260.0 + Vector2(dir.y, -dir.x) * 120.0
			lvl.char_pos[0] = st - dir * 90.0
			_walk_to(lvl, 0, Vector2(c["target"]) + dir * 60.0, 60)
			if Vector2(c["pos"]).distance_to(st) > 3.0:
				_fail("重木箱一個人就推動了")
			if lvl.char_pos[0].distance_to(c["pos"]) < 69.0:
				_fail("角色穿過重木箱")
			lvl.char_pos[1] = st - dir * 190.0
			lvl.holding_hands = true
			_walk_to(lvl, 0, Vector2(c["target"]) + dir * 60.0, 400)
			if not c["locked"]:
				_fail("兩人牽手推不動重木箱（%s → %s）" % [c["pos"], c["target"]])
			lvl.holding_hands = false
		# 2b. 壓板門
		if not lvl.door.is_empty() and int(lvl.door["zone"]) == z:
			used.append("壓板門")
			var dy := float(lvl.door["y"])
			var cx := GameData.ISLAND_CENTER.x
			lvl.holding_hands = false
			lvl.char_pos[1] = Vector2(lvl.door["plate"]) + Vector2(0, 200)
			lvl.char_pos[0] = Vector2(cx, dy + 70.0)
			_walk_to(lvl, 0, Vector2(cx, dy - 90.0), 90)
			if lvl.char_pos[0].y < dy:
				_fail("門關著也走過去了")
			lvl.char_pos[1] = lvl.door["plate"]
			_step(lvl, 2)
			_walk_to(lvl, 0, Vector2(cx, dy - 90.0), 120)
			if lvl.char_pos[0].y > dy:
				_fail("踩住壓板後還是過不去")
			var si := int(lvl.door["switch_id"])
			lvl.char_pos[0] = Vector2(lvl.switches[si]["pos"]) + Vector2(0, 50)
			lvl._on_interact()
			lvl.char_pos[1] = Vector2(lvl.door["plate"]) + Vector2(0, 200)
			_step(lvl, 2)
			if not lvl._door_open():
				_fail("拉了門開關、離開壓板後門又關了")
		# 2c. 同步拉桿
		var sync_ids: Array = []
		for i in range(lvl.switches.size()):
			if int(lvl.switches[i]["zone"]) == z and int(lvl.switches[i]["sync"]) > 0:
				sync_ids.append(i)
		if sync_ids.size() > 0:
			used.append("同步拉桿")
			if sync_ids.size() != 2:
				_fail("同步拉桿不是兩支")
			else:
				var a: Vector2 = lvl.switches[sync_ids[0]]["pos"]
				var b: Vector2 = lvl.switches[sync_ids[1]]["pos"]
				if a.distance_to(b) < 300.0:
					_fail("同步拉桿太近，一個人就拉得到")
				lvl.holding_hands = false
				lvl.char_pos[0] = a + Vector2(0, 50)
				lvl.char_pos[1] = b + Vector2(0, 50)
				lvl.active_char = 0
				lvl._on_interact()
				_step(lvl, int((lvl.SYNC_WINDOW_SOLO + 0.6) / DT))
				if lvl.switches[sync_ids[0]]["active"]:
					_fail("只拉一支，時間到沒有彈回去")
				lvl.active_char = 0
				lvl._on_interact()
				_step(lvl, 20)
				lvl.active_char = 1
				lvl._on_interact()
				_step(lvl, int((lvl.SYNC_WINDOW_SOLO + 0.6) / DT))
				if not (lvl.switches[sync_ids[0]]["active"] and lvl.switches[sync_ids[1]]["active"]):
					_fail("兩支一起拉了卻沒有成功")
		# 2d. 滾木頭
		for li in range(lvl.logs.size()):
			if int(lvl.logs[li]["zone"]) != z:
				continue
			used.append("滾木頭")
			var lg: Dictionary = lvl.logs[li]
			lvl.holding_hands = false
			# 找一個木頭在島中間附近的時間點
			for q in range(400):
				if absf(lvl._log_x(li, 0) - GameData.ISLAND_CENTER.x) < 200.0:
					break
				lvl.play_time += 0.05
			lvl.char_pos[0] = Vector2(lvl._log_x(li, 0), float(lg["y"]))
			lvl._update_puzzles(DT)
			if lvl.char_pos[0].distance_to(lvl._zone_entrance(z, 0)) > 1.0:
				_fail("被滾木頭撞到沒有回到入口")
			if lvl._zone_at(lvl._zone_entrance(z, 0)) != z:
				_fail("入口不在島上")
			# 中間要有夠長的空隙可以過
			var keep_t: float = lvl.play_time
			var best_gap := 0.0
			var gap := 0.0
			var t := 0.0
			while t < 12.0:
				lvl.play_time = keep_t + t
				var free := true
				for k in range(int(lg["count"])):
					if absf(lvl._log_x(li, k) - GameData.ISLAND_CENTER.x) < 110.0:
						free = false
				gap = gap + 0.05 if free else 0.0
				best_gap = maxf(best_gap, gap)
				t += 0.05
			lvl.play_time = keep_t
			if best_gap < 1.0:
				_fail("滾木頭空隙太短（%.1f 秒）" % best_gap)
		# 2e. 搗蛋小動物
		_check_hazards(lvl, z, used)

		# 完成這座島其他機關，牽手走彩虹橋
		for c in lvl.crates:
			if int(c["zone"]) == z:
				c["pos"] = c["target"]
				c["locked"] = true
		for s in lvl.switches:
			if int(s["zone"]) == z:
				s["active"] = true
		lvl._recompute_mechanisms()
		if not lvl.sky_bridges[z]["open"]:
			_fail("第 %d 座島完成後彩虹橋沒出現" % [z + 1])
			return
		_step(lvl, 60)
		var head := Vector2(720.0, zc.y - GameData.ISLAND_RY + 80.0)
		lvl.char_pos[0] = head
		lvl.char_pos[1] = head + Vector2(40, 30)
		lvl.holding_hands = true
		var top := Vector2(720.0, lvl.zone_centers[z + 1].y + GameData.ISLAND_RY - 230.0)
		_walk_to(lvl, 0, top, 1500)
		_step(lvl, 30)
		if lvl._zone_at(lvl.char_pos[0]) != z + 1 or lvl._zone_at(lvl.char_pos[1]) != z + 1:
			_fail("牽手後沒走到第 %d 座島" % [z + 2])
			return
		lvl.holding_hands = false

	# 3. 最後一座島
	if lvl.code_show_t <= 0.0:
		_fail("到最後一座島時沒有顯示密碼")
	_check_hazards(lvl, fz, used)
	# 3a. 長密碼：先踩錯一次，再照順序踩
	used.append("長密碼")
	var neutral: Vector2 = Vector2(lvl.layout["cage_pos"]) + Vector2(0, 110)
	lvl.holding_hands = false
	lvl.char_pos[1] = neutral + Vector2(140, 0)
	var order: Array = lvl.seq_order
	var wrong: int = (int(order[0]) + 1) % int(lvl.seq_pads.size())
	lvl.char_pos[0] = neutral
	_step(lvl, 3)
	lvl.code_show_t = 0.0
	lvl.char_pos[0] = lvl.seq_pads[wrong]["pos"]
	_step(lvl, 2)
	if lvl.seq_progress != 0 or lvl.code_show_t <= 0.0:
		_fail("踩錯密碼沒有重來／沒有再顯示密碼")
	lvl.char_pos[0] = neutral
	_step(lvl, 30)
	for k in range(order.size()):
		lvl.char_pos[0] = lvl.seq_pads[int(order[k])]["pos"]
		_step(lvl, 15)
		lvl.char_pos[0] = neutral
		_step(lvl, 3)
	if lvl.seq_progress != order.size():
		_fail("照順序踩完密碼沒有成功（%d/%d）" % [lvl.seq_progress, order.size()])
	# 3b. 燈塔反射鏡
	if bool(feat["mirrors"]):
		used.append("反射鏡")
		if lvl.mirror_done:
			_fail("鏡子一開始就對好了")
		for i in range(3):
			lvl.char_pos[0] = lvl._mirror_point(i + 1) + Vector2(0, 60)
			var tries := 0
			while int(lvl.mirror["rot"][i]) != int(lvl.mirror["correct"][i]) and tries < 4:
				lvl._on_interact()
				tries += 1
			if lvl._mirror_reach() < i + 1:
				_fail("轉第 %d 面鏡子後光沒有前進" % [i + 1])
		if not lvl.mirror_done:
			_fail("三面鏡子都對好，星柱沒亮")

	# 3c. 其他條件，雙踏板過關
	for c in lvl.crates:
		c["pos"] = c["target"]
		c["locked"] = true
	for s in lvl.switches:
		s["active"] = true
	for b in lvl.beacons:
		b["lit"] = true
	lvl._recompute_mechanisms()
	if not lvl.gate_open:
		_fail("木柵沒打開")
	if not lvl._all_prereqs_met():
		_fail("全部完成但條件不成立")
	lvl.char_pos[0] = lvl.layout["pink_plate_pos"]
	lvl.char_pos[1] = lvl.layout["blue_plate_pos"]
	_step(lvl, 3)
	if lvl.state != "cleared":
		_fail("站上雙踏板沒過關（state=%s）" % lvl.state)
	elif SaveManager.get_challenge_best(lid) <= 0:
		_fail("挑戰版過關沒有存檔")
	print("CHTEST ok %s：%s" % [tag, "、".join(used)])
	await get_tree().create_timer(0.05).timeout

func _check_hazards(lvl, z: int, used: Array[String]) -> void:
	for i in range(lvl.hazards.size()):
		var hz: Dictionary = lvl.hazards[i]
		if int(hz["zone"]) != z:
			continue
		used.append("搗蛋" + ("螃蟹" if hz["kind"] == "crab" else "蜜蜂"))
		var hp: Vector2 = lvl._hazard_pos(i)
		if lvl._zone_at(hp) != z:
			_fail("搗蛋小動物跑到島外")
		lvl.holding_hands = false
		lvl.char_stun[0] = 0.0
		lvl.char_pos[0] = hp + Vector2(10, 0)
		var before: Vector2 = lvl.char_pos[0]
		lvl._update_puzzles(DT)
		if lvl.char_stun[0] <= 0.0:
			_fail("碰到搗蛋小動物沒有被推開")
		_step(lvl, 20)
		if lvl.char_pos[0].distance_to(before) < 60.0:
			_fail("被推開的距離太短")
		lvl.char_stun[0] = 0.0
		lvl.char_knock[0] = Vector2.ZERO
