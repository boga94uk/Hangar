extends RefCounted
class_name PosterTheme

static func build() -> Theme:
	var theme := Theme.new()
	var text := _font("res://assets/fonts/AtkinsonHyperlegible-Regular.ttf")
	var bold := _font("res://assets/fonts/AtkinsonHyperlegible-Bold.ttf")
	if text:
		theme.default_font = text
	theme.default_font_size = 22
	if bold:
		theme.set_font("font", "Button", bold)
	var ghost := _box(PosterArt.IVORY, PosterArt.INK, 2)
	var hover := _box(Color("fff8ea"), PosterArt.INK, 2)
	var pressed := _box(PosterArt.IVORY_DEEP, PosterArt.INK, 2)
	theme.set_stylebox("normal", "Button", ghost)
	theme.set_stylebox("hover", "Button", hover)
	theme.set_stylebox("pressed", "Button", pressed)
	theme.set_stylebox("focus", "Button", _box(PosterArt.IVORY, PosterArt.VERMILION, 3))
	theme.set_stylebox("disabled", "Button", _box(Color("e6dcc6"), Color("8d8474"), 2))
	theme.set_color("font_color", "Button", PosterArt.INK)
	theme.set_color("font_hover_color", "Button", PosterArt.INK)
	theme.set_color("font_pressed_color", "Button", PosterArt.INK)
	theme.set_color("font_disabled_color", "Button", Color("6d6558"))
	theme.set_font_size("font_size", "Button", 20)
	var line := _box(Color("fffaf0"), PosterArt.INK, 2)
	theme.set_stylebox("normal", "LineEdit", line)
	theme.set_stylebox("focus", "LineEdit", _box(Color("fffaf0"), PosterArt.VERMILION, 3))
	theme.set_color("font_color", "LineEdit", PosterArt.INK)
	theme.set_color("font_placeholder_color", "LineEdit", Color("8a8172"))
	theme.set_color("caret_color", "LineEdit", PosterArt.VERMILION)
	theme.set_font_size("font_size", "LineEdit", 22)
	theme.set_color("font_color", "Label", PosterArt.INK)
	theme.set_stylebox("panel", "PanelContainer", _box(Color(0.98, 0.95, 0.89, 0.94), PosterArt.INK, 2))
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
	var fill := PosterArt.IVORY
	var font := PosterArt.INK
	var border := PosterArt.INK
	match kind:
		"ink":
			fill = PosterArt.INK
			font = PosterArt.IVORY
			border = PosterArt.INK
		"vermilion":
			fill = PosterArt.VERMILION
			font = PosterArt.PAPER
			border = PosterArt.VERMILION_DARK
		"teal":
			fill = PosterArt.TEAL
			font = PosterArt.PAPER
			border = PosterArt.TEAL_DARK
		"ghost":
			fill = PosterArt.IVORY
			font = PosterArt.INK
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
