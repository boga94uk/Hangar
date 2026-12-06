extends RefCounted
class_name PosterTheme

static func build() -> Theme:
	var night := PosterArt.is_night()
	var theme := Theme.new()
	var text := _font("res://assets/fonts/AtkinsonHyperlegible-Regular.ttf")
	var bold := _font("res://assets/fonts/AtkinsonHyperlegible-Bold.ttf")
	if text:
		theme.default_font = text
	theme.default_font_size = 22
	if bold:
		theme.set_font("font", "Button", bold)
	var paper := Color("16202b") if night else PosterArt.IVORY
	var paper_hot := Color("1d2a38") if night else Color("fff8ea")
	var ink := PosterArt.ui_ink()
	var ghost := _box(paper, ink, 2)
	var hover := _box(paper_hot, ink, 2)
	var pressed := _box(paper.darkened(0.08) if night else PosterArt.IVORY_DEEP, ink, 2)
	theme.set_stylebox("normal", "Button", ghost)
	theme.set_stylebox("hover", "Button", hover)
	theme.set_stylebox("pressed", "Button", pressed)
	theme.set_stylebox("focus", "Button", _box(paper, PosterArt.VERMILION, 3))
	theme.set_stylebox("disabled", "Button", _box(Color("24303c") if night else Color("e6dcc6"), Color("5c6a78") if night else Color("8d8474"), 2))
	theme.set_color("font_color", "Button", ink)
	theme.set_color("font_hover_color", "Button", ink)
	theme.set_color("font_pressed_color", "Button", ink)
	theme.set_color("font_disabled_color", "Button", Color("8ea0b0") if night else Color("6d6558"))
	theme.set_font_size("font_size", "Button", 20)
	var field := Color("101820") if night else Color("fffaf0")
	var line := _box(field, ink, 2)
	theme.set_stylebox("normal", "LineEdit", line)
	theme.set_stylebox("focus", "LineEdit", _box(field, PosterArt.VERMILION, 3))
	theme.set_color("font_color", "LineEdit", ink)
	theme.set_color("font_placeholder_color", "LineEdit", Color("8ea0b0") if night else Color("8a8172"))
	theme.set_color("caret_color", "LineEdit", PosterArt.VERMILION)
	theme.set_font_size("font_size", "LineEdit", 22)
	theme.set_color("font_color", "Label", ink)
	var panel := Color(0.07, 0.1, 0.14, 0.94) if night else Color(0.98, 0.95, 0.89, 0.94)
	var panel_box := _box(panel, ink, 2)
	panel_box.content_margin_left = 20
	panel_box.content_margin_right = 20
	panel_box.content_margin_top = 14
	panel_box.content_margin_bottom = 14
	theme.set_stylebox("panel", "PanelContainer", panel_box)
	var track := StyleBoxFlat.new()
	track.bg_color = Color(ink, 0.12)
	track.set_corner_radius_all(3)
	var grab := _box(ink, ink, 0)
	grab.set_corner_radius_all(3)
	grab.content_margin_left = 4
	grab.content_margin_right = 4
	grab.content_margin_top = 8
	grab.content_margin_bottom = 8
	theme.set_stylebox("scroll", "VScrollBar", track)
	theme.set_stylebox("scroll_focus", "VScrollBar", track)
	theme.set_stylebox("grabber", "VScrollBar", grab)
	theme.set_stylebox("grabber_highlight", "VScrollBar", grab)
	theme.set_stylebox("grabber_pressed", "VScrollBar", grab)
	return theme

static func display_font() -> Font:
	var font := _font("res://assets/fonts/PlayfairDisplay-Bold.ttf")
	if font == null:
		font = _font("res://assets/fonts/AtkinsonHyperlegible-Bold.ttf")
	if font == null:
		return ThemeDB.fallback_font
	var varied := FontVariation.new()
	varied.base_font = font
	varied.spacing_glyph = 1
	return varied

static func text_font(bold: bool) -> Font:
	var path := "res://assets/fonts/AtkinsonHyperlegible-Bold.ttf" if bold else "res://assets/fonts/AtkinsonHyperlegible-Regular.ttf"
	var font := _font(path)
	if font == null:
		return ThemeDB.fallback_font
	return font

static func paint_button(btn: Button, kind: String) -> void:
	var night := PosterArt.is_night()
	var fill := Color("16202b") if night else PosterArt.IVORY
	var font := PosterArt.ui_ink()
	var border := PosterArt.ui_ink()
	match kind:
		"ink":
			fill = PosterArt.ui_ink()
			font = Color("16202b") if night else PosterArt.IVORY
			border = fill
		"paper":
			fill = PosterArt.IVORY
			font = PosterArt.INK
			border = PosterArt.IVORY_DEEP
		"vermilion":
			fill = PosterArt.VERMILION
			font = PosterArt.PAPER
			border = PosterArt.VERMILION_DARK
		"teal":
			fill = PosterArt.TEAL
			font = PosterArt.PAPER
			border = PosterArt.TEAL_DARK
		"ghost":
			pass
	var normal := _box(fill, border, 2)
	var hover := _box(fill.lightened(0.08), border, 2)
	var pressed := _box(fill.darkened(0.08), border, 2)
	btn.add_theme_stylebox_override("normal", normal)
	btn.add_theme_stylebox_override("hover", hover)
	btn.add_theme_stylebox_override("pressed", pressed)
	btn.add_theme_stylebox_override("disabled", _box(fill.darkened(0.25), border.lightened(0.2), 2))
	btn.add_theme_color_override("font_color", font)
	btn.add_theme_color_override("font_hover_color", font)
	btn.add_theme_color_override("font_pressed_color", font)
	btn.add_theme_color_override("font_disabled_color", font.darkened(0.15) if kind == "ghost" else Color("f4e6c8"))

static func _box(fill: Color, border: Color, width: int) -> StyleBoxFlat:
	var box := StyleBoxFlat.new()
	box.bg_color = fill
	box.border_color = border
	box.set_border_width_all(width)
	box.set_corner_radius_all(2)
	box.content_margin_left = 16
	box.content_margin_right = 16
	box.content_margin_top = 10
	box.content_margin_bottom = 10
	return box

static func _font(path: String) -> Font:
	if ResourceLoader.exists(path):
		return load(path)
	return null
