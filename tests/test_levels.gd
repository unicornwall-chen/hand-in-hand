extends Node
# 自動測試（發佈前執行）：20 關 × 3 組配置，用真正的關卡程式從頭玩到過關
# 檢查：物件位置、彩虹橋開啟、牽手規則、碎片撿得到、最後雙踏板過關

const DT := 1.0 / 30.0
var fails: Array[String] = []

func _fail(msg: String) -> void:
	fails.append(msg)
	print("LEVELTEST FAIL ", msg)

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
			return

func _ready() -> void:
	var main: Node = load("res://scenes/Main.tscn").instantiate()
	get_tree().root.add_child.call_deferred(main)
	await get_tree().process_frame
	await get_tree().process_frame
	var total := 0
	for lid in range(1, 21):
		for sd in [101, 20202, 3030303]:
			total += 1
			await _test_level(main, lid, sd)
	print("LEVELTEST 測了 %d 組，失敗 %d 項" % [total, fails.size()])
	print("LEVELTEST PASS" if fails.is_empty() else "LEVELTEST FAIL 總結")
	get_tree().quit(0 if fails.is_empty() else 1)

func _test_level(main: Node, lid: int, sd: int) -> void:
	main.start_level(lid, sd)
	await get_tree().process_frame
	var lvl = main.active_level
	var tag := "關卡 %d（seed %d）" % [lid, sd]
	lvl.intro_overview_timer = 0.0
	lvl.overview_mode = false
	var zones: int = lvl.zones
	var fz := zones - 1
	if zones != GameData.zone_count(lid):
		_fail("%s 島數錯誤 %d" % [tag, zones])

	# 1. 位置：每個物件都在自己的島上，彼此不重疊
	var pts: Array = []  # [名稱, 位置, 半徑]
	for c in lvl.crates:
		pts.append(["木箱起點", c["pos"], 40.0])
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
	for pt in pts:
		if lvl._zone_at(pt[1]) < 0:
			_fail("%s %s 不在島上 %s" % [tag, pt[0], pt[1]])
	for i in range(pts.size()):
		for j in range(i + 1, pts.size()):
			if pts[i][0] == "木箱起點" and pts[j][0] == "木箱目標":
				continue
			var d: float = Vector2(pts[i][1]).distance_to(pts[j][1])
			if d < float(pts[i][2]) + float(pts[j][2]):
				_fail("%s %s 和 %s 太近（%.0f）" % [tag, pts[i][0], pts[j][0], d])
	for sh in lvl.shards:
		if lvl._zone_at(sh["pos"]) < 0 and lvl._bridge_at(sh["pos"]) < 0:
			_fail("%s 碎片 %d 不在可走的地方" % [tag, sh["id"]])

	# 1b. 拉木箱：抓住後往後走，木箱跟著動；放開後不動
	for ci in range(lvl.crates.size()):
		var c: Dictionary = lvl.crates[ci]
		if int(c["zone"]) != 0:
			continue
		var st: Vector2 = c["pos"]
		var dirc: Vector2 = (Vector2(lvl.zone_centers[0]) - st).normalized()
		var hp: Vector2 = st + dirc * 95.0
		var near_sw := false
		for s in lvl.switches:
			if hp.distance_to(s["pos"]) <= lvl.INTERACT_DIST:
				near_sw = true
		if near_sw:
			break
		lvl.holding_hands = false
		lvl.char_pos[0] = hp
		lvl.char_pos[1] = hp + Vector2(0, 400)
		lvl.active_char = 0
		lvl._on_interact()
		if lvl.grab[0] != ci:
			_fail("%s 按互動機關沒有抓住木箱" % tag)
			break
		_walk_to(lvl, 0, st + dirc * 240.0, 60)
		var moved: float = Vector2(c["pos"]).distance_to(st)
		if moved < 80.0 and not c["locked"]:
			_fail("%s 拉木箱沒有跟著走（%.0f）" % [tag, moved])
		lvl._on_interact()
		var keep: Vector2 = c["pos"]
		_walk_to(lvl, 0, Vector2(lvl.char_pos[0]) + dirc * 60.0, 20)
		if lvl.grab[0] != -1 or (Vector2(c["pos"]).distance_to(keep) > 1.0 and not c["locked"]):
			_fail("%s 放開木箱後還在跟著走" % tag)
		c["pos"] = st
		c["locked"] = false
		lvl._recompute_mechanisms()
		break

	# 2. 一開始彩虹橋都還沒出現
	for sb in lvl.sky_bridges:
		if sb["open"]:
			_fail("%s 彩虹橋一開始就出現" % tag)

	# 3. 一座一座島解開，然後真的走過彩虹橋
	for z in range(fz):
		# 完成這座島的所有機關
		for c in lvl.crates:
			if int(c["zone"]) == z:
				c["pos"] = c["target"]
				c["locked"] = true
		for s in lvl.switches:
			if int(s["zone"]) == z:
				s["active"] = true
		lvl._recompute_mechanisms()
		if z == 0 and not lvl.bridge_open:
			_fail("%s 第一座島的中央橋沒放下" % tag)
		if not lvl.sky_bridges[z]["open"]:
			_fail("%s 第 %d 座島完成後彩虹橋沒出現" % [tag, z + 1])
			return
		_step(lvl, 60)  # 等彩虹橋長出來
		# 兩人走到橋頭
		var zc: Vector2 = lvl.zone_centers[z]
		var head := Vector2(720.0, zc.y - GameData.ISLAND_RY + 80.0)
		lvl.holding_hands = false
		_walk_to(lvl, 1, head + Vector2(40, 30), 600)
		_walk_to(lvl, 0, head, 600)
		var top := Vector2(720.0, lvl.zone_centers[z + 1].y + GameData.ISLAND_RY - 230.0)
		# 沒牽手：上不了橋
		_walk_to(lvl, 0, top, 200)
		if lvl._zone_at(lvl.char_pos[0]) < 0:
			_fail("%s 沒牽手也走上了彩虹橋" % tag)
		# 牽手：兩人一起走到上面的島
		lvl.holding_hands = true
		_walk_to(lvl, 0, top, 1500)
		_step(lvl, 60)
		if lvl._zone_at(lvl.char_pos[0]) != z + 1 or lvl._zone_at(lvl.char_pos[1]) != z + 1:
			_fail("%s 牽手後沒走到第 %d 座島（%s / %s）" % [tag, z + 2, lvl.char_pos[0], lvl.char_pos[1]])
			return
		lvl.holding_hands = false

	# 4. 碎片都撿得到（把角色放到碎片上）
	for c in lvl.crates:
		c["pos"] = c["target"]
	for i in range(lvl.shards.size()):
		var sh: Dictionary = lvl.shards[i]
		if sh["got"]:
			continue  # 走過去時已經撿到（例如彩虹橋中間那顆）
		if not lvl._shard_visible(sh):
			_fail("%s 碎片 %d 該出現時沒出現" % [tag, i])
			continue
		var keep: Vector2 = lvl.char_pos[1]
		lvl.char_pos[1] = sh["pos"]
		lvl._update_puzzles(DT)
		lvl.char_pos[1] = keep
		if not sh["got"]:
			_fail("%s 碎片 %d 撿不起來" % [tag, i])

	# 5. 最後一座島：完成木柵條件，兩人站上雙踏板 → 過關
	for c in lvl.crates:
		c["locked"] = true
	for s in lvl.switches:
		s["active"] = true
	for b in lvl.beacons:
		b["lit"] = true
	lvl.seq_progress = lvl.seq_order.size()
	lvl._recompute_mechanisms()
	if not lvl.gate_open:
		_fail("%s 木柵沒打開" % tag)
	if not lvl._all_prereqs_met():
		_fail("%s 全部完成但條件不成立" % tag)
	lvl.char_pos[0] = lvl.layout["pink_plate_pos"]
	lvl.char_pos[1] = lvl.layout["blue_plate_pos"]
	_step(lvl, 3)
	if lvl.state != "cleared":
		_fail("%s 站上雙踏板沒過關（state=%s）" % [tag, lvl.state])
	var stars := GameData.stars_for(lid, int(lvl.play_time))
	print("LEVELTEST ok %s：%d 座島，用時 %.0f 秒 ★%d，碎片 %d/3" % [tag, zones, lvl.play_time, stars, lvl._shards_got()])
	await get_tree().create_timer(0.05).timeout
