extends Node2D

# 《牽牽手大冒險》2.5D 精美浮島圖層版 v2 完整關卡控制器
# - 1440x2560 (2 倍大) 可捲動 2.5D 微縮浮島世界
# - 開場 1.5 秒全景 → 平順跟隨鏡頭 ＋ 一鍵全景切換
# - Y-Sort 立體層次、Q 彈跑步伸縮、接地軟影、腳步粒子、點地波紋、弧形金色光束
# - 完整 20 關解謎機制：雙踏板、推木箱、伸縮橋、北側木柵、順序密碼板、星座燈柱／折射鏡
# - 倒數計時（超時失敗可同 seed 無限重試）、32-bit level_seed 動態多解法、單人雙角＋雙手機 WebRTC 連線

signal back_to_select_requested
signal retry_same_seed_requested(level_id: int, same_seed: int)
signal next_level_requested(next_level_id: int)
signal open_settings_requested

const MOVE_SPEED: float = 285.0
const HAND_HOLD_DIST: float = 110.0
const INTERACT_DIST: float = 135.0
const PLATE_RADIUS: float = 58.0
const CRATE_SIZE: float = 72.0

var level_id: int = 1
var level_seed: int = 100001
var level_info: Dictionary = {}
var chapter_info: Dictionary = {}
var layout: Dictionary = {}

# State
var time_left: float = 180.0
var elapsed: float = 0.0
var state: String = "playing" # playing, paused, cleared, timeout
var active_char: int = 0 # 0 = 芯芯, 1 = 星星
var holding_hands: bool = false
var overview_mode: bool = true
var intro_overview_timer: float = 1.55
var preview_frozen: bool = false

# Characters
var char_pos: Array[Vector2] = [Vector2.ZERO, Vector2.ZERO]
var char_vel: Array[Vector2] = [Vector2.ZERO, Vector2.ZERO]
var char_facing_left: Array[bool] = [false, true]
var char_walk_phase: Array[float] = [0.0, 0.0]
var tap_target: Vector2 = Vector2.ZERO
var has_tap_target: bool = false
var ripple_pos: Vector2 = Vector2.ZERO
var ripple_t: float = 99.0

# Puzzle state
var bridge_open: bool = true
var bridge_anim: float = 1.0
var gate_open: bool = true
var gate_anim: float = 1.0
var pink_pressed: bool = false
var blue_pressed: bool = false
var pink_depress: float = 0.0
var blue_depress: float = 0.0
var beam_power: float = 0.0
var cage_open_anim: float = 0.0

var crates: Array[Dictionary] = []
var switches: Array[Dictionary] = []
var seq_pads: Array[Dictionary] = []
var seq_order: Array[int] = []
var seq_progress: int = 0
var seq_cooldown: float = 0.0
var beacons: Array[Dictionary] = []

# Visual particles
var dust_particles: Array[Dictionary] = []
var ambient_particles: Array[Dictionary] = []
var confetti_particles: Array[Dictionary] = []

# Scene nodes
var cam: Camera2D
var bg_sprite: Sprite2D
var ground_fx_layer: Node2D
var entities_layer: Node2D
var beam_overlay_layer: Node2D
var bubble_layer: Node2D

var xinxin_node: Node2D
var xinxin_sprite: Node2D  # 角色骨架：後腳＋前腳＋身體（P20 走路擺腳）
var xingxing_node: Node2D
var xingxing_sprite: Node2D
var cage_node: Node2D
var animal_sprite: Sprite2D
var crate_nodes: Array[Node2D] = []
var switch_nodes: Array[Node2D] = []
var beacon_nodes: Array[Node2D] = []

# HUD
var hud_layer: CanvasLayer
var timer_lbl: Label
var status_lbl: Label
var btn_cam: Button
var btn_switch_char: Button
var btn_hand: Button
var btn_interact: Button
var joy_base: Control
var joy_knob: Control
var joy_active: bool = false
var joy_vec: Vector2 = Vector2.ZERO
var joy_touch_id: int = -1
var modal_overlay: ColorRect
var net_sync_accum: float = 0.0
var time_sync_accum: float = 0.0
var remote_target: Vector2 = Vector2.ZERO
var has_remote_target: bool = false
var net_wait_lbl: Label = null

func setup(p_level_id: int, p_seed: int) -> void:
	level_id = p_level_id
	level_seed = p_seed
	level_info = GameData.get_level(level_id)
	chapter_info = GameData.get_chapter(int(level_info["chapter"]))
	layout = GameData.generate_level_layout(level_id, level_seed)

func _ready() -> void:
	time_left = float(level_info.get("time_limit", 180))
	bridge_open = bool(layout.get("bridge_starts_open", true))
	bridge_anim = 1.0 if bridge_open else 0.0
	gate_open = not bool(layout.get("has_gate", false))
	gate_anim = 1.0 if gate_open else 0.0

	char_pos[0] = layout["xinxin_spawn"]
	char_pos[1] = layout["xingxing_spawn"]

	# Initialize puzzle arrays from deterministic layout
	crates.clear()
	for c in layout["crates"]:
		crates.append({
			"id": int(c["id"]),
			"pos": Vector2(c["start"]),
			"target": Vector2(c["target"]),
			"purpose": str(c["purpose"]),
			"locked": false,
		})

	switches.clear()
	for s in layout["switches"]:
		switches.append({
			"id": int(s["id"]),
			"pos": Vector2(s["pos"]),
			"purpose": str(s["purpose"]),
			"active": false,
		})

	seq_pads.clear()
	for p in layout["seq_pads"]:
		seq_pads.append({
			"idx": int(p["idx"]),
			"pos": Vector2(p["pos"]),
			"color": Color(p["color"]),
			"label": str(p["label"]),
			"lit": false,
		})
	seq_order.clear()
	for idx in layout["seq_order"]:
		seq_order.append(int(idx))

	beacons.clear()
	for b in layout["beacons"]:
		beacons.append({
			"idx": int(b["idx"]),
			"pos": Vector2(b["pos"]),
			"lit": false,
		})

	# Play chapter BGM
	AudioManager.play_bgm(str(chapter_info.get("bgm", "ch1")))

	# Connect co-op messages
	if not NetworkManager.message_received.is_connected(_on_net_msg):
		NetworkManager.message_received.connect(_on_net_msg)
	# P3：斷線／重連／逾時要有畫面提示
	NetworkManager.peer_disconnected.connect(_on_peer_disconnected)
	NetworkManager.reconnect_tick.connect(_on_reconnect_tick)
	NetworkManager.peer_reconnected.connect(_on_partner_back)
	NetworkManager.peer_connected.connect(_on_partner_back)
	NetworkManager.reconnect_timeout.connect(_on_reconnect_timeout)

	_build_world()
	_build_hud()
	_init_ambient_particles()
	refresh_control_mode_ui()

func _exit_tree() -> void:
	if NetworkManager.message_received.is_connected(_on_net_msg):
		NetworkManager.message_received.disconnect(_on_net_msg)
	for pair in [[NetworkManager.peer_disconnected, _on_peer_disconnected], [NetworkManager.reconnect_tick, _on_reconnect_tick], [NetworkManager.peer_reconnected, _on_partner_back], [NetworkManager.peer_connected, _on_partner_back], [NetworkManager.reconnect_timeout, _on_reconnect_timeout]]:
		var sig: Signal = pair[0]
		if sig.is_connected(pair[1]):
			sig.disconnect(pair[1])

func _build_world() -> void:
	# 1. Backdrop ColorRect so even ultra-wide screens show chapter sky color
	var sky_rect := ColorRect.new()
	sky_rect.position = Vector2(-600, -600)
	sky_rect.size = Vector2(GameData.WORLD_W + 1200.0, GameData.WORLD_H + 1200.0)
	sky_rect.color = chapter_info.get("sky_color", Color(0.56, 0.82, 0.98))
	sky_rect.z_index = -10
	# P19：天空底色只是背景，不能攔截點擊
	sky_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(sky_rect)

	# 2. Pre-rendered 2.5D clay miniature floating island background (1440x2560 world)
	bg_sprite = Sprite2D.new()
	bg_sprite.texture = load(str(chapter_info["bg_path"]))
	bg_sprite.centered = true
	bg_sprite.position = Vector2(GameData.WORLD_W * 0.5, GameData.WORLD_H * 0.5)
	bg_sprite.flip_h = bool(layout.get("mirrored", false))
	if bg_sprite.texture:
		var sx := GameData.WORLD_W / float(bg_sprite.texture.get_width())
		var sy := GameData.WORLD_H / float(bg_sprite.texture.get_height())
		bg_sprite.scale = Vector2(sx, sy)
	bg_sprite.z_index = 0
	add_child(bg_sprite)

	# 3. Ground interactive layer (plates, bridge, gate, crate targets, seq pads, ripples, shadows)
	ground_fx_layer = Node2D.new()
	ground_fx_layer.z_index = 10
	ground_fx_layer.draw.connect(_draw_ground_fx)
	add_child(ground_fx_layer)

	# 4. Y-sorted 2.5D entities layer (characters, cage + animal, crates, switches, beacons)
	entities_layer = Node2D.new()
	entities_layer.y_sort_enabled = true
	entities_layer.z_index = 20
	add_child(entities_layer)

	# Build Characters
	xinxin_node = Node2D.new()
	xinxin_node.position = char_pos[0]
	entities_layer.add_child(xinxin_node)
	xinxin_sprite = _make_walker("char_xinxin", 0.62, Vector2(92, 284), Vector2(152, 292))
	xinxin_node.add_child(xinxin_sprite)

	xingxing_node = Node2D.new()
	xingxing_node.position = char_pos[1]
	entities_layer.add_child(xingxing_node)
	xingxing_sprite = _make_walker("char_xingxing", 0.58, Vector2(86, 266), Vector2(126, 264))
	xingxing_sprite.scale.x = -xingxing_sprite.scale.x
	xingxing_node.add_child(xingxing_sprite)

	# Build Cage & Animal
	cage_node = Node2D.new()
	cage_node.position = layout["cage_pos"]
	entities_layer.add_child(cage_node)

	animal_sprite = _make_foot_sprite(str(chapter_info["animal_sprite"]), 0.56)
	animal_sprite.modulate = level_info.get("animal_tint", Color.WHITE)
	cage_node.add_child(animal_sprite)

	var cage_draw := Node2D.new()
	cage_draw.z_index = 2
	cage_draw.draw.connect(_draw_cage_and_accessory.bind(cage_draw))
	cage_node.add_child(cage_draw)

	# Build Crates (Y-sorted)
	crate_nodes.clear()
	for i in range(crates.size()):
		var cn := Node2D.new()
		cn.position = crates[i]["pos"]
		cn.draw.connect(_draw_crate.bind(cn, i))
		entities_layer.add_child(cn)
		crate_nodes.append(cn)

	# Build Switches (Y-sorted)
	switch_nodes.clear()
	for i in range(switches.size()):
		var sn := Node2D.new()
		sn.position = switches[i]["pos"]
		sn.draw.connect(_draw_switch.bind(sn, i))
		entities_layer.add_child(sn)
		switch_nodes.append(sn)

	# Build Beacons (Y-sorted)
	beacon_nodes.clear()
	for i in range(beacons.size()):
		var bn := Node2D.new()
		bn.position = beacons[i]["pos"]
		bn.draw.connect(_draw_beacon.bind(bn, i))
		entities_layer.add_child(bn)
		beacon_nodes.append(bn)

	# 5. Beams & Starburst layer
	beam_overlay_layer = Node2D.new()
	beam_overlay_layer.z_index = 18
	beam_overlay_layer.draw.connect(_draw_beams_and_fx)
	add_child(beam_overlay_layer)

	# 6. Character speech/status bubbles & floating world prompts
	bubble_layer = Node2D.new()
	bubble_layer.z_index = 45
	bubble_layer.draw.connect(_draw_bubbles)
	add_child(bubble_layer)

	# 7. Camera2D (starts in Overview 0.5x -> smooth follow 0.92x)
	cam = Camera2D.new()
	cam.position = Vector2(GameData.WORLD_W * 0.5, GameData.WORLD_H * 0.5)
	cam.zoom = Vector2(0.50, 0.50)
	cam.limit_left = 0
	cam.limit_top = 0
	cam.limit_right = int(GameData.WORLD_W)
	cam.limit_bottom = int(GameData.WORLD_H)
	cam.enabled = true
	add_child(cam)
	cam.make_current()

# P20：角色拆成後腳、前腳、身體三層，腳以臀部為軸前後擺動
# 圖檔由原角色圖切出（char_xxx_body / _leg_back / _leg_front，與原圖同尺寸），pivot 是臀部在原圖上的座標
const LEG_SWING: float = 0.32  # 腳擺動幅度（弧度）

func _make_walker(base_name: String, sc: float, back_pivot: Vector2, front_pivot: Vector2) -> Node2D:
	var rig := Node2D.new()
	rig.scale = Vector2(sc, sc)
	var body_tex: Texture2D = load("res://assets/sprites/%s_body.png" % base_name)
	var w := float(body_tex.get_width())
	var h := float(body_tex.get_height())
	# 跟原本 _make_foot_sprite 對齊：腳底在節點原點附近
	var top_left := Vector2(-w * 0.5, -h * 0.95)
	for leg in [["back", back_pivot], ["front", front_pivot]]:
		var ls := Sprite2D.new()
		ls.name = "leg_" + leg[0]
		ls.texture = load("res://assets/sprites/%s_leg_%s.png" % [base_name, leg[0]])
		ls.centered = false
		ls.offset = -leg[1]
		ls.position = top_left + leg[1]
		rig.add_child(ls)
	var body := Sprite2D.new()
	body.name = "body"
	body.texture = body_tex
	body.centered = false
	body.position = top_left
	rig.add_child(body)
	return rig

func _set_leg_swing(rig: Node2D, angle: float) -> void:
	var back: Sprite2D = rig.get_node("leg_back")
	var front: Sprite2D = rig.get_node("leg_front")
	back.rotation = -angle
	front.rotation = angle

func _make_foot_sprite(res_path: String, sc: float) -> Sprite2D:
	var sp := Sprite2D.new()
	sp.texture = load(res_path)
	sp.scale = Vector2(sc, sc)
	if sp.texture:
		sp.offset = Vector2(0.0, -float(sp.texture.get_height()) * 0.45)
	return sp

func _init_ambient_particles() -> void:
	ambient_particles.clear()
	var rng := RandomNumberGenerator.new()
	rng.seed = level_seed + 77
	for i in range(24):
		ambient_particles.append({
			"x": rng.randf_range(120.0, GameData.WORLD_W - 120.0),
			"y": rng.randf_range(400.0, GameData.WORLD_H - 360.0),
			"r": rng.randf_range(3.0, 6.5),
			"spd": rng.randf_range(14.0, 32.0),
			"phase": rng.randf_range(0.0, TAU),
		})

# ==============================================================================
# HUD (GenSenRounded2TW Traditional Chinese)
# ==============================================================================
func _build_hud() -> void:
	hud_layer = CanvasLayer.new()
	hud_layer.layer = 10
	add_child(hud_layer)

	var root := Control.new()
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hud_layer.add_child(root)

	# Top Bar
	var top_margin := MarginContainer.new()
	top_margin.set_anchors_preset(Control.PRESET_TOP_WIDE)
	top_margin.add_theme_constant_override("margin_left", 16)
	top_margin.add_theme_constant_override("margin_right", 16)
	top_margin.add_theme_constant_override("margin_top", 18)
	top_margin.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(top_margin)

	var top_vb := VBoxContainer.new()
	top_vb.add_theme_constant_override("separation", 8)
	top_vb.mouse_filter = Control.MOUSE_FILTER_IGNORE
	top_margin.add_child(top_vb)

	var top_row := HBoxContainer.new()
	top_row.add_theme_constant_override("separation", 10)
	top_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	top_vb.add_child(top_row)

	# Level Title Pill
	var title_pill := PanelContainer.new()
	title_pill.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title_pill.add_theme_stylebox_override("panel", UiTheme.box(Color(1.0, 0.98, 0.93, 0.95), Color(0.86, 0.72, 0.50), 22, 14, 8, 3))
	top_row.add_child(title_pill)
	var tvb := VBoxContainer.new()
	tvb.add_theme_constant_override("separation", 2)
	title_pill.add_child(tvb)
	tvb.add_child(UiTheme.make_label("%s  %s" % [level_info["code"], level_info["name"]], 21, true, Color(0.30, 0.18, 0.08)))
	var seed_note := "解法 %s%s  ｜  救出：%s" % [layout["seed_tag"], " ⇄" if layout["mirrored"] else "", level_info["animal"]]
	tvb.add_child(UiTheme.make_label(seed_note, 14, false, Color(0.50, 0.34, 0.20)))

	# Countdown Timer Pill
	var timer_pill := PanelContainer.new()
	timer_pill.custom_minimum_size = Vector2(126, 0)
	timer_pill.add_theme_stylebox_override("panel", UiTheme.box(Color(1.0, 0.98, 0.93, 0.95), Color(0.86, 0.72, 0.50), 22, 10, 8, 3))
	top_row.add_child(timer_pill)
	timer_lbl = UiTheme.make_label(_fmt_time(time_left), 26, true, Color(0.24, 0.38, 0.18), HORIZONTAL_ALIGNMENT_CENTER)
	timer_pill.add_child(timer_lbl)

	# Overview / Follow Toggle Button
	btn_cam = UiTheme.make_button("跟隨", Color(0.88, 0.95, 1.0, 0.95), Color(0.18, 0.32, 0.48), 18, 56)
	btn_cam.custom_minimum_size.x = 76
	btn_cam.pressed.connect(func():
		AudioManager.play_sfx("btn")
		intro_overview_timer = 0.0
		overview_mode = not overview_mode
		btn_cam.text = "跟隨" if overview_mode else "全景"
	)
	top_row.add_child(btn_cam)

	# Pause Button
	var btn_pause := UiTheme.make_button("暫停", Color(1.0, 0.92, 0.78, 0.95), Color(0.36, 0.22, 0.12), 18, 56)
	btn_pause.custom_minimum_size.x = 76
	btn_pause.pressed.connect(func():
		AudioManager.play_sfx("btn")
		_open_pause_modal()
	)
	top_row.add_child(btn_pause)

	# Objective / Hint Strip
	var hint_pill := PanelContainer.new()
	hint_pill.add_theme_stylebox_override("panel", UiTheme.box(Color(0.16, 0.22, 0.18, 0.72), Color(1.0, 0.96, 0.84, 0.35), 16, 12, 6, 1))
	top_vb.add_child(hint_pill)
	status_lbl = UiTheme.make_label(_build_objective_text(), 16, true, Color(1.0, 0.98, 0.92), HORIZONTAL_ALIGNMENT_CENTER)
	hint_pill.add_child(status_lbl)

	# Bottom Action Bar
	var bot_margin := MarginContainer.new()
	bot_margin.set_anchors_preset(Control.PRESET_BOTTOM_WIDE)
	bot_margin.grow_vertical = Control.GROW_DIRECTION_BEGIN
	bot_margin.offset_top = -104
	bot_margin.offset_bottom = -16
	bot_margin.add_theme_constant_override("margin_left", 18)
	bot_margin.add_theme_constant_override("margin_right", 18)
	bot_margin.add_theme_constant_override("margin_bottom", 8)
	bot_margin.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(bot_margin)

	var bot_row := HBoxContainer.new()
	bot_row.add_theme_constant_override("separation", 12)
	bot_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	bot_margin.add_child(bot_row)

	btn_switch_char = UiTheme.make_button("切換：芯芯", Color(1.0, 0.74, 0.80), Color(0.42, 0.14, 0.20), 21, 66)
	btn_switch_char.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	btn_switch_char.pressed.connect(_on_switch_char)
	bot_row.add_child(btn_switch_char)

	btn_hand = UiTheme.make_button("牽手跟隨", Color(0.99, 0.86, 0.44), Color(0.34, 0.20, 0.06), 21, 66)
	btn_hand.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	btn_hand.pressed.connect(_on_toggle_hand)
	bot_row.add_child(btn_hand)

	btn_interact = UiTheme.make_button("互動機關", Color(0.60, 0.88, 0.64), Color(0.14, 0.34, 0.16), 21, 66)
	btn_interact.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	btn_interact.pressed.connect(_on_interact)
	bot_row.add_child(btn_interact)

	# Virtual Joystick (hidden in tap mode)
	joy_base = Control.new()
	joy_base.position = Vector2(36, 980)
	joy_base.size = Vector2(160, 160)
	joy_base.mouse_filter = Control.MOUSE_FILTER_IGNORE
	joy_base.draw.connect(func():
		joy_base.draw_circle(Vector2(80, 80), 74, Color(1.0, 0.98, 0.92, 0.35))
		joy_base.draw_arc(Vector2(80, 80), 74, 0, TAU, 36, Color(1.0, 1.0, 1.0, 0.75), 3.0)
	)
	root.add_child(joy_base)

	joy_knob = Control.new()
	joy_knob.position = Vector2(50, 50)
	joy_knob.size = Vector2(60, 60)
	joy_knob.mouse_filter = Control.MOUSE_FILTER_IGNORE
	joy_knob.draw.connect(func():
		joy_knob.draw_circle(Vector2(30, 30), 28, Color(1.0, 0.84, 0.44, 0.90))
		joy_knob.draw_arc(Vector2(30, 30), 28, 0, TAU, 24, Color(1.0, 1.0, 1.0, 0.95), 3.0)
	)
	joy_base.add_child(joy_knob)

	# Modal Overlay (Pause / Clear / Timeout)
	modal_overlay = ColorRect.new()
	modal_overlay.set_anchors_preset(Control.PRESET_FULL_RECT)
	modal_overlay.color = Color(0.10, 0.08, 0.06, 0.62)
	modal_overlay.visible = false
	root.add_child(modal_overlay)

	if NetworkManager.is_connected_peer:
		active_char = 0 if NetworkManager.local_role == "xinxin" else 1
		btn_switch_char.text = "連線角色：" + ("芯芯" if active_char == 0 else "星星")
		btn_switch_char.disabled = true

func refresh_control_mode_ui() -> void:
	var is_joy := (str(SaveManager.settings.get("control_mode", "tap")) == "joystick")
	if joy_base:
		joy_base.visible = is_joy
		# P10：搖桿跟著螢幕高度放在底部按鈕列上方
		joy_base.position = Vector2(36, get_viewport().get_visible_rect().size.y - 300.0)

func _fmt_time(sec: float) -> String:
	var s := maxi(0, int(ceil(sec)))
	return "%02d:%02d" % [s / 60, s % 60]

func _build_objective_text() -> String:
	var parts: Array[String] = []
	if not bridge_open:
		parts.append("先開啟中央橋樑")
	if not gate_open:
		parts.append("解鎖北側木柵")
	if seq_order.size() > 0 and seq_progress < seq_order.size():
		var code_names: Array[String] = []
		for idx in seq_order:
			code_names.append(str(seq_pads[idx]["label"]))
		parts.append("順序密碼：%s (%d/%d)" % ["→".join(code_names), seq_progress, seq_order.size()])
	if beacons.size() > 0:
		var lit_c := 0
		for b in beacons:
			if b["lit"]: lit_c += 1
		if lit_c < beacons.size():
			parts.append("點亮星柱/鏡子 %d/%d" % [lit_c, beacons.size()])
	if parts.is_empty():
		parts.append("姊弟同時踩上粉紅＆天藍踏板，救出%s！" % level_info["animal"])
	return "  ｜  ".join(parts)

# ==============================================================================
# Input Handling (Tap-to-Move + Virtual Joystick + Keyboard)
# ==============================================================================
func _unhandled_input(event: InputEvent) -> void:
	if state != "playing" or preview_frozen:
		return

	var is_joy := (str(SaveManager.settings.get("control_mode", "tap")) == "joystick")

	if is_joy:
		if event is InputEventScreenTouch:
			var et := event as InputEventScreenTouch
			var rect := Rect2(joy_base.global_position - Vector2(30, 30), joy_base.size + Vector2(60, 60))
			if et.pressed and rect.has_point(et.position):
				joy_active = true
				joy_touch_id = et.index
				_update_joystick(et.position)
			elif not et.pressed and et.index == joy_touch_id:
				joy_active = false
				joy_touch_id = -1
				joy_vec = Vector2.ZERO
				joy_knob.position = Vector2(50, 50)
		elif event is InputEventScreenDrag and joy_active:
			var ed := event as InputEventScreenDrag
			if ed.index == joy_touch_id:
				_update_joystick(ed.position)
	else:
		# Tap-to-move: convert screen touch/click to 2.5D world coordinate
		# P16：滑鼠點擊已由專案設定轉成觸控事件，只處理觸控，避免一次點擊觸發兩次
		var tap_screen: Vector2 = Vector2(-1, -1)
		if event is InputEventScreenTouch and (event as InputEventScreenTouch).pressed:
			tap_screen = (event as InputEventScreenTouch).position

		# P10：可點範圍依實際螢幕高度計算（扣掉底部按鈕列）
		var tap_bottom:= get_viewport().get_visible_rect().size.y - 112.0
		if tap_screen.x >= 0.0 and tap_screen.y > 145.0 and tap_screen.y < tap_bottom:
			var world_pt := get_canvas_transform().affine_inverse() * tap_screen
			tap_target = _clamp_to_island(world_pt, char_pos[active_char])
			has_tap_target = true
			ripple_pos = tap_target
			ripple_t = 0.0
			AudioManager.play_sfx("tap")

	if event is InputEventKey and (event as InputEventKey).pressed:
		var kc := (event as InputEventKey).keycode
		if kc == KEY_SPACE or kc == KEY_E:
			_on_interact()
		elif kc == KEY_TAB or kc == KEY_Q:
			if not NetworkManager.is_connected_peer:
				_on_switch_char()
		elif kc == KEY_H:
			_on_toggle_hand()

func _update_joystick(screen_pos: Vector2) -> void:
	var center := joy_base.global_position + Vector2(80, 80)
	var delta := screen_pos - center
	if delta.length() > 56.0:
		delta = delta.normalized() * 56.0
	joy_knob.position = Vector2(50, 50) + delta
	joy_vec = delta / 56.0

func _on_switch_char() -> void:
	if state != "playing" or NetworkManager.is_connected_peer:
		return
	AudioManager.play_sfx("btn")
	active_char = 1 - active_char
	has_tap_target = false
	btn_switch_char.text = "切換：" + ("芯芯" if active_char == 0 else "星星")
	var tint := Color(1.0, 0.74, 0.80) if active_char == 0 else Color(0.68, 0.88, 1.0)
	var fg := Color(0.42, 0.14, 0.20) if active_char == 0 else Color(0.12, 0.28, 0.44)
	btn_switch_char.add_theme_stylebox_override("normal", UiTheme.box(tint, tint.darkened(0.20), 22, 14, 8, 3))
	btn_switch_char.add_theme_color_override("font_color", fg)

func _on_toggle_hand() -> void:
	if state != "playing":
		return
	holding_hands = not holding_hands
	AudioManager.play_sfx("handhold")
	btn_hand.text = "牽手中 ♥" if holding_hands else "牽手跟隨"
	if NetworkManager.is_connected_peer:
		NetworkManager.send_msg("hand", {"on": holding_hands})

func _on_interact() -> void:
	if state != "playing":
		return
	var p := char_pos[active_char]
	var did_any := false
	for i in range(switches.size()):
		if not switches[i]["active"] and p.distance_to(switches[i]["pos"]) <= INTERACT_DIST:
			switches[i]["active"] = true
			did_any = true
			AudioManager.play_sfx("interact")
			if NetworkManager.is_connected_peer:
				NetworkManager.send_msg("sw", {"id": i})
	for i in range(beacons.size()):
		if not beacons[i]["lit"] and p.distance_to(beacons[i]["pos"]) <= INTERACT_DIST:
			beacons[i]["lit"] = true
			did_any = true
			AudioManager.play_sfx("interact")
			if NetworkManager.is_connected_peer:
				NetworkManager.send_msg("beacon", {"id": i})
	if did_any:
		_recompute_mechanisms()
	else:
		AudioManager.play_sfx("ping")

# ==============================================================================
# Main Loop
# ==============================================================================
func _process(delta: float) -> void:
	elapsed += delta
	ripple_t += delta
	if seq_cooldown > 0.0:
		seq_cooldown = maxf(0.0, seq_cooldown - delta)

	if state == "playing" and not preview_frozen:
		# Countdown timer
		time_left = maxf(0.0, time_left - delta)
		timer_lbl.text = _fmt_time(time_left)
		if time_left <= 30.0:
			var pulse := 0.5 + 0.5 * sin(elapsed * 8.0)
			timer_lbl.add_theme_color_override("font_color", Color(0.85, 0.16 + pulse * 0.12, 0.16))
		if time_left <= 0.0:
			# P7：連線時由房主判定時間到，加入方等房主通知
			if _is_authority():
				if NetworkManager.is_connected_peer:
					NetworkManager.send_msg("timeout", {})
				_trigger_timeout()
				return

		# Intro overview countdown -> smooth zoom to gameplay follow
		if intro_overview_timer > 0.0:
			intro_overview_timer -= delta
			if intro_overview_timer <= 0.0:
				overview_mode = false
				btn_cam.text = "全景"

		_update_movement(delta)
		_update_remote_char(delta)
		_update_puzzles(delta)

		# Network state sync (15 Hz)
		if NetworkManager.is_connected_peer:
			net_sync_accum += delta
			if net_sync_accum >= 0.066:
				net_sync_accum = 0.0
				NetworkManager.send_msg("pos", {
					"c": active_char,
					"x": char_pos[active_char].x,
					"y": char_pos[active_char].y,
					"fl": char_facing_left[active_char],
				})
			if NetworkManager.is_host:
				time_sync_accum += delta
				if time_sync_accum >= 1.0:
					time_sync_accum = 0.0
					NetworkManager.send_msg("time", {"left": time_left })

	# Smooth animations
	bridge_anim = move_toward(bridge_anim, 1.0 if bridge_open else 0.0, delta * 2.4)
	gate_anim = move_toward(gate_anim, 1.0 if gate_open else 0.0, delta * 2.4)
	pink_depress = move_toward(pink_depress, 1.0 if pink_pressed else 0.0, delta * 7.0)
	blue_depress = move_toward(blue_depress, 1.0 if blue_pressed else 0.0, delta * 7.0)
	var target_beam := 1.0 if (pink_pressed and blue_pressed and _all_prereqs_met()) else (0.35 if (pink_pressed or blue_pressed) else 0.0)
	beam_power = move_toward(beam_power, target_beam, delta * 3.0)
	if state == "cleared":
		cage_open_anim = move_toward(cage_open_anim, 1.0, delta * 2.2)

	_update_visuals(delta)
	_update_camera(delta)

func _update_movement(delta: float) -> void:
	var dir := Vector2.ZERO
	# Keyboard
	if Input.is_key_pressed(KEY_A) or Input.is_key_pressed(KEY_LEFT): dir.x -= 1.0
	if Input.is_key_pressed(KEY_D) or Input.is_key_pressed(KEY_RIGHT): dir.x += 1.0
	if Input.is_key_pressed(KEY_W) or Input.is_key_pressed(KEY_UP): dir.y -= 1.0
	if Input.is_key_pressed(KEY_S) or Input.is_key_pressed(KEY_DOWN): dir.y += 1.0
	if dir.length() > 0.01:
		dir = dir.normalized()
		has_tap_target = false
	elif joy_active and joy_vec.length() > 0.08:
		dir = joy_vec
		has_tap_target = false
	elif has_tap_target:
		var diff := tap_target - char_pos[active_char]
		if diff.length() < 14.0:
			has_tap_target = false
		else:
			dir = diff.normalized()

	char_vel[active_char] = dir * MOVE_SPEED
	if dir.length() > 0.05:
		char_facing_left[active_char] = dir.x < -0.05
		char_walk_phase[active_char] += delta * 13.0
		var next_p := _clamp_to_island(char_pos[active_char] + char_vel[active_char] * delta, char_pos[active_char])
		_try_push_crates(char_pos[active_char], next_p, delta)
		char_pos[active_char] = next_p
		if randf() < delta * 10.0:
			dust_particles.append({
				"pos": char_pos[active_char] + Vector2(randf_range(-12, 12), randf_range(-4, 6)),
				"r": randf_range(5.0, 10.0),
				"life": 0.45,
				"max_life": 0.45,
			})
	else:
		char_vel[active_char] = Vector2.ZERO

	# Hand-hold companion follow (in single-player mode)
	if not NetworkManager.is_connected_peer:
		var other := 1 - active_char
		if holding_hands:
			var d := char_pos[active_char] - char_pos[other]
			if d.length() > HAND_HOLD_DIST:
				var fdir := d.normalized()
				char_vel[other] = fdir * (MOVE_SPEED * 0.96)
				char_facing_left[other] = fdir.x < -0.05
				char_walk_phase[other] += delta * 12.0
				char_pos[other] = _clamp_to_island(char_pos[other] + char_vel[other] * delta, char_pos[other])
			else:
				char_vel[other] = Vector2.ZERO
		else:
			char_vel[other] = Vector2.ZERO

func _clamp_to_island(p: Vector2, prev_p: Vector2) -> Vector2:
	# 1. Elliptical walkable island surface clamp
	var rel := p - GameData.ISLAND_CENTER
	var nx := rel.x / GameData.ISLAND_RX
	var ny := rel.y / GameData.ISLAND_RY
	var d2 := nx * nx + ny * ny
	if d2 > 1.0:
		var s := 1.0 / sqrt(d2)
		p = GameData.ISLAND_CENTER + Vector2(rel.x * s, rel.y * s)

	# 2. Central stream barrier when bridge is retracted
	if not bridge_open:
		if prev_p.y >= GameData.STREAM_Y + 34.0 and p.y < GameData.STREAM_Y + 34.0:
			p.y = GameData.STREAM_Y + 34.0
		elif prev_p.y <= GameData.STREAM_Y - 34.0 and p.y > GameData.STREAM_Y - 34.0:
			p.y = GameData.STREAM_Y - 34.0

	# 3. North gate barrier when gate is locked
	if not gate_open:
		if prev_p.y >= GameData.GATE_Y + 26.0 and p.y < GameData.GATE_Y + 26.0:
			p.y = GameData.GATE_Y + 26.0

	return p

func _try_push_crates(old_p: Vector2, new_p: Vector2, delta: float) -> void:
	var move_dir := new_p - old_p
	if move_dir.length() < 0.1:
		return
	for i in range(crates.size()):
		if crates[i]["locked"]:
			continue
		var cpos: Vector2 = crates[i]["pos"]
		if new_p.distance_to(cpos) < 74.0:
			var push_v := (cpos - new_p).normalized()
			var next_c := _clamp_to_island(cpos + push_v * (MOVE_SPEED * 0.85 * delta), cpos)
			crates[i]["pos"] = next_c
			if next_c.distance_to(crates[i]["target"]) < 42.0:
				crates[i]["pos"] = crates[i]["target"]
				crates[i]["locked"] = true
				AudioManager.play_sfx("interact")
				_recompute_mechanisms()
			if NetworkManager.is_connected_peer:
				NetworkManager.send_msg("crate", {"id": i, "x": crates[i]["pos"].x, "y": crates[i]["pos"].y, "lk": crates[i]["locked"]})

func _recompute_mechanisms() -> void:
	# Check bridge unlock
	if not bool(layout.get("bridge_starts_open", true)):
		var need_bridge_crate := false
		var bridge_crate_ok := true
		for c in crates:
			if c["purpose"] == "bridge":
				need_bridge_crate = true
				if not c["locked"]: bridge_crate_ok = false
		var need_bridge_sw := false
		var bridge_sw_ok := true
		for s in switches:
			if s["purpose"] == "bridge":
				need_bridge_sw = true
				if not s["active"]: bridge_sw_ok = false
		if (need_bridge_crate or need_bridge_sw) and bridge_crate_ok and bridge_sw_ok:
			if not bridge_open:
				bridge_open = true
				AudioManager.play_sfx("connect")

	# Check gate unlock
	if bool(layout.get("has_gate", false)):
		var gate_ok := true
		for c in crates:
			if c["purpose"] == "gate" and not c["locked"]: gate_ok = false
		for s in switches:
			if s["purpose"] == "gate" and not s["active"]: gate_ok = false
		if seq_order.size() > 0 and seq_progress < seq_order.size():
			gate_ok = false
		for b in beacons:
			if not b["lit"]: gate_ok = false
		if gate_ok and not gate_open:
			gate_open = true
			AudioManager.play_sfx("connect")

	if status_lbl:
		status_lbl.text = _build_objective_text()

func _all_prereqs_met() -> bool:
	if not bridge_open or not gate_open:
		return false
	for c in crates:
		if not c["locked"]: return false
	for s in switches:
		if not s["active"]: return false
	if seq_order.size() > 0 and seq_progress < seq_order.size():
		return false
	for b in beacons:
		if not b["lit"]: return false
	return true

func _update_puzzles(_delta: float) -> void:
	# Sequence pads check
	if _is_authority() and seq_order.size() > 0 and seq_progress < seq_order.size() and seq_cooldown <= 0.0:
		for i in range(seq_pads.size()):
			var ppos: Vector2 = seq_pads[i]["pos"]
			var stepped := (char_pos[0].distance_to(ppos) < 48.0) or (char_pos[1].distance_to(ppos) < 48.0)
			if stepped and not seq_pads[i]["lit"]:
				if i == seq_order[seq_progress]:
					seq_pads[i]["lit"] = true
					seq_progress += 1
					seq_cooldown = 0.35
					AudioManager.play_sfx("interact")
					_recompute_mechanisms()
					_send_seq_state()
				else:
					# Wrong order -> reset
					for sp in seq_pads:
						sp["lit"] = false
					seq_progress = 0
					seq_cooldown = 0.70
					AudioManager.play_sfx("ping")
					if status_lbl:
						status_lbl.text = _build_objective_text()
					_send_seq_state()
				break

	# Twin pressure plates (either sibling can stand on either plate, must press both simultaneously)
	var p_pos: Vector2 = layout["pink_plate_pos"]
	var b_pos: Vector2 = layout["blue_plate_pos"]
	pink_pressed = (char_pos[0].distance_to(p_pos) < PLATE_RADIUS) or (char_pos[1].distance_to(p_pos) < PLATE_RADIUS)
	blue_pressed = (char_pos[0].distance_to(b_pos) < PLATE_RADIUS) or (char_pos[1].distance_to(b_pos) < PLATE_RADIUS)

	# Victory check!
	# P7：連線時由房主判定過關
	if pink_pressed and blue_pressed and _all_prereqs_met() and _is_authority():
		_trigger_clear()

func _trigger_clear(forced_used_sec: int = -1) -> void:
	if state != "playing":
		return
	state = "cleared"
	# P14：原本播放不存在的 "victory"，改用已有的救援音效
	AudioManager.play_sfx("rescue")
	var used_sec := forced_used_sec if forced_used_sec >= 0 else int(round(float(level_info["time_limit"]) - time_left))
	if NetworkManager.is_connected_peer and _is_authority():
		NetworkManager.send_msg("clear", {"used": used_sec})
	SaveManager.record_level_clear(level_id, used_sec)
	if NetworkManager.is_connected_peer:
		NetworkManager.send_msg("sync_slot", {"slot_idx": SaveManager.active_slot, "slot": SaveManager.get_current_slot()})

	# Burst celebratory confetti
	var rng := RandomNumberGenerator.new()
	var cpos: Vector2 = layout["cage_pos"]
	for i in range(42):
		var ang := rng.randf_range(0.0, TAU)
		var spd := rng.randf_range(120.0, 380.0)
		confetti_particles.append({
			"pos": cpos + Vector2(0, -40),
			"vel": Vector2(cos(ang) * spd, sin(ang) * spd - 180.0),
			"col": Color.from_hsv(rng.randf(), 0.75, 1.0),
			"size": rng.randf_range(7.0, 13.0),
			"life": 2.4,
		})

	await get_tree().create_timer(1.25).timeout
	if is_inside_tree():
		_open_clear_modal(used_sec)

func _trigger_timeout() -> void:
	if state != "playing":
		return
	state = "timeout"
	AudioManager.play_sfx("timeout")
	_open_timeout_modal()

# ==============================================================================
# Visuals & Camera
# ==============================================================================
func _update_visuals(delta: float) -> void:
	# Update characters with bouncy squash-and-stretch
	for i in range(2):
		var nd: Node2D = xinxin_node if i == 0 else xingxing_node
		var sp: Node2D = xinxin_sprite if i == 0 else xingxing_sprite
		var base_sc := 0.62 if i == 0 else 0.58
		nd.position = char_pos[i]
		var flip := -1.0 if char_facing_left[i] else 1.0
		var moving := char_vel[i].length() > 12.0
		if moving:
			var hop := absf(sin(char_walk_phase[i])) * 14.0
			var sq := sin(char_walk_phase[i] * 2.0) * 0.05
			sp.position = Vector2(0.0, -hop)
			sp.scale = Vector2(base_sc * (1.0 - sq) * flip, base_sc * (1.0 + sq))
			sp.rotation = sin(char_walk_phase[i]) * 0.05
			# P20：每彈跳一次換一隻腳在前
			_set_leg_swing(sp, sin(char_walk_phase[i]) * LEG_SWING)
		else:
			var breath := sin(elapsed * 3.0 + float(i) * 1.4) * 0.018
			sp.position = Vector2.ZERO
			sp.scale = Vector2(base_sc * (1.0 - breath) * flip, base_sc * (1.0 + breath))
			sp.rotation = 0.0
			# 停下來時腳慢慢收回原本姿勢
			var back: Sprite2D = sp.get_node("leg_back")
			_set_leg_swing(sp, lerpf(-back.rotation, 0.0, clampf(delta * 10.0, 0.0, 1.0)))

	# Animal bounce inside / out of cage
	if animal_sprite:
		var hop_a := absf(sin(elapsed * (6.5 if state == "cleared" else 2.6))) * (28.0 if state == "cleared" else 6.0)
		animal_sprite.position = Vector2(0.0, -hop_a)

	# Sync prop node positions & redraw
	for i in range(crate_nodes.size()):
		crate_nodes[i].position = crates[i]["pos"]
		crate_nodes[i].queue_redraw()
	for i in range(switch_nodes.size()):
		switch_nodes[i].queue_redraw()
	for i in range(beacon_nodes.size()):
		beacon_nodes[i].queue_redraw()
	if cage_node and cage_node.get_child_count() > 1:
		cage_node.get_child(1).queue_redraw()

	# Update dust & confetti
	for i in range(dust_particles.size() - 1, -1, -1):
		dust_particles[i]["life"] -= delta
		dust_particles[i]["pos"].y -= delta * 18.0
		if dust_particles[i]["life"] <= 0.0:
			dust_particles.remove_at(i)
	for i in range(confetti_particles.size() - 1, -1, -1):
		confetti_particles[i]["life"] -= delta
		confetti_particles[i]["vel"].y += delta * 520.0
		confetti_particles[i]["pos"] += confetti_particles[i]["vel"] * delta
		if confetti_particles[i]["life"] <= 0.0:
			confetti_particles.remove_at(i)

	ground_fx_layer.queue_redraw()
	beam_overlay_layer.queue_redraw()
	bubble_layer.queue_redraw()

func _update_camera(delta: float) -> void:
	if cam == null:
		return
	var target_pos: Vector2
	var target_zoom: Vector2
	if overview_mode:
		target_pos = Vector2(GameData.WORLD_W * 0.5, GameData.WORLD_H * 0.5)
		target_zoom = Vector2(0.50, 0.50)
	else:
		target_pos = (char_pos[0] + char_pos[1]) * 0.5 if holding_hands else char_pos[active_char]
		# Keep camera nicely centered on the floating island
		target_pos.x = clampf(target_pos.x, 380.0, GameData.WORLD_W - 380.0)
		target_pos.y = clampf(target_pos.y, 680.0, GameData.WORLD_H - 680.0)
		target_zoom = Vector2(0.92, 0.92)

	var t := clampf(delta * 4.5, 0.0, 1.0)
	cam.position = cam.position.lerp(target_pos, t)
	cam.zoom = cam.zoom.lerp(target_zoom, t)

# ==============================================================================
# 2.5D Custom Drawing (Plates, Shadows, Bridges, Gates, Crates, Beacons, Cage, Beams, Bubbles)
# ==============================================================================
func _draw_ellipse(canvas: Node2D, center: Vector2, rx: float, ry: float, col: Color, segs: int = 32) -> void:
	var pts := PackedVector2Array()
	for i in range(segs):
		var a := TAU * float(i) / float(segs)
		pts.append(center + Vector2(cos(a) * rx, sin(a) * ry))
	canvas.draw_colored_polygon(pts, col)

func _draw_ground_fx() -> void:
	var c := ground_fx_layer

	# 1. Central retractable bridge overlay (if level has retractable bridge)
	if not bool(layout.get("bridge_starts_open", true)):
		var bp: Vector2 = layout["bridge_pos"]
		if bridge_anim < 0.99:
			# Barrier posts & caution rope when retracted
			c.draw_line(bp + Vector2(-460, 0), bp + Vector2(460, 0), Color(0.98, 0.55, 0.30, 0.45 * (1.0 - bridge_anim)), 8.0)
		if bridge_anim > 0.02:
			var bw := 210.0 * bridge_anim
			var bh := 120.0
			var rect := Rect2(bp - Vector2(bw * 0.5, bh * 0.5), Vector2(bw, bh))
			c.draw_rect(rect.grow(6), Color(0.42, 0.24, 0.12, 0.85))
			# Colorful wooden planks
			var plank_cols := [Color(0.98, 0.56, 0.56), Color(0.99, 0.80, 0.42), Color(0.62, 0.88, 0.56), Color(0.52, 0.82, 0.98)]
			var n_planks := 6
			var ph := bh / float(n_planks)
			for i in range(n_planks):
				var pr := Rect2(rect.position.x + 6, rect.position.y + i * ph + 3, maxf(2.0, bw - 12), ph - 6)
				c.draw_rect(pr, plank_cols[i % plank_cols.size()])

	# 2. North wooden gate barrier (if level has gate)
	if bool(layout.get("has_gate", false)) and gate_anim < 0.98:
		var gp: Vector2 = layout["gate_pos"]
		var alpha := 1.0 - gate_anim
		var half_gap := 150.0 * gate_anim
		# Left and right sliding wooden fence bars
		c.draw_rect(Rect2(gp.x - 420.0 - half_gap, gp.y - 16, 410.0, 26), Color(0.58, 0.34, 0.18, alpha))
		c.draw_rect(Rect2(gp.x + 10.0 + half_gap, gp.y - 16, 410.0, 26), Color(0.58, 0.34, 0.18, alpha))
		c.draw_circle(gp + Vector2(0, -4), 26.0, Color(0.98, 0.80, 0.28, alpha))
		c.draw_arc(gp + Vector2(0, -4), 26.0, 0, TAU, 24, Color(0.52, 0.30, 0.10, alpha), 4.0)

	# 3. Crate target glowing squares
	for cr in crates:
		var tp: Vector2 = cr["target"]
		var col := Color(0.50, 0.96, 0.58, 0.85) if cr["locked"] else Color(1.0, 0.86, 0.32, 0.78)
		c.draw_rect(Rect2(tp - Vector2(44, 34), Vector2(88, 68)), col * Color(1, 1, 1, 0.32))
		c.draw_rect(Rect2(tp - Vector2(44, 34), Vector2(88, 68)), col, false, 5.0)

	# 4. Sequence password pads + hint signboard
	if seq_pads.size() > 0:
		for i in range(seq_pads.size()):
			var sp: Dictionary = seq_pads[i]
			var pp: Vector2 = sp["pos"]
			var col: Color = sp["color"]
			_draw_ellipse(c, pp + Vector2(0, 6), 54, 36, Color(0.10, 0.12, 0.08, 0.35))
			_draw_ellipse(c, pp, 50, 33, col.darkened(0.28))
			_draw_ellipse(c, pp + Vector2(0, -5), 44, 28, col.lightened(0.25) if sp["lit"] else col)
			if sp["lit"]:
				_draw_ellipse(c, pp + Vector2(0, -5), 58, 38, Color(1.0, 0.96, 0.70, 0.35))
			c.draw_string(UiTheme.bold(), pp + Vector2(-12, 4), str(sp["label"]), HORIZONTAL_ALIGNMENT_CENTER, -1, 24, Color.WHITE)

	# 5. Twin Glowing Pressure Plates (Pink + Sky Blue)
	_draw_pressure_plate(c, layout["pink_plate_pos"], Color(1.0, 0.45, 0.62), pink_pressed, pink_depress)
	_draw_pressure_plate(c, layout["blue_plate_pos"], Color(0.32, 0.76, 1.0), blue_pressed, blue_depress)

	# 6. Tap-to-move glowing concentric ripple
	if ripple_t < 0.85:
		var prog := ripple_t / 0.85
		var rad := 18.0 + prog * 64.0
		var a := (1.0 - prog) * 0.85
		c.draw_arc(ripple_pos, rad, 0, TAU, 32, Color(1.0, 0.98, 0.78, a), 4.0)
		c.draw_arc(ripple_pos, rad * 0.58, 0, TAU, 24, Color(1.0, 0.90, 0.52, a * 0.75), 3.0)

	# 7. Hand-holding golden heart tether between siblings
	if holding_hands:
		var p0 := char_pos[0] + Vector2(0, -32)
		var p1 := char_pos[1] + Vector2(0, -32)
		c.draw_line(p0, p1, Color(1.0, 0.84, 0.40, 0.80), 6.0)
		var mid := (p0 + p1) * 0.5 + Vector2(0, -14 + sin(elapsed * 5.0) * 5.0)
		c.draw_circle(mid, 14.0, Color(1.0, 0.48, 0.64, 0.92))

	# 8. Soft contact shadows under characters & cage
	_draw_ellipse(c, char_pos[0] + Vector2(0, 6), 54, 20, Color(0.08, 0.14, 0.06, 0.34))
	_draw_ellipse(c, char_pos[1] + Vector2(0, 6), 50, 19, Color(0.08, 0.14, 0.06, 0.34))
	_draw_ellipse(c, layout["cage_pos"] + Vector2(0, 10), 68, 26, Color(0.08, 0.14, 0.06, 0.36))

	# 9. Footstep dust puffs
	for d in dust_particles:
		var a := float(d["life"]) / float(d["max_life"])
		c.draw_circle(d["pos"], float(d["r"]) * (1.3 - a * 0.3), Color(1.0, 0.98, 0.90, a * 0.65))

func _draw_pressure_plate(c: Node2D, pos: Vector2, col: Color, pressed: bool, depress: float) -> void:
	var pulse := 0.5 + 0.5 * sin(elapsed * 4.2)
	# Outer soft glow
	_draw_ellipse(c, pos, 74 + pulse * 8.0, 48 + pulse * 5.0, Color(col.r, col.g, col.b, 0.24 if pressed else 0.14))
	# Ground shadow
	_draw_ellipse(c, pos + Vector2(0, 8), 64, 40, Color(0.10, 0.14, 0.08, 0.36))
	# 3D rim base
	_draw_ellipse(c, pos + Vector2(0, 4), 60, 38, col.darkened(0.32))
	# Top cap with physical depress offset
	var dy := -8.0 + depress * 6.0
	_draw_ellipse(c, pos + Vector2(0, dy), 55, 34, col.lightened(0.28) if pressed else col)
	# Inner ring highlight
	_draw_ellipse(c, pos + Vector2(0, dy - 2), 38, 22, Color(1.0, 1.0, 1.0, 0.42 if pressed else 0.24))

func _draw_crate(c: Node2D, idx: int) -> void:
	var locked: bool = crates[idx]["locked"]
	var hs := CRATE_SIZE * 0.5
	# Ground shadow
	_draw_ellipse(c, Vector2(0, 10), 48, 20, Color(0.08, 0.12, 0.06, 0.36))
	# 2.5D wooden crate body
	var body_col := Color(0.76, 0.58, 0.30) if not locked else Color(0.56, 0.84, 0.46)
	var top_col := body_col.lightened(0.20)
	var rim_col := body_col.darkened(0.32)
	c.draw_rect(Rect2(-hs, -hs - 16, CRATE_SIZE, CRATE_SIZE), body_col)
	c.draw_rect(Rect2(-hs, -hs - 28, CRATE_SIZE, 20), top_col)
	c.draw_rect(Rect2(-hs, -hs - 28, CRATE_SIZE, CRATE_SIZE + 12), rim_col, false, 4.0)
	# Cross plank
	c.draw_line(Vector2(-hs + 8, -hs - 8), Vector2(hs - 8, hs - 24), rim_col, 4.0)
	c.draw_line(Vector2(hs - 8, -hs - 8), Vector2(-hs + 8, hs - 24), rim_col, 4.0)

func _draw_switch(c: Node2D, idx: int) -> void:
	var active: bool = switches[idx]["active"]
	_draw_ellipse(c, Vector2(0, 8), 38, 16, Color(0.08, 0.12, 0.06, 0.34))
	# Pedestal
	c.draw_rect(Rect2(-24, -42, 48, 46), Color(0.62, 0.44, 0.28))
	c.draw_rect(Rect2(-24, -42, 48, 46), Color(0.38, 0.24, 0.14), false, 3.0)
	# Lever arm + glowing orb
	var ang := -0.45 if not active else 0.45
	var tip := Vector2(sin(ang) * 42.0, -42.0 - cos(ang) * 42.0)
	c.draw_line(Vector2(0, -42), tip, Color(0.45, 0.30, 0.18), 8.0)
	var orb_col := Color(0.42, 0.96, 0.54) if active else Color(1.0, 0.48, 0.38)
	c.draw_circle(tip, 15.0, orb_col)
	c.draw_circle(tip + Vector2(-4, -4), 5.0, Color(1, 1, 1, 0.75))

func _draw_beacon(c: Node2D, idx: int) -> void:
	var lit: bool = beacons[idx]["lit"]
	_draw_ellipse(c, Vector2(0, 8), 36, 16, Color(0.08, 0.12, 0.06, 0.34))
	# Stone/wood pillar
	c.draw_rect(Rect2(-18, -76, 36, 80), Color(0.76, 0.74, 0.82))
	c.draw_rect(Rect2(-18, -76, 36, 80), Color(0.46, 0.42, 0.56), false, 3.0)
	# Crystal lamp top
	var glow_col := Color(1.0, 0.92, 0.44) if lit else Color(0.56, 0.62, 0.74)
	if lit:
		c.draw_circle(Vector2(0, -90), 38.0, Color(1.0, 0.92, 0.44, 0.30))
	c.draw_circle(Vector2(0, -90), 20.0, glow_col)
	c.draw_arc(Vector2(0, -90), 20.0, 0, TAU, 20, Color.WHITE, 3.0)

func _draw_cage_and_accessory(c: Node2D) -> void:
	# Cute per-stage animal accessory above animal head
	var acc := str(level_info.get("accessory", "none"))
	var head_y := -128.0 - (absf(sin(elapsed * (6.5 if state == "cleared" else 2.6))) * (28.0 if state == "cleared" else 6.0))
	if acc == "halo":
		c.draw_arc(Vector2(0, head_y - 14), 24.0, 0, TAU, 24, Color(1.0, 0.92, 0.42, 0.92), 4.0)
	elif acc == "crown":
		var pts := PackedVector2Array([Vector2(-18, head_y), Vector2(-14, head_y - 18), Vector2(-4, head_y - 8), Vector2(0, head_y - 22), Vector2(4, head_y - 8), Vector2(14, head_y - 18), Vector2(18, head_y)])
		c.draw_colored_polygon(pts, Color(1.0, 0.84, 0.24))
	elif acc == "star_hat":
		c.draw_circle(Vector2(0, head_y - 10), 12.0, Color(1.0, 0.86, 0.30))
	elif acc == "bow":
		c.draw_circle(Vector2(-10, head_y - 2), 9.0, Color(1.0, 0.48, 0.66))
		c.draw_circle(Vector2(10, head_y - 2), 9.0, Color(1.0, 0.48, 0.66))
		c.draw_circle(Vector2(0, head_y - 2), 5.0, Color(1.0, 0.82, 0.88))

	# 2.5D Wooden Slat Cage (lifts & fades away smoothly when opened!)
	var alpha := clampf(1.0 - cage_open_anim, 0.0, 1.0)
	if alpha > 0.02:
		var lift := -cage_open_anim * 90.0
		var wood := Color(0.62, 0.38, 0.18, alpha)
		var wood_hi := Color(0.80, 0.56, 0.30, alpha)
		# Roof frame
		c.draw_rect(Rect2(-62, -162 + lift, 124, 16), wood_hi)
		c.draw_rect(Rect2(-62, -162 + lift, 124, 16), wood, false, 3.0)
		# Vertical slats
		for sx in [-52, -26, 0, 26, 52]:
			c.draw_rect(Rect2(sx - 4, -146 + lift, 8, 148), wood_hi)
		# Bottom rail
		c.draw_rect(Rect2(-62, -8 + lift, 124, 14), wood)

	# Floating golden star above cage
	var star_y := -194.0 + sin(elapsed * 3.4) * 8.0
	c.draw_circle(Vector2(0, star_y), 26.0, Color(1.0, 0.92, 0.46, 0.30))
	_draw_star(c, Vector2(0, star_y), 18.0, 8.0, Color(1.0, 0.90, 0.28))

func _draw_star(c: Node2D, center: Vector2, r_out: float, r_in: float, col: Color) -> void:
	var pts := PackedVector2Array()
	for i in range(10):
		var a := -PI * 0.5 + float(i) * PI / 5.0
		var r := r_out if i % 2 == 0 else r_in
		pts.append(center + Vector2(cos(a) * r, sin(a) * r))
	c.draw_colored_polygon(pts, col)

func _draw_beams_and_fx() -> void:
	var c := beam_overlay_layer
	var cage_top: Vector2 = layout["cage_pos"] + Vector2(0, -155)

	# Golden curved energy beams from pressure plates to cage
	if beam_power > 0.02:
		if pink_pressed:
			_draw_curved_beam(c, layout["pink_plate_pos"] + Vector2(0, -14), cage_top, Color(1.0, 0.72, 0.84, beam_power), Color(1.0, 0.94, 0.56, beam_power))
		if blue_pressed:
			_draw_curved_beam(c, layout["blue_plate_pos"] + Vector2(0, -14), cage_top, Color(0.58, 0.88, 1.0, beam_power), Color(1.0, 0.94, 0.56, beam_power))

	# Lit beacon constellation links
	var lit_pts: Array[Vector2] = []
	for b in beacons:
		if b["lit"]:
			lit_pts.append(Vector2(b["pos"]) + Vector2(0, -90))
	for i in range(lit_pts.size() - 1):
		c.draw_line(lit_pts[i], lit_pts[i + 1], Color(1.0, 0.92, 0.44, 0.40), 16.0)
		c.draw_line(lit_pts[i], lit_pts[i + 1], Color(1.0, 0.98, 0.82, 0.92), 6.0)

	# Ambient floating chapter particles (fireflies / petals / stars)
	var pcol: Color = chapter_info.get("particle_color", Color(1.0, 0.96, 0.72, 0.75))
	for p in ambient_particles:
		var py := fmod(float(p["y"]) - elapsed * float(p["spd"]) + GameData.WORLD_H, GameData.WORLD_H)
		var px := float(p["x"]) + sin(elapsed * 1.4 + float(p["phase"])) * 16.0
		var a := 0.35 + 0.50 * (0.5 + 0.5 * sin(elapsed * 2.6 + float(p["phase"])))
		c.draw_circle(Vector2(px, py), float(p["r"]) * 2.0, Color(pcol.r, pcol.g, pcol.b, a * 0.28))
		c.draw_circle(Vector2(px, py), float(p["r"]), Color(pcol.r, pcol.g, pcol.b, a))

	# Celebratory confetti
	for cf in confetti_particles:
		var col: Color = cf["col"]
		col.a = clampf(float(cf["life"]) * 0.7, 0.0, 1.0)
		c.draw_circle(cf["pos"], float(cf["size"]) * 0.5, col)

func _draw_curved_beam(c: Node2D, p0: Vector2, p2: Vector2, glow_col: Color, core_col: Color) -> void:
	var ctrl := (p0 + p2) * 0.5 + Vector2(0, -140.0)
	var pts := PackedVector2Array()
	for i in range(25):
		var t := float(i) / 24.0
		var omt := 1.0 - t
		pts.append(omt * omt * p0 + 2.0 * omt * t * ctrl + t * t * p2)
	c.draw_polyline(pts, Color(glow_col.r, glow_col.g, glow_col.b, glow_col.a * 0.35), 24.0, true)
	c.draw_polyline(pts, glow_col, 11.0, true)
	c.draw_polyline(pts, core_col, 4.5, true)

func _draw_bubbles() -> void:
	var c := bubble_layer
	# Active character indicator arrow + cute speech bubble (heart for Xinxin, star for Xingxing)
	for i in range(2):
		var bpos := char_pos[i] + Vector2(0, -238.0 + sin(elapsed * 3.8 + float(i)) * 6.0)
		if i == active_char:
			c.draw_circle(bpos, 22.0, Color(1.0, 1.0, 1.0, 0.94))
			var ring := Color(1.0, 0.45, 0.62) if i == 0 else Color(0.32, 0.74, 1.0)
			c.draw_arc(bpos, 22.0, 0, TAU, 24, ring, 3.5)
			if i == 0:
				# Cute pink heart
				c.draw_circle(bpos + Vector2(-5, -2), 6.0, ring)
				c.draw_circle(bpos + Vector2(5, -2), 6.0, ring)
				c.draw_colored_polygon(PackedVector2Array([bpos + Vector2(-11, 0), bpos + Vector2(11, 0), bpos + Vector2(0, 11)]), ring)
			else:
				_draw_star(c, bpos, 12.0, 5.5, Color(1.0, 0.80, 0.22))

# ==============================================================================
# Modals (Pause, Victory, Timeout)
# ==============================================================================
func _clear_modal() -> void:
	for ch in modal_overlay.get_children():
		ch.queue_free()

func _open_pause_modal(from_remote: bool = false) -> void:
	# P15：只有遊戲進行中才能暫停（過關、時間到之後不行）
	if state != "playing":
		return
	# P6：連線時暫停同步給夥伴
	if NetworkManager.is_connected_peer and not from_remote:
		NetworkManager.send_msg("pause", {"on": true })
	state = "paused"
	_clear_modal()
	modal_overlay.visible = true

	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	modal_overlay.add_child(center)

	var card := PanelContainer.new()
	card.custom_minimum_size = Vector2(540, 0)
	card.add_theme_stylebox_override("panel", UiTheme.box(Color(1.0, 0.97, 0.91), Color(0.86, 0.68, 0.44), 32, 24, 22, 3))
	center.add_child(card)

	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 14)
	card.add_child(vb)
	vb.add_child(UiTheme.make_label("夥伴按了暫停" if from_remote else "遊戲暫停", 34, true, Color(0.36, 0.20, 0.10), HORIZONTAL_ALIGNMENT_CENTER))
	vb.add_child(UiTheme.make_label("%s  %s  （解法 %s）" % [level_info["code"], level_info["name"], layout["seed_tag"]], 20, false, Color(0.50, 0.34, 0.20), HORIZONTAL_ALIGNMENT_CENTER))

	var b_res := UiTheme.make_button("繼續冒險", Color(0.62, 0.90, 0.56), Color(0.16, 0.34, 0.14), 24, 66)
	b_res.pressed.connect(func():
		AudioManager.play_sfx("btn")
		modal_overlay.visible = false
		state = "playing"
		if NetworkManager.is_connected_peer:
			NetworkManager.send_msg("pause", {"on": false })
	)
	vb.add_child(b_res)

	var b_retry := UiTheme.make_button("重玩本關（保留同一題）", Color(1.0, 0.84, 0.42), Color(0.34, 0.20, 0.08), 22, 62)
	b_retry.pressed.connect(func():
		AudioManager.play_sfx("btn")
		retry_same_seed_requested.emit(level_id, level_seed)
	)
	vb.add_child(b_retry)

	var b_set := UiTheme.make_button("系統設定（操作／音量）", Color(0.86, 0.92, 1.0), Color(0.18, 0.30, 0.46), 22, 62)
	b_set.pressed.connect(func():
		AudioManager.play_sfx("btn")
		open_settings_requested.emit()
	)
	vb.add_child(b_set)

	var b_sel := UiTheme.make_button("回到選關（下次換新解法）", Color(0.96, 0.86, 0.78), Color(0.36, 0.20, 0.12), 22, 62)
	b_sel.pressed.connect(func():
		AudioManager.play_sfx("btn")
		back_to_select_requested.emit()
	)
	vb.add_child(b_sel)

func _open_clear_modal(used_sec: int) -> void:
	_clear_modal()
	modal_overlay.visible = true

	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	modal_overlay.add_child(center)

	var card := PanelContainer.new()
	card.custom_minimum_size = Vector2(560, 0)
	card.add_theme_stylebox_override("panel", UiTheme.box(Color(1.0, 0.98, 0.92), Color(0.96, 0.76, 0.28), 32, 24, 22, 4))
	center.add_child(card)

	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 14)
	card.add_child(vb)
	vb.add_child(UiTheme.make_label("★ 過關成功！救出%s！ ★" % level_info["animal"], 30, true, Color(0.76, 0.42, 0.08), HORIZONTAL_ALIGNMENT_CENTER))
	vb.add_child(UiTheme.make_label("通關用時：%02d:%02d  ｜  解法 %s" % [used_sec / 60, used_sec % 60, layout["seed_tag"]], 21, true, Color(0.30, 0.46, 0.20), HORIZONTAL_ALIGNMENT_CENTER))
	vb.add_child(UiTheme.make_label(str(level_info["animal_bio"]), 18, false, Color(0.44, 0.30, 0.18), HORIZONTAL_ALIGNMENT_CENTER))

	if level_id < GameData.LEVELS.size():
		var b_next := UiTheme.make_button("前進下一關 →", Color(0.62, 0.90, 0.56), Color(0.16, 0.34, 0.14), 24, 68)
		b_next.pressed.connect(func():
			AudioManager.play_sfx("btn")
			next_level_requested.emit(level_id + 1)
		)
		vb.add_child(b_next)

	var b_sel := UiTheme.make_button("回到選關畫面", Color(0.98, 0.84, 0.44), Color(0.32, 0.18, 0.08), 22, 62)
	b_sel.pressed.connect(func():
		AudioManager.play_sfx("btn")
		back_to_select_requested.emit()
	)
	vb.add_child(b_sel)

func _open_timeout_modal() -> void:
	_clear_modal()
	modal_overlay.visible = true

	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	modal_overlay.add_child(center)

	var card := PanelContainer.new()
	card.custom_minimum_size = Vector2(540, 0)
	card.add_theme_stylebox_override("panel", UiTheme.box(Color(1.0, 0.96, 0.94), Color(0.90, 0.44, 0.38), 32, 24, 22, 4))
	center.add_child(card)

	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 14)
	card.add_child(vb)
	vb.add_child(UiTheme.make_label("時間到囉！再試一次吧", 32, true, Color(0.76, 0.24, 0.18), HORIZONTAL_ALIGNMENT_CENTER))
	vb.add_child(UiTheme.make_label("別氣餒！按「再試一次」會保留同一組機關配置（%s），方便姊弟再挑戰一次！" % layout["seed_tag"], 18, false, Color(0.46, 0.28, 0.22), HORIZONTAL_ALIGNMENT_CENTER))

	var b_retry := UiTheme.make_button("再試一次（同一題）", Color(0.98, 0.80, 0.38), Color(0.32, 0.18, 0.08), 24, 68)
	b_retry.pressed.connect(func():
		AudioManager.play_sfx("btn")
		# Strict v2 rule: keep exact same level_seed!
		retry_same_seed_requested.emit(level_id, level_seed)
	)
	vb.add_child(b_retry)

	var b_sel := UiTheme.make_button("回到選關（重進換新題）", Color(0.94, 0.90, 0.84), Color(0.36, 0.22, 0.14), 22, 60)
	b_sel.pressed.connect(func():
		AudioManager.play_sfx("btn")
		back_to_select_requested.emit()
	)
	vb.add_child(b_sel)

# ==============================================================================
# Co-op WebRTC Message Handler
# ==============================================================================
func _on_net_msg(msg: Dictionary) -> void:
	var t := str(msg.get("t", ""))
	var d: Dictionary = msg.get("d", {})
	if t == "pos":
		var c := int(d.get("c", 1 - active_char))
		if c != active_char:
			# P17：不直接瞬移，交給 _update_remote_char 平滑移動並播走路動畫
			remote_target = Vector2(float(d.get("x", char_pos[c].x)), float(d.get("y", char_pos[c].y)))
			if not has_remote_target:
				char_pos[c] = remote_target
			has_remote_target = true
			char_facing_left[c] = bool(d.get("fl", false))
	elif t == "seq":
		var lit_arr: Array = d.get("lit", [])
		for i in range(mini(lit_arr.size(), seq_pads.size())):
			seq_pads[i]["lit"] = bool(lit_arr[i])
		seq_progress = clampi(int(d.get("p", 0)), 0, seq_order.size())
		_recompute_mechanisms()
	elif t == "clear":
		if state == "playing" or state == "paused" or state == "net_wait":
			modal_overlay.visible = false
			state = "playing"
			_trigger_clear(int(d.get("used", -1)))
	elif t == "timeout":
		if state == "playing" or state == "paused" or state == "net_wait":
			modal_overlay.visible = false
			state = "playing"
			time_left = 0.0
			_trigger_timeout()
	elif t == "time":
		if not NetworkManager.is_host and state == "playing":
			time_left = maxf(0.0, float(d.get("left", time_left)))
	elif t == "pause":
		if bool(d.get("on", false)):
			_open_pause_modal(true)
		elif state == "paused":
			modal_overlay.visible = false
			state = "playing"
	elif t == "sync_state":
		_apply_snapshot(d)
	elif t == "hand":
		holding_hands = bool(d.get("on", false))
		btn_hand.text = "牽手中 ♥" if holding_hands else "牽手跟隨"
	elif t == "sw":
		var idx := int(d.get("id", 0))
		if idx >= 0 and idx < switches.size():
			switches[idx]["active"] = true
			_recompute_mechanisms()
	elif t == "beacon":
		var idx := int(d.get("id", 0))
		if idx >= 0 and idx < beacons.size():
			beacons[idx]["lit"] = true
			_recompute_mechanisms()
	elif t == "crate":
		var idx := int(d.get("id", 0))
		if idx >= 0 and idx < crates.size():
			crates[idx]["pos"] = Vector2(float(d.get("x", 0)), float(d.get("y", 0)))
			crates[idx]["locked"] = bool(d.get("lk", false))
			_recompute_mechanisms()

# ==============================================================================
# Preview Helper for Automated Visual Inspection (--preview-shots)
# ==============================================================================
func setup_preview_pose(show_overview: bool = true) -> void:
	preview_frozen = true
	intro_overview_timer = 0.0
	overview_mode = show_overview
	btn_cam.text = "跟隨" if overview_mode else "全景"
	# Place siblings dynamically near plates / mechanisms so screenshot showcases rich 2.5D gameplay
	char_pos[0] = layout["pink_plate_pos"] + Vector2(-12, 8)
	char_pos[1] = layout["blue_plate_pos"] + Vector2(12, 8)
	char_facing_left[0] = false
	char_facing_left[1] = true
	pink_pressed = true
	blue_pressed = true
	pink_depress = 1.0
	blue_depress = 1.0
	beam_power = 0.95
	ripple_pos = (char_pos[0] + char_pos[1]) * 0.5 + Vector2(0, 75)
	ripple_t = 0.25
	for b in beacons:
		b["lit"] = true
	if cam:
		if overview_mode:
			cam.position = Vector2(GameData.WORLD_W * 0.5, GameData.WORLD_H * 0.5)
			cam.zoom = Vector2(0.50, 0.50)
		else:
			cam.position = (char_pos[0] + char_pos[1]) * 0.5 + Vector2(0, -60)
			cam.zoom = Vector2(0.88, 0.88)
	_update_visuals(0.016)


# ===== 連線同步（P3／P7）=====

func _is_authority() -> bool:
	return not NetworkManager.is_connected_peer or NetworkManager.is_host

func _send_seq_state() -> void:
	if not NetworkManager.is_connected_peer:
		return
	var lit_arr: Array = []
	for sp in seq_pads:
		lit_arr.append(bool(sp["lit"]))
	NetworkManager.send_msg("seq", {"p": seq_progress, "lit": lit_arr })

func _update_remote_char(delta: float) -> void:
	if not NetworkManager.is_connected_peer or not has_remote_target:
		return
	var o:= 1 - active_char
	var diff:= remote_target - char_pos[o]
	if diff.length() > 320.0:
		char_pos[o] = remote_target
		char_vel[o] = Vector2.ZERO
		return
	var step:= diff * clampf(delta * 12.0, 0.0, 1.0)
	char_pos[o] += step
	char_vel[o] = step / maxf(delta, 0.001)
	if char_vel[o].length() > 12.0:
		char_walk_phase[o] += delta * 13.0

func _make_snapshot() -> Dictionary:
	var sw: Array = []
	for x in switches:
		sw.append(bool(x["active"]))
	var bc: Array = []
	for x in beacons:
		bc.append(bool(x["lit"]))
	var cr: Array = []
	for x in crates:
		cr.append([x["pos"].x, x["pos"].y, bool(x["locked"])])
	var lit_arr: Array = []
	for x in seq_pads:
		lit_arr.append(bool(x["lit"]))
	return {"sw": sw, "bc": bc, "cr": cr, "p": seq_progress, "lit": lit_arr, "t": time_left, "h": holding_hands }

func _apply_snapshot(d: Dictionary) -> void:
	var sw: Array = d.get("sw", [])
	for i in range(mini(sw.size(), switches.size())):
		switches[i]["active"] = bool(sw[i])
	var bc: Array = d.get("bc", [])
	for i in range(mini(bc.size(), beacons.size())):
		beacons[i]["lit"] = bool(bc[i])
	var cr: Array = d.get("cr", [])
	for i in range(mini(cr.size(), crates.size())):
		var row: Array = cr[i]
		if row.size() >= 3:
			crates[i]["pos"] = Vector2(float(row[0]), float(row[1]))
			crates[i]["locked"] = bool(row[2])
	var lit_arr: Array = d.get("lit", [])
	for i in range(mini(lit_arr.size(), seq_pads.size())):
		seq_pads[i]["lit"] = bool(lit_arr[i])
	seq_progress = clampi(int(d.get("p", seq_progress)), 0, seq_order.size())
	time_left = maxf(0.0, float(d.get("t", time_left)))
	holding_hands = bool(d.get("h", holding_hands))
	btn_hand.text = "牽手中 ♥" if holding_hands else "牽手跟隨"
	_recompute_mechanisms()

func _on_peer_disconnected(reason: String) -> void:
	if reason == "waiting_reconnect":
		_open_net_wait_modal(60)
	else:
		_on_partner_gone(reason)

func _on_reconnect_tick(seconds_left: int) -> void:
	if net_wait_lbl != null and is_instance_valid(net_wait_lbl):
		net_wait_lbl.text = "等待夥伴重新連線… 剩 %d 秒" % seconds_left

func _on_reconnect_timeout() -> void:
	_on_partner_gone("超過 60 秒沒有重新連線")

func _on_partner_back() -> void:
	if not NetworkManager.is_connected_peer:
		return
	if state == "net_wait":
		modal_overlay.visible = false
		net_wait_lbl = null
		state = "playing"
	# 房主把目前機關狀態整包送給加入方，避免斷線期間不同步
	if NetworkManager.is_host:
		NetworkManager.send_msg("sync_state", _make_snapshot())

func _open_net_wait_modal(seconds_left: int) -> void:
	if state != "playing" and state != "paused" and state != "net_wait":
		return
	state = "net_wait"
	_clear_modal()
	modal_overlay.visible = true

	var center:= CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	modal_overlay.add_child(center)
	var card:= PanelContainer.new()
	card.custom_minimum_size = Vector2(540, 0)
	card.add_theme_stylebox_override("panel", UiTheme.box(Color(0.95, 0.97, 1.0), Color(0.5, 0.7, 0.92), 32, 24, 22, 4))
	center.add_child(card)
	var vb:= VBoxContainer.new()
	vb.add_theme_constant_override("separation", 14)
	card.add_child(vb)
	vb.add_child(UiTheme.make_label("夥伴連線中斷", 32, true, Color(0.18, 0.32, 0.5), HORIZONTAL_ALIGNMENT_CENTER))
	net_wait_lbl = UiTheme.make_label("等待夥伴重新連線… 剩 %d 秒" % seconds_left, 22, true, Color(0.3, 0.42, 0.56), HORIZONTAL_ALIGNMENT_CENTER)
	vb.add_child(net_wait_lbl)
	vb.add_child(UiTheme.make_label("倒數已暫停，夥伴回來後會自動繼續。", 18, false, Color(0.4, 0.46, 0.54), HORIZONTAL_ALIGNMENT_CENTER))
	var b_solo:= UiTheme.make_button("不等了，改單人繼續", Color(0.98, 0.84, 0.42), Color(0.34, 0.2, 0.08), 22, 62)
	b_solo.pressed.connect(func():
		AudioManager.play_sfx("btn")
		NetworkManager.disconnect_room(false)
		_switch_to_solo()
		modal_overlay.visible = false
		net_wait_lbl = null
		state = "playing"
	)
	vb.add_child(b_solo)
	var b_sel:= UiTheme.make_button("回到選關", Color(0.94, 0.9, 0.84), Color(0.36, 0.22, 0.14), 22, 60)
	b_sel.pressed.connect(func():
		AudioManager.play_sfx("btn")
		NetworkManager.disconnect_room(false)
		back_to_select_requested.emit()
	)
	vb.add_child(b_sel)

func _on_partner_gone(reason: String) -> void:
	_switch_to_solo()
	if state != "playing" and state != "paused" and state != "net_wait":
		return
	state = "net_wait"
	net_wait_lbl = null
	_clear_modal()
	modal_overlay.visible = true

	var center:= CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	modal_overlay.add_child(center)
	var card:= PanelContainer.new()
	card.custom_minimum_size = Vector2(540, 0)
	card.add_theme_stylebox_override("panel", UiTheme.box(Color(1.0, 0.96, 0.94), Color(0.9, 0.56, 0.44), 32, 24, 22, 4))
	center.add_child(card)
	var vb:= VBoxContainer.new()
	vb.add_theme_constant_override("separation", 14)
	card.add_child(vb)
	vb.add_child(UiTheme.make_label("夥伴已離線", 32, true, Color(0.7, 0.28, 0.2), HORIZONTAL_ALIGNMENT_CENTER))
	vb.add_child(UiTheme.make_label("（%s）已切換成單人模式，可用「切換」按鈕操作兩個角色。" % reason, 19, false, Color(0.46, 0.3, 0.22), HORIZONTAL_ALIGNMENT_CENTER))
	var b_go:= UiTheme.make_button("單人繼續", Color(0.62, 0.9, 0.56), Color(0.16, 0.34, 0.14), 22, 62)
	b_go.pressed.connect(func():
		AudioManager.play_sfx("btn")
		modal_overlay.visible = false
		state = "playing"
	)
	vb.add_child(b_go)
	var b_sel:= UiTheme.make_button("回到選關", Color(0.94, 0.9, 0.84), Color(0.36, 0.22, 0.14), 22, 60)
	b_sel.pressed.connect(func():
		AudioManager.play_sfx("btn")
		back_to_select_requested.emit()
	)
	vb.add_child(b_sel)

func _switch_to_solo() -> void:
	has_remote_target = false
	NetworkManager.in_game_session = false
	if btn_switch_char:
		btn_switch_char.disabled = false
		btn_switch_char.text = "切換：" + ("芯芯" if active_char == 0 else "星星")
