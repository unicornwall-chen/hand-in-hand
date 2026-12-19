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
var play_time: float = 0.0  # P22：改成正數計時（時間到不算失敗，依時間給星星）
var elapsed: float = 0.0
var state: String = "playing" # playing, paused, cleared, timeout
var active_char: int = 0 # 0 = 芯芯, 1 = 星星
var holding_hands: bool = false
var overview_mode: bool = true
var intro_overview_timer: float = 3.4  # P22：開場先看最上面的島（動物求救），再移到姊弟身上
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

# ===== P22：多座浮島、彩虹橋、碎片、台詞 =====
var zones: int = 1
var zone_centers: Array[Vector2] = []
var world_h: float = 2560.0
var sky_bridges: Array[Dictionary] = []  # {from, y_bottom, y_top, open, anim}
var shards: Array[Dictionary] = []  # {id, pos, under_crate, got}
var visited_zone: int = 0
var last_zone: int = 0
var banner_panel: PanelContainer = null
var banner_lbl: Label = null
var banner_t: float = 0.0
var block_msg_t: float = 0.0
var star_lbl: Label = null

# ===== 挑戰版 =====
var challenge: bool = false
var door: Dictionary = {}          # {zone, y, plate, switch_id}
var door_pressed: bool = false
var door_anim: float = 0.0
var logs: Array[Dictionary] = []
var log_nodes: Array[Node2D] = []
var hazards: Array[Dictionary] = []
var hazard_nodes: Array[Node2D] = []
var mirror: Dictionary = {}        # {source, nodes, target, correct, rot}
var mirror_nodes: Array[Node2D] = []
var mirror_done: bool = false
var char_stun: Array[float] = [0.0, 0.0]
var char_knock: Array[Vector2] = [Vector2.ZERO, Vector2.ZERO]
var remote_intent: Vector2 = Vector2.ZERO  # 夥伴手機上「想走的方向」（推重木箱用）
var char_on_pad: Array[int] = [-1, -1]
var code_show_t: float = 0.0
var code_seen_final: bool = false
var heavy_msg_t: float = 0.0
const SYNC_WINDOW_NET: float = 2.5
const SYNC_WINDOW_SOLO: float = 4.0
const DOOR_GAP: float = 120.0

# 拉木箱：按「互動機關」抓住旁邊的木箱，往後走就能拉；再按一次放開
var grab: Array[int] = [-1, -1]
var grab_off: Array[Vector2] = [Vector2.ZERO, Vector2.ZERO]
var heavy_pull_on: Dictionary = {}   # 重木箱 index → 兩人一起抓住時的相對位置
var pull_msg_t: float = 0.0
const GRAB_DIST: float = 125.0

# 提示：預設隱藏，按「提示」才顯示要做什麼（設定裡可改成一直顯示）
var hint_t: float = 0.0
var hint_uses: int = 0
var stuck_t: float = 0.0
var stuck_nudged: bool = false

func setup(p_level_id: int, p_seed: int, p_challenge: bool = false) -> void:
	level_id = p_level_id
	level_seed = p_seed
	challenge = p_challenge
	level_info = GameData.get_level(level_id)
	chapter_info = GameData.get_chapter(int(level_info["chapter"]))
	layout = GameData.generate_level_layout(level_id, level_seed, challenge)

func _ready() -> void:
	play_time = 0.0
	zones = int(layout.get("zones", 1))
	world_h = float(layout.get("world_h", GameData.WORLD_H))
	zone_centers.clear()
	for zc in layout.get("zone_centers", [GameData.ISLAND_CENTER]):
		zone_centers.append(Vector2(zc))
	sky_bridges.clear()
	for sb in layout.get("sky_bridges", []):
		sky_bridges.append({"from": int(sb["from"]), "y_bottom": float(sb["y_bottom"]), "y_top": float(sb["y_top"]), "open": false, "anim": 0.0})
	shards.clear()
	for sh in layout.get("shards", []):
		shards.append({"id": int(sh["id"]), "pos": Vector2(sh["pos"]), "under_crate": int(sh["under_crate"]), "bridge": int(sh.get("bridge", -1)), "got": false})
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
			"zone": int(c.get("zone", 0)),
			"heavy": bool(c.get("heavy", false)),
			"locked": false,
		})

	switches.clear()
	for s in layout["switches"]:
		switches.append({
			"id": int(s["id"]),
			"pos": Vector2(s["pos"]),
			"purpose": str(s["purpose"]),
			"zone": int(s.get("zone", 0)),
			"lever": bool(s.get("lever", false)),
			"sync": int(s.get("sync", 0)),
			"pulled_at": -99.0,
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

	# 挑戰版機關
	door = layout.get("door", {})
	logs.clear()
	for lg in layout.get("logs", []):
		logs.append(lg)
	hazards.clear()
	for hz in layout.get("hazards", []):
		var h: Dictionary = hz.duplicate()
		h["pos"] = Vector2(h.get("a", h.get("c", Vector2.ZERO)))
		hazards.append(h)
	mirror = {}
	var lm: Dictionary = layout.get("mirrors", {})
	if not lm.is_empty():
		mirror = {"source": Vector2(lm["source"]), "nodes": lm["nodes"], "target": Vector2(lm["target"]), "correct": lm["correct"], "rot": (lm["start"] as Array).duplicate()}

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
	# P22：開場動物求救
	_show_banner("%s：%s" % [level_info["animal"], GameData.animal_plea(level_id)], 4.2)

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
	sky_rect.size = Vector2(GameData.WORLD_W + 1200.0, world_h + 1200.0)
	sky_rect.color = chapter_info.get("sky_color", Color(0.56, 0.82, 0.98))
	sky_rect.z_index = -10
	# P19：天空底色只是背景，不能攔截點擊
	sky_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(sky_rect)

	# 2. Pre-rendered 2.5D clay miniature floating island background (1440x2560 world)
	# P22：每座島一張背景，上下疊放；圖的上下緣淡出到天空色，接縫看不出來；相鄰兩座島左右相反，看起來不重複
	var fade_shader := Shader.new()
	fade_shader.code = "shader_type canvas_item;\nuniform float fade = 0.09;\nvoid fragment() {\n\tvec4 c = texture(TEXTURE, UV);\n\tfloat a = smoothstep(0.0, fade, UV.y) * smoothstep(0.0, fade, 1.0 - UV.y);\n\tCOLOR = vec4(c.rgb, c.a * a);\n}\n"
	for z in range(zones):
		var bgs := Sprite2D.new()
		bgs.texture = load(str(chapter_info["bg_path"]))
		bgs.centered = true
		bgs.position = Vector2(GameData.WORLD_W * 0.5, GameData.WORLD_H * 0.5 + GameData.zone_offset(z, zones))
		bgs.flip_h = bool(layout.get("mirrored", false)) != (z % 2 == 1)
		if bgs.texture:
			var sx := GameData.WORLD_W / float(bgs.texture.get_width())
			var sy := GameData.WORLD_H / float(bgs.texture.get_height())
			bgs.scale = Vector2(sx, sy)
		if zones > 1:
			var mat := ShaderMaterial.new()
			mat.shader = fade_shader
			bgs.material = mat
		bgs.z_index = 0
		add_child(bgs)
		if z == 0:
			bg_sprite = bgs
		# 彩虹橋從島的後面出去：把島後方的房子／樹／燈塔剪下來蓋在橋上面（角色還是畫在最上面）
		if z < zones - 1:
			var occ_tex: Texture2D = load("res://assets/props/occl_ch%d.png" % int(chapter_info["id"]))
			if occ_tex:
				var occ := Sprite2D.new()
				occ.texture = occ_tex
				occ.centered = true
				occ.flip_h = bgs.flip_h
				occ.position = Vector2(GameData.WORLD_W * 0.5, 960.0 - float(occ_tex.get_height()) * 0.5 + GameData.zone_offset(z, zones))
				occ.z_index = 15
				add_child(occ)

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
	xinxin_sprite = _make_walker("char_xinxin", 0.62, {"leg_back": Vector2(92, 284), "leg_front": Vector2(152, 292), "arm_back": Vector2(100, 182), "arm_front": Vector2(184, 184)})
	xinxin_node.add_child(xinxin_sprite)

	xingxing_node = Node2D.new()
	xingxing_node.position = char_pos[1]
	entities_layer.add_child(xingxing_node)
	xingxing_sprite = _make_walker("char_xingxing", 0.58, {"leg_back": Vector2(86, 266), "leg_front": Vector2(126, 264), "arm_back": Vector2(92, 180), "arm_front": Vector2(154, 182)})
	xingxing_sprite.scale.x = -xingxing_sprite.scale.x
	xingxing_node.add_child(xingxing_sprite)

	# Build Cage & Animal
	cage_node = Node2D.new()
	cage_node.position = layout["cage_pos"]
	entities_layer.add_child(cage_node)

	animal_sprite = _make_foot_sprite(str(level_info.get("animal_sprite", chapter_info["animal_sprite"])), ANIMAL_SCALE)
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

	# 挑戰版：滾木頭、搗蛋小動物、反射鏡（跟角色一起依 y 排前後）
	log_nodes.clear()
	for i in range(logs.size()):
		for k in range(int(logs[i]["count"])):
			var ln := Node2D.new()
			ln.draw.connect(_draw_log.bind(ln, i, k))
			entities_layer.add_child(ln)
			log_nodes.append(ln)
	hazard_nodes.clear()
	for i in range(hazards.size()):
		var hn := Node2D.new()
		hn.position = hazards[i]["pos"]
		hn.draw.connect(_draw_hazard.bind(hn, i))
		entities_layer.add_child(hn)
		hazard_nodes.append(hn)
	mirror_nodes.clear()
	if not mirror.is_empty():
		for i in range(5):
			var mn := Node2D.new()
			mn.position = _mirror_point(i)
			mn.draw.connect(_draw_mirror_node.bind(mn, i))
			entities_layer.add_child(mn)
			mirror_nodes.append(mn)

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
	# P22：開場先看最上面那座島（動物在那裡），再慢慢往下移到姊弟身上
	cam.position = Vector2(GameData.WORLD_W * 0.5, GameData.WORLD_H * 0.5 + GameData.zone_offset(zones - 1, zones))
	cam.zoom = Vector2(0.50, 0.50)
	cam.limit_left = 0
	cam.limit_top = 0
	cam.limit_right = int(GameData.WORLD_W)
	cam.limit_bottom = int(world_h)
	cam.enabled = true
	add_child(cam)
	cam.make_current()

# P20：角色拆成後腳、前腳、身體三層，腳以臀部為軸前後擺動
# 圖檔由原角色圖切出（char_xxx_body / _leg_back / _leg_front，與原圖同尺寸），pivot 是臀部在原圖上的座標
# P23：像真人走路：手腳交叉擺動、往前跨的腳會抬起、身體只微微起伏並稍微前傾
const LEG_SWING: float = 0.30  # 腳擺動幅度（弧度）
const ARM_SWING: float = 0.34  # 手擺動幅度（弧度）
const FOOT_LIFT: float = 7.0  # 往前跨時腳抬起的高度（原圖像素）

func _make_walker(base_name: String, sc: float, pivots: Dictionary) -> Node2D:
	var rig := Node2D.new()
	rig.scale = Vector2(sc, sc)
	var body_tex: Texture2D = load("res://assets/sprites/%s_body.png" % base_name)
	var w := float(body_tex.get_width())
	var h := float(body_tex.get_height())
	# 跟原本 _make_foot_sprite 對齊：腳底在節點原點附近
	var top_left := Vector2(-w * 0.5, -h * 0.95)
	# 四肢都畫在身體後面（接縫被身體蓋住）
	for part in ["arm_back", "leg_back", "leg_front", "arm_front"]:
		var pv: Vector2 = pivots[part]
		var ls := Sprite2D.new()
		ls.name = part
		ls.texture = load("res://assets/sprites/%s_%s.png" % [base_name, part])
		ls.centered = false
		ls.offset = -pv
		ls.position = top_left + pv
		ls.set_meta("base_pos", ls.position)
		rig.add_child(ls)
	var body := Sprite2D.new()
	body.name = "body"
	body.texture = body_tex
	body.centered = false
	body.position = top_left
	rig.add_child(body)
	return rig

# s = sin(步伐相位)、c = cos(步伐相位)、k = 動作強度（0＝站好、1＝走路）
func _set_limbs(rig: Node2D, s: float, c: float, k: float) -> void:
	var leg_b: Sprite2D = rig.get_node("leg_back")
	var leg_f: Sprite2D = rig.get_node("leg_front")
	var arm_b: Sprite2D = rig.get_node("arm_back")
	var arm_f: Sprite2D = rig.get_node("arm_front")
	leg_b.rotation = -s * LEG_SWING * k
	leg_f.rotation = s * LEG_SWING * k
	leg_b.position = Vector2(leg_b.get_meta("base_pos")) + Vector2(0, -maxf(0.0, -c) * FOOT_LIFT * k)
	leg_f.position = Vector2(leg_f.get_meta("base_pos")) + Vector2(0, -maxf(0.0, c) * FOOT_LIFT * k)
	# 手跟同一側的腳反方向擺
	arm_b.rotation = s * ARM_SWING * k
	arm_f.rotation = -s * ARM_SWING * k

func _set_leg_swing(rig: Node2D, angle: float) -> void:
	_set_limbs(rig, angle / LEG_SWING, 0.0, 1.0)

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
	for i in range(24 * zones):
		ambient_particles.append({
			"x": rng.randf_range(120.0, GameData.WORLD_W - 120.0),
			"y": rng.randf_range(400.0, world_h - 360.0),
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
	tvb.add_child(UiTheme.make_label("%s  %s%s" % [level_info["code"], level_info["name"], "  ⚡挑戰版" if challenge else ""], 21, true, Color(0.50, 0.18, 0.62) if challenge else Color(0.30, 0.18, 0.08)))
	var seed_note := "解法 %s%s  ｜  救出：%s" % [layout["seed_tag"], " ⇄" if layout["mirrored"] else "", level_info["animal"]]
	tvb.add_child(UiTheme.make_label(seed_note, 14, false, Color(0.50, 0.34, 0.20)))

	# Countdown Timer Pill
	var timer_pill := PanelContainer.new()
	timer_pill.custom_minimum_size = Vector2(126, 0)
	timer_pill.add_theme_stylebox_override("panel", UiTheme.box(Color(1.0, 0.98, 0.93, 0.95), Color(0.86, 0.72, 0.50), 22, 10, 8, 3))
	top_row.add_child(timer_pill)
	var timer_vb := VBoxContainer.new()
	timer_vb.add_theme_constant_override("separation", 0)
	timer_pill.add_child(timer_vb)
	timer_lbl = UiTheme.make_label(_fmt_time(play_time), 24, true, Color(0.24, 0.38, 0.18), HORIZONTAL_ALIGNMENT_CENTER)
	timer_vb.add_child(timer_lbl)
	star_lbl = UiTheme.make_label("★★★", 18, true, Color(0.96, 0.66, 0.10), HORIZONTAL_ALIGNMENT_CENTER)
	timer_vb.add_child(star_lbl)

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

	# 提示按鈕
	var btn_hint := UiTheme.make_button("提示", Color(1.0, 0.95, 0.62, 0.95), Color(0.42, 0.30, 0.04), 18, 56)
	btn_hint.custom_minimum_size.x = 76
	btn_hint.pressed.connect(_on_hint)
	top_row.add_child(btn_hint)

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
	status_lbl = UiTheme.make_label(_build_objective_text(), 17, true, Color(1.0, 0.98, 0.92), HORIZONTAL_ALIGNMENT_CENTER)
	hint_pill.add_child(status_lbl)

	# P22：動物台詞／提示橫幅（幾秒後自動消失）
	banner_panel = PanelContainer.new()
	banner_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	banner_panel.add_theme_stylebox_override("panel", UiTheme.box(Color(1.0, 0.97, 0.86, 0.96), Color(0.96, 0.66, 0.30), 26, 16, 10, 3))
	banner_panel.visible = false
	top_vb.add_child(banner_panel)
	banner_lbl = UiTheme.make_label("", 22, true, Color(0.46, 0.24, 0.10), HORIZONTAL_ALIGNMENT_CENTER)
	banner_panel.add_child(banner_lbl)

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

func _show_banner(text: String, seconds: float = 3.5) -> void:
	if banner_panel == null:
		return
	banner_lbl.text = text
	banner_panel.visible = true
	banner_t = seconds

func _refresh_timer_ui() -> void:
	if timer_lbl == null:
		return
	timer_lbl.text = _fmt_time(play_time)
	var stars := GameData.stars_for(level_id, int(play_time), challenge)
	star_lbl.text = "★".repeat(stars) + "☆".repeat(3 - stars)
	var col := Color(0.24, 0.38, 0.18) if stars == 3 else (Color(0.70, 0.42, 0.08) if stars == 2 else Color(0.46, 0.40, 0.36))
	timer_lbl.add_theme_color_override("font_color", col)

func _fmt_time(sec: float) -> String:
	var s := maxi(0, int(ceil(sec)))
	return "%02d:%02d" % [s / 60, s % 60]

func _hints_hidden() -> bool:
	return str(SaveManager.settings.get("hints", "hidden")) != "always" and hint_t <= 0.0

# 提示文字：隱藏模式下給比較模糊的說法，讓小孩自己發現
func _tip(full: String, vague: String) -> String:
	return vague if _hints_hidden() else full

func _on_hint() -> void:
	if state != "playing":
		return
	AudioManager.play_sfx("btn")
	hint_t = 9.0
	hint_uses += 1
	stuck_t = 0.0
	stuck_nudged = false
	if status_lbl:
		status_lbl.text = _build_objective_text()
	_show_banner("提示：" + _full_objective_text().split("  ｜  碎片")[0], 6.0)

func _build_objective_text() -> String:
	if not _hints_hidden():
		return _full_objective_text()
	# 隱藏提示：只顯示在第幾座島、密碼（密碼本身是機關的一部分）、碎片
	var z := _zone_index_of(char_pos[active_char]) if zone_centers.size() > 0 else 0
	var parts: Array[String] = ["第 %d / %d 座島" % [z + 1, zones]]
	if z == zones - 1 and seq_order.size() > 0 and seq_progress < seq_order.size():
		parts.append("%s (%d/%d)" % [_code_text(), seq_progress, seq_order.size()])
	if shards.size() > 0:
		parts.append("碎片 %d/3" % _shards_got())
	return "  ｜  ".join(parts) + "  ｜  不知道怎麼做？按「提示」"

func _full_objective_text() -> String:
	# P22：顯示目前所在那座島要做的事（字短、7 歲看得懂）
	var z := _zone_index_of(char_pos[active_char]) if zone_centers.size() > 0 else 0
	var shard_txt := "  ｜  碎片 %d/3" % _shards_got() if shards.size() > 0 else ""
	if z < zones - 1:
		var todo: Array[String] = []
		if z == 0 and not bridge_open:
			todo.append("放下橋")
		var crate_left := 0
		var sw_left := 0
		var lever_left := 0
		for c in crates:
			if int(c["zone"]) == z and not c["locked"]:
				crate_left += 1
		for s in switches:
			if int(s["zone"]) == z and not s["active"]:
				if bool(s["lever"]):
					lever_left += 1
				else:
					sw_left += 1
		var heavy_left := false
		for c in crates:
			if int(c["zone"]) == z and not c["locked"] and bool(c["heavy"]):
				heavy_left = true
		if heavy_left:
			todo.append("兩人一起推重木箱")
			crate_left -= 1
		if not door.is_empty() and int(door["zone"]) == z and not _door_fixed():
			todo.append("一人踩黃板開門、另一人進去拉門開關")
			sw_left -= 1
		var sync_left := 0
		for s in switches:
			if int(s["zone"]) == z and int(s["sync"]) > 0 and not s["active"]:
				sync_left += 1
		if sync_left > 0:
			todo.append("兩支拉桿要一起拉（喊 3、2、1！）")
			lever_left -= sync_left
		if crate_left > 0:
			todo.append("推木箱")
		if sw_left > 0:
			todo.append("轉開關")
		if lever_left > 0:
			todo.append("拉彩虹拉桿")
		if todo.is_empty():
			return "牽著手，走彩虹橋到上面的島！" + shard_txt
		return "第 %d 座島：%s" % [z + 1, "、".join(todo)] + shard_txt
	var parts: Array[String] = []
	if not bridge_open:
		parts.append("先開啟中央橋樑")
	if not gate_open:
		parts.append("解鎖北側木柵")
	if seq_order.size() > 0 and seq_progress < seq_order.size():
		parts.append("%s (%d/%d)" % [_code_text(), seq_progress, seq_order.size()])
	if not mirror.is_empty() and not mirror_done:
		parts.append("轉鏡子把燈塔的光送到星柱 %d/3" % _mirror_reach())
	if beacons.size() > 0:
		var lit_c := 0
		for b in beacons:
			if b["lit"]: lit_c += 1
		if lit_c < beacons.size():
			parts.append("點亮星柱/鏡子 %d/%d" % [lit_c, beacons.size()])
	if parts.is_empty():
		parts.append("兩人同時踩粉紅和天藍踏板，救出%s！" % level_info["animal"])
	return "  ｜  ".join(parts) + shard_txt

func _shards_got() -> int:
	var n := 0
	for sh in shards:
		if bool(sh["got"]):
			n += 1
	return n

func _shard_visible(sh: Dictionary) -> bool:
	if bool(sh["got"]):
		return false
	var bi := int(sh["bridge"])
	if bi >= 0 and bi < sky_bridges.size() and float(sky_bridges[bi]["anim"]) < 0.95:
		return false
	var ci := int(sh["under_crate"])
	if ci >= 0 and ci < crates.size():
		# 藏在木箱底下：木箱推開才看得到
		return Vector2(crates[ci]["pos"]).distance_to(sh["pos"]) > 70.0
	return true

func _collect_shard(i: int, from_net: bool = false) -> void:
	if i < 0 or i >= shards.size() or bool(shards[i]["got"]):
		return
	shards[i]["got"] = true
	AudioManager.play_sfx("shard")
	if NetworkManager.is_connected_peer and not from_net:
		NetworkManager.send_msg("shard", {"id": i})
	var n := _shards_got()
	_show_banner("找到星光碎片！%d / 3" % n + ("  全部找到了！" if n == 3 else ""), 2.5)
	if status_lbl:
		status_lbl.text = _build_objective_text()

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
	# P22：在彩虹橋上不能放手
	if holding_hands and (_on_any_bridge(char_pos[0]) or _on_any_bridge(char_pos[1])):
		_block_msg("在彩虹橋上不能放手！")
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
	# 正在拉木箱：再按一次放開
	if grab[active_char] >= 0:
		_set_grab(active_char, -1)
		AudioManager.play_sfx("btn")
		return
	for i in range(switches.size()):
		if not switches[i]["active"] and p.distance_to(switches[i]["pos"]) <= INTERACT_DIST:
			switches[i]["active"] = true
			switches[i]["pulled_at"] = elapsed
			did_any = true
			AudioManager.play_sfx("interact")
			if int(switches[i]["sync"]) > 0 and not _sync_group_done(i):
				_show_banner(_tip("快！另一支拉桿也要馬上拉！", "喀！拉桿動了一下…"), 2.0)
			if NetworkManager.is_connected_peer:
				NetworkManager.send_msg("sw", {"id": i})
	for i in range(beacons.size()):
		if not beacons[i]["lit"] and p.distance_to(beacons[i]["pos"]) <= INTERACT_DIST:
			beacons[i]["lit"] = true
			did_any = true
			AudioManager.play_sfx("interact")
			if NetworkManager.is_connected_peer:
				NetworkManager.send_msg("beacon", {"id": i})
	if not mirror.is_empty() and not mirror_done:
		# 一次只轉最近的那面鏡子
		var best := -1
		var best_d := INTERACT_DIST
		for i in range(3):
			var md := p.distance_to(_mirror_point(i + 1))
			if md <= best_d:
				best_d = md
				best = i
		for i in [best]:
			if i >= 0:
				mirror["rot"][i] = (int(mirror["rot"][i]) + 1) % 4
				did_any = true
				AudioManager.play_sfx("interact")
				if NetworkManager.is_connected_peer:
					NetworkManager.send_msg("mir", {"id": i, "r": int(mirror["rot"][i])})
	if not did_any:
		# 旁邊有木箱：抓住它（往後走就能拉出來）
		var best_c := -1
		var best_cd := INF
		for i in range(crates.size()):
			if crates[i]["locked"]:
				continue
			var cd := p.distance_to(crates[i]["pos"])
			if cd <= GRAB_DIST + (15.0 if bool(crates[i]["heavy"]) else 0.0) and cd < best_cd:
				best_cd = cd
				best_c = i
		if best_c >= 0:
			_set_grab(active_char, best_c)
			AudioManager.play_sfx("handhold")
			_show_banner("抓住木箱了！往後走可以拉，再按一次放開", 2.6)
			return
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
		# P22：正數計時，依時間顯示目前可拿到的星星（時間到不會失敗）
		play_time += delta
		_refresh_timer_ui()
		if banner_t > 0.0:
			banner_t -= delta
			if banner_t <= 0.0 and banner_panel:
				banner_panel.visible = false
		if block_msg_t > 0.0:
			block_msg_t -= delta
		if heavy_msg_t > 0.0:
			heavy_msg_t -= delta
		if pull_msg_t > 0.0:
			pull_msg_t -= delta
		if hint_t > 0.0:
			hint_t -= delta
			if hint_t <= 0.0 and status_lbl:
				status_lbl.text = _build_objective_text()
		stuck_t += delta
		if stuck_t > 75.0 and not stuck_nudged and _hints_hidden():
			stuck_nudged = true
			_show_banner("卡住了嗎？可以按右上角的「提示」喔", 4.0)
		if code_show_t > 0.0:
			code_show_t -= delta
			if code_show_t <= 0.0 and status_lbl:
				status_lbl.text = _build_objective_text()
		for i in range(2):
			char_stun[i] = maxf(0.0, char_stun[i] - delta)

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
					"vx": char_vel[active_char].x,
					"vy": char_vel[active_char].y,
				})
			if NetworkManager.is_host:
				time_sync_accum += delta
				if time_sync_accum >= 1.0:
					time_sync_accum = 0.0
					NetworkManager.send_msg("time", {"left": play_time })

	# Smooth animations
	bridge_anim = move_toward(bridge_anim, 1.0 if bridge_open else 0.0, delta * 2.4)
	for sb in sky_bridges:
		sb["anim"] = move_toward(float(sb["anim"]), 1.0 if bool(sb["open"]) else 0.0, delta * 0.9)
	gate_anim = move_toward(gate_anim, 1.0 if gate_open else 0.0, delta * 2.4)
	door_anim = move_toward(door_anim, 1.0 if _door_open() else 0.0, delta * 3.0)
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
	if char_stun[active_char] > 0.0:
		dir = Vector2.ZERO  # 被搗蛋小動物撞到：暈一下

	# 被推開的位移（兩個角色都要算）
	for i in range(2):
		if char_knock[i].length() > 4.0:
			char_pos[i] = _block_heavy(_clamp_to_island(char_pos[i] + char_knock[i] * delta, char_pos[i], -1), i)
			char_knock[i] = char_knock[i].move_toward(Vector2.ZERO, delta * 2400.0)

	# 拉重木箱時走比較慢
	var spd := MOVE_SPEED
	if grab[active_char] >= 0 and grab[active_char] < crates.size() and bool(crates[grab[active_char]]["heavy"]) and heavy_pull_on.has(grab[active_char]):
		spd = MOVE_SPEED * 0.6
	char_vel[active_char] = dir * spd
	if dir.length() > 0.05:
		char_facing_left[active_char] = dir.x < -0.05
		char_walk_phase[active_char] += delta * 8.0
		var next_p := _clamp_to_island(char_pos[active_char] + char_vel[active_char] * delta, char_pos[active_char], active_char)
		next_p = _block_heavy(next_p, active_char)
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

	_update_grabs(delta)

	# Hand-hold companion follow (in single-player mode)
	if not NetworkManager.is_connected_peer:
		var other := 1 - active_char
		if holding_hands:
			var d := char_pos[active_char] - char_pos[other]
			if d.length() > HAND_HOLD_DIST:
				var fdir := d.normalized()
				char_vel[other] = fdir * (MOVE_SPEED * 0.96)
				char_facing_left[other] = fdir.x < -0.05
				char_walk_phase[other] += delta * 8.0
				char_pos[other] = _block_heavy(_clamp_to_island(char_pos[other] + char_vel[other] * delta, char_pos[other], other), other)
			else:
				char_vel[other] = Vector2.ZERO
		else:
			char_vel[other] = Vector2.ZERO

# P22：可以走的範圍 = 每座島的橢圓 ＋ 已出現的彩虹橋
# who：移動的是哪個角色（0／1），木箱傳 -1；allow_bridge：木箱不能推上彩虹橋
func _clamp_to_island(p: Vector2, prev_p: Vector2, who: int = -1, allow_bridge: bool = true) -> Vector2:
	# 已經在彩虹橋上：左右不能超出橋面（沿著橋滑動，不會卡住）
	if allow_bridge and _on_any_bridge(prev_p):
		p.x = clampf(p.x, GameData.ISLAND_CENTER.x - GameData.SKY_BRIDGE_HALF_W, GameData.ISLAND_CENTER.x + GameData.SKY_BRIDGE_HALF_W)
	if _zone_at(p) < 0:
		var bi := _bridge_at(p) if allow_bridge else -1
		if bi >= 0 and bool(sky_bridges[bi]["open"]):
			# 彩虹橋上：要牽手，而且不能離夥伴太遠
			if who >= 0 and not _can_walk_bridge(who, p, prev_p):
				return prev_p
			p.x = clampf(p.x, GameData.ISLAND_CENTER.x - GameData.SKY_BRIDGE_HALF_W, GameData.ISLAND_CENTER.x + GameData.SKY_BRIDGE_HALF_W)
			return p
		# 1. Elliptical walkable island surface clamp（夾回目前所在的那座島）
		var z := _zone_at(prev_p)
		if z < 0:
			z = _zone_index_of(prev_p)
			if _bridge_at(prev_p) >= 0 and bool(sky_bridges[_bridge_at(prev_p)]["open"]):
				# 本來就在橋上、這一步走出橋外：留在原地
				return prev_p
		var center: Vector2 = zone_centers[z]
		var rel := p - center
		var nx := rel.x / GameData.ISLAND_RX
		var ny := rel.y / GameData.ISLAND_RY
		var d2 := nx * nx + ny * ny
		if d2 > 1.0:
			var s := 1.0 / sqrt(d2)
			p = center + Vector2(rel.x * s, rel.y * s)

	# 2. Central stream barrier when bridge is retracted（第一座島）
	var stream_y := float(layout.get("stream_y", GameData.STREAM_Y))
	if not bridge_open:
		if prev_p.y >= stream_y + 34.0 and p.y < stream_y + 34.0:
			p.y = stream_y + 34.0
		elif prev_p.y <= stream_y - 34.0 and p.y > stream_y - 34.0:
			p.y = stream_y - 34.0

	# 挑戰版：壓板門（關著時整條擋住；開著時只能從中間的門口過）
	if not door.is_empty():
		var dy := float(door["y"])
		var crossing := (prev_p.y >= dy and p.y < dy) or (prev_p.y <= dy and p.y > dy)
		if crossing and (not _door_open() or absf(p.x - GameData.ISLAND_CENTER.x) > DOOR_GAP):
			p.y = dy + (22.0 if prev_p.y >= dy else -22.0)
			if who >= 0 and not _door_open():
				_block_msg(_tip("門關著！要有人踩住黃色壓板才會開", "門打不開…附近有沒有什麼可以踩的？"))

	# 3. North gate barrier when gate is locked（最後一座島）
	var gate_y := float(layout.get("gate_y", GameData.GATE_Y))
	if not gate_open:
		if prev_p.y >= gate_y + 26.0 and p.y < gate_y + 26.0:
			p.y = gate_y + 26.0

	return p

# 點在哪座島的橢圓裡（都不在就回傳 -1）
func _zone_at(p: Vector2) -> int:
	for z in range(zone_centers.size()):
		var rel := p - zone_centers[z]
		var nx := rel.x / GameData.ISLAND_RX
		var ny := rel.y / GameData.ISLAND_RY
		if nx * nx + ny * ny <= 1.0:
			return z
	return -1

# 離哪座島最近（用高度判斷）
func _zone_index_of(p: Vector2) -> int:
	var best := 0
	var best_d := INF
	for z in range(zone_centers.size()):
		var dd := absf(p.y - zone_centers[z].y)
		if dd < best_d:
			best_d = dd
			best = z
	return best

func _bridge_at(p: Vector2) -> int:
	for i in range(sky_bridges.size()):
		var sb: Dictionary = sky_bridges[i]
		if absf(p.x - GameData.ISLAND_CENTER.x) <= GameData.SKY_BRIDGE_HALF_W + 2.0 and p.y <= float(sb["y_bottom"]) + 40.0 and p.y >= float(sb["y_top"]) - 40.0:
			return i
	return -1

func _on_any_bridge(p: Vector2) -> bool:
	return _zone_at(p) < 0 and _bridge_at(p) >= 0

const BRIDGE_PARTNER_DIST: float = 200.0

func _can_walk_bridge(who: int, p: Vector2, prev_p: Vector2) -> bool:
	if not holding_hands:
		_block_msg(_tip("彩虹橋好高！要牽著手才敢走喔", "彩虹橋好高…一個人不敢走"))
		return false
	var other := char_pos[1 - who]
	var nd := p.distance_to(other)
	if nd > BRIDGE_PARTNER_DIST and nd > prev_p.distance_to(other):
		_block_msg("等等夥伴！要一起走")
		return false
	return true

func _block_msg(text: String) -> void:
	if block_msg_t > 0.0:
		return
	block_msg_t = 2.5
	AudioManager.play_sfx("wrong")
	_show_banner(text, 2.2)

func _try_push_crates(old_p: Vector2, new_p: Vector2, delta: float) -> void:
	var move_dir := new_p - old_p
	if move_dir.length() < 0.1:
		return
	for i in range(crates.size()):
		if crates[i]["locked"] or bool(crates[i]["heavy"]) or grab[0] == i or grab[1] == i:
			continue
		var cpos: Vector2 = crates[i]["pos"]
		if new_p.distance_to(cpos) < 74.0:
			var push_v := (cpos - new_p).normalized()
			var next_c := _clamp_to_island(cpos + push_v * (MOVE_SPEED * 0.85 * delta), cpos, -1, false)
			crates[i]["pos"] = next_c
			if next_c.distance_to(crates[i]["target"]) < 42.0:
				crates[i]["pos"] = crates[i]["target"]
				crates[i]["locked"] = true
				AudioManager.play_sfx("interact")
				_recompute_mechanisms()
			if NetworkManager.is_connected_peer:
				NetworkManager.send_msg("crate", {"id": i, "x": crates[i]["pos"].x, "y": crates[i]["pos"].y, "lk": crates[i]["locked"]})

func _recompute_mechanisms() -> void:
	stuck_t = 0.0
	stuck_nudged = false
	if not mirror.is_empty() and not mirror_done and _mirror_reach() >= 3:
		mirror_done = true
		AudioManager.play_sfx("skill")
		_show_banner("燈塔的光照到星柱了！", 3.0)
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
		if not mirror.is_empty() and not mirror_done:
			gate_ok = false
		if gate_ok and not gate_open:
			gate_open = true
			AudioManager.play_sfx("connect")

	# P22：一座島上的機關全部完成 → 通往上一座島的彩虹橋出現
	for sb in sky_bridges:
		if bool(sb["open"]):
			continue
		if _zone_done(int(sb["from"])):
			sb["open"] = true
			AudioManager.play_sfx("skill")
			_show_banner("彩虹橋出現了！牽著手一起走過去吧！", 4.0)

	if status_lbl:
		status_lbl.text = _build_objective_text()

# 某座島上的木箱、開關都完成了沒（第一座島還要中央橋已放下）
func _zone_done(z: int) -> bool:
	if z == 0 and not bridge_open:
		return false
	for c in crates:
		if int(c["zone"]) == z and not c["locked"]:
			return false
	for s in switches:
		if int(s["zone"]) == z and not s["active"]:
			return false
	return true

func _all_prereqs_met() -> bool:
	if not bridge_open or not gate_open:
		return false
	for sb in sky_bridges:
		if not bool(sb["open"]):
			return false
	for c in crates:
		if not c["locked"]: return false
	for s in switches:
		if not s["active"]: return false
	if seq_order.size() > 0 and seq_progress < seq_order.size():
		return false
	for b in beacons:
		if not b["lit"]: return false
	if not mirror.is_empty() and not mirror_done:
		return false
	return true

func _update_puzzles(_delta: float) -> void:
	# Sequence pads check
	# 順序板：「踩上去」那一刻才算（挑戰版密碼同一塊板可能要踩兩次，要先離開再踩）
	var entered: Array[int] = []
	for w in range(2):
		if seq_cooldown > 0.0:
			break  # 冷卻中先不更新，冷卻結束後還站著的新板子才會算
		var on := -1
		for i in range(seq_pads.size()):
			if char_pos[w].distance_to(seq_pads[i]["pos"]) < 48.0:
				on = i
				break
		if on >= 0 and on != char_on_pad[w]:
			entered.append(on)
		char_on_pad[w] = on
	if _is_authority() and seq_order.size() > 0 and seq_progress < seq_order.size() and seq_cooldown <= 0.0:
		for i in entered:
			if i == seq_order[seq_progress]:
				seq_progress += 1
				_refresh_seq_lit()
				seq_cooldown = 0.35
				AudioManager.play_sfx("interact")
				_recompute_mechanisms()
				_send_seq_state()
			elif not challenge and bool(seq_pads[i]["lit"]):
				continue  # 一般版：踩到已經亮的板不算錯
			else:
				# Wrong order -> reset
				seq_progress = 0
				_refresh_seq_lit()
				seq_cooldown = 0.70
				AudioManager.play_sfx("ping")
				if challenge:
					_on_code_wrong()
				if status_lbl:
					status_lbl.text = _build_objective_text()
				_send_seq_state()
			break

	# 挑戰版其他機關
	if challenge:
		_update_challenge(_delta)

	# P22：撿碎片（兩人都可以撿）
	for i in range(shards.size()):
		if _shard_visible(shards[i]):
			if char_pos[0].distance_to(shards[i]["pos"]) < 54.0 or char_pos[1].distance_to(shards[i]["pos"]) < 54.0:
				_collect_shard(i)

	# P22：走到新的島上時顯示橫幅
	var cz := _zone_at(char_pos[active_char])
	if cz >= 0 and cz != last_zone:
		last_zone = cz
		if status_lbl:
			status_lbl.text = _build_objective_text()
		if cz > visited_zone:
			visited_zone = cz
			if cz == zones - 1:
				_show_banner("%s：我在這裡！快來救我！" % level_info["animal"], 3.5)
				if challenge and not code_seen_final:
					code_seen_final = true
					_on_code_wrong(true)
			else:
				_show_banner("來到第 %d 座島！" % (cz + 1), 2.5)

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
	var used_sec := forced_used_sec if forced_used_sec >= 0 else int(round(play_time))
	if NetworkManager.is_connected_peer and _is_authority():
		NetworkManager.send_msg("clear", {"used": used_sec})
	if challenge:
		SaveManager.record_challenge_clear(level_id, used_sec, _shards_got())
	else:
		SaveManager.record_level_clear(level_id, used_sec)
		SaveManager.record_level_shards(level_id, _shards_got())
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
		# P23：走路強度平滑變化（起步、停下不會突然切換）
		var k_key := "walk_k"
		var k: float = float(sp.get_meta(k_key, 0.0))
		k = move_toward(k, 1.0 if moving else 0.0, delta * 6.0)
		sp.set_meta(k_key, k)
		var ph := char_walk_phase[i]
		var s := sin(ph)
		var cph := cos(ph)
		var breath := sin(elapsed * 3.0 + float(i) * 1.4) * 0.018 * (1.0 - k)
		# 身體：雙腳張開時最低、交錯時最高（每一步起伏一次），略往前傾
		var bob := (1.0 - absf(s)) * 4.0 * k
		sp.position = Vector2(0.0, -bob)
		sp.scale = Vector2(base_sc * (1.0 - breath) * flip, base_sc * (1.0 + breath))
		sp.rotation = (0.05 + sin(ph * 2.0) * 0.012) * k * flip
		_set_limbs(sp, s, cph, k)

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
	var ln_i := 0
	for li in range(logs.size()):
		for k in range(int(logs[li]["count"])):
			if ln_i < log_nodes.size():
				log_nodes[ln_i].position = Vector2(_log_x(li, k), float(logs[li]["y"]))
				log_nodes[ln_i].queue_redraw()
			ln_i += 1
	for i in range(hazard_nodes.size()):
		hazards[i]["pos"] = _hazard_pos(i)
		hazard_nodes[i].position = hazards[i]["pos"]
		hazard_nodes[i].queue_redraw()
	for mn in mirror_nodes:
		mn.queue_redraw()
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
		# 全景：看目前所在的那座島（開場前半段看最上面的島）
		var oz := _zone_index_of(char_pos[active_char])
		if intro_overview_timer > 1.7:
			oz = zones - 1
		target_pos = Vector2(GameData.WORLD_W * 0.5, GameData.WORLD_H * 0.5 + GameData.zone_offset(oz, zones))
		target_zoom = Vector2(0.50, 0.50)
	else:
		target_pos = (char_pos[0] + char_pos[1]) * 0.5 if holding_hands else char_pos[active_char]
		# Keep camera nicely centered on the floating island
		target_pos.x = clampf(target_pos.x, 380.0, GameData.WORLD_W - 380.0)
		target_pos.y = clampf(target_pos.y, 680.0, world_h - 680.0)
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

	# P22：島與島之間的彩虹橋（從下往上長出來）；還沒出現時只有閃閃的虛線
	var cx := GameData.ISLAND_CENTER.x
	var hw := GameData.SKY_BRIDGE_HALF_W
	for sb in sky_bridges:
		var yb := float(sb["y_bottom"]) + 30.0
		var yt := float(sb["y_top"]) - 30.0
		var an := float(sb["anim"])
		if an < 0.99:
			# 還沒出現：淡淡的橋影＋閃閃的虛線（告訴小孩這裡會有橋）
			var dash_a := 0.35 + 0.25 * sin(elapsed * 3.0)
			_draw_rainbow_bridge(c, cx, yb, yt, 0.10 + 0.06 * sin(elapsed * 3.0), false)
			var yy := yb
			while yy > yt:
				c.draw_line(Vector2(cx - hw - 22.0, yy), Vector2(cx - hw - 22.0, yy - 26.0), Color(1, 1, 1, dash_a), 4.0)
				c.draw_line(Vector2(cx + hw + 22.0, yy), Vector2(cx + hw + 22.0, yy - 26.0), Color(1, 1, 1, dash_a), 4.0)
				yy -= 52.0
		if an > 0.01:
			# 跟背景圖一樣的黏土彩虹木橋（從下面往上長出來）
			_draw_rainbow_bridge(c, cx, yb, yb - (yb - yt) * an, 1.0, an > 0.98)

	# 1. Central retractable bridge overlay (if level has retractable bridge)
	if not bool(layout.get("bridge_starts_open", true)):
		var bp: Vector2 = layout["bridge_pos"]
		var cb_h := 150.0
		var cb_y := bp.y + cb_h * 0.5
		if bridge_anim < 0.99:
			# Barrier posts & caution rope when retracted
			c.draw_line(bp + Vector2(-460, 0), bp + Vector2(460, 0), Color(0.98, 0.55, 0.30, 0.45 * (1.0 - bridge_anim)), 8.0)
			_draw_rainbow_bridge(c, bp.x, cb_y, cb_y - cb_h, 0.12 + 0.06 * sin(elapsed * 3.0), false)
		if bridge_anim > 0.02:
			_draw_rainbow_bridge(c, bp.x, cb_y, cb_y - cb_h * bridge_anim, 1.0, bridge_anim > 0.98)

	# 2. North wooden gate barrier (if level has gate)
	if bool(layout.get("has_gate", false)) and gate_anim < 0.98:
		var gp: Vector2 = layout["gate_pos"]
		var alpha := 1.0 - gate_anim
		var half_gap := 150.0 * gate_anim
		# P23：立體木柵（左右各 3 段往兩邊滑開）＋中間金色鎖頭
		var seg_w := 1.6 * float(PROP_SIZE["fence"])
		for k in range(3):
			_draw_prop(c, "fence", Vector2(gp.x - 14.0 - half_gap - seg_w * (float(k) + 0.5), gp.y + 10.0), Color(1, 1, 1, alpha))
			_draw_prop(c, "fence", Vector2(gp.x + 14.0 + half_gap + seg_w * (float(k) + 0.5), gp.y + 10.0), Color(1, 1, 1, alpha))
		_draw_prop(c, "lock", gp + Vector2(0, 14.0 - gate_anim * 60.0), Color(1, 1, 1, alpha))

	# 挑戰版：壓板門、同步拉桿、滾木頭跑道
	if challenge:
		_draw_challenge_ground(c)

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
			# P23：立體順序板（紅愛心／藍水滴／黃星星／紫月亮），顏色名寫在下面
			_draw_ellipse(c, pp + Vector2(0, 8), 58, 34, Color(0.10, 0.12, 0.08, 0.30))
			if sp["lit"]:
				_draw_ellipse(c, pp, 66, 42, Color(1.0, 0.96, 0.70, 0.45 + 0.15 * sin(elapsed * 5.0)))
			var pad_names := ["seq_red", "seq_blue", "seq_yellow", "seq_purple"]
			_draw_prop(c, pad_names[clampi(int(sp["idx"]), 0, 3)], pp + Vector2(0, 4), Color(1.25, 1.25, 1.15) if sp["lit"] else Color.WHITE)
			var lp := pp + Vector2(-12, 58)
			c.draw_string_outline(UiTheme.bold(), lp, str(sp["label"]), HORIZONTAL_ALIGNMENT_LEFT, -1, 24, 6, Color(0.25, 0.16, 0.10, 0.9))
			c.draw_string(UiTheme.bold(), lp, str(sp["label"]), HORIZONTAL_ALIGNMENT_LEFT, -1, 24, col.lightened(0.35))

	# 5. Twin Glowing Pressure Plates (Pink + Sky Blue)
	_draw_pressure_plate(c, layout["pink_plate_pos"], Color(1.0, 0.45, 0.62), pink_pressed, pink_depress)
	_draw_pressure_plate(c, layout["blue_plate_pos"], Color(0.32, 0.76, 1.0), blue_pressed, blue_depress)

	# P22：星光碎片（閃亮的小星星，上下浮動）
	for sh in shards:
		if _shard_visible(sh):
			# P23：立體水晶星（上下浮動、發光、閃爍十字光）
			var sp: Vector2 = Vector2(sh["pos"]) + Vector2(0, -34.0 + sin(elapsed * 3.2 + float(sh["id"])) * 7.0)
			var tw := 0.6 + 0.4 * sin(elapsed * 6.0 + float(sh["id"]) * 2.0)
			_draw_ellipse(c, Vector2(sh["pos"]) + Vector2(0, 6), 22, 9, Color(0.10, 0.14, 0.10, 0.25))
			c.draw_circle(sp, 40.0, Color(0.55, 0.85, 1.0, 0.18 * tw))
			c.draw_circle(sp, 26.0, Color(0.75, 0.95, 1.0, 0.25 * tw))
			_draw_prop(c, "shard", sp)
			var sk := sp + Vector2(12, -14)
			var sl := 10.0 + 6.0 * tw
			c.draw_line(sk - Vector2(sl, 0), sk + Vector2(sl, 0), Color(1, 1, 1, 0.85 * tw), 3.0)
			c.draw_line(sk - Vector2(0, sl), sk + Vector2(0, sl), Color(1, 1, 1, 0.85 * tw), 3.0)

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

	# 拉木箱：角色和木箱之間畫一條繩子
	for w in range(2):
		if grab[w] >= 0 and grab[w] < crates.size():
			var cp2: Vector2 = Vector2(crates[grab[w]]["pos"]) + Vector2(0, -40)
			var hp2 := char_pos[w] + Vector2(0, -60)
			c.draw_line(hp2, cp2, Color(0.46, 0.30, 0.14, 0.95), 7.0)
			c.draw_line(hp2, cp2, Color(0.80, 0.62, 0.36, 0.95), 3.0)
			c.draw_circle(hp2, 9.0, Color(1.0, 0.86, 0.70))

	# 8. Soft contact shadows under characters & cage
	_draw_ellipse(c, char_pos[0] + Vector2(0, 6), 54, 20, Color(0.08, 0.14, 0.06, 0.34))
	_draw_ellipse(c, char_pos[1] + Vector2(0, 6), 50, 19, Color(0.08, 0.14, 0.06, 0.34))
	_draw_ellipse(c, layout["cage_pos"] + Vector2(0, 10), 92, 34, Color(0.08, 0.14, 0.06, 0.36))

	# 9. Footstep dust puffs
	for d in dust_particles:
		var a := float(d["life"]) / float(d["max_life"])
		c.draw_circle(d["pos"], float(d["r"]) * (1.3 - a * 0.3), Color(1.0, 0.98, 0.90, a * 0.65))


# ===== P23：立體黏土風道具圖（assets/props，由 SDF 渲染產生）=====
# 每張圖：[地面中心 x, 地面中心 y, 每單位像素]；PROP_SIZE：遊戲裡每單位要幾像素
const ANIMAL_SCALE := 0.42  # 動物要整隻在籠子木條後面看得到
const PROP_META := {
	"beacon_off": [70.0, 210.2, 127.27],
	"beacon_on": [70.0, 210.2, 127.27],
	"cage": [110.0, 195.7, 115.79],
	"crate": [100.0, 147.5, 95.24],
	"fence": [110.0, 136.1, 115.79],
	"lever_off": [90.0, 155.9, 105.88],
	"lever_on": [90.0, 155.9, 105.88],
	"lock": [50.0, 104.5, 131.58],
	"plate_blue": [110.0, 82.4, 115.79],
	"plate_blue_on": [110.0, 82.4, 115.79],
	"plate_pink": [110.0, 82.4, 115.79],
	"plate_pink_on": [110.0, 82.4, 115.79],
	"seq_blue": [90.0, 65.5, 112.50],
	"seq_purple": [90.0, 65.5, 112.50],
	"seq_red": [90.0, 65.5, 112.50],
	"seq_yellow": [90.0, 65.5, 112.50],
	"shard": [70.0, 70.0, 93.33],
	"switch_off": [90.0, 155.9, 105.88],
	"switch_on": [90.0, 155.9, 105.88],
}
const PROP_SIZE := {"crate": 102.0, "switch": 94.0, "lever": 94.0, "plate": 100.0, "seq": 92.0, "beacon": 86.0, "shard": 56.0, "fence": 90.0, "lock": 120.0, "cage": 168.0}
var _prop_tex: Dictionary = {}

func _prop(name: String) -> Texture2D:
	if not _prop_tex.has(name):
		_prop_tex[name] = load("res://assets/props/%s.png" % name)
	return _prop_tex[name]

func _draw_prop(c: CanvasItem, name: String, at: Vector2, mod: Color = Color.WHITE, size_mul: float = 1.0) -> void:
	var tex := _prop(name)
	if tex == null:
		return
	var m: Array = PROP_META[name]
	var family := name.split("_")[0]
	var k: float = float(PROP_SIZE.get(family, 80.0)) * size_mul / float(m[2])
	c.draw_texture_rect(tex, Rect2(at - Vector2(float(m[0]), float(m[1])) * k, tex.get_size() * k), false, mod)

func _draw_pressure_plate(c: Node2D, pos: Vector2, col: Color, pressed: bool, depress: float) -> void:
	var pulse := 0.5 + 0.5 * sin(elapsed * 4.2)
	# Outer soft glow
	_draw_ellipse(c, pos, 74 + pulse * 8.0, 48 + pulse * 5.0, Color(col.r, col.g, col.b, 0.24 if pressed else 0.14))
	# Ground shadow
	_draw_ellipse(c, pos + Vector2(0, 10), 68, 40, Color(0.10, 0.14, 0.08, 0.30))
	# P23：立體踏板（粉紅愛心／天藍星星，踩下去會凹）
	var nm := ("plate_pink" if col.r > col.b else "plate_blue") + ("_on" if depress > 0.5 else "")
	_draw_prop(c, nm, pos + Vector2(0, 6))
	if pressed:
		_draw_ellipse(c, pos + Vector2(0, -2), 46, 26, Color(1.0, 1.0, 1.0, 0.16 + pulse * 0.08))

func _draw_crate(c: Node2D, idx: int) -> void:
	var locked: bool = crates[idx]["locked"]
	# Ground shadow
	_draw_ellipse(c, Vector2(0, 10), 72, 28, Color(0.08, 0.12, 0.06, 0.36))
	# P23：立體木箱；推到定位後底下發綠光
	if locked:
		_draw_ellipse(c, Vector2(0, 8), 82, 34, Color(0.50, 1.0, 0.56, 0.40 + 0.15 * sin(elapsed * 4.0)))
	if bool(crates[idx]["heavy"]):
		# 挑戰版重木箱：比較大、顏色比較深、上面寫「重」
		_draw_prop(c, "crate", Vector2(0, 8), Color(0.80, 1.0, 0.78) if locked else Color(0.74, 0.66, 0.62), 1.28)
		if not locked:
			_draw_heavy_badge(c)
		return
	_draw_prop(c, "crate", Vector2(0, 8), Color(0.88, 1.0, 0.86) if locked else Color.WHITE)

func _draw_switch(c: Node2D, idx: int) -> void:
	var active: bool = switches[idx]["active"]
	_draw_ellipse(c, Vector2(0, 8), 46, 18, Color(0.08, 0.12, 0.06, 0.34))
	# P23：立體開關（紅球＝還沒開、綠球＝開了）；彩虹拉桿底座有彩虹，還沒拉時會閃
	var is_lever: bool = bool(switches[idx]["lever"])
	var nm := ("lever_" if is_lever else "switch_") + ("on" if active else "off")
	if is_lever and not active:
		_draw_ellipse(c, Vector2(0, 0), 56, 26, Color.from_hsv(fmod(elapsed * 0.25, 1.0), 0.45, 1.0, 0.30 + 0.15 * sin(elapsed * 5.0)))
	_draw_prop(c, nm, Vector2(0, 6))

func _draw_beacon(c: Node2D, idx: int) -> void:
	var lit: bool = beacons[idx]["lit"]
	_draw_ellipse(c, Vector2(0, 8), 40, 16, Color(0.08, 0.12, 0.06, 0.34))
	# P23：立體星柱（石柱＋水晶燈）；點亮後水晶發光
	_draw_prop(c, "beacon_on" if lit else "beacon_off", Vector2(0, 6))
	if lit:
		var gl := 0.30 + 0.10 * sin(elapsed * 3.0)
		c.draw_circle(Vector2(0, -100), 44.0, Color(1.0, 0.92, 0.44, gl))
		c.draw_circle(Vector2(0, -100), 22.0, Color(1.0, 0.98, 0.80, gl + 0.2))

func _draw_cage_and_accessory(c: Node2D) -> void:
	# Cute per-stage animal accessory above animal head
	var acc := str(level_info.get("accessory", "none"))
	var head_y := -128.0 * ANIMAL_SCALE / 0.56 - (absf(sin(elapsed * (6.5 if state == "cleared" else 2.6))) * (28.0 if state == "cleared" else 6.0))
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
		# P23：立體木籠（打開時往上飄走淡出）
		_draw_prop(c, "cage", Vector2(0, 6 + lift), Color(1, 1, 1, alpha))

	# 籠子上方的動物頭像泡泡（小孩一眼就認得要救誰）；救出後換成金色星星
	var star_y := -292.0 + sin(elapsed * 3.4) * 8.0
	var tex: Texture2D = animal_sprite.texture if animal_sprite else null
	if alpha > 0.02 and tex:
		var bc := Vector2(0, star_y - 8)
		c.draw_circle(bc + Vector2(0, 5), 50.0, Color(0.30, 0.18, 0.08, 0.25 * alpha))
		c.draw_circle(bc, 50.0, Color(1.0, 0.86, 0.36, alpha))
		c.draw_circle(bc, 45.0, Color(1.0, 0.99, 0.95, alpha))
		var ts := tex.get_size()
		var fit := 76.0 / maxf(ts.x, ts.y)
		c.draw_texture_rect(tex, Rect2(bc - ts * fit * 0.5 + Vector2(0, 2), ts * fit), false, Color(1, 1, 1, alpha))
		c.draw_colored_polygon(PackedVector2Array([bc + Vector2(-10, 44), bc + Vector2(10, 44), bc + Vector2(0, 60)]), Color(1.0, 0.86, 0.36, alpha))
	else:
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
	var cage_top: Vector2 = layout["cage_pos"] + Vector2(0, -230)

	# Golden curved energy beams from pressure plates to cage
	if beam_power > 0.02:
		if pink_pressed:
			_draw_curved_beam(c, layout["pink_plate_pos"] + Vector2(0, -14), cage_top, Color(1.0, 0.72, 0.84, beam_power), Color(1.0, 0.94, 0.56, beam_power))
		if blue_pressed:
			_draw_curved_beam(c, layout["blue_plate_pos"] + Vector2(0, -14), cage_top, Color(0.58, 0.88, 1.0, beam_power), Color(1.0, 0.94, 0.56, beam_power))

	# 挑戰版：燈塔反射鏡的光線
	_draw_mirror_beams(c)

	# 彩虹橋入口：橋出現後，在橋頭畫一圈彩色光環（橋頭被島後方的房子擋住，小孩才找得到）
	for sb in sky_bridges:
		if float(sb["anim"]) > 0.5:
			var ep := Vector2(GameData.ISLAND_CENTER.x, float(sb["y_bottom"]) + 30.0)
			var pl := 0.5 + 0.5 * sin(elapsed * 4.0)
			for k in range(3):
				var col := Color.from_hsv(fmod(elapsed * 0.2 + float(k) * 0.33, 1.0), 0.55, 1.0, (0.55 - float(k) * 0.15) * float(sb["anim"]))
				c.draw_arc(ep + Vector2(0, 10), 70.0 + float(k) * 14.0 + pl * 8.0, PI, TAU, 28, col, 6.0)
			_draw_star(c, ep + Vector2(0, -60.0 - pl * 12.0), 16.0, 7.0, Color(1.0, 0.92, 0.36, float(sb["anim"])))

	# Lit beacon constellation links
	var lit_pts: Array[Vector2] = []
	for b in beacons:
		if b["lit"]:
			lit_pts.append(Vector2(b["pos"]) + Vector2(0, -100))
	for i in range(lit_pts.size() - 1):
		c.draw_line(lit_pts[i], lit_pts[i + 1], Color(1.0, 0.92, 0.44, 0.40), 16.0)
		c.draw_line(lit_pts[i], lit_pts[i + 1], Color(1.0, 0.98, 0.82, 0.92), 6.0)

	# Ambient floating chapter particles (fireflies / petals / stars)
	var pcol: Color = chapter_info.get("particle_color", Color(1.0, 0.96, 0.72, 0.75))
	for p in ambient_particles:
		var py := fmod(float(p["y"]) - elapsed * float(p["spd"]) + world_h, world_h)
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
	vb.add_child(UiTheme.make_label(("挑戰版過關！" if challenge else "過關成功！") + "救出%s！" % level_info["animal"], 30, true, Color(0.56, 0.22, 0.66) if challenge else Color(0.76, 0.42, 0.08), HORIZONTAL_ALIGNMENT_CENTER))
	# P22：星星評分與碎片
	var stars := GameData.stars_for(level_id, used_sec, challenge)
	vb.add_child(UiTheme.make_label("★".repeat(stars) + "☆".repeat(3 - stars), 54, true, Color(0.98, 0.70, 0.12), HORIZONTAL_ALIGNMENT_CENTER))
	var tg := GameData.star_targets(level_id, challenge)
	var next_tip := ""
	if stars < 3:
		var goal := tg[0] if stars == 2 else tg[1]
		next_tip = "  ｜  %02d:%02d 內有 %d 顆星" % [goal / 60, goal % 60, stars + 1]
	vb.add_child(UiTheme.make_label("用時 %02d:%02d%s" % [used_sec / 60, used_sec % 60, next_tip], 21, true, Color(0.30, 0.46, 0.20), HORIZONTAL_ALIGNMENT_CENTER))
	var got := _shards_got()
	vb.add_child(UiTheme.make_label("星光碎片 %d / 3%s" % [got, "  全部找到了！" if got == 3 else ""], 21, true, Color(0.22, 0.48, 0.70), HORIZONTAL_ALIGNMENT_CENTER))
	if hint_uses == 0:
		vb.add_child(UiTheme.make_label("沒看提示就過關，好厲害！", 20, true, Color(0.30, 0.50, 0.24), HORIZONTAL_ALIGNMENT_CENTER))
	else:
		vb.add_child(UiTheme.make_label("看了 %d 次提示，下次試試自己發現！" % hint_uses, 19, false, Color(0.50, 0.40, 0.24), HORIZONTAL_ALIGNMENT_CENTER))
	vb.add_child(UiTheme.make_label("%s：謝謝芯芯和星星！" % level_info["animal"], 22, true, Color(0.62, 0.30, 0.36), HORIZONTAL_ALIGNMENT_CENTER))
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
			remote_intent = Vector2(float(d.get("vx", 0.0)), float(d.get("vy", 0.0)))
	elif t == "seq":
		var old_p := seq_progress
		seq_progress = clampi(int(d.get("p", 0)), 0, seq_order.size())
		_refresh_seq_lit()
		if challenge and seq_progress == 0 and old_p > 0:
			_on_code_wrong()
		_recompute_mechanisms()
	elif t == "swr":
		for idx in d.get("ids", []):
			var k := int(idx)
			if k >= 0 and k < switches.size():
				switches[k]["active"] = false
				switches[k]["pulled_at"] = -99.0
		_show_banner(_tip("太慢了！兩支拉桿要差不多同時拉", "拉桿又彈回去了…"), 2.5)
		_recompute_mechanisms()
	elif t == "grab":
		var gc := int(d.get("c", -1))
		if gc >= 0 and gc < 2:
			grab[gc] = int(d.get("id", -1))
			grab_off[gc] = Vector2(float(d.get("ox", 0.0)), float(d.get("oy", 0.0)))
	elif t == "mir":
		var mi := int(d.get("id", -1))
		if not mirror.is_empty() and mi >= 0 and mi < 3:
			mirror["rot"][mi] = int(d.get("r", 0)) % 4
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
			play_time = 0.0
			_trigger_timeout()
	elif t == "time":
		if not NetworkManager.is_host and state == "playing":
			play_time = maxf(0.0, float(d.get("left", play_time)))
	elif t == "pause":
		if bool(d.get("on", false)):
			_open_pause_modal(true)
		elif state == "paused":
			modal_overlay.visible = false
			state = "playing"
	elif t == "sync_state":
		_apply_snapshot(d)
	elif t == "shard":
		_collect_shard(int(d.get("id", -1)), true)
	elif t == "hand":
		holding_hands = bool(d.get("on", false))
		btn_hand.text = "牽手中 ♥" if holding_hands else "牽手跟隨"
	elif t == "sw":
		var idx := int(d.get("id", 0))
		if idx >= 0 and idx < switches.size():
			switches[idx]["active"] = true
			switches[idx]["pulled_at"] = elapsed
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
			cam.position = Vector2(GameData.WORLD_W * 0.5, GameData.WORLD_H * 0.5 + GameData.zone_offset(zones - 1, zones))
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
		char_walk_phase[o] += delta * 8.0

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
	var sh_arr: Array = []
	for x in shards:
		sh_arr.append(bool(x["got"]))
	return {"sw": sw, "bc": bc, "cr": cr, "p": seq_progress, "lit": lit_arr, "t": play_time, "h": holding_hands, "sh": sh_arr, "mr": (mirror.get("rot", []) as Array).duplicate() }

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
	seq_progress = clampi(int(d.get("p", seq_progress)), 0, seq_order.size())
	_refresh_seq_lit()
	var mr: Array = d.get("mr", [])
	if not mirror.is_empty():
		for i in range(mini(mr.size(), 3)):
			mirror["rot"][i] = int(mr[i]) % 4
	play_time = maxf(0.0, float(d.get("t", play_time)))
	var sh_arr: Array = d.get("sh", [])
	for i in range(mini(sh_arr.size(), shards.size())):
		shards[i]["got"] = bool(sh_arr[i])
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

# ==============================================================================
# 挑戰版機關：重木箱、壓板門、同步拉桿、分開的長密碼、滾木頭、搗蛋小動物、燈塔反射鏡
# ==============================================================================
func _door_fixed() -> bool:
	if door.is_empty():
		return true
	var si := int(door["switch_id"])
	return si >= 0 and si < switches.size() and bool(switches[si]["active"])

func _door_open() -> bool:
	return door.is_empty() or _door_fixed() or door_pressed

func _sync_group_done(i: int) -> bool:
	var z := int(switches[i]["zone"])
	for s in switches:
		if int(s["zone"]) == z and int(s["sync"]) > 0 and not s["active"]:
			return false
	return true

func _refresh_seq_lit() -> void:
	for sp in seq_pads:
		sp["lit"] = false
	for k in range(mini(seq_progress, seq_order.size())):
		seq_pads[seq_order[k]]["lit"] = true

func _code_names() -> String:
	var names: Array[String] = []
	for idx in seq_order:
		names.append(str(seq_pads[idx]["label"]))
	return "→".join(names)

# 密碼要不要顯示：一般版一直顯示；挑戰版連線時只有芯芯的手機看得到，單人時只顯示 5 秒
func _code_text() -> String:
	if not challenge:
		return "順序密碼：" + _code_names()
	if NetworkManager.is_connected_peer:
		if active_char == 0:
			return "密碼（只有你看得到，告訴星星！）：" + _code_names()
		return "密碼在芯芯的手機上，聽芯芯指揮！"
	if code_show_t > 0.0:
		return "記住密碼：" + _code_names()
	return "密碼：？？？（踩錯會再看到一次）"

func _on_code_wrong(first: bool = false) -> void:
	if NetworkManager.is_connected_peer:
		if active_char == 0:
			_show_banner(("新密碼！" if first else "重來！") + "告訴星星：" + _code_names(), 5.0)
		else:
			_show_banner(("問芯芯密碼是什麼！" if first else "踩錯了！再問芯芯一次密碼"), 3.0)
	else:
		code_show_t = 5.0
		_show_banner(("記住密碼（5 秒）：" if first else "踩錯了！再看一次（5 秒）：") + _code_names(), 5.0)
	if status_lbl:
		status_lbl.text = _build_objective_text()

func _mirror_point(i: int) -> Vector2:
	if i == 0:
		return mirror["source"]
	if i == 4:
		return mirror["target"]
	return Vector2(mirror["nodes"][i - 1])

# 光從光源出發，連續對準的鏡子有幾面（3 = 照到星柱）
func _mirror_reach() -> int:
	if mirror.is_empty():
		return 0
	var n := 0
	for i in range(3):
		if int(mirror["rot"][i]) == int(mirror["correct"][i]):
			n += 1
		else:
			break
	return n

func _mirror_angle(i: int) -> float:
	var a := (_mirror_point(i + 2) - _mirror_point(i + 1)).angle()
	return a + float(int(mirror["rot"][i]) - int(mirror["correct"][i])) * PI * 0.5

# 角色不能穿過還沒推好的重木箱
func _block_heavy(p: Vector2, _who: int) -> Vector2:
	for c in crates:
		if bool(c["heavy"]) and not c["locked"]:
			var cp: Vector2 = c["pos"]
			var off := p - cp
			if off.length() < 70.0:
				if off.length() < 0.5:
					off = Vector2(0, 1)
				p = cp + off.normalized() * 70.0
	return p

func _zone_entrance(z: int, who: int) -> Vector2:
	if z <= 0:
		return layout["xinxin_spawn"] if who == 0 else layout["xingxing_spawn"]
	return Vector2(GameData.ISLAND_CENTER.x + (-40.0 if who == 0 else 40.0), zone_centers[z].y + GameData.ISLAND_RY - 120.0)

func _char_intent(w: int) -> Vector2:
	if NetworkManager.is_connected_peer and w != active_char:
		return remote_intent
	return char_vel[w]

# 這支手機要負責判定哪些角色（被撞、被推開）：單人＝兩個都要；連線＝只有自己
func _local_chars() -> Array[int]:
	var out: Array[int] = [active_char]
	if not NetworkManager.is_connected_peer:
		out.append(1 - active_char)
	return out

func _update_challenge(delta: float) -> void:
	# 1. 壓板門：有人站在黃色壓板上，門就打開
	if not door.is_empty():
		var dp: Vector2 = door["plate"]
		var was := door_pressed
		door_pressed = char_pos[0].distance_to(dp) < PLATE_RADIUS or char_pos[1].distance_to(dp) < PLATE_RADIUS
		if door_pressed and not was and not _door_fixed():
			AudioManager.play_sfx("interact")

	# 2. 重木箱：兩個人在同一邊一起推才推得動（房主判定）
	if _is_authority():
		for i in range(crates.size()):
			var c: Dictionary = crates[i]
			if not bool(c["heavy"]) or c["locked"]:
				continue
			var cp: Vector2 = c["pos"]
			var pushing: Array[bool] = [false, false]
			var offs: Array[Vector2] = [cp - char_pos[0], cp - char_pos[1]]
			for w in range(2):
				var it := _char_intent(w)
				if offs[w].length() < 150.0 and it.length() > 40.0 and it.normalized().dot(offs[w].normalized()) > 0.45:
					pushing[w] = true
			# 單人牽手：跟在後面的夥伴也算一起推
			if not NetworkManager.is_connected_peer and holding_hands:
				var o := 1 - active_char
				if pushing[active_char] and offs[o].length() < 230.0 and offs[o].normalized().dot(offs[active_char].normalized()) > 0.3:
					pushing[o] = true
			var same_side := offs[0].normalized().dot(offs[1].normalized()) > 0.3
			if pushing[0] and pushing[1] and same_side:
				var dir := (offs[0].normalized() + offs[1].normalized()).normalized()
				var next_c := _clamp_to_island(cp + dir * (MOVE_SPEED * 0.55 * delta), cp, -1, false)
				c["pos"] = next_c
				if next_c.distance_to(c["target"]) < 46.0:
					c["pos"] = c["target"]
					c["locked"] = true
					AudioManager.play_sfx("interact")
					_show_banner("推好了！兩個人一起力氣好大！", 2.5)
					_recompute_mechanisms()
				if NetworkManager.is_connected_peer:
					NetworkManager.send_msg("crate", {"id": i, "x": c["pos"].x, "y": c["pos"].y, "lk": c["locked"]})
			elif (pushing[0] or pushing[1]) and heavy_msg_t <= 0.0:
				heavy_msg_t = 4.0
				_show_banner(_tip("好重！要兩個人從同一邊一起推" + ("（單人可以牽手一起推）" if not NetworkManager.is_connected_peer else ""), "好重！一個人推不動…"), 2.6)

	# 3. 同步拉桿：只拉一支，時間內另一支沒拉就彈回去（房主判定）
	if _is_authority():
		var window := SYNC_WINDOW_NET if NetworkManager.is_connected_peer else SYNC_WINDOW_SOLO
		var groups := {}
		for i in range(switches.size()):
			if int(switches[i]["sync"]) > 0:
				var z := int(switches[i]["zone"])
				if not groups.has(z):
					groups[z] = []
				groups[z].append(i)
		for z in groups.keys():
			var ids: Array = groups[z]
			var act: Array = []
			var first_t := INF
			for i in ids:
				if switches[i]["active"]:
					act.append(i)
					first_t = minf(first_t, float(switches[i]["pulled_at"]))
			if act.size() > 0 and act.size() < ids.size() and elapsed - first_t > window:
				for i in act:
					switches[i]["active"] = false
					switches[i]["pulled_at"] = -99.0
				AudioManager.play_sfx("wrong")
				_show_banner(_tip("太慢了！兩支拉桿要差不多同時拉（喊 3、2、1！）", "拉桿又彈回去了…"), 2.8)
				if NetworkManager.is_connected_peer:
					NetworkManager.send_msg("swr", {"ids": act})
				_recompute_mechanisms()

	# 4. 滾木頭：被撞到回到這座島的入口
	for li in range(logs.size()):
		var lg: Dictionary = logs[li]
		for w in _local_chars():
			if _zone_at(char_pos[w]) != int(lg["zone"]):
				continue
			if absf(char_pos[w].y - float(lg["y"])) > 30.0:
				continue
			for k in range(int(lg["count"])):
				if absf(char_pos[w].x - _log_x(li, k)) < 88.0:
					_hit_by_log(w, int(lg["zone"]))
					break

	# 5. 搗蛋小動物：碰到會被推開、暈一下
	for i in range(hazards.size()):
		var hz: Dictionary = hazards[i]
		hz["pos"] = _hazard_pos(i)
		for w in _local_chars():
			if char_stun[w] > 0.0 or _zone_at(char_pos[w]) != int(hz["zone"]):
				continue
			if char_pos[w].distance_to(hz["pos"]) < 58.0:
				var away := char_pos[w] - Vector2(hz["pos"])
				if away.length() < 1.0:
					away = Vector2(0, 1)
				char_knock[w] = away.normalized() * 760.0
				char_stun[w] = 0.7
				has_tap_target = false
				AudioManager.play_sfx("wrong")
				_show_banner(("小螃蟹把%s夾開了！" if hz["kind"] == "crab" else "調皮蜜蜂把%s撞開了！") % ("芯芯" if w == 0 else "星星"), 2.0)

func _hit_by_log(w: int, z: int) -> void:
	var who: Array[int] = [w]
	if not NetworkManager.is_connected_peer and holding_hands:
		who = [0, 1]
	for q in who:
		char_pos[q] = _zone_entrance(z, q)
		char_knock[q] = Vector2.ZERO
	has_tap_target = false
	AudioManager.play_sfx("wrong")
	_show_banner(_tip("咚！被滾木頭撞到，回到島的入口了！看準空隙再過", "咚！被滾木頭撞回入口了！"), 2.8)

func _log_x(li: int, k: int) -> float:
	var lg: Dictionary = logs[li]
	var x0 := float(lg["x0"])
	var L := float(lg["x1"]) - x0
	var n := float(lg["count"])
	return x0 + fposmod(float(lg["phase"]) + play_time * float(lg["speed"]) + float(k) * L / n, L)

func _hazard_pos(i: int) -> Vector2:
	var hz: Dictionary = hazards[i]
	if hz["kind"] == "crab":
		var a: Vector2 = hz["a"]
		var b: Vector2 = hz["b"]
		var L := a.distance_to(b)
		var u := fposmod(play_time * float(hz["speed"]), L * 2.0)
		return a.lerp(b, (u if u < L else L * 2.0 - u) / L)
	var ang := play_time * float(hz["speed"])
	return Vector2(hz["c"]) + Vector2(cos(ang) * float(hz["r"]), sin(ang) * float(hz["r"]) * 0.62)

# ----- 挑戰版畫圖 -----
func _draw_challenge_ground(c: Node2D) -> void:
	# 壓板門：一排木柵，中間的門踩住黃色壓板才打開
	if not door.is_empty():
		var dy := float(door["y"])
		var cx := GameData.ISLAND_CENTER.x
		var seg_w := 1.6 * float(PROP_SIZE["fence"])
		for k in range(3):
			var ox := DOOR_GAP + seg_w * (float(k) + 0.5) - 20.0
			_draw_prop(c, "fence", Vector2(cx - ox, dy + 10.0))
			_draw_prop(c, "fence", Vector2(cx + ox, dy + 10.0))
		var da := 1.0 - door_anim
		if da > 0.02:
			var slide := door_anim * 70.0
			_draw_prop(c, "fence", Vector2(cx - 58.0 - slide, dy + 10.0), Color(1.0, 0.92, 0.55, da), 0.82)
			_draw_prop(c, "fence", Vector2(cx + 58.0 + slide, dy + 10.0), Color(1.0, 0.92, 0.55, da), 0.82)
		if _door_fixed():
			c.draw_string_outline(UiTheme.bold(), Vector2(cx - 40, dy - 70), "門開了", HORIZONTAL_ALIGNMENT_LEFT, -1, 24, 6, Color(0.2, 0.3, 0.1, 0.9))
			c.draw_string(UiTheme.bold(), Vector2(cx - 40, dy - 70), "門開了", HORIZONTAL_ALIGNMENT_LEFT, -1, 24, Color(0.7, 1.0, 0.6))
		# 黃色壓板
		var dp: Vector2 = door["plate"]
		var pulse := 0.5 + 0.5 * sin(elapsed * 4.0)
		_draw_ellipse(c, dp, 74 + pulse * 6.0, 46 + pulse * 4.0, Color(1.0, 0.86, 0.30, 0.30 if door_pressed else 0.16))
		_draw_ellipse(c, dp + Vector2(0, 8), 64, 36, Color(0.10, 0.12, 0.08, 0.30))
		_draw_prop(c, "seq_yellow", dp + Vector2(0, 4), Color(1.25, 1.2, 1.05) if door_pressed else Color.WHITE, 1.25)
		if not _hints_hidden():
			var tl := dp + Vector2(-52, 66)
			c.draw_string_outline(UiTheme.bold(), tl, "踩住開門", HORIZONTAL_ALIGNMENT_LEFT, -1, 24, 6, Color(0.3, 0.2, 0.05, 0.9))
			c.draw_string(UiTheme.bold(), tl, "踩住開門", HORIZONTAL_ALIGNMENT_LEFT, -1, 24, Color(1.0, 0.92, 0.5))
			var si := int(door["switch_id"])
			if si >= 0 and si < switches.size():
				var sl: Vector2 = Vector2(switches[si]["pos"]) + Vector2(-40, 52)
				c.draw_string_outline(UiTheme.bold(), sl, "門開關", HORIZONTAL_ALIGNMENT_LEFT, -1, 22, 6, Color(0.3, 0.2, 0.05, 0.9))
				c.draw_string(UiTheme.bold(), sl, "門開關", HORIZONTAL_ALIGNMENT_LEFT, -1, 22, Color(1.0, 0.92, 0.5))

	# 同步拉桿：兩支之間一條閃亮虛線；拉了一支後另一支外面有倒數圈
	var window := SYNC_WINDOW_NET if NetworkManager.is_connected_peer else SYNC_WINDOW_SOLO
	var by_zone := {}
	for i in range(switches.size()):
		if int(switches[i]["sync"]) > 0:
			var z := int(switches[i]["zone"])
			if not by_zone.has(z):
				by_zone[z] = []
			by_zone[z].append(i)
	for z in by_zone.keys():
		var ids: Array = by_zone[z]
		if ids.size() < 2:
			continue
		var a: Vector2 = switches[ids[0]]["pos"]
		var b: Vector2 = switches[ids[1]]["pos"]
		var done := bool(switches[ids[0]]["active"]) and bool(switches[ids[1]]["active"])
		var n := int(a.distance_to(b) / 34.0)
		for k in range(n):
			if k % 2 == 0:
				var t0 := float(k) / float(n)
				var t1 := float(k + 1) / float(n)
				var col := Color(0.6, 1.0, 0.6, 0.8) if done else Color.from_hsv(fmod(elapsed * 0.3 + t0, 1.0), 0.5, 1.0, 0.45 + 0.25 * sin(elapsed * 5.0))
				c.draw_line(a.lerp(b, t0) + Vector2(0, 8), a.lerp(b, t1) + Vector2(0, 8), col, 6.0)
		var mid := (a + b) * 0.5 + Vector2(-62, -12)
		var txt := ("一起拉！" if not _hints_hidden() else "") if not done else "成功！"
		c.draw_string_outline(UiTheme.bold(), mid, txt, HORIZONTAL_ALIGNMENT_LEFT, -1, 30, 7, Color(0.25, 0.12, 0.3, 0.9))
		c.draw_string(UiTheme.bold(), mid, txt, HORIZONTAL_ALIGNMENT_LEFT, -1, 30, Color(1.0, 0.86, 1.0))
		if not done:
			for i in ids:
				if switches[i]["active"]:
					var left := clampf(1.0 - (elapsed - float(switches[i]["pulled_at"])) / window, 0.0, 1.0)
					for j in ids:
						if not switches[j]["active"]:
							var jp: Vector2 = switches[j]["pos"]
							c.draw_arc(jp + Vector2(0, -40), 70.0, -PI * 0.5, -PI * 0.5 + TAU * left, 40, Color(1.0, 0.42, 0.42, 0.95), 9.0)

	# 滾木頭跑道
	for lg in logs:
		var ly := float(lg["y"])
		var x0 := float(lg["x0"]) + 60.0
		var x1 := float(lg["x1"]) - 60.0
		c.draw_rect(Rect2(x0, ly - 30.0, x1 - x0, 60.0), Color(0.45, 0.30, 0.16, 0.20))
		var xx := x0
		while xx < x1:
			c.draw_line(Vector2(xx, ly - 30.0), Vector2(xx + 30.0, ly - 30.0), Color(0.98, 0.86, 0.5, 0.55), 4.0)
			c.draw_line(Vector2(xx, ly + 30.0), Vector2(xx + 30.0, ly + 30.0), Color(0.98, 0.86, 0.5, 0.55), 4.0)
			xx += 60.0

func _draw_log(c: Node2D, li: int, k: int) -> void:
	var lg: Dictionary = logs[li]
	var x := c.position.x
	var edge := minf(x - float(lg["x0"]), float(lg["x1"]) - x)
	var a := clampf(edge / 140.0, 0.0, 1.0)
	if a <= 0.02:
		return
	_draw_ellipse(c, Vector2(0, 8), 86, 16, Color(0.08, 0.10, 0.06, 0.30 * a))
	var body := Color(0.58, 0.36, 0.18, a)
	var dark := Color(0.40, 0.24, 0.12, a)
	c.draw_rect(Rect2(-72, -50, 144, 46), body)
	c.draw_circle(Vector2(-72, -27), 23.0, dark)
	c.draw_circle(Vector2(72, -27), 23.0, Color(0.86, 0.66, 0.40, a))
	c.draw_arc(Vector2(72, -27), 14.0, 0, TAU, 20, Color(0.62, 0.42, 0.22, a), 3.0)
	c.draw_arc(Vector2(72, -27), 6.0, 0, TAU, 12, Color(0.62, 0.42, 0.22, a), 3.0)
	# 滾動的紋路
	var spin := fposmod(x * 0.12 * signf(float(lg["speed"])), 28.0)
	var gx := -64.0 + spin
	while gx < 60.0:
		c.draw_line(Vector2(gx, -48), Vector2(gx + 6, -6), Color(0.46, 0.28, 0.14, a), 4.0)
		gx += 28.0
	c.draw_rect(Rect2(-72, -50, 144, 10), Color(0.72, 0.50, 0.28, a))

var _hazard_tex: Dictionary = {}

func _draw_hazard(c: Node2D, i: int) -> void:
	var hz: Dictionary = hazards[i]
	var kind := str(hz["kind"])
	if not _hazard_tex.has(kind):
		_hazard_tex[kind] = load("res://assets/sprites/obstacle_%s.png" % kind)
	var tex: Texture2D = _hazard_tex[kind]
	var fly := 0.0
	if kind == "bee":
		fly = 70.0 + sin(elapsed * 6.0) * 8.0
	_draw_ellipse(c, Vector2(0, 6), 46 if kind == "crab" else 30, 16 if kind == "crab" else 10, Color(0.08, 0.10, 0.06, 0.32))
	if tex == null:
		c.draw_circle(Vector2(0, -40 - fly), 36.0, Color(1, 0.4, 0.3))
		return
	var sc := (100.0 if kind == "crab" else 92.0) / float(tex.get_height())
	var sz := tex.get_size() * sc
	var face := 1.0
	if kind == "bee":
		face = -1.0 if sin(play_time * float(hz["speed"])) > 0.0 else 1.0
	c.draw_set_transform(Vector2(0, -fly - sz.y * 0.5 + 6.0), sin(elapsed * 9.0) * 0.08 if kind == "crab" else 0.0, Vector2(face, 1.0))
	c.draw_texture_rect(tex, Rect2(-sz * 0.5, sz), false)
	c.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)

func _draw_mirror_node(c: Node2D, i: int) -> void:
	if i == 4:
		# 星柱（光照到就亮）
		_draw_ellipse(c, Vector2(0, 8), 40, 16, Color(0.08, 0.12, 0.06, 0.34))
		_draw_prop(c, "beacon_on" if mirror_done else "beacon_off", Vector2(0, 6))
		if mirror_done:
			var gl := 0.30 + 0.10 * sin(elapsed * 3.0)
			c.draw_circle(Vector2(0, -100), 50.0, Color(1.0, 0.92, 0.44, gl))
		return
	# 木柱底座
	_draw_ellipse(c, Vector2(0, 8), 34, 13, Color(0.08, 0.12, 0.06, 0.34))
	c.draw_rect(Rect2(-9, -64, 18, 68), Color(0.52, 0.34, 0.18))
	c.draw_rect(Rect2(-9, -64, 6, 68), Color(0.66, 0.46, 0.26))
	if i == 0:
		# 燈塔光源
		var pl := 0.5 + 0.5 * sin(elapsed * 4.0)
		c.draw_circle(Vector2(0, -84), 46.0 + pl * 6.0, Color(1.0, 0.92, 0.5, 0.25))
		c.draw_circle(Vector2(0, -84), 26.0, Color(1.0, 0.86, 0.36))
		c.draw_circle(Vector2(0, -84), 14.0, Color(1.0, 0.98, 0.84))
		c.draw_string_outline(UiTheme.bold(), Vector2(-44, 42), "燈塔光", HORIZONTAL_ALIGNMENT_LEFT, -1, 24, 6, Color(0.3, 0.2, 0.05, 0.9))
		c.draw_string(UiTheme.bold(), Vector2(-44, 42), "燈塔光", HORIZONTAL_ALIGNMENT_LEFT, -1, 24, Color(1.0, 0.92, 0.5))
		return
	# 反射鏡：圓形鏡面＋箭頭（箭頭指向的方向就是光會跑去的方向）
	var mi := i - 1
	var lit := _mirror_reach() >= mi
	var ok := int(mirror["rot"][mi]) == int(mirror["correct"][mi]) and lit
	var center := Vector2(0, -88)
	c.draw_circle(center, 46.0, Color(0.38, 0.56, 0.82) if not ok else Color(0.40, 0.80, 0.46))
	c.draw_circle(center, 38.0, Color(0.88, 0.94, 1.0) if lit else Color(0.70, 0.76, 0.84))
	c.draw_circle(center + Vector2(-9, -10), 8.0, Color(1, 1, 1, 0.8))
	var ang := _mirror_angle(mi)
	var dir := Vector2(cos(ang), sin(ang))
	var tip := center + dir * 32.0
	var tail := center - dir * 24.0
	var nrm := Vector2(-dir.y, dir.x)
	var acol := Color(0.98, 0.56, 0.22) if not ok else Color(0.22, 0.62, 0.26)
	c.draw_line(tail, tip - dir * 10.0, acol, 8.0)
	c.draw_colored_polygon(PackedVector2Array([tip, tip - dir * 18.0 + nrm * 13.0, tip - dir * 18.0 - nrm * 13.0]), acol)
	var lbl := str(mi + 1)
	c.draw_string_outline(UiTheme.bold(), Vector2(-8, 40), lbl, HORIZONTAL_ALIGNMENT_LEFT, -1, 26, 6, Color(0.1, 0.15, 0.3, 0.9))
	c.draw_string(UiTheme.bold(), Vector2(-8, 40), lbl, HORIZONTAL_ALIGNMENT_LEFT, -1, 26, Color(0.8, 0.92, 1.0))

func _draw_mirror_beams(c: Node2D) -> void:
	if mirror.is_empty():
		return
	var reach := _mirror_reach()
	var pts: Array[Vector2] = [_mirror_point(0) + Vector2(0, -84)]
	for i in range(reach + 1):
		if i + 1 <= 4:
			pts.append(_mirror_point(i + 1) + Vector2(0, -88 if i + 1 < 4 else -100))
	var fl := 0.8 + 0.2 * sin(elapsed * 6.0)
	for k in range(pts.size() - 1):
		c.draw_line(pts[k], pts[k + 1], Color(1.0, 0.92, 0.46, 0.35 * fl), 22.0)
		c.draw_line(pts[k], pts[k + 1], Color(1.0, 0.98, 0.82, 0.95), 7.0)
	# 光停在第一面沒對準的鏡子：往箭頭方向射出一小段（提示要轉哪一面）
	if reach < 3:
		var mp := _mirror_point(reach + 1) + Vector2(0, -88)
		var ang := _mirror_angle(reach)
		var end := mp + Vector2(cos(ang), sin(ang)) * 160.0
		c.draw_line(mp, end, Color(1.0, 0.92, 0.46, 0.25), 16.0)
		c.draw_line(mp, end, Color(1.0, 0.98, 0.82, 0.55), 5.0)

func _draw_heavy_badge(c: Node2D) -> void:
	c.draw_circle(Vector2(0, -150), 30.0, Color(0.30, 0.30, 0.34))
	c.draw_circle(Vector2(0, -150), 25.0, Color(0.92, 0.88, 0.80))
	c.draw_string(UiTheme.bold(), Vector2(-16, -139), "重", HORIZONTAL_ALIGNMENT_LEFT, -1, 30, Color(0.30, 0.18, 0.10))
	if not _hints_hidden():
		c.draw_string_outline(UiTheme.bold(), Vector2(-46, 52), "兩人推", HORIZONTAL_ALIGNMENT_LEFT, -1, 24, 6, Color(0.2, 0.15, 0.1, 0.9))
		c.draw_string(UiTheme.bold(), Vector2(-46, 52), "兩人推", HORIZONTAL_ALIGNMENT_LEFT, -1, 24, Color(1.0, 0.9, 0.7))

# ===== 拉木箱 =====
func _set_grab(w: int, idx: int) -> void:
	grab[w] = idx
	if idx >= 0:
		grab_off[w] = Vector2(crates[idx]["pos"]) - char_pos[w]
	if w == active_char and btn_interact:
		btn_interact.text = "放開木箱" if idx >= 0 else "互動機關"
	if NetworkManager.is_connected_peer and w == active_char:
		NetworkManager.send_msg("grab", {"c": w, "id": idx, "ox": grab_off[w].x, "oy": grab_off[w].y})

func _crate_moved(i: int) -> void:
	var c: Dictionary = crates[i]
	if Vector2(c["pos"]).distance_to(c["target"]) < 42.0:
		c["pos"] = c["target"]
		c["locked"] = true
		AudioManager.play_sfx("interact")
		for w in range(2):
			if grab[w] == i:
				if w == active_char:
					_set_grab(w, -1)
				else:
					grab[w] = -1
		_recompute_mechanisms()
	if NetworkManager.is_connected_peer:
		NetworkManager.send_msg("crate", {"id": i, "x": c["pos"].x, "y": c["pos"].y, "lk": c["locked"]})

func _update_grabs(_delta: float) -> void:
	# 一般木箱：抓住的人往哪走，木箱就跟著（這支手機負責自己的角色）
	for w in _local_chars():
		var gi := grab[w]
		if gi < 0 or gi >= crates.size():
			continue
		var c: Dictionary = crates[gi]
		if c["locked"]:
			grab[w] = -1
			continue
		if bool(c["heavy"]):
			continue
		var cp: Vector2 = c["pos"]
		var want := char_pos[w] + grab_off[w]
		if want.distance_to(cp) < 0.5:
			continue
		var np := _clamp_to_island(want, cp, -1, false)
		c["pos"] = np
		if char_pos[w].distance_to(np) > 175.0:
			if w == active_char:
				_set_grab(w, -1)
			else:
				grab[w] = -1
			_show_banner("木箱卡住了，先放開囉", 2.0)
			continue
		_crate_moved(gi)

	# 重木箱：兩個人都抓住（單人＝牽手時抓住）才拉得動（房主判定）
	if not _is_authority():
		return
	for i in range(crates.size()):
		var c: Dictionary = crates[i]
		if not bool(c["heavy"]) or c["locked"]:
			heavy_pull_on.erase(i)
			continue
		var solo_pair := not NetworkManager.is_connected_peer and holding_hands and grab[active_char] == i
		var both := (grab[0] == i and grab[1] == i) or solo_pair
		var anchor: Vector2 = char_pos[active_char] if solo_pair else (char_pos[0] + char_pos[1]) * 0.5
		if not both:
			heavy_pull_on.erase(i)
			if (grab[0] == i or grab[1] == i) and pull_msg_t <= 0.0:
				pull_msg_t = 4.0
				_show_banner(_tip("好重！要兩個人一起抓住才拉得動" + ("（單人可以牽手再抓）" if not NetworkManager.is_connected_peer else ""), "好重！一個人拉不動…"), 2.6)
			continue
		if not heavy_pull_on.has(i):
			heavy_pull_on[i] = Vector2(c["pos"]) - anchor
			continue
		var cp: Vector2 = c["pos"]
		var want: Vector2 = anchor + Vector2(heavy_pull_on[i])
		if want.distance_to(cp) < 0.5:
			continue
		# 重木箱拉起來比較慢
		var stepv := (want - cp).limit_length(MOVE_SPEED * 0.6 * _delta)
		c["pos"] = _clamp_to_island(cp + stepv, cp, -1, false)
		if char_pos[active_char].distance_to(c["pos"]) > 230.0:
			heavy_pull_on.erase(i)
			for w in range(2):
				if grab[w] == i:
					grab[w] = -1
			if btn_interact:
				btn_interact.text = "互動機關"
			continue
		_crate_moved(i)

# 統一的彩虹木橋（黏土風，跟背景圖裡的彩虹橋同一個樣子）：從 y_bottom 往上畫到 y_top
const BRIDGE_TILE_W: float = 172.0
const BRIDGE_TILE_H: float = 96.0

func _draw_rainbow_bridge(c: CanvasItem, cx: float, y_bottom: float, y_top: float, alpha: float, posts: bool) -> void:
	if y_bottom - y_top < 1.0:
		return
	var tex := _prop("bridge_tile")
	if tex == null:
		return
	var ts := tex.get_size()
	var x := cx - BRIDGE_TILE_W * 0.5
	if alpha > 0.5:
		c.draw_rect(Rect2(x + 12.0, y_top + 18.0, BRIDGE_TILE_W, y_bottom - y_top), Color(0.10, 0.16, 0.28, 0.16 * alpha))
	var y := y_bottom
	while y > y_top + 0.5:
		var h := minf(BRIDGE_TILE_H, y - y_top)
		var src := Rect2(0.0, (BRIDGE_TILE_H - h) / BRIDGE_TILE_H * ts.y, ts.x, h / BRIDGE_TILE_H * ts.y)
		c.draw_texture_rect_region(tex, Rect2(x, y - h, BRIDGE_TILE_W, h), src, Color(1, 1, 1, alpha))
		y -= h
	if posts:
		var post := _prop("bridge_post")
		if post == null:
			return
		var ys: Array[float] = [y_bottom]
		var n := int((y_bottom - y_top) / 380.0)
		for k in range(1, n):
			ys.append(y_bottom - (y_bottom - y_top) * float(k) / float(n))
		ys.append(y_top + 30.0)
		for py in ys:
			for px in [x + 6.0, x + BRIDGE_TILE_W - 6.0]:
				c.draw_texture_rect(post, Rect2(px - 17.0, py - 42.0, 34.0, 50.0), false, Color(1, 1, 1, alpha))
