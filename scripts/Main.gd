extends Node

const LevelControllerScript := preload("res://scripts/game/LevelController25D.gd")
const TitleDioramaScript := preload("res://scripts/ui/TitleDiorama25D.gd")
const QrCodeGenScript := preload("res://scripts/ui/QrCodeGen.gd")

var world_container: Node2D
var ui_layer: CanvasLayer
var ui_root: Control
var settings_overlay: Control

var active_level: Node2D = null
var current_chapter_tab: int = 1
var coop_status_lbl: Label = null
var lobby_qr_rect: TextureRect = null
var lobby_code_lbl: Label = null
var lobby_join_input: LineEdit = null
var lobby_ready_btn: Button = null
var lobby_role_lbl: Label = null
var toast_layer: CanvasLayer
var toast_lbl: Label = null
var _toast_tween: Tween = null
var _last_start_level: int = -1
var _last_start_ms: int = -100000

func _ready() -> void:
	world_container = Node2D.new()
	world_container.name = "WorldContainer"
	add_child(world_container)

	ui_layer = CanvasLayer.new()
	ui_layer.layer = 5
	add_child(ui_layer)

	ui_root = Control.new()
	ui_root.set_anchors_preset(Control.PRESET_FULL_RECT)
	# P19：空白的全螢幕介面層不能攔截點擊，否則關卡裡點地移動、搖桿都收不到
	ui_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	ui_layer.add_child(ui_root)

	settings_overlay = Control.new()
	settings_overlay.set_anchors_preset(Control.PRESET_FULL_RECT)
	settings_overlay.visible = false
	var s_layer := CanvasLayer.new()
	s_layer.layer = 20
	add_child(s_layer)
	s_layer.add_child(settings_overlay)

	NetworkManager.room_ready.connect(_on_room_ready)
	NetworkManager.peer_connected.connect(_on_peer_connected)
	NetworkManager.net_error.connect(_on_net_error)
	NetworkManager.qr_scanned.connect(_on_qr_scanned)
	NetworkManager.message_received.connect(_on_global_net_msg)
	NetworkManager.peer_disconnected.connect(_on_peer_disconnected)
	NetworkManager.roles_changed.connect(_update_lobby_roles)

	toast_layer = CanvasLayer.new()
	toast_layer.layer = 30
	add_child(toast_layer)

	# Check automated preview screenshot mode (for visual check under Xvfb)
	var args := OS.get_cmdline_user_args()
	if args.has("--preview-shots"):
		_run_preview_capture()
		return

	# Auto-open lobby if ?room=XXXX is in URL
	var url_room := NetworkManager.get_initial_room_from_url()
	if url_room.length() == 4:
		show_lobby_screen(url_room)
	else:
		show_title_screen()

func _clear_world() -> void:
	for c in world_container.get_children():
		c.queue_free()
	active_level = null

func _clear_ui() -> void:
	for c in ui_root.get_children():
		c.queue_free()
	coop_status_lbl = null
	lobby_qr_rect = null
	lobby_code_lbl = null
	lobby_join_input = null
	lobby_ready_btn = null
	lobby_role_lbl = null

func _show_toast(text: String, seconds: float = 3.0) -> void:
	if toast_lbl == null:
		var pc:= PanelContainer.new()
		pc.set_anchors_preset(Control.PRESET_CENTER_TOP)
		pc.position = Vector2(-300, 150)
		pc.custom_minimum_size = Vector2(600, 0)
		pc.mouse_filter = Control.MOUSE_FILTER_IGNORE
		pc.add_theme_stylebox_override("panel", UiTheme.box(Color(0.2, 0.16, 0.12, 0.88), Color(1.0, 0.86, 0.5), 22, 18, 12, 2))
		toast_layer.add_child(pc)
		toast_lbl = UiTheme.make_label("", 20, true, Color(1.0, 0.97, 0.88), HORIZONTAL_ALIGNMENT_CENTER)
		pc.add_child(toast_lbl)
	var panel: Control = toast_lbl.get_parent()
	toast_lbl.text = text
	panel.visible = true
	panel.modulate.a = 1.0
	if _toast_tween != null and _toast_tween.is_valid():
		_toast_tween.kill()
	_toast_tween = create_tween()
	_toast_tween.tween_interval(seconds)
	_toast_tween.tween_property(panel, "modulate:a", 0.0, 0.4)
	_toast_tween.tween_callback(func(): panel.visible = false)

# P6／P7：連線時一律由房主決定題目，加入方只送請求，避免雙方題目不同
func _request_start(level_id: int, level_seed: int, challenge: bool = false) -> void:
	current_chapter_tab = int(GameData.get_level(level_id)["chapter"])
	if NetworkManager.is_connected_peer and not NetworkManager.is_host:
		NetworkManager.send_msg("request_start", {"level_id": level_id, "seed": level_seed, "ch": challenge })
		_show_toast("已通知房主，即將一起出發…", 2.0)
		return
	if NetworkManager.is_connected_peer:
		NetworkManager.send_msg("start_level", {"level_id": level_id, "seed": level_seed, "ch": challenge })
	start_level(level_id, level_seed, challenge)

# ==============================================================================
# 1. Title Screen (with live 3D rotating miniature floating island!)
# ==============================================================================
func show_title_screen() -> void:
	_clear_world()
	_clear_ui()
	AudioManager.play_bgm("title")

	var diorama: Node2D = TitleDioramaScript.new()
	world_container.add_child(diorama)

	var margin := MarginContainer.new()
	margin.set_anchors_preset(Control.PRESET_FULL_RECT)
	margin.add_theme_constant_override("margin_left", 28)
	margin.add_theme_constant_override("margin_right", 28)
	margin.add_theme_constant_override("margin_top", 44)
	margin.add_theme_constant_override("margin_bottom", 36)
	ui_root.add_child(margin)

	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 14)
	margin.add_child(vb)

	# Title Banner
	var banner := PanelContainer.new()
	banner.add_theme_stylebox_override("panel", UiTheme.box(Color(1.0, 0.96, 0.88, 0.92), Color(0.88, 0.66, 0.36), 34, 24, 18, 4))
	vb.add_child(banner)

	var bvb := VBoxContainer.new()
	bvb.add_theme_constant_override("separation", 6)
	banner.add_child(bvb)
	bvb.add_child(UiTheme.make_label("牽牽手大冒險", 44, true, Color(0.38, 0.20, 0.08), HORIZONTAL_ALIGNMENT_CENTER))
	bvb.add_child(UiTheme.make_label("芯芯與星星的 20 關 2.5D 精美浮島大冒險（v2）", 20, false, Color(0.54, 0.34, 0.18), HORIZONTAL_ALIGNMENT_CENTER))

	var cur_slot := SaveManager.get_current_slot()
	var prog_lbl := UiTheme.make_label(
		"目前存檔：%s  ｜  已過 %d / 20 關  ｜  星燈碎片 %d 顆" % [cur_slot["name"], cur_slot["cleared_levels"].size(), int(cur_slot["star_shards"])],
		18, true, Color(0.46, 0.30, 0.14), HORIZONTAL_ALIGNMENT_CENTER
	)
	bvb.add_child(prog_lbl)

	# Spacer so live 3D island & waving characters shine right in the center!
	var spacer := Control.new()
	spacer.size_flags_vertical = Control.SIZE_EXPAND_FILL
	vb.add_child(spacer)

	# Action buttons at bottom
	var btn_solo := UiTheme.make_button("單人雙角冒險（20 關地圖）", Color(0.98, 0.80, 0.40), Color(0.30, 0.18, 0.08), 26, 74)
	btn_solo.pressed.connect(func():
		AudioManager.play_sfx("btn")
		show_level_select()
	)
	vb.add_child(btn_solo)

	var btn_coop := UiTheme.make_button("雙手機遠端連線（房號 / QR Code）", Color(0.62, 0.86, 0.98), Color(0.16, 0.28, 0.42), 25, 72)
	btn_coop.pressed.connect(func():
		AudioManager.play_sfx("btn")
		show_lobby_screen("")
	)
	vb.add_child(btn_coop)

	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 12)
	vb.add_child(row)

	var btn_slots := UiTheme.make_button("3 組存檔", Color(0.98, 0.92, 0.78), Color(0.36, 0.22, 0.12), 21, 62)
	btn_slots.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	btn_slots.pressed.connect(func(): AudioManager.play_sfx("btn"); show_save_slots())
	row.add_child(btn_slots)

	var btn_book := UiTheme.make_button("小動物圖鑑", Color(0.84, 0.94, 0.76), Color(0.24, 0.36, 0.16), 21, 62)
	btn_book.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	btn_book.pressed.connect(func(): AudioManager.play_sfx("btn"); show_encyclopedia())
	row.add_child(btn_book)

	var btn_set := UiTheme.make_button("設定", Color(0.94, 0.86, 0.98), Color(0.32, 0.20, 0.42), 21, 62)
	btn_set.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	btn_set.pressed.connect(func(): AudioManager.play_sfx("btn"); open_settings())
	row.add_child(btn_set)

# ==============================================================================
# 2. 5-Chapter × 4-Level Select Screen
# ==============================================================================
func show_level_select() -> void:
	_clear_world()
	_clear_ui()
	AudioManager.play_bgm("title")

	var bg := ColorRect.new()
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	bg.color = Color(0.99, 0.95, 0.86)
	ui_root.add_child(bg)

	var margin := MarginContainer.new()
	margin.set_anchors_preset(Control.PRESET_FULL_RECT)
	margin.add_theme_constant_override("margin_left", 20)
	margin.add_theme_constant_override("margin_right", 20)
	margin.add_theme_constant_override("margin_top", 22)
	margin.add_theme_constant_override("margin_bottom", 22)
	ui_root.add_child(margin)

	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 14)
	margin.add_child(vb)

	# Header
	var hdr := HBoxContainer.new()
	hdr.add_theme_constant_override("separation", 10)
	vb.add_child(hdr)
	var btn_back := UiTheme.make_button("← 返回", Color(1.0, 0.92, 0.78), Color(0.36, 0.22, 0.12), 20, 56)
	btn_back.custom_minimum_size.x = 120
	btn_back.pressed.connect(func(): AudioManager.play_sfx("btn"); show_title_screen())
	hdr.add_child(btn_back)

	var htitle := UiTheme.make_label("冒險關卡地圖（5 章 20 關）", 28, true, Color(0.36, 0.20, 0.10), HORIZONTAL_ALIGNMENT_CENTER)
	htitle.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	htitle.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	hdr.add_child(htitle)

	# Chapter Tabs (Ch1..Ch5)
	var tab_row := HBoxContainer.new()
	tab_row.add_theme_constant_override("separation", 8)
	vb.add_child(tab_row)
	for ch in GameData.CHAPTERS:
		var cid: int = int(ch["id"])
		var active := (cid == current_chapter_tab)
		var col: Color = ch["theme_color"] if active else Color(0.94, 0.89, 0.80)
		var tcol: Color = Color.WHITE if active else Color(0.38, 0.24, 0.14)
		var tb := UiTheme.make_button("第%s章" % ch["num"], col, tcol, 20, 56)
		tb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		tb.pressed.connect(func():
			AudioManager.play_sfx("btn")
			current_chapter_tab = cid
			show_level_select()
		)
		tab_row.add_child(tb)

	# Chapter Info Card
	var ch_info := GameData.get_chapter(current_chapter_tab)
	var info_card := PanelContainer.new()
	info_card.add_theme_stylebox_override("panel", UiTheme.box(Color(1.0, 0.98, 0.93), ch_info["theme_color"], 24, 18, 14, 3))
	vb.add_child(info_card)
	var ivb := VBoxContainer.new()
	ivb.add_theme_constant_override("separation", 6)
	info_card.add_child(ivb)
	ivb.add_child(UiTheme.make_label("第%s章：%s  ｜  %d 座浮島" % [ch_info["num"], ch_info["name"], GameData.zone_count(int(GameData.LEVELS[(int(current_chapter_tab) - 1) * 4]["id"]))], 24, true, Color(0.34, 0.20, 0.10)))
	ivb.add_child(UiTheme.make_label(str(ch_info["story"]), 18, false, Color(0.46, 0.30, 0.18)))
	ivb.add_child(UiTheme.make_label("※ 每次進關機關位置都不一樣；時間到不會失敗，越快星星越多！", 16, true, Color(0.74, 0.38, 0.18)))

	# 4 Level Cards for the selected chapter
	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	vb.add_child(scroll)

	var list_vb := VBoxContainer.new()
	list_vb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	list_vb.add_theme_constant_override("separation", 14)
	scroll.add_child(list_vb)

	var slot := SaveManager.get_current_slot()
	var cleared: Array = slot["cleared_levels"]
	var best_times: Dictionary = slot["best_times"]

	for lvl in GameData.LEVELS:
		if int(lvl["chapter"]) != current_chapter_tab:
			continue
		var lid: int = int(lvl["id"])
		var is_cleared := cleared.has(lid)
		var card := PanelContainer.new()
		var bg_c := Color(0.92, 0.98, 0.88) if is_cleared else Color(1.0, 0.98, 0.94)
		card.add_theme_stylebox_override("panel", UiTheme.box(bg_c, Color(0.84, 0.72, 0.54), 24, 18, 14, 3))
		list_vb.add_child(card)

		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 12)
		card.add_child(row)

		var lvb := VBoxContainer.new()
		lvb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		lvb.add_theme_constant_override("separation", 4)
		row.add_child(lvb)

		# P22：顯示最佳星星數與碎片
		var badge := "待救援"
		var bt_str := ""
		if best_times.has(str(lid)):
			var bs := int(best_times[str(lid)])
			var st := GameData.stars_for(lid, bs)
			badge = "★".repeat(st) + "☆".repeat(3 - st)
			bt_str = "  ｜  最佳 %02d:%02d" % [bs / 60, bs % 60]
		elif is_cleared:
			badge = "已通關"
		lvb.add_child(UiTheme.make_label("%s  %s  %s" % [lvl["code"], lvl["name"], badge], 23, true, Color(0.32, 0.18, 0.10)))
		var tg := GameData.star_targets(lid)
		lvb.add_child(UiTheme.make_label("救援：%s  ｜  碎片 %d/3  ｜  三星 %02d:%02d 內%s" % [lvl["animal"], SaveManager.get_level_shards(lid), tg[0] / 60, tg[0] % 60, bt_str], 17, false, Color(0.48, 0.34, 0.22)))
		var hints_on := str(SaveManager.settings.get("hints", "hidden")) == "always"
		if hints_on or is_cleared:
			lvb.add_child(UiTheme.make_label(str(lvl["hint"]), 16, false, Color(0.54, 0.40, 0.28)))

		# 挑戰版：一般版過關後才出現
		if is_cleared:
			var cb := SaveManager.get_challenge_best(lid)
			var ctg := GameData.star_targets(lid, true)
			var cbadge := "未挑戰"
			if cb > 0:
				var cst := GameData.stars_for(lid, cb, true)
				cbadge = "★".repeat(cst) + "☆".repeat(3 - cst) + "  最佳 %02d:%02d" % [cb / 60, cb % 60]
			var cdesc := GameData.challenge_desc(lid)
			if cb <= 0 and not hints_on:
				cdesc = "%d 個新機關等你發現" % cdesc.split("、").size()
			lvb.add_child(UiTheme.make_label("⚡挑戰版：%s  ｜  %s  ｜  三星 %02d:%02d 內" % [cdesc, cbadge, ctg[0] / 60, ctg[0] % 60], 16, true, Color(0.50, 0.22, 0.62)))
		else:
			lvb.add_child(UiTheme.make_label("⚡過關後解鎖挑戰版", 16, true, Color(0.62, 0.52, 0.66)))

		var btn_col := VBoxContainer.new()
		btn_col.add_theme_constant_override("separation", 8)
		btn_col.alignment = BoxContainer.ALIGNMENT_CENTER
		row.add_child(btn_col)
		var btn_go := UiTheme.make_button("出發！", Color(0.98, 0.80, 0.38), Color(0.30, 0.18, 0.08), 22, 64)
		btn_go.custom_minimum_size.x = 128
		btn_go.pressed.connect(func():
			AudioManager.play_sfx("btn")
			_request_start(lid, GameData.new_level_seed())
		)
		btn_col.add_child(btn_go)
		if is_cleared:
			var btn_ch := UiTheme.make_button("⚡挑戰", Color(0.78, 0.62, 0.96), Color(0.26, 0.10, 0.40), 20, 56)
			btn_ch.custom_minimum_size.x = 128
			btn_ch.pressed.connect(func():
				AudioManager.play_sfx("btn")
				_request_start(lid, GameData.new_level_seed(), true)
			)
			btn_col.add_child(btn_ch)

# ==============================================================================
# 3. Start Level (fresh seed from select, OR exact same seed on Retry!)
# ==============================================================================
func start_level(level_id: int, level_seed: int, challenge: bool = false) -> void:
	_last_start_level = level_id
	_last_start_ms = Time.get_ticks_msec()
	_clear_world()
	_clear_ui()
	NetworkManager.in_game_session = NetworkManager.is_connected_peer

	var ctrl: Node2D = LevelControllerScript.new()
	ctrl.setup(level_id, level_seed, challenge)
	ctrl.back_to_select_requested.connect(func():
		# P6：連線時通知夥伴一起回選關
		if NetworkManager.is_connected_peer:
			NetworkManager.send_msg("back_to_select", {})
		NetworkManager.in_game_session = false
		show_level_select()
	)
	ctrl.retry_same_seed_requested.connect(func(lid: int, same_seed: int):
		# Strict v2 rule: Retry keeps the EXACT SAME level_seed!（P6：連線時由房主統一開始）
		_request_start(lid, same_seed, challenge)
	)
	ctrl.next_level_requested.connect(func(next_id: int):
		# 挑戰版的下一關：那一關一般版過關過才繼續玩挑戰版
		var next_ch: bool = challenge and SaveManager.get_current_slot()["cleared_levels"].has(next_id)
		_request_start(next_id, GameData.new_level_seed(), next_ch)
	)
	ctrl.open_settings_requested.connect(open_settings)
	world_container.add_child(ctrl)
	active_level = ctrl

# ==============================================================================
# 4. Save Slots Screen (3 slots)
# ==============================================================================
func show_save_slots() -> void:
	_clear_world()
	_clear_ui()
	var bg := ColorRect.new()
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	bg.color = Color(0.99, 0.95, 0.86)
	ui_root.add_child(bg)

	var margin := MarginContainer.new()
	margin.set_anchors_preset(Control.PRESET_FULL_RECT)
	margin.add_theme_constant_override("margin_left", 24)
	margin.add_theme_constant_override("margin_right", 24)
	margin.add_theme_constant_override("margin_top", 28)
	margin.add_theme_constant_override("margin_bottom", 28)
	ui_root.add_child(margin)

	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 18)
	margin.add_child(vb)

	var hdr := HBoxContainer.new()
	vb.add_child(hdr)
	var b_back := UiTheme.make_button("← 返回", Color(1.0, 0.92, 0.78), Color(0.36, 0.22, 0.12), 20, 56)
	b_back.custom_minimum_size.x = 120
	b_back.pressed.connect(func(): AudioManager.play_sfx("btn"); show_title_screen())
	hdr.add_child(b_back)
	var ht := UiTheme.make_label("3 組冒險存檔管理（支援雙機同步）", 26, true, Color(0.36, 0.20, 0.10), HORIZONTAL_ALIGNMENT_CENTER)
	ht.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	hdr.add_child(ht)

	for i in range(3):
		var s: Dictionary = SaveManager.slots[i]
		var is_act := (i == SaveManager.active_slot)
		var card := PanelContainer.new()
		card.add_theme_stylebox_override("panel", UiTheme.box(Color(0.93, 0.98, 0.88) if is_act else Color(1.0, 0.98, 0.94), Color(0.46, 0.76, 0.36) if is_act else Color(0.84, 0.72, 0.54), 26, 20, 16, 3))
		vb.add_child(card)
		var cvb := VBoxContainer.new()
		cvb.add_theme_constant_override("separation", 10)
		card.add_child(cvb)
		var tag := "【使用中】" if is_act else ""
		cvb.add_child(UiTheme.make_label("%s  %s" % [s["name"], tag], 24, true))
		cvb.add_child(UiTheme.make_label("已通關：%d / 20 關  ｜  星燈碎片：%d 顆" % [s["cleared_levels"].size(), int(s["star_shards"])], 19))
		var brow := HBoxContainer.new()
		brow.add_theme_constant_override("separation", 12)
		cvb.add_child(brow)
		var b_sel := UiTheme.make_button("切換使用", Color(0.68, 0.90, 0.62), Color(0.20, 0.34, 0.16), 20, 56)
		b_sel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b_sel.pressed.connect(func(): AudioManager.play_sfx("btn"); SaveManager.select_slot(i); show_save_slots())
		brow.add_child(b_sel)
		var b_rst := UiTheme.make_button("清空此槽", Color(0.98, 0.76, 0.72), Color(0.44, 0.16, 0.14), 20, 56)
		b_rst.pressed.connect(func(): AudioManager.play_sfx("btn"); SaveManager.reset_slot(i); show_save_slots())
		brow.add_child(b_rst)

# ==============================================================================
# 5. Co-op Lobby Screen (WebRTC 4-digit Room + QR Code + Role + Save Sync)
# ==============================================================================
func show_lobby_screen(prefill_room: String) -> void:
	_clear_world()
	_clear_ui()
	var bg := ColorRect.new()
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	bg.color = Color(0.94, 0.97, 1.0)
	ui_root.add_child(bg)

	var margin := MarginContainer.new()
	margin.set_anchors_preset(Control.PRESET_FULL_RECT)
	margin.add_theme_constant_override("margin_left", 24)
	margin.add_theme_constant_override("margin_right", 24)
	margin.add_theme_constant_override("margin_top", 24)
	margin.add_theme_constant_override("margin_bottom", 24)
	ui_root.add_child(margin)

	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 14)
	margin.add_child(vb)

	var hdr := HBoxContainer.new()
	vb.add_child(hdr)
	var b_back := UiTheme.make_button("← 返回", Color(1.0, 0.92, 0.78), Color(0.36, 0.22, 0.12), 20, 56)
	b_back.custom_minimum_size.x = 120
	b_back.pressed.connect(func():
		AudioManager.play_sfx("btn")
		NetworkManager.disconnect_room(true)
		show_title_screen()
	)
	hdr.add_child(b_back)
	var ht := UiTheme.make_label("雙手機遠端連線大廳", 28, true, Color(0.16, 0.30, 0.48), HORIZONTAL_ALIGNMENT_CENTER)
	ht.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	hdr.add_child(ht)

	coop_status_lbl = UiTheme.make_label("請選擇「建立房間」或輸入夥伴的 4 碼房號連線（支援 60 秒斷線自動重連）", 19, true, Color(0.24, 0.38, 0.56), HORIZONTAL_ALIGNMENT_CENTER)
	vb.add_child(coop_status_lbl)

	# Role Picker
	var role_row := HBoxContainer.new()
	role_row.add_theme_constant_override("separation", 12)
	vb.add_child(role_row)
	var b_rx := UiTheme.make_button("我當 芯芯（姊姊）", Color(0.98, 0.74, 0.64), Color(0.36, 0.18, 0.10), 21, 60)
	b_rx.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	b_rx.pressed.connect(func(): AudioManager.play_sfx("btn"); NetworkManager.set_local_role("xinxin"))
	role_row.add_child(b_rx)
	var b_rs := UiTheme.make_button("我當 星星（弟弟）", Color(0.64, 0.86, 0.98), Color(0.14, 0.28, 0.44), 21, 60)
	b_rs.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	b_rs.pressed.connect(func(): AudioManager.play_sfx("btn"); NetworkManager.set_local_role("xingxing"))
	role_row.add_child(b_rs)

	# P2：顯示雙方目前的角色
	lobby_role_lbl = UiTheme.make_label("", 20, true, Color(0.42, 0.22, 0.3), HORIZONTAL_ALIGNMENT_CENTER)
	vb.add_child(lobby_role_lbl)
	_update_lobby_roles()

	# Host Card
	var host_card := PanelContainer.new()
	host_card.add_theme_stylebox_override("panel", UiTheme.box(Color.WHITE, Color(0.56, 0.78, 0.94), 24, 18, 14, 3))
	vb.add_child(host_card)
	var hvb := VBoxContainer.new()
	hvb.add_theme_constant_override("separation", 10)
	host_card.add_child(hvb)
	var b_host := UiTheme.make_button("建立 4 碼房間並產生 QR Code", Color(0.98, 0.82, 0.40), Color(0.30, 0.18, 0.08), 22, 62)
	b_host.pressed.connect(func():
		AudioManager.play_sfx("btn")
		var code := NetworkManager.host_room()
		_update_lobby_qr(code)
	)
	hvb.add_child(b_host)
	lobby_code_lbl = UiTheme.make_label("房號：----", 30, true, Color(0.18, 0.34, 0.56), HORIZONTAL_ALIGNMENT_CENTER)
	hvb.add_child(lobby_code_lbl)

	var qr_center := CenterContainer.new()
	hvb.add_child(qr_center)
	lobby_qr_rect = TextureRect.new()
	lobby_qr_rect.custom_minimum_size = Vector2(210, 210)
	lobby_qr_rect.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	qr_center.add_child(lobby_qr_rect)

	var b_copy:= UiTheme.make_button("複製邀請連結", Color(0.9, 0.94, 1.0), Color(0.18, 0.3, 0.46), 19, 52)
	b_copy.pressed.connect(func():
		AudioManager.play_sfx("btn")
		if NetworkManager.room_code.length() != 4:
			_show_toast("請先建立房間")
		elif NetworkManager.copy_share_url(NetworkManager.room_code):
			_show_toast("已複製邀請連結，貼給夥伴即可加入")
		else:
			_show_toast("無法複製，請讓夥伴輸入房號 " + NetworkManager.room_code)
	)
	hvb.add_child(b_copy)

	# Join Card
	var join_card := PanelContainer.new()
	join_card.add_theme_stylebox_override("panel", UiTheme.box(Color.WHITE, Color(0.56, 0.78, 0.94), 24, 18, 14, 3))
	vb.add_child(join_card)
	var jvb := VBoxContainer.new()
	jvb.add_theme_constant_override("separation", 10)
	join_card.add_child(jvb)
	lobby_join_input = LineEdit.new()
	lobby_join_input.placeholder_text = "輸入 4 位數房號（例如 1234）"
	lobby_join_input.text = prefill_room
	lobby_join_input.alignment = HORIZONTAL_ALIGNMENT_CENTER
	lobby_join_input.custom_minimum_size.y = 56
	lobby_join_input.add_theme_font_override("font", UiTheme.bold())
	lobby_join_input.add_theme_font_size_override("font_size", 24)
	jvb.add_child(lobby_join_input)

	var jrow := HBoxContainer.new()
	jrow.add_theme_constant_override("separation", 10)
	jvb.add_child(jrow)
	var b_join := UiTheme.make_button("加入房間", Color(0.66, 0.90, 0.62), Color(0.18, 0.34, 0.16), 22, 60)
	b_join.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	b_join.pressed.connect(func():
		AudioManager.play_sfx("btn")
		NetworkManager.join_room(lobby_join_input.text)
	)
	jrow.add_child(b_join)
	var b_scan := UiTheme.make_button("掃描 QR", Color(0.84, 0.80, 0.98), Color(0.28, 0.18, 0.44), 22, 60)
	b_scan.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	b_scan.pressed.connect(func():
		AudioManager.play_sfx("btn")
		NetworkManager.start_qr_scanner()
	)
	jrow.add_child(b_scan)

	lobby_ready_btn = UiTheme.make_button("連線成功後前往選關出發！", Color(0.98, 0.78, 0.44), Color(0.32, 0.18, 0.08), 23, 66)
	lobby_ready_btn.disabled = not NetworkManager.is_connected_peer
	lobby_ready_btn.pressed.connect(func():
		AudioManager.play_sfx("btn")
		show_level_select()
	)
	vb.add_child(lobby_ready_btn)

func _update_lobby_roles() -> void:
	if lobby_role_lbl == null:
		return
	var partner := NetworkManager.role_display(NetworkManager.remote_role) if NetworkManager.is_connected_peer else "尚未連線"
	lobby_role_lbl.text = "你：%s  ｜  夥伴：%s" % [NetworkManager.role_display(NetworkManager.local_role), partner]

# P9：QR Code（版本 4）最多放 76 bytes，網址太長就改用短網址或短格式，房號才不會被截掉
func _qr_payload(code: String) -> String:
	var url := NetworkManager.get_share_url(code)
	if url.to_utf8_buffer().size() <= 76:
		return url
	var short_url := url.replace("/index.html?", "/?")
	if short_url.to_utf8_buffer().size() <= 76:
		return short_url
	return "HIHA:" + code

func _update_lobby_qr(code: String) -> void:
	if lobby_code_lbl != null:
		lobby_code_lbl.text = "房號：%s" % code
	if lobby_qr_rect != null:
		var url := _qr_payload(code)
		var tex: ImageTexture = QrCodeGenScript.generate_texture(url, 6)
		lobby_qr_rect.texture = tex

func _on_room_ready(code: String) -> void:
	_update_lobby_qr(code)
	if coop_status_lbl != null:
		coop_status_lbl.text = "房間 %s 已開啟！請讓夥伴輸入房號或掃描 QR Code。" % code

func _on_peer_connected() -> void:
	AudioManager.play_sfx("connect")
	# Exchange current save slot for dual-device sync!
	NetworkManager.send_msg("sync_slot", {"slot_idx": SaveManager.active_slot, "slot": SaveManager.get_current_slot()})
	if coop_status_lbl != null:
		coop_status_lbl.text = "雙手機連線成功！已自動同步 3 組存檔進度，可立即選關出發！"
	if lobby_ready_btn != null:
		lobby_ready_btn.disabled = false
	_update_lobby_roles()

# P3：大廳／選關畫面的斷線提示（關卡內由關卡自己處理）
func _on_peer_disconnected(reason: String) -> void:
	_update_lobby_roles()
	if reason == "waiting_reconnect" or active_level != null:
		return
	if lobby_ready_btn != null:
		lobby_ready_btn.disabled = true
	if coop_status_lbl != null:
		coop_status_lbl.text = "連線中斷：%s，可重新建立房間或加入。" % reason
	_show_toast("夥伴已離線（%s）" % reason, 3.5)

func _on_net_error(msg: String) -> void:
	if coop_status_lbl != null:
		coop_status_lbl.text = "連線提示：" + msg

func _on_qr_scanned(res: String) -> void:
	if res.begins_with("ERR:"):
		if coop_status_lbl != null:
			coop_status_lbl.text = res.substr(4)
	else:
		var digits := ""
		for i in range(res.length()):
			var ch := res[i]
			if ch >= "0" and ch <= "9": digits += ch
		if digits.length() >= 4:
			var code := digits.substr(digits.length() - 4, 4)
			if lobby_join_input != null: lobby_join_input.text = code
			NetworkManager.join_room(code)

func _on_global_net_msg(msg: Dictionary) -> void:
	var t := str(msg.get("t", ""))
	var d: Dictionary = msg.get("d", {})
	if t == "sync_slot":
		# P8：合併到自己目前使用的存檔槽，不改槽號
		var remote_s: Dictionary = d.get("slot", {})
		var idx := SaveManager.active_slot
		var merged := SaveManager.compare_and_merge(SaveManager.slots[idx], remote_s)
		SaveManager.apply_merged_slot(idx, merged)
	elif t == "start_level":
		var lid := int(d.get("level_id", 1))
		current_chapter_tab = int(GameData.get_level(lid)["chapter"])
		start_level(lid, int(d.get("seed", 100001)), bool(d.get("ch", false)))
	elif t == "request_start":
		var req_lid := int(d.get("level_id", 1))
		# 雙方同時按下一關／重玩時，3 秒內的重複請求忽略
		if req_lid == _last_start_level and Time.get_ticks_msec() - _last_start_ms < 3000:
			return
		if NetworkManager.is_host:
			_request_start(int(d.get("level_id", 1)), int(d.get("seed", GameData.new_level_seed())), bool(d.get("ch", false)))
	elif t == "back_to_select":
		if active_level != null:
			NetworkManager.in_game_session = false
			show_level_select()
			_show_toast("夥伴回到選關畫面了", 2.5)

# ==============================================================================
# 6. Encyclopedia Screen (20 Rescued Animals)
# ==============================================================================
func show_encyclopedia() -> void:
	_clear_world()
	_clear_ui()
	var bg := ColorRect.new()
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	bg.color = Color(0.99, 0.96, 0.89)
	ui_root.add_child(bg)

	var margin := MarginContainer.new()
	margin.set_anchors_preset(Control.PRESET_FULL_RECT)
	margin.add_theme_constant_override("margin_left", 20)
	margin.add_theme_constant_override("margin_right", 20)
	margin.add_theme_constant_override("margin_top", 24)
	margin.add_theme_constant_override("margin_bottom", 24)
	ui_root.add_child(margin)

	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 12)
	margin.add_child(vb)

	var hdr := HBoxContainer.new()
	vb.add_child(hdr)
	var b_back := UiTheme.make_button("← 返回", Color(1.0, 0.92, 0.78), Color(0.36, 0.22, 0.12), 20, 56)
	b_back.custom_minimum_size.x = 120
	b_back.pressed.connect(func(): AudioManager.play_sfx("btn"); show_title_screen())
	hdr.add_child(b_back)
	var rescued := SaveManager.get_all_rescued_across_slots()
	var ht := UiTheme.make_label("小動物圖鑑（已收集 %d / 20）" % rescued.size(), 26, true, Color(0.36, 0.20, 0.10), HORIZONTAL_ALIGNMENT_CENTER)
	ht.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	hdr.add_child(ht)

	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	vb.add_child(scroll)
	var lvb := VBoxContainer.new()
	lvb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	lvb.add_theme_constant_override("separation", 10)
	scroll.add_child(lvb)

	for lvl in GameData.LEVELS:
		var lid: int = int(lvl["id"])
		var unlocked := rescued.has(lid)
		var card := PanelContainer.new()
		card.add_theme_stylebox_override("panel", UiTheme.box(Color(0.95, 0.99, 0.92) if unlocked else Color(0.95, 0.93, 0.88), Color(0.82, 0.74, 0.58), 20, 16, 12, 2))
		lvb.add_child(card)
		var chb := HBoxContainer.new()
		chb.add_theme_constant_override("separation", 14)
		card.add_child(chb)
		var pic := TextureRect.new()
		var pic_path := str(lvl.get("animal_sprite", GameData.get_chapter(int(lvl["chapter"])).get("animal_sprite", "")))
		if ResourceLoader.exists(pic_path):
			pic.texture = load(pic_path)
		pic.custom_minimum_size = Vector2(88, 88)
		pic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		pic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		pic.mouse_filter = Control.MOUSE_FILTER_IGNORE
		if not unlocked:
			pic.modulate = Color(0.25, 0.22, 0.20, 0.55)
		chb.add_child(pic)
		var cvb := VBoxContainer.new()
		cvb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		chb.add_child(cvb)
		var title_s := "%s  %s" % [lvl["code"], lvl["animal"]] if unlocked else "%s  ？？？ （尚未救出）" % lvl["code"]
		cvb.add_child(UiTheme.make_label(title_s, 21, true))
		cvb.add_child(UiTheme.make_label(str(lvl["animal_bio"]) if unlocked else "通過本關卡即可解鎖小動物介紹與星燈碎片！", 16, false, Color(0.50, 0.36, 0.24)))

# ==============================================================================
# 7. Settings Modal (Tap-to-Move / Virtual Joystick + BGM/SFX Volume)
# ==============================================================================
func _refresh_level_hint() -> void:
	if active_level != null and active_level.get("status_lbl") != null:
		active_level.status_lbl.text = active_level._build_objective_text()

func open_settings() -> void:
	for c in settings_overlay.get_children():
		c.queue_free()
	settings_overlay.visible = true

	var dim := ColorRect.new()
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	dim.color = Color(0.14, 0.10, 0.08, 0.52)
	settings_overlay.add_child(dim)

	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	settings_overlay.add_child(center)

	var card := PanelContainer.new()
	card.custom_minimum_size = Vector2(560, 0)
	card.add_theme_stylebox_override("panel", UiTheme.box(Color(1.0, 0.97, 0.91), Color(0.86, 0.68, 0.44), 32, 24, 22, 3))
	center.add_child(card)

	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 18)
	card.add_child(vb)
	vb.add_child(UiTheme.make_label("系統設定", 34, true, Color(0.36, 0.20, 0.10), HORIZONTAL_ALIGNMENT_CENTER))

	# Control Mode Switch
	vb.add_child(UiTheme.make_label("移動操作模式：", 22, true))
	var crow := HBoxContainer.new()
	crow.add_theme_constant_override("separation", 12)
	vb.add_child(crow)
	var is_tap := (str(SaveManager.settings.get("control_mode", "tap")) == "tap")
	var b_tap := UiTheme.make_button("點地移動（預設）", Color(0.68, 0.90, 0.62) if is_tap else Color(0.92, 0.90, 0.86), Color(0.24, 0.18, 0.10), 20, 58)
	b_tap.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	b_tap.pressed.connect(func():
		AudioManager.play_sfx("btn")
		SaveManager.settings["control_mode"] = "tap"
		SaveManager.save_all()
		if active_level != null and active_level.has_method("refresh_control_mode_ui"):
			active_level.refresh_control_mode_ui()
		open_settings()
	)
	crow.add_child(b_tap)

	var b_joy := UiTheme.make_button("虛擬搖桿", Color(0.68, 0.90, 0.62) if not is_tap else Color(0.92, 0.90, 0.86), Color(0.24, 0.18, 0.10), 20, 58)
	b_joy.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	b_joy.pressed.connect(func():
		AudioManager.play_sfx("btn")
		SaveManager.settings["control_mode"] = "joystick"
		SaveManager.save_all()
		if active_level != null and active_level.has_method("refresh_control_mode_ui"):
			active_level.refresh_control_mode_ui()
		open_settings()
	)
	crow.add_child(b_joy)

	# 提示顯示方式
	vb.add_child(UiTheme.make_label("關卡提示：", 22, true))
	var hrow := HBoxContainer.new()
	hrow.add_theme_constant_override("separation", 12)
	vb.add_child(hrow)
	var hidden_h := (str(SaveManager.settings.get("hints", "hidden")) != "always")
	var b_hh := UiTheme.make_button("隱藏，自己發現（預設）", Color(0.68, 0.90, 0.62) if hidden_h else Color(0.92, 0.90, 0.86), Color(0.24, 0.18, 0.10), 18, 58)
	b_hh.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	b_hh.pressed.connect(func():
		AudioManager.play_sfx("btn")
		SaveManager.settings["hints"] = "hidden"
		SaveManager.save_all()
		_refresh_level_hint()
		open_settings()
	)
	hrow.add_child(b_hh)
	var b_ha := UiTheme.make_button("一直顯示", Color(0.68, 0.90, 0.62) if not hidden_h else Color(0.92, 0.90, 0.86), Color(0.24, 0.18, 0.10), 18, 58)
	b_ha.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	b_ha.pressed.connect(func():
		AudioManager.play_sfx("btn")
		SaveManager.settings["hints"] = "always"
		SaveManager.save_all()
		_refresh_level_hint()
		open_settings()
	)
	hrow.add_child(b_ha)

	# BGM Volume
	vb.add_child(UiTheme.make_label("背景音樂音量：%d%%" % int(round(float(SaveManager.settings.get("bgm_volume", 0.75)) * 100.0)), 20, true))
	var s_bgm := HSlider.new()
	s_bgm.min_value = 0.0
	s_bgm.max_value = 1.0
	s_bgm.step = 0.05
	s_bgm.value = float(SaveManager.settings.get("bgm_volume", 0.75))
	s_bgm.value_changed.connect(func(v: float):
		SaveManager.settings["bgm_volume"] = v
		AudioManager.apply_volumes()
		SaveManager.save_all()
	)
	vb.add_child(s_bgm)

	# SFX Volume
	vb.add_child(UiTheme.make_label("遊戲音效音量：%d%%" % int(round(float(SaveManager.settings.get("sfx_volume", 0.85)) * 100.0)), 20, true))
	var s_sfx := HSlider.new()
	s_sfx.min_value = 0.0
	s_sfx.max_value = 1.0
	s_sfx.step = 0.05
	s_sfx.value = float(SaveManager.settings.get("sfx_volume", 0.85))
	s_sfx.value_changed.connect(func(v: float):
		SaveManager.settings["sfx_volume"] = v
		SaveManager.save_all()
		AudioManager.play_sfx("tap")
	)
	vb.add_child(s_sfx)

	var b_close := UiTheme.make_button("完成關閉", Color(0.98, 0.82, 0.42), Color(0.30, 0.18, 0.08), 24, 66)
	b_close.pressed.connect(func():
		AudioManager.play_sfx("btn")
		settings_overlay.visible = false
	)
	vb.add_child(b_close)

# ==============================================================================
# 8. Automated Preview Screenshot Capture (--preview-shots)
# ==============================================================================
func _run_preview_capture() -> void:
	var out_dir := "/workspace/hand-in-hand-25d-v2/previews"
	DirAccess.make_dir_recursive_absolute(out_dir)

	# 1. Main Title Screen
	show_title_screen()
	await _wait_frames(16)
	await _save_shot(out_dir + "/01_title.png")

	# 2. Ch1 Level 1-1 外婆的果園 (Overview 2.5D island + twin plates + beams)
	start_level(1, 101010)
	active_level.setup_preview_pose(true)
	await _wait_frames(12)
	await _save_shot(out_dir + "/02_ch1_orchard.png")

	# 3. Ch2 Level 2-1 彩虹小溪橋 (Gameplay Follow Zoom showing 2x scale detail!)
	start_level(5, 202020)
	active_level.setup_preview_pose(false)
	await _wait_frames(12)
	await _save_shot(out_dir + "/03_ch2_creek.png")

	# 4. Ch3 Level 3-2 蜂蜜烘焙屋 (Overview with sequence pads + crate/switch)
	start_level(10, 303030)
	active_level.setup_preview_pose(true)
	await _wait_frames(12)
	await _save_shot(out_dir + "/04_ch3_bakery.png")

	# 5. Ch4 Level 4-1 糖果星空營地 (Overview with glowing constellation beacons)
	start_level(13, 404040)
	active_level.setup_preview_pose(true)
	await _wait_frames(12)
	await _save_shot(out_dir + "/05_ch4_camp.png")

	# 6. Ch5 Level 5-4 海邊燈塔港口（終極大燈塔）
	start_level(20, 505050)
	active_level.setup_preview_pose(true)
	await _wait_frames(12)
	await _save_shot(out_dir + "/06_ch5_lighthouse.png")

	print("PREVIEW_SHOTS_DONE")
	get_tree().quit(0)

func _wait_frames(n: int) -> void:
	for i in range(n):
		await get_tree().process_frame

func _save_shot(path: String) -> void:
	await RenderingServer.frame_post_draw
	var img := get_viewport().get_texture().get_image()
	img.save_png(path)
	print("Saved preview: ", path)
