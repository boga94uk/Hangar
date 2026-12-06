extends RefCounted
class_name PosterArt

const IVORY := Color("f4e6c8")
const IVORY_DEEP := Color("e7d3a4")
const HORIZON := Color("e8c48a")
const SUN := Color("f8f1dd")
const SUN_RING := Color("e2b15a")
const RIDGE_FAR := Color("7e909c")
const RIDGE_NEAR := Color("3e4e5c")
const INK := Color("1c2430")
const CREAM := Color("f6e7c4")
const VERMILION := Color("d9382b")
const VERMILION_DARK := Color("8e1e16")
const TEAL := Color("0e6e6a")
const TEAL_DARK := Color("083f3e")
const ROUNDEL_RED := Color("c73a2a")
const PAPER := Color("f4f0e4")
const COLOR_IDS: PackedStringArray = ["vermilion", "teal", "gold", "silver", "plum", "forest", "copper", "azure", "rose", "violet"]
const STYLE_IDS: PackedStringArray = ["stripe", "stripes", "roundel", "chevron", "star"]

static func is_night() -> bool:
	return Room.layout_theme == "night"

static func ui_ink() -> Color:
	return Color("f4e6c8") if is_night() else INK

static func ui_caption() -> Color:
	return Color("9fd0cc") if is_night() else TEAL_DARK

static func draw_field(ci: CanvasItem, rect: Rect2, time_s: float) -> void:
	var night := is_night()
	var sky_bottom := rect.position.y + BiplaneTuning.SKY_BOTTOM * (rect.size.y / BiplaneTuning.WORLD.y)
	var bands := 12
	var sky_h := sky_bottom - rect.position.y
	var sky_top := Color("07111f") if night else IVORY
	var sky_low := Color("243e62") if night else HORIZON
	for i in bands:
		var t := float(i) / float(bands - 1)
		var color := sky_top.lerp(sky_low, t)
		var y := rect.position.y + sky_h * float(i) / float(bands)
		var h := sky_h / float(bands) + 1.5
		ci.draw_rect(Rect2(rect.position.x, y, rect.size.x, h), color)
	var sun := rect.position + Vector2(rect.size.x * 0.20, rect.size.y * 0.20)
	var sun_r := minf(rect.size.x, rect.size.y) * 0.075
	if night:
		ci.draw_circle(sun, sun_r * 1.05, Color("c5d4e8"))
		ci.draw_circle(sun, sun_r * 0.72, Color("f4f7fb"))
	else:
		ci.draw_circle(sun, sun_r * 1.18, SUN_RING)
		ci.draw_circle(sun, sun_r, SUN)
	draw_clouds(ci, rect, time_s, night)
	var far := _ridge_poly(rect, sky_bottom - rect.size.y * 0.035, 0.055, 11)
	var near := _ridge_poly(rect, sky_bottom + rect.size.y * 0.012, 0.085, 7)
	ci.draw_colored_polygon(far, Color("1a2836") if night else RIDGE_FAR)
	ci.draw_colored_polygon(near, Color("101820") if night else RIDGE_NEAR)
	ci.draw_polyline(_crest(near), Color(0.93, 0.89, 0.80, 0.35), maxf(2.0, rect.size.y * 0.004), true)
	_shed(ci, rect)

static func draw_shadow(ci: CanvasItem, x: float, scale: float = 1.0) -> void:
	var y := BiplaneTuning.SKY_BOTTOM + 22.0
	ci.draw_set_transform(Vector2(x, y), 0.0, Vector2(1.8, 0.18) * scale)
	ci.draw_circle(Vector2.ZERO, 28.0, Color(0.08, 0.10, 0.12, 0.26))
	ci.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)

static func normalize_color(color_id: String) -> String:
	if color_id == "navy":
		return "silver"
	if color_id in COLOR_IDS:
		return color_id
	return "vermilion"

static func swatch(color_id: String) -> Dictionary:
	match normalize_color(color_id):
		"teal":
			return {"id": "teal", "label": "Teal", "body": TEAL, "dark": TEAL_DARK}
		"gold":
			return {"id": "gold", "label": "Gold", "body": Color("c48612"), "dark": Color("7a4e08")}
		"silver", "navy":
			return {"id": "silver", "label": "Silver", "body": Color("c5ccd1"), "dark": Color("6e767c")}
		"plum":
			return {"id": "plum", "label": "Plum", "body": Color("6b2d6b"), "dark": Color("3d1840")}
		"forest":
			return {"id": "forest", "label": "Forest", "body": Color("2d6a32"), "dark": Color("16381a")}
		"copper":
			return {"id": "copper", "label": "Copper", "body": Color("c4622d"), "dark": Color("7a3414")}
		"azure":
			return {"id": "azure", "label": "Azure", "body": Color("2a6fbf"), "dark": Color("143e73")}
		"rose":
			return {"id": "rose", "label": "Rose", "body": Color("d4537e"), "dark": Color("8a2850")}
		"violet":
			return {"id": "violet", "label": "Violet", "body": Color("6a4cc4"), "dark": Color("3a2878")}
		_:
			return {"id": "vermilion", "label": "Vermilion", "body": VERMILION, "dark": VERMILION_DARK}

static func normalize_style(style_id: String) -> String:
	if style_id in STYLE_IDS:
		return style_id
	return "stripes"

static func style_label(style_id: String) -> String:
	match normalize_style(style_id):
		"stripe":
			return "1 stripe"
		"roundel":
			return "Roundel"
		"chevron":
			return "Chevron"
		"star":
			return "Star"
		_:
			return "2 stripes"

static func other_style(style_id: String) -> String:
	var current := normalize_style(style_id)
	var index := STYLE_IDS.find(current)
	return STYLE_IDS[(index + 1) % STYLE_IDS.size()]

static func other_than(color_id: String) -> String:
	if normalize_color(color_id) == "teal":
		return "vermilion"
	return "teal"

static func on_ink(color_id: String) -> Color:
	var body: Color = swatch(color_id)["body"]
	if body.get_luminance() < 0.2:
		return body.lightened(0.5)
	return body

static func draw_biplane(ci: CanvasItem, pos: Vector2, rot: float, role: String, prop_frame: int, flashing: bool, scale: float = 1.0, style: String = "") -> void:
	var paint := swatch(role)
	var livery := normalize_style(style)
	var body: Color = paint["body"]
	var body_dark: Color = paint["dark"]
	var heading := wrapf(rot, -PI, PI)
	var draw_rot := heading
	var draw_scale := Vector2(scale, scale)
	if absf(heading) > PI * 0.5:
		draw_rot = wrapf(heading - PI, -PI, PI)
		draw_scale.x = -scale
	ci.draw_set_transform(pos, draw_rot, draw_scale)
	_tail(ci, body, body_dark)
	_wing(ci, Rect2(Vector2(-22, 8), Vector2(72, 7)), body, livery)
	_gear(ci)
	ci.draw_line(Vector2(52, -46), Vector2(40, 10), INK, 2.2)
	ci.draw_line(Vector2(8, -46), Vector2(-2, 10), INK, 2.2)
	ci.draw_line(Vector2(52, -46), Vector2(-2, 10), Color(INK, 0.55), 1.0)
	ci.draw_line(Vector2(8, -46), Vector2(40, 10), Color(INK, 0.55), 1.0)
	_poly(ci, PackedVector2Array([
		Vector2(-90, -1), Vector2(-55, -7), Vector2(0, -9), Vector2(40, -8),
		Vector2(64, -6), Vector2(78, 0), Vector2(64, 10), Vector2(10, 12),
		Vector2(-40, 11), Vector2(-90, 5),
	]), body)
	ci.draw_line(Vector2(-70, 1), Vector2(48, 1), CREAM, 1.4)
	_livery_body(ci, livery)
	ci.draw_rect(Rect2(6, -13, 18, 6), INK)
	ci.draw_circle(Vector2(15, -15), 3.4, INK)
	ci.draw_circle(Vector2(16.2, -16.2), 1.1, CREAM)
	_wing(ci, Rect2(Vector2(-10, -52), Vector2(80, 6)), body, livery)
	ci.draw_line(Vector2(48, -8), Vector2(56, -46), INK, 2.0)
	ci.draw_line(Vector2(6, -9), Vector2(12, -46), INK, 2.0)
	ci.draw_circle(Vector2(72, 1), 12.0, Color("5c6564"))
	ci.draw_circle(Vector2(74, -3), 3.2, Color("c9c4b4"))
	ci.draw_line(Vector2(66, -4), Vector2(66, 7), Color("2c3332"), 1.2)
	ci.draw_line(Vector2(70, -6), Vector2(70, 8), Color("2c3332"), 1.2)
	_propeller(ci, prop_frame)
	if flashing:
		var nose := Vector2(100, 1)
		ci.draw_colored_polygon(PackedVector2Array([
			nose,
			nose + Vector2(18, -4),
			nose + Vector2(11, 0),
			nose + Vector2(17, 4),
		]), Color("fff6d4"))
	ci.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)

static func draw_bullet(ci: CanvasItem, pos: Vector2, vel: Vector2, role: String) -> void:
	var dir := vel.normalized()
	if dir.length_squared() < 0.01:
		dir = Vector2.RIGHT
	var tint: Color = swatch(role)["body"]
	ci.draw_line(pos - dir * 12.0, pos + dir * 3.0, Color("fff8e6"), 3.2)
	ci.draw_circle(pos, 3.0, tint)
	ci.draw_circle(pos, 1.3, PAPER)

static func draw_smoke(ci: CanvasItem, pos: Vector2, radius: float, alpha: float, phase: float = 0.0) -> void:
	var haze := clampf(alpha, 0.0, 1.0)
	if haze <= 0.02 or radius <= 0.5:
		return
	var spin := phase + pos.x * 0.02 + pos.y * 0.015
	var drift := Vector2(sin(spin), cos(spin * 0.8)) * radius * 0.12
	var main := pos + drift
	_soft_disk(ci, main + Vector2(0.0, radius * 0.12), radius * 1.12, Color(0.22, 0.21, 0.2), haze * 0.9)
	_soft_disk(ci, main, radius, Color(0.72, 0.7, 0.66), haze)
	var lobe := Vector2(sin(spin + 1.2), cos(spin)) * radius * 0.34
	_soft_disk(ci, main + lobe, radius * 0.72, Color(0.8, 0.78, 0.74), haze * 0.75)
	_soft_disk(ci, main + Vector2(-lobe.x * 0.4, radius * 0.16), radius * 0.5, Color(0.55, 0.54, 0.52), haze * 0.6)
	_soft_disk(ci, main + Vector2(radius * 0.06, -radius * 0.28), radius * 0.32, Color(0.93, 0.91, 0.86), haze * 0.45)

static func draw_slick(ci: CanvasItem, pos: Vector2, radius: float, alpha: float) -> void:
	var haze := clampf(alpha, 0.0, 1.0)
	if haze <= 0.02 or radius <= 0.5:
		return
	ci.draw_set_transform(pos, 0.0, Vector2(1.85, 0.42))
	_soft_disk(ci, Vector2.ZERO, radius, Color(0.05, 0.045, 0.03), haze)
	_soft_disk(ci, Vector2(radius * 0.22, 0.0), radius * 0.48, Color(0.16, 0.13, 0.08), haze * 0.45)
	ci.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)

static func _soft_disk(ci: CanvasItem, center: Vector2, radius: float, color: Color, alpha: float) -> void:
	if alpha < 0.02 or radius < 0.5:
		return
	var rings := 8
	for i in rings:
		var t := float(i) / float(rings - 1)
		var ring_alpha := alpha * pow(t, 1.2) * 0.28
		if ring_alpha < 0.01:
			continue
		var wobble := Vector2(sin(t * 9.0 + center.x * 0.05), cos(t * 7.0 + center.y * 0.05)) * radius * 0.05
		ci.draw_circle(center + wobble, lerpf(radius * 1.08, radius * 0.16, t), Color(color.r, color.g, color.b, ring_alpha))

static func draw_bird(ci: CanvasItem, pos: Vector2, flap: float, perched: bool) -> void:
	var wing := 7.0 + (0.0 if perched else sin(flap) * 5.0)
	var body := Color("2a241c")
	ci.draw_colored_polygon(PackedVector2Array([
		pos + Vector2(-8, 1),
		pos + Vector2(-1, -wing),
		pos + Vector2(2, 0),
	]), Color("3e3428"))
	ci.draw_colored_polygon(PackedVector2Array([
		pos + Vector2(-8, 1),
		pos + Vector2(-1, wing),
		pos + Vector2(2, 0),
	]), Color("2c241c"))
	ci.draw_circle(pos, 4.2, body)
	ci.draw_colored_polygon(PackedVector2Array([
		pos + Vector2(3, -1),
		pos + Vector2(9, 0),
		pos + Vector2(3, 2),
	]), Color("c48612"))
	ci.draw_circle(pos + Vector2(1.5, -1.2), 0.8, Color("f4e6c8"))

static func draw_flame(ci: CanvasItem, pos: Vector2, scale: float, time_s: float) -> void:
	var flick := 0.74 + 0.26 * sin(time_s * 31.0)
	var lean := sin(time_s * 17.0) * 2.4 * scale
	var base_l := pos + Vector2(-5.5 * scale, 2.4 * scale)
	var base_r := pos + Vector2(5.5 * scale, 2.6 * scale)
	var tip := pos + Vector2(lean, -12.0 * scale * flick)
	ci.draw_colored_polygon(PackedVector2Array([base_l, base_r, tip]), Color(0.86, 0.24, 0.05, 0.9))
	ci.draw_colored_polygon(PackedVector2Array([
		pos + Vector2(-3.0 * scale, 1.6 * scale),
		pos + Vector2(3.0 * scale, 1.8 * scale),
		pos + Vector2(lean * 0.45, -7.2 * scale * flick),
	]), Color(1.0, 0.74, 0.26, 0.95))
	ci.draw_circle(pos + Vector2(lean * 0.15, 0.6 * scale), 2.4 * scale, Color(1.0, 0.94, 0.7, 0.92))

static func draw_bang(ci: CanvasItem, pos: Vector2, radius: float, alpha: float) -> void:
	ci.draw_circle(pos, radius, Color(1.0, 0.82, 0.38, alpha * 0.85))
	ci.draw_circle(pos, radius * 0.62, Color(0.86, 0.22, 0.06, alpha * 0.9))
	ci.draw_circle(pos, radius * 0.28, Color(0.16, 0.1, 0.08, alpha))

static func draw_ship(ci: CanvasItem, pos: Vector2, face: float, heel: float, aim: float, role: String, style: String, damage: int, time_s: float, speed: float) -> void:
	var paint := swatch(role)
	var body: Color = paint["body"]
	var body_dark: Color = paint["dark"]
	var livery := normalize_style(style)
	ci.draw_set_transform(pos, heel, Vector2(face, 1.0))
	if absf(speed) > 12.0:
		var wake := Color(0.85, 0.93, 0.95, 0.55)
		ci.draw_line(Vector2(-46, 6), Vector2(-70, 10), wake, 2.2)
		ci.draw_line(Vector2(-40, 8), Vector2(-62, 14), Color(wake, 0.7), 1.4)
	_poly(ci, PackedVector2Array([
		Vector2(-50, 4), Vector2(-46, -6), Vector2(-18, -11), Vector2(8, -12),
		Vector2(34, -9), Vector2(52, -2), Vector2(46, 7), Vector2(12, 10), Vector2(-36, 9),
	]), body)
	ci.draw_line(Vector2(-44, 4), Vector2(44, 5), body_dark, 3.0)
	ci.draw_line(Vector2(-40, -1), Vector2(36, -1), CREAM, 1.2)
	for i in 5:
		var px := -28.0 + float(i) * 12.0
		ci.draw_circle(Vector2(px, -1.5), 1.7, INK)
		ci.draw_circle(Vector2(px + 0.4, -2.0), 0.6, CREAM)
	_poly(ci, PackedVector2Array([
		Vector2(-8, -12), Vector2(-6, -24), Vector2(16, -24), Vector2(18, -11),
	]), body_dark)
	ci.draw_rect(Rect2(-2, -21, 5, 4), Color("d7ecf4"))
	ci.draw_rect(Rect2(6, -21, 5, 4), Color("d7ecf4"))
	ci.draw_rect(Rect2(4, -30, 8, 8), body)
	ci.draw_rect(Rect2(4, -30, 8, 8).grow(0.6), INK, false, 1.4)
	ci.draw_rect(Rect2(4, -26, 8, 2.4), CREAM)
	ci.draw_line(Vector2(8, -12), Vector2(8, -38), INK, 1.6)
	ci.draw_line(Vector2(2, -34), Vector2(14, -34), INK, 1.2)
	var flap := sin(time_s * 4.0) * 2.0
	ci.draw_colored_polygon(PackedVector2Array([
		Vector2(8, -38), Vector2(18, -36 + flap), Vector2(8, -34),
	]), CREAM)
	_vessel_mark(ci, Vector2(-24, -4), livery, 0.7)
	var mount := Vector2(30, -12)
	var barrel := Vector2(cos(aim), -sin(aim))
	ci.draw_circle(mount, 4.2, INK)
	ci.draw_line(mount, mount + barrel * 22.0, INK, 3.2)
	ci.draw_line(mount + barrel * 16.0, mount + barrel * 22.0, body, 4.0)
	ci.draw_line(Vector2(48, -2), Vector2(58, -5), INK, 1.6)
	ci.draw_line(Vector2(-48, 2), Vector2(-56, 8), INK, 1.8)
	if damage >= 3:
		draw_flame(ci, Vector2(-18, -14), 0.8, time_s)
	if damage >= 4:
		draw_flame(ci, Vector2(16, -16), 0.9, time_s + 0.4)
	ci.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)

static func island_shore(rect: Rect2) -> float:
	return rect.position.y + 116.0

static func island_land(rect: Rect2) -> PackedVector2Array:
	var left := rect.position.x
	var width := rect.size.x
	var shore := island_shore(rect)
	var crown := shore - 86.0
	return PackedVector2Array([
		Vector2(left + 4, shore),
		Vector2(left + 14, shore - 6),
		Vector2(left + 26, shore - 40),
		Vector2(left + 44, crown + 16),
		Vector2(left + 68, crown),
		Vector2(left + width - 58, crown + 4),
		Vector2(left + width - 36, crown + 18),
		Vector2(left + width - 18, shore - 36),
		Vector2(left + width - 8, shore - 6),
		Vector2(left + width - 2, shore),
	])

static func island_root(rect: Rect2) -> PackedVector2Array:
	var left := rect.position.x
	var width := rect.size.x
	var shore := island_shore(rect)
	return PackedVector2Array([
		Vector2(left + 6, shore - 2),
		Vector2(left + 14, shore + 48),
		Vector2(left + 28, 720),
		Vector2(left + width - 28, 720),
		Vector2(left + width - 14, shore + 48),
		Vector2(left + width - 4, shore - 2),
	])

static func island_blocks(point: Vector2, rect: Rect2) -> bool:
	if Geometry2D.is_point_in_polygon(point, island_land(rect)):
		return true
	return Geometry2D.is_point_in_polygon(point, island_root(rect))

static func draw_island(ci: CanvasItem, rect: Rect2, night: bool, time_s: float) -> void:
	var rock := Color("6d5a3a") if night else Color("8a7352")
	var rock_dark := Color("3e3428") if night else Color("5c4632")
	var wet := Color("2c4038") if night else Color("3d5348")
	var sand := Color("c4a36a") if night else Color("e6d2a4")
	var grass := Color("3d4a32") if night else Color("6e8a48")
	var grass_dark := Color("243024") if night else Color("3e5a32")
	var left := rect.position.x
	var width := rect.size.x
	var shore := island_shore(rect)
	var crown := shore - 86.0
	var column := island_root(rect)
	var column_rock := rock_dark.lerp(wet, 0.42)
	ci.draw_colored_polygon(column, column_rock)
	var column_span := column[2].y - column[0].y
	for band in 6:
		var t := float(band + 1) / 7.0
		var y := lerpf(column[0].y + 18.0, column[2].y - 12.0, t)
		var down := clampf((y - column[0].y) / column_span, 0.0, 1.0)
		var x0 := lerpf(column[0].x, column[2].x, down)
		var x1 := lerpf(column[5].x, column[3].x, down)
		ci.draw_line(Vector2(x0 + 10.0, y), Vector2(x1 - 10.0, y + 2.0), wet.darkened(0.12), 2.2)
	ci.draw_line(column[0], column[2], wet.lightened(0.16), 3.0)
	ci.draw_line(column[5], column[3], rock_dark, 4.0)
	var land := island_land(rect)
	_poly(ci, land, rock)
	ci.draw_line(Vector2(left + 40, crown + 28), Vector2(left + width - 36, crown + 30), rock_dark, 1.5)
	ci.draw_line(Vector2(left + 32, shore - 28), Vector2(left + width - 24, shore - 26), rock_dark, 1.3)
	ci.draw_colored_polygon(PackedVector2Array([
		Vector2(left + 16, shore - 1),
		Vector2(left + 30, shore - 12),
		Vector2(left + width * 0.5, shore - 8),
		Vector2(left + width - 28, shore - 11),
		Vector2(left + width - 10, shore - 1),
	]), sand)
	ci.draw_colored_polygon(PackedVector2Array([
		Vector2(left + 72, crown + 10),
		Vector2(left + 96, crown - 2),
		Vector2(left + width - 64, crown + 2),
		Vector2(left + width - 70, crown + 16),
		Vector2(left + 80, crown + 16),
	]), grass)
	ci.draw_colored_polygon(PackedVector2Array([
		Vector2(left + 88, crown + 12),
		Vector2(left + width * 0.48, crown + 2),
		Vector2(left + width - 78, crown + 12),
	]), grass_dark)
	_tree(ci, Vector2(left + 84, crown + 6), 14.0, time_s, night)
	_tree(ci, Vector2(left + width * 0.48, crown - 2), 18.0, time_s + 0.6, night)
	_tree(ci, Vector2(left + width - 72, crown + 8), 12.0, time_s + 1.1, night)
	var hut := Rect2(left + width * 0.56, crown + 2, 14, 10)
	ci.draw_rect(hut, Color("e7d3a4") if not night else Color("8a7352"))
	ci.draw_rect(hut, INK, false, 1.2)
	ci.draw_colored_polygon(PackedVector2Array([
		hut.position + Vector2(-2, 0),
		hut.position + Vector2(hut.size.x * 0.5, -6),
		hut.position + Vector2(hut.size.x + 2, 0),
	]), Color("8e1e16"))
	ci.draw_rect(Rect2(hut.position + Vector2(5, 4), Vector2(3, 6)), Color("5c4632"))
	for i in 6:
		var tx := left + 28.0 + float(i) * 22.0
		var lift := sin(time_s * 1.4 + float(i)) * 1.4
		ci.draw_line(Vector2(tx, shore + lift), Vector2(tx + 8.0, shore - 3.0 + lift), Color(0.95, 0.97, 0.96, 0.75), 1.5)

static func _tree(ci: CanvasItem, base: Vector2, height: float, time_s: float, night: bool) -> void:
	var sway := sin(time_s * 1.6) * 2.0
	var leaf := Color("1d3a24") if night else Color("2f6a32")
	ci.draw_line(base, base + Vector2(sway, -height * 0.55), Color("5c4632"), 2.2)
	ci.draw_circle(base + Vector2(sway, -height * 0.72), height * 0.28, leaf)
	ci.draw_circle(base + Vector2(sway - 4.0, -height * 0.58), height * 0.2, leaf.lightened(0.08))
	ci.draw_circle(base + Vector2(sway, -height * 0.72), height * 0.28, INK, false, 1.3)

static func draw_submarine(ci: CanvasItem, pos: Vector2, face: float, role: String, style: String, time_s: float) -> void:
	var paint := swatch(role)
	var body: Color = paint["body"]
	var body_dark: Color = paint["dark"]
	ci.draw_set_transform(pos, 0.0, Vector2(face, 1.0))
	ci.draw_colored_polygon(PackedVector2Array([
		Vector2(-8, 7), Vector2(-18, 16), Vector2(-28, 7),
	]), Color(0.75, 0.88, 0.9, 0.35))
	_poly(ci, PackedVector2Array([
		Vector2(-46, 2), Vector2(-40, -8), Vector2(-16, -12), Vector2(18, -11),
		Vector2(40, -5), Vector2(48, 0), Vector2(40, 7), Vector2(16, 11), Vector2(-28, 10), Vector2(-44, 6),
	]), body)
	ci.draw_line(Vector2(-36, 5), Vector2(36, 5), body_dark, 2.4)
	ci.draw_line(Vector2(-34, -1), Vector2(32, -1), CREAM, 1.1)
	for i in 4:
		var px := -22.0 + float(i) * 12.0
		ci.draw_circle(Vector2(px, 1.0), 1.6, INK)
		ci.draw_circle(Vector2(px + 0.4, 0.5), 0.55, CREAM)
	_poly(ci, PackedVector2Array([
		Vector2(-4, -11), Vector2(-2, -22), Vector2(14, -22), Vector2(16, -10),
	]), body_dark)
	ci.draw_rect(Rect2(2, -19, 6, 4), Color("d7ecf4"))
	ci.draw_line(Vector2(6, -22), Vector2(6, -30), INK, 1.5)
	ci.draw_line(Vector2(6, -30), Vector2(12, -30), INK, 1.5)
	ci.draw_line(Vector2(22, 1), Vector2(34, -4), body_dark, 2.2)
	ci.draw_line(Vector2(22, 3), Vector2(34, 7), body_dark, 2.2)
	ci.draw_line(Vector2(-36, -2), Vector2(-46, -7), body_dark, 2.0)
	ci.draw_line(Vector2(-36, 4), Vector2(-46, 8), body_dark, 2.0)
	var spin := int(time_s * 8.0) % 2
	ci.draw_line(Vector2(-46, 0), Vector2(-52, -6 if spin == 0 else 6), CREAM, 1.6)
	ci.draw_line(Vector2(-46, 0), Vector2(-52, 6 if spin == 0 else -6), CREAM, 1.6)
	ci.draw_circle(Vector2(-46, 0), 1.8, INK)
	ci.draw_line(Vector2(-44, -4), Vector2(-50, -2), INK, 1.4)
	_vessel_mark(ci, Vector2(-16, -2), normalize_style(style), 0.65)
	ci.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)

static func draw_iceberg(ci: CanvasItem, pos: Vector2, radius: float, time_s: float) -> void:
	var bob := sin(time_s * 1.3 + pos.x * 0.01) * 1.6
	var tip := pos + Vector2(0, bob)
	var width := radius * 1.35
	var snow := Color("f4f7fb")
	var shade := Color("c5d4e4")
	var deep := Color("7ea3b8")
	var under := Color(0.45, 0.68, 0.74, 0.45)
	ci.draw_colored_polygon(PackedVector2Array([
		tip + Vector2(-width * 0.85, radius * 0.55),
		tip + Vector2(-width * 0.35, radius * 0.95),
		tip + Vector2(width * 0.45, radius * 0.85),
		tip + Vector2(width * 0.9, radius * 0.4),
	]), under)
	_poly(ci, PackedVector2Array([
		tip + Vector2(-width * 0.72, radius * 0.35),
		tip + Vector2(-width * 0.28, -radius * 0.95),
		tip + Vector2(width * 0.08, -radius * 0.45),
		tip + Vector2(width * 0.46, -radius * 0.15),
		tip + Vector2(width * 0.7, radius * 0.38),
		tip + Vector2(width * 0.1, radius * 0.48),
		tip + Vector2(-width * 0.2, radius * 0.22),
	]), snow)
	ci.draw_colored_polygon(PackedVector2Array([
		tip + Vector2(-width * 0.05, -radius * 0.2),
		tip + Vector2(width * 0.42, -radius * 0.08),
		tip + Vector2(width * 0.62, radius * 0.36),
		tip + Vector2(width * 0.05, radius * 0.28),
	]), shade)
	ci.draw_line(tip + Vector2(-width * 0.1, -radius * 0.55), tip + Vector2(-width * 0.02, radius * 0.1), deep, 1.6)
	ci.draw_line(tip + Vector2(width * 0.16, -radius * 0.28), tip + Vector2(width * 0.22, radius * 0.18), Color("e7eef4"), 1.3)

static func draw_shell(ci: CanvasItem, pos: Vector2, vel: Vector2, role: String) -> void:
	var dir := vel.normalized()
	if dir.length_squared() < 0.01:
		dir = Vector2.RIGHT
	var tint: Color = swatch(role)["body"]
	ci.draw_line(pos - dir * 10.0, pos, Color(0.2, 0.16, 0.1, 0.35), 2.0)
	ci.draw_line(pos - dir * 6.0, pos + dir * 5.0, INK, 3.4)
	ci.draw_circle(pos + dir * 5.0, 2.6, tint)
	ci.draw_circle(pos - dir * 2.0, 1.5, Color("f4e6c8"))

static func draw_fish(ci: CanvasItem, pos: Vector2, dir: float, time_s: float, pitch: float = 0.0) -> void:
	var face := 1.0 if dir >= 0.0 else -1.0
	var wag := sin(time_s * 7.0 + pos.x * 0.04) * 2.4
	var warm := int(absf(pos.x)) % 2 == 0
	var back := Color("d06a2a") if warm else Color("3d7f96")
	var belly := Color("f6e2c8") if warm else Color("e7f3f4")
	var fin := back.darkened(0.18)
	ci.draw_set_transform(pos, pitch, Vector2(face, 1.0))
	_poly(ci, PackedVector2Array([
		Vector2(-16, 0),
		Vector2(-22, -5 + wag),
		Vector2(-17, wag * 0.2),
		Vector2(-22, 5 + wag * 0.4),
	]), fin)
	_poly(ci, PackedVector2Array([
		Vector2(-12, 0),
		Vector2(-4, -5.2),
		Vector2(6, -4.2),
		Vector2(13, -1.2),
		Vector2(13, 2.2),
		Vector2(5, 5.0),
		Vector2(-5, 4.2),
	]), back)
	ci.draw_colored_polygon(PackedVector2Array([
		Vector2(-8, 1.2),
		Vector2(8, 0.4),
		Vector2(11, 2.0),
		Vector2(4, 4.6),
		Vector2(-5, 3.8),
	]), belly)
	_poly(ci, PackedVector2Array([
		Vector2(-1, -4),
		Vector2(2, -9),
		Vector2(6, -3.2),
	]), fin)
	ci.draw_line(Vector2(1, 2), Vector2(6, 5), fin, 1.3)
	ci.draw_circle(Vector2(7.2, -1.1), 1.5, INK)
	ci.draw_circle(Vector2(7.6, -1.4), 0.55, CREAM)
	ci.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)

static func draw_boulder(ci: CanvasItem, pos: Vector2, radius: float, time_s: float) -> void:
	var rock := Color("3e4852")
	var lite := Color("8ea0ac")
	var pts := PackedVector2Array()
	for i in 7:
		var angle := -PI * 0.62 + TAU * float(i) / 7.0
		var wobble := 0.76 + 0.24 * absf(sin(float(i) * 1.7 + pos.x * 0.013))
		var flat := 0.62 if sin(angle) > 0.15 else 0.92
		pts.append(pos + Vector2(cos(angle) * radius * wobble, sin(angle) * radius * flat * wobble))
	_poly(ci, pts, rock)
	var gleam := Vector2(sin(time_s * 0.7 + pos.y), 0.0)
	ci.draw_colored_polygon(PackedVector2Array([
		pts[1], pts[2], (pts[2] + pts[3]) * 0.5, (pts[1] + pts[5]) * 0.5,
	]), lite)
	ci.draw_line(pts[6] + gleam, pts[0], Color(0.9, 0.93, 0.95, 0.45), 1.2)

static func draw_kelp(ci: CanvasItem, base: Vector2, time_s: float, height: float, alpha: float) -> void:
	var ink := Color(0.08, 0.16, 0.12, alpha)
	ci.draw_circle(base + Vector2(0, 1), 2.4, Color(0.32, 0.24, 0.16, alpha))
	for i in 3:
		var reach := height * (0.72 + float(i) * 0.14)
		var phase := time_s * 1.25 + float(i) * 0.9 + base.x * 0.03
		var origin := base + Vector2(float(i) * 4.0 - 4.0, 0.0)
		var mid := origin + Vector2(sin(phase) * 6.0, -reach * 0.48)
		var tip := origin + Vector2(sin(phase + 0.5) * 12.0, -reach)
		var green := Color(0.12, 0.42, 0.28, alpha).lerp(Color(0.36, 0.72, 0.4, alpha), float(i) / 2.0)
		ci.draw_polyline(PackedVector2Array([origin, mid, tip]), green, 2.3, true)
		ci.draw_colored_polygon(PackedVector2Array([
			tip,
			tip + Vector2(9.0, 5.0),
			tip + Vector2(2.0, 8.0),
			tip + Vector2(-6.0, 4.0),
		]), green)
		ci.draw_polyline(PackedVector2Array([
			tip, tip + Vector2(9.0, 5.0), tip + Vector2(2.0, 8.0), tip + Vector2(-6.0, 4.0), tip,
		]), ink, 1.0, true)

static func draw_torpedo(ci: CanvasItem, pos: Vector2, vel: Vector2) -> void:
	var dir := vel.normalized()
	if dir.length_squared() < 0.01:
		dir = Vector2.RIGHT
	var side := Vector2(-dir.y, dir.x)
	ci.draw_colored_polygon(PackedVector2Array([
		pos - dir * 9.0 + side * 2.2,
		pos + dir * 7.0,
		pos - dir * 9.0 - side * 2.2,
	]), Color("d7d2c4"))
	ci.draw_line(pos - dir * 8.0, pos + dir * 6.0, INK, 1.2)
	ci.draw_circle(pos + dir * 6.0, 1.6, Color("c48612"))
	ci.draw_line(pos - dir * 9.0, pos - dir * 16.0, Color(0.8, 0.9, 0.92, 0.45), 1.4)

static func _vessel_mark(ci: CanvasItem, origin: Vector2, style: String, scale: float) -> void:
	match style:
		"stripe":
			ci.draw_rect(Rect2(origin + Vector2(-2, -6) * scale, Vector2(5, 12) * scale), CREAM)
		"stripes":
			ci.draw_rect(Rect2(origin + Vector2(-6, -6) * scale, Vector2(3.5, 12) * scale), CREAM)
			ci.draw_rect(Rect2(origin + Vector2(1, -6) * scale, Vector2(3.5, 12) * scale), CREAM)
		"roundel":
			_roundel(ci, origin, 5.5 * scale)
		"chevron":
			_chevron(ci, origin, 10.0 * scale, 5.0 * scale)
		"star":
			_star(ci, origin, 6.0 * scale, CREAM)

static func draw_clouds(ci: CanvasItem, rect: Rect2, time_s: float, night: bool) -> void:
	var seeds := PackedVector3Array([
		Vector3(0.08, 0.08, 0.052),
		Vector3(0.28, 0.16, 0.036),
		Vector3(0.46, 0.06, 0.060),
		Vector3(0.63, 0.20, 0.034),
		Vector3(0.78, 0.11, 0.048),
		Vector3(0.94, 0.26, 0.030),
	])
	var speeds := PackedFloat32Array([14.0, 9.0, 20.0, 12.0, 17.0, 8.0])
	for i in seeds.size():
		var seed := seeds[i]
		var radius := rect.size.y * seed.z
		var span := rect.size.x + radius * 5.0
		var along := fposmod(rect.size.x * seed.x + time_s * speeds[i], span) - radius * 2.0
		var bob := sin(time_s * 0.35 + float(i) * 1.3) * radius * 0.18
		var center := rect.position + Vector2(along, rect.size.y * seed.y + bob)
		_cloud(ci, center, radius, night)

static func _cloud(ci: CanvasItem, center: Vector2, r: float, night: bool = false) -> void:
	var puff := Color(0.62, 0.70, 0.82, 0.42) if night else Color(0.99, 0.97, 0.94, 0.94)
	var shade := Color(0.34, 0.42, 0.54, 0.28) if night else Color(0.78, 0.82, 0.86, 0.45)
	ci.draw_circle(center + Vector2(0, r * 0.22), r * 0.96, shade)
	ci.draw_circle(center, r, puff)
	ci.draw_circle(center + Vector2(r * 0.95, r * 0.08), r * 0.78, puff)
	ci.draw_circle(center + Vector2(-r * 0.86, r * 0.1), r * 0.66, puff)
	ci.draw_circle(center + Vector2(r * 0.28, -r * 0.46), r * 0.52, puff)

static func _ridge_poly(rect: Rect2, y: float, amp: float, count: int) -> PackedVector2Array:
	var pts := PackedVector2Array()
	pts.append(Vector2(rect.position.x - 4.0, rect.end.y + 4.0))
	for i in count + 1:
		var t := float(i) / float(count)
		var x := rect.position.x + rect.size.x * t
		var wave := sin(t * TAU * 1.7 + float(count)) * 0.55 + sin(t * TAU * 3.1) * 0.45
		var peak := y - rect.size.y * amp * (0.35 + 0.65 * absf(wave))
		pts.append(Vector2(x, peak))
	pts.append(Vector2(rect.end.x + 4.0, rect.end.y + 4.0))
	return pts

static func _crest(poly: PackedVector2Array) -> PackedVector2Array:
	if poly.size() < 3:
		return poly
	return poly.slice(1, poly.size() - 1)

static func _shed(ci: CanvasItem, rect: Rect2) -> void:
	var hangar := BiplaneTuning.hangar_rect()
	var scale := rect.size / BiplaneTuning.WORLD
	var wall := Rect2(rect.position + Vector2(hangar.position.x * scale.x, hangar.position.y * scale.y), Vector2(hangar.size.x * scale.x, hangar.size.y * scale.y))
	ci.draw_rect(wall, Color("2c3a46"))
	var rise := wall.size.y * 0.42
	ci.draw_colored_polygon(PackedVector2Array([
		wall.position + Vector2(-wall.size.x * 0.08, 0),
		wall.position + Vector2(wall.size.x * 0.5, -rise),
		wall.position + Vector2(wall.size.x * 1.08, 0),
	]), INK)
	ci.draw_rect(Rect2(wall.position + Vector2(wall.size.x * 0.38, wall.size.y * 0.38), Vector2(wall.size.x * 0.24, wall.size.y * 0.62)), IVORY_DEEP)

static func _wing(ci: CanvasItem, rect: Rect2, body: Color, style: String = "") -> void:
	ci.draw_rect(rect.grow(1.5), INK)
	ci.draw_rect(rect, body)
	var leading := rect.position + Vector2(2.0, 1.6)
	ci.draw_line(leading, leading + Vector2(rect.size.x - 4.0, 0.0), CREAM, 1.3)
	var livery := style
	if livery == "stripe":
		var stripe_w := rect.size.x / 8.0
		ci.draw_rect(Rect2(rect.position.x + rect.size.x * 0.42, rect.position.y, stripe_w, rect.size.y), CREAM)
	elif livery == "stripes":
		var band := rect.size.x / 9.0
		ci.draw_rect(Rect2(rect.position.x + rect.size.x * 0.28, rect.position.y, band, rect.size.y), CREAM)
		ci.draw_rect(Rect2(rect.position.x + rect.size.x * 0.52, rect.position.y, band, rect.size.y), CREAM)
	elif livery == "roundel":
		_roundel(ci, rect.get_center(), rect.size.y * 0.62)
	elif livery == "chevron":
		_chevron(ci, rect.get_center() + Vector2(-rect.size.y, 0), rect.size.y * 1.4, rect.size.y * 0.42)
	elif livery == "star":
		_star(ci, rect.get_center(), maxf(2.4, rect.size.y * 0.55), CREAM)

static func _roundel(ci: CanvasItem, center: Vector2, rad: float) -> void:
	ci.draw_circle(center, rad, PAPER)
	ci.draw_circle(center, rad * 0.66, ROUNDEL_RED)
	ci.draw_circle(center, rad * 0.28, INK)

static func _gear(ci: CanvasItem) -> void:
	ci.draw_line(Vector2(50, 12), Vector2(36, 40), INK, 2.2)
	ci.draw_line(Vector2(22, 12), Vector2(36, 40), INK, 2.2)
	ci.draw_line(Vector2(28, 40), Vector2(44, 40), INK, 2.0)
	ci.draw_circle(Vector2(36, 46), 10.0, INK)
	ci.draw_circle(Vector2(36, 46), 4.2, CREAM)
	ci.draw_line(Vector2(-96, 6), Vector2(-108, 18), INK, 1.8)

static func _livery_body(ci: CanvasItem, style: String) -> void:
	match style:
		"stripe":
			ci.draw_rect(Rect2(-46, -7, 11, 18), CREAM)
		"stripes":
			ci.draw_rect(Rect2(-70, -6, 7, 16), CREAM)
			ci.draw_rect(Rect2(-56, -7, 7, 17), CREAM)
		"roundel":
			_roundel(ci, Vector2(-16, 1), 8.0)
		"chevron":
			_chevron(ci, Vector2(-58, 0), 16.0, 7.0)
			_chevron(ci, Vector2(-36, 0), 16.0, 7.0)
		"star":
			_star(ci, Vector2(-22, 0), 8.0, CREAM)

static func _chevron(ci: CanvasItem, origin: Vector2, width: float, height: float) -> void:
	ci.draw_colored_polygon(PackedVector2Array([
		origin + Vector2(0, -height),
		origin + Vector2(width, 0),
		origin + Vector2(0, height),
		origin + Vector2(width * 0.38, 0),
	]), CREAM)

static func _star(ci: CanvasItem, center: Vector2, radius: float, fill: Color) -> void:
	var pts := PackedVector2Array()
	for i in 10:
		var angle := -PI * 0.5 + float(i) * PI / 5.0
		var reach := radius if i % 2 == 0 else radius * 0.42
		pts.append(center + Vector2(cos(angle), sin(angle)) * reach)
	_poly(ci, pts, fill)

static func _tail(ci: CanvasItem, body: Color, body_dark: Color) -> void:
	_wing(ci, Rect2(Vector2(-112, -1), Vector2(32, 5)), body)
	_poly(ci, PackedVector2Array([
		Vector2(-82, -5), Vector2(-104, -30), Vector2(-86, -28), Vector2(-72, -4),
	]), body_dark)

static func _propeller(ci: CanvasItem, frame: int) -> void:
	var hub := Vector2(84, 1)
	var spin := float(frame) * 0.72
	ci.draw_circle(hub, 12.0, Color(0.95, 0.9, 0.78, 0.22))
	ci.draw_arc(hub, 26.0, 0, TAU, 32, Color(0.22, 0.16, 0.1, 0.22), 1.0)
	_prop_blade(ci, hub, spin + 0.45, 22.0, Color(0.93, 0.84, 0.62, 0.35), false)
	_prop_blade(ci, hub, spin + PI + 0.45, 22.0, Color(0.93, 0.84, 0.62, 0.35), false)
	_prop_blade(ci, hub, spin, 27.0, Color("e7c98a"), true)
	_prop_blade(ci, hub, spin + PI, 27.0, Color("e7c98a"), true)
	ci.draw_circle(hub, 4.6, Color("4e5658"))
	ci.draw_circle(hub, 4.6, INK, false, 1.2)
	ci.draw_circle(hub + Vector2(1.1, -1.2), 1.5, Color("e6e0d2"))

static func _prop_blade(ci: CanvasItem, hub: Vector2, angle: float, length: float, wood: Color, outlined: bool) -> void:
	var dir := Vector2.from_angle(angle)
	var normal := Vector2(-dir.y, dir.x)
	var root := hub + dir * 3.2
	var belly := hub + dir * length * 0.58
	var tip := hub + dir * length
	var pts := PackedVector2Array([
		root + normal * 1.3,
		belly + normal * 4.6,
		tip + normal * 0.8,
		tip - normal * 0.45,
		belly - normal * 2.2,
		root - normal * 1.5,
	])
	if outlined:
		_poly(ci, pts, wood)
		ci.draw_line(root + dir * 2.0, tip - dir * 2.0, Color("f3e6c4"), 1.1)
	else:
		ci.draw_colored_polygon(pts, wood)

static func _poly(ci: CanvasItem, pts: PackedVector2Array, fill: Color) -> void:
	ci.draw_colored_polygon(pts, fill)
	var closed := pts.duplicate()
	closed.append(pts[0])
	ci.draw_polyline(closed, INK, 2.0, true)
