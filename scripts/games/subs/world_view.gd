extends Node2D

var sim: Node

func _process(_delta: float) -> void:
	queue_redraw()

func _draw() -> void:
	if sim == null:
		return
	var world := Vector2(1280, 720)
	var night := PosterArt.is_night()
	draw_rect(Rect2(Vector2.ZERO, world), Color("061018") if night else Color("083044"))
	for i in 10:
		var t := float(i) / 9.0
		var y := float(i) * 72.0
		var color := Color("1a6e86").lerp(Color("041018"), t) if not night else Color("0d3048").lerp(Color("02060c"), t)
		draw_rect(Rect2(0, y, world.x, 74), color)
	var crest := PackedVector2Array()
	for x in 33:
		var px := float(x) * 40.0
		crest.append(Vector2(px, 118.0 + sin(float(sim.age) * 1.4 + px * 0.02) * 6.0))
	if crest.size() >= 2:
		draw_polyline(crest, Color(0.75, 0.9, 0.95, 0.7), 2.5, false)
	for berg in sim.bergs:
		_ice(berg)
	for plant in sim.plants:
		_plant(plant)
	for rock in sim.rocks:
		_rock(rock["pos"], float(rock["radius"]))
	for fish in sim.fish:
		_fish(fish["pos"], float(fish["dir"]))
	for bubble in sim.bubbles:
		var alpha := clampf(float(bubble["life"]) / 3.0, 0.0, 1.0)
		draw_circle(bubble["pos"], float(bubble["radius"]), Color(0.85, 0.93, 0.96, alpha * 0.65))
	for shot in sim.shots:
		draw_circle(shot["pos"], 3.5, Color("f6e7c4"))
	for sub in sim.planes:
		if not bool(sub["alive"]):
			continue
		_sub(sub)

func _revealed(pos: Vector2) -> bool:
	if pos.y < 360.0:
		return true
	for sub in sim.planes:
		if not bool(sub["alive"]):
			continue
		if (sub["pos"] as Vector2).distance_to(pos) <= 150.0:
			return true
	return false

func _rock(pos: Vector2, radius: float) -> void:
	var shown := _revealed(pos)
	var alpha := 0.95 if shown else 0.08
	draw_circle(pos, radius, Color(0.35, 0.38, 0.4, alpha))
	draw_circle(pos + Vector2(-radius * 0.2, -radius * 0.25), radius * 0.45, Color(0.55, 0.58, 0.6, alpha * 0.8))

func _plant(pos: Vector2) -> void:
	var alpha := 0.9 if _revealed(pos) else 0.07
	var sway := sin(float(sim.age) * 1.5 + pos.x) * 6.0
	draw_line(pos, pos + Vector2(sway, -28), Color(0.15, 0.45, 0.32, alpha), 3.0)
	draw_line(pos, pos + Vector2(sway * 0.4, -18), Color(0.2, 0.55, 0.36, alpha), 2.0)

func _fish(pos: Vector2, dir: float) -> void:
	var alpha := 0.95 if _revealed(pos) else 0.08
	var face := 1.0 if dir >= 0.0 else -1.0
	draw_colored_polygon(PackedVector2Array([
		pos + Vector2(-10 * face, 0),
		pos + Vector2(7 * face, -5),
		pos + Vector2(7 * face, 5),
	]), Color(0.85, 0.55, 0.2, alpha))

func _ice(pos: Vector2) -> void:
	draw_colored_polygon(PackedVector2Array([
		pos + Vector2(-26, 18),
		pos + Vector2(-6, -26),
		pos + Vector2(8, -10),
		pos + Vector2(28, 18),
	]), Color("d5e7ea"))

func _sub(sub: Dictionary) -> void:
	var pos: Vector2 = sub["pos"]
	var face := float(sub["facing"])
	var body: Color = PosterArt.swatch(str(sub["role"]))["body"]
	draw_set_transform(pos, 0.0, Vector2(face, 1.0))
	draw_colored_polygon(PackedVector2Array([
		Vector2(-28, -8), Vector2(22, -8), Vector2(34, 0), Vector2(22, 8), Vector2(-28, 8),
	]), body)
	draw_rect(Rect2(-6, -16, 10, 10), body.darkened(0.2))
	draw_circle(Vector2(8, -2), 2.2, Color("f4e6c8"))
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
	if pos.y >= 360.0:
		draw_circle(pos, 150, Color(1, 0.95, 0.8, 0.045))

