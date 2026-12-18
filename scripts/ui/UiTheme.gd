class_name UiTheme
extends RefCounted

static var _bold: FontFile
static var _med: FontFile

static func bold() -> FontFile:
	if _bold == null:
		_bold = load("res://assets/fonts/GenSenRounded2TW-B.otf")
	return _bold

static func med() -> FontFile:
	if _med == null:
		_med = load("res://assets/fonts/GenSenRounded2TW-M.otf")
	return _med

static func box(bg: Color, border: Color, radius: int = 24, pad_h: int = 18, pad_v: int = 12, bw: int = 3) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = bg
	sb.border_color = border
	sb.set_border_width_all(bw)
	sb.set_corner_radius_all(radius)
	sb.shadow_color = Color(0.22, 0.14, 0.08, 0.20)
	sb.shadow_size = 8
	sb.shadow_offset = Vector2(0, 4)
	sb.content_margin_left = pad_h
	sb.content_margin_right = pad_h
	sb.content_margin_top = pad_v
	sb.content_margin_bottom = pad_v
	return sb

static func make_button(text: String, bg: Color, text_col: Color = Color(0.30, 0.18, 0.10), font_size: int = 24, min_h: int = 68) -> Button:
	var b := Button.new()
	b.text = text
	b.custom_minimum_size = Vector2(0, min_h)
	b.add_theme_font_override("font", bold())
	b.add_theme_font_size_override("font_size", font_size)
	b.add_theme_color_override("font_color", text_col)
	b.add_theme_color_override("font_hover_color", text_col)
	b.add_theme_color_override("font_pressed_color", text_col)
	b.add_theme_stylebox_override("normal", box(bg, bg.darkened(0.22), 26, 18, 10, 3))
	b.add_theme_stylebox_override("hover", box(bg.lightened(0.08), bg.darkened(0.18), 26, 18, 10, 3))
	b.add_theme_stylebox_override("pressed", box(bg.darkened(0.08), bg.darkened(0.28), 26, 18, 10, 3))
	return b

static func make_label(text: String, size: int = 22, is_bold: bool = false, col: Color = Color(0.34, 0.20, 0.12), align: HorizontalAlignment = HORIZONTAL_ALIGNMENT_LEFT) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_override("font", bold() if is_bold else med())
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", col)
	l.horizontal_alignment = align
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	return l
