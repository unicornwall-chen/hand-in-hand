extends Node2D

# 《牽牽手大冒險》2.5D 主標題微縮浮島背景演出：
# Ch1 精美果園浮島底圖＋柔和漂浮星光粒子＋開心蹦跳迎賓的芯芯、星星、小白兔

var _t: float = 0.0
var _bg: Sprite2D
var _xinxin: Sprite2D
var _xingxing: Sprite2D
var _bunny: Sprite2D
var _fx: Node2D
var _particles: Array[Dictionary] = []

const XINXIN_BASE := Vector2(215.0, 810.0)
const XINGXING_BASE := Vector2(510.0, 800.0)
const BUNNY_BASE := Vector2(364.0, 742.0)

func _ready() -> void:
	# 1. Full-bleed Ch1 orchard floating island background
	_bg = Sprite2D.new()
	_bg.texture = load("res://assets/sprites/bg_ch1_orchard.png")
	_bg.centered = true
	_bg.position = Vector2(360.0, 640.0)
	if _bg.texture:
		var sx := 748.0 / float(_bg.texture.get_width())
		var sy := 1330.0 / float(_bg.texture.get_height())
		var s := maxf(sx, sy)
		_bg.scale = Vector2(s, s)
	add_child(_bg)

	# 2. Ground shadows + floating golden fireflies layer
	_fx = Node2D.new()
	_fx.z_index = 5
	_fx.draw.connect(_draw_fx)
	add_child(_fx)

	# 3. Welcoming 2.5D cutout characters
	_bunny = _make_char("res://assets/sprites/char_bunny.png", BUNNY_BASE, 0.44, false, 8)
	_xinxin = _make_char("res://assets/sprites/char_xinxin.png", XINXIN_BASE, 0.50, false, 10)
	_xingxing = _make_char("res://assets/sprites/char_xingxing.png", XINGXING_BASE, 0.47, true, 10)

	var rng := RandomNumberGenerator.new()
	rng.seed = 20261218
	for i in range(28):
		_particles.append({
			"x": rng.randf_range(30.0, 690.0),
			"y": rng.randf_range(80.0, 1200.0),
			"r": rng.randf_range(2.5, 6.0),
			"spd": rng.randf_range(12.0, 28.0),
			"phase": rng.randf_range(0.0, TAU),
		})

func _make_char(res_path: String, foot_pos: Vector2, sc: float, flip_h: bool, z_idx: int) -> Sprite2D:
	var sp := Sprite2D.new()
	sp.texture = load(res_path)
	sp.scale = Vector2(sc, sc)
	sp.flip_h = flip_h
	sp.z_index = z_idx
	if sp.texture:
		sp.offset = Vector2(0.0, -float(sp.texture.get_height()) * 0.46)
	sp.position = foot_pos
	add_child(sp)
	return sp

func _process(delta: float) -> void:
	_t += delta
	# Gentle floating diorama drift
	if _bg:
		_bg.position = Vector2(360.0 + sin(_t * 0.45) * 8.0, 640.0 + cos(_t * 0.35) * 6.0)
	# Cheerful welcoming hops
	var bx := absf(sin(_t * 3.0)) * 16.0
	var sx := absf(sin(_t * 3.0 + 0.9)) * 15.0
	var rx := absf(sin(_t * 3.8 + 1.8)) * 18.0
	if _xinxin:
		_xinxin.position = Vector2(XINXIN_BASE.x, XINXIN_BASE.y - bx)
		_xinxin.scale = Vector2(0.50 * (1.0 - bx * 0.003), 0.50 * (1.0 + bx * 0.004))
	if _xingxing:
		_xingxing.position = Vector2(XINGXING_BASE.x, XINGXING_BASE.y - sx)
		_xingxing.scale = Vector2(0.47 * (1.0 - sx * 0.003), 0.47 * (1.0 + sx * 0.004))
	if _bunny:
		_bunny.position = Vector2(BUNNY_BASE.x, BUNNY_BASE.y - rx)
		_bunny.scale = Vector2(0.44 * (1.0 - rx * 0.003), 0.44 * (1.0 + rx * 0.004))
	if _fx:
		_fx.queue_redraw()

func _draw_ellipse(center: Vector2, rx: float, ry: float, col: Color) -> void:
	var pts := PackedVector2Array()
	for i in range(28):
		var a := TAU * float(i) / 28.0
		pts.append(center + Vector2(cos(a) * rx, sin(a) * ry))
	_fx.draw_colored_polygon(pts, col)

func _draw_fx() -> void:
	# Soft contact shadows under welcoming trio
	_draw_ellipse(XINXIN_BASE + Vector2(0, 4), 48.0, 16.0, Color(0.08, 0.14, 0.06, 0.34))
	_draw_ellipse(XINGXING_BASE + Vector2(0, 4), 44.0, 15.0, Color(0.08, 0.14, 0.06, 0.34))
	_draw_ellipse(BUNNY_BASE + Vector2(0, 4), 32.0, 11.0, Color(0.08, 0.14, 0.06, 0.30))

	# Warm golden floating starlight particles
	for p in _particles:
		var py := fmod(float(p["y"]) - _t * float(p["spd"]) + 1280.0, 1280.0)
		var px := float(p["x"]) + sin(_t * 1.4 + float(p["phase"])) * 14.0
		var alpha := 0.35 + 0.50 * (0.5 + 0.5 * sin(_t * 2.6 + float(p["phase"])))
		var r := float(p["r"])
		_fx.draw_circle(Vector2(px, py), r * 2.2, Color(1.0, 0.96, 0.72, alpha * 0.25))
		_fx.draw_circle(Vector2(px, py), r, Color(1.0, 0.98, 0.85, alpha))
