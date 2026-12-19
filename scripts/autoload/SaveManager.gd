extends Node

# 3 組存檔槽 + 雙手機存檔比對合併 + v2 設定（點地移動 / 虛擬搖桿切換）
const SAVE_PATH := "user://hand_in_hand_3d_v2_save.json"

var active_slot: int = 0
var slots: Array[Dictionary] = []
var settings: Dictionary = {
	"control_mode": "tap", # "tap" | "joystick"
	"bgm_volume": 0.75,
	"sfx_volume": 0.85,
	"high_contrast": false,
	"hints": "hidden", # "hidden"：按「提示」才看得到；"always"：一直顯示
}

func _ready() -> void:
	_init_default_slots()
	load_all()

func _make_empty_slot(idx: int) -> Dictionary:
	return {
		"slot_index": idx,
		"name": "冒險存檔 %d" % (idx + 1),
		"unlocked_level": 1,
		"cleared_levels": [],
		"rescued_animals": [],
		"best_times": {},
		"level_shards": {},  # P22：每關找到的星光碎片最高紀錄（0～3）
		"star_shards": 0,
		"challenge_best": {},  # 挑戰版：每關最佳秒數（有紀錄＝挑戰版過關）
		"challenge_shards": {},
		"updated_at": "",
	}

func _init_default_slots() -> void:
	slots.clear()
	for i in range(3):
		slots.append(_make_empty_slot(i))

func _normalize_slot(raw: Dictionary, idx: int) -> Dictionary:
	var s := _make_empty_slot(idx)
	s.name = str(raw.get("name", s.name))
	s.unlocked_level = clampi(int(raw.get("unlocked_level", 1)), 1, 20)
	s.cleared_levels = []
	for x in raw.get("cleared_levels", []):
		var iv := int(x)
		if iv >= 1 and iv <= 20 and not s.cleared_levels.has(iv):
			s.cleared_levels.append(iv)
	s.cleared_levels.sort()
	s.rescued_animals = []
	for x in raw.get("rescued_animals", []):
		var iv := int(x)
		if iv >= 1 and iv <= 20 and not s.rescued_animals.has(iv):
			s.rescued_animals.append(iv)
	s.rescued_animals.sort()
	var bt = raw.get("best_times", {})
	if bt is Dictionary:
		s.best_times = bt.duplicate(true)
	var ls = raw.get("level_shards", {})
	if ls is Dictionary:
		s.level_shards = ls.duplicate(true)
	s.star_shards = s.rescued_animals.size()
	var cb = raw.get("challenge_best", {})
	if cb is Dictionary:
		s.challenge_best = cb.duplicate(true)
	var cs = raw.get("challenge_shards", {})
	if cs is Dictionary:
		s.challenge_shards = cs.duplicate(true)
	s.updated_at = str(raw.get("updated_at", ""))
	return s

func _load_text() -> String:
	if FileAccess.file_exists(SAVE_PATH):
		var f := FileAccess.open(SAVE_PATH, FileAccess.READ)
		if f != null:
			var txt := f.get_as_text()
			f.close()
			if not txt.is_empty():
				return txt
	# P18：網頁版若檔案系統沒保留（例如 iPhone Safari 嵌入框），改讀 localStorage 備份
	if OS.has_feature("web"):
		var res = JavaScriptBridge.eval("window.HIHANet ? window.HIHANet.loadLocal('save') : ''")
		if res is String:
			return res
	return ""

func load_all() -> void:
	var txt := _load_text()
	if txt.is_empty():
		return
	var parsed = JSON.parse_string(txt)
	if not (parsed is Dictionary):
		return
	active_slot = clampi(int(parsed.get("active_slot", 0)), 0, 2)
	var raw_slots = parsed.get("slots", [])
	if raw_slots is Array and raw_slots.size() == 3:
		for i in range(3):
			if raw_slots[i] is Dictionary:
				slots[i] = _normalize_slot(raw_slots[i], i)
	var raw_set = parsed.get("settings", {})
	if raw_set is Dictionary:
		for k in settings.keys():
			if raw_set.has(k):
				settings[k] = raw_set[k]

func save_all() -> void:
	var data := {
		"version": 2,
		"active_slot": active_slot,
		"slots": slots,
		"settings": settings,
	}
	var f := FileAccess.open(SAVE_PATH, FileAccess.WRITE)
	if f != null:
		f.store_string(JSON.stringify(data, "\t"))
		f.close()
	# P18：同時備份到 localStorage
	if OS.has_feature("web"):
		var js_literal:= JSON.stringify(JSON.stringify(data))
		JavaScriptBridge.eval("if(window.HIHANet) window.HIHANet.saveLocal('save', %s);" % js_literal)

func get_current_slot() -> Dictionary:
	return slots[clampi(active_slot, 0, 2)]

func select_slot(idx: int) -> void:
	active_slot = clampi(idx, 0, 2)
	save_all()

func reset_slot(idx: int) -> void:
	idx = clampi(idx, 0, 2)
	slots[idx] = _make_empty_slot(idx)
	save_all()

func record_level_clear(level_id: int, time_used_sec: float) -> void:
	var s := get_current_slot()
	if not s.cleared_levels.has(level_id):
		s.cleared_levels.append(level_id)
		s.cleared_levels.sort()
	if not s.rescued_animals.has(level_id):
		s.rescued_animals.append(level_id)
		s.rescued_animals.sort()
	s.unlocked_level = maxi(int(s.unlocked_level), mini(level_id + 1, 20))
	s.star_shards = s.rescued_animals.size()
	var key := str(level_id)
	var used_i := maxi(1, int(round(time_used_sec)))
	if not s.best_times.has(key) or used_i < int(s.best_times[key]):
		s.best_times[key] = used_i
	s.updated_at = Time.get_datetime_string_from_system()
	save_all()

# 挑戰版過關：只記最佳時間與碎片（一般版要先過關才會出現挑戰版）
func record_challenge_clear(level_id: int, time_used_sec: float, shards: int) -> void:
	var s := get_current_slot()
	var key := str(level_id)
	var used_i := maxi(1, int(round(time_used_sec)))
	if not s.challenge_best.has(key) or used_i < int(s.challenge_best[key]):
		s.challenge_best[key] = used_i
	if int(s.challenge_shards.get(key, 0)) < shards:
		s.challenge_shards[key] = clampi(shards, 0, 3)
	s.updated_at = Time.get_datetime_string_from_system()
	save_all()

func get_challenge_best(level_id: int) -> int:
	return int(get_current_slot().get("challenge_best", {}).get(str(level_id), -1))

func get_challenge_shards(level_id: int) -> int:
	return int(get_current_slot().get("challenge_shards", {}).get(str(level_id), 0))

# P22：記錄這一關找到幾顆碎片（只保留最高）
func record_level_shards(level_id: int, count: int) -> void:
	var s := get_current_slot()
	var key := str(level_id)
	if int(s.level_shards.get(key, 0)) < count:
		s.level_shards[key] = clampi(count, 0, 3)
		save_all()

func get_level_shards(level_id: int) -> int:
	return int(get_current_slot().get("level_shards", {}).get(str(level_id), 0))

func get_total_level_shards() -> int:
	var n := 0
	for v in get_current_slot().get("level_shards", {}).values():
		n += int(v)
	return n

func get_all_rescued_across_slots() -> Array:
	var out: Array = []
	for s in slots:
		for aid in s.rescued_animals:
			var id_int := int(aid)
			if not out.has(id_int):
				out.append(id_int)
	out.sort()
	return out

static func _array_union(a: Array, b: Array) -> Array:
	var out: Array = []
	for x in a:
		var ix := int(x)
		if not out.has(ix): out.append(ix)
	for y in b:
		var iy := int(y)
		if not out.has(iy): out.append(iy)
	out.sort()
	return out

func compare_and_merge(local_s: Dictionary, remote_s: Dictionary) -> Dictionary:
	var merged := _make_empty_slot(int(local_s.get("slot_index", active_slot)))
	merged.name = str(local_s.get("name", merged.name))
	merged.unlocked_level = maxi(int(local_s.get("unlocked_level", 1)), int(remote_s.get("unlocked_level", 1)))
	merged.cleared_levels = _array_union(local_s.get("cleared_levels", []), remote_s.get("cleared_levels", []))
	merged.rescued_animals = _array_union(local_s.get("rescued_animals", []), remote_s.get("rescued_animals", []))
	merged.star_shards = merged.rescued_animals.size()
	var lbt: Dictionary = local_s.get("best_times", {})
	var rbt: Dictionary = remote_s.get("best_times", {})
	var mbt: Dictionary = lbt.duplicate(true)
	for k in rbt.keys():
		if not mbt.has(k) or int(rbt[k]) < int(mbt[k]):
			mbt[k] = int(rbt[k])
	merged.best_times = mbt
	var lls: Dictionary = local_s.get("level_shards", {})
	var rls: Dictionary = remote_s.get("level_shards", {})
	var mls: Dictionary = lls.duplicate(true)
	for k in rls.keys():
		if int(rls[k]) > int(mls.get(k, 0)):
			mls[k] = int(rls[k])
	merged.level_shards = mls
	for key in ["challenge_best", "challenge_shards"]:
		var lo: Dictionary = local_s.get(key, {})
		var ro: Dictionary = remote_s.get(key, {})
		var mo: Dictionary = lo.duplicate(true)
		for k in ro.keys():
			if key == "challenge_best":
				if not mo.has(k) or int(ro[k]) < int(mo[k]):
					mo[k] = int(ro[k])
			elif int(ro[k]) > int(mo.get(k, 0)):
				mo[k] = int(ro[k])
		merged[key] = mo
	merged.updated_at = Time.get_datetime_string_from_system()
	return merged

func is_slot_different(a: Dictionary, b: Dictionary) -> bool:
	return int(a.get("unlocked_level", 1)) != int(b.get("unlocked_level", 1)) or \
		a.get("rescued_animals", []).size() != b.get("rescued_animals", []).size() or \
		a.get("cleared_levels", []).size() != b.get("cleared_levels", []).size()

func apply_merged_slot(slot_idx: int, merged: Dictionary) -> void:
	active_slot = clampi(slot_idx, 0, 2)
	slots[active_slot] = _normalize_slot(merged, active_slot)
	save_all()
