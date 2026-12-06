extends Node2D

var sim: Node
var _soot: Array[Dictionary] = []
var _soot_wait := 0.0

func _process(delta: float) -> void:
	_step_soot(delta)
	queue_redraw()

func _step_soot(delta: float) -> void:
	if sim == null:
		return
	_soot_wait -= delta
	if _soot_wait <= 0.0 and _soot.size() < 48:
		_soot_wait = 0.1
		for craft in sim.planes:
			if not bool(craft["alive"]):
				continue
			var damage := int(craft.get("damage", 0))
			if damage < 1:
				continue
			var face := float(craft["facing"])
			var pos := Vector2(float(craft["x"]), float(craft["y"]))
			var span := randf_range(0.7, 1.1)
			_soot.append({
				"pos": pos + Vector2(-16.0 * face, -8.0),
				"vel": Vector2(randf_range(-8.0, 8.0), randf_range(-26.0, -10.0)),
				"life": span,
				"span": span,
				"radius": randf_range(12.0, 18.0),
				"kind": "smoke",
			})
			if damage >= 2:
				_soot.append({
					"pos": pos + Vector2(14.0 * face, -8.0),
					"vel": Vector2(randf_range(-8.0, 8.0), randf_range(-24.0, -8.0)),
					"life": span,
					"span": span,
					"radius": randf_range(11.0, 16.0),
					"kind": "smoke",
				})
			if damage >= 3:
				var oil_span := randf_range(1.3, 1.9)
				_soot.append({
					"pos": pos + Vector2(-26.0 * face, 16.0),
					"vel": Vector2(-18.0 * face, randf_range(-2.0, 2.0)),
					"life": oil_span,
					"span": oil_span,
					"radius": randf_range(10.0, 16.0),
					"kind": "oil",
				})
	var kept: Array[Dictionary] = []
	for puff in _soot:
		puff["life"] = float(puff["life"]) - delta
		puff["pos"] = (puff["pos"] as Vector2) + (puff["vel"] as Vector2) * delta
		puff["radius"] = float(puff["radius"]) + (6.0 if str(puff["kind"]) == "oil" else 12.0) * delta
		if float(puff["life"]) > 0.0:
			kept.append(puff)
	_soot = kept

func _draw() -> void:
	if sim == null:
		return
	var world := Vector2(1280, 720)
	var night := PosterArt.is_night()
	var sky := Color("102033") if night else Color("d7ecf4")
	var deep := Color("0b3a4a") if night else Color("1c7c8a")
	var shallow := Color("14607a") if night else Color("3aa0b0")
	draw_rect(Rect2(Vector2.ZERO, world), sky)
	draw_rect(Rect2(0, 300, world.x, world.y - 300), deep)
	for i in 8:
		var y := 300.0 + float(i) * 18.0
		draw_rect(Rect2(0, y, world.x, 18), shallow.lerp(deep, float(i) / 7.0))
	var crest := PackedVector2Array()
	for x in 33:
		var px := float(x) * 40.0
		crest.append(Vector2(px, sim.wave_y(px) - 8.0))
	if crest.size() >= 2:
		draw_polyline(crest, Color(0.85, 0.95, 0.96, 0.85), 3.0, false)
	var island := Rect2(560, 390, 160, 180)
	draw_rect(island, Color("c4a36a") if not night else Color("6d5a3a"))
	draw_colored_polygon(PackedVector2Array([
		Vector2(560, 430), Vector2(640, 340), Vector2(720, 430),
	]), Color("8d9a62") if not night else Color("3d4a32"))
	for rock in sim.rocks:
		var pos: Vector2 = rock
		draw_circle(pos, 18, Color(0.25, 0.32, 0.38, 0.55))
		draw_circle(pos + Vector2(-6, -4), 8, Color(0.4, 0.48, 0.52, 0.4))
	for fish in sim.fish:
		_fish(fish["pos"], float(fish["dir"]))
	for berg in sim.icebergs:
		_ice(berg["pos"])
	for shell in sim.shells:
		draw_circle(shell["pos"], 4.0, Color("f4e6c8"))
		draw_circle(shell["pos"], 2.0, PosterArt.swatch(str(shell.get("color", "vermilion")))["body"])
	for puff in _soot:
		var life := float(puff["life"])
		var span := float(puff["span"])
		var alpha := clampf(life / span, 0.0, 1.0)
		if str(puff["kind"]) == "oil":
			PosterArt.draw_slick(self, puff["pos"], float(puff["radius"]), alpha * 0.85)
		else:
			PosterArt.draw_smoke(self, puff["pos"], float(puff["radius"]), alpha, float(sim.age))
	for craft in sim.planes:
		if not bool(craft["alive"]):
			continue
		_ship(craft)

func _fish(pos: Vector2, dir: float) -> void:
	var face := 1.0 if dir >= 0.0 else -1.0
	draw_colored_polygon(PackedVector2Array([
		pos + Vector2(-12 * face, 0),
		pos + Vector2(8 * face, -6),
		pos + Vector2(8 * face, 6),
	]), Color("e07a32"))
	draw_circle(pos + Vector2(2 * face, 0), 6, Color("f0a35a"))

func _ice(pos: Vector2) -> void:
	draw_colored_polygon(PackedVector2Array([
		pos + Vector2(-22, 16),
		pos + Vector2(-8, -20),
		pos + Vector2(6, -8),
		pos + Vector2(20, 16),
	]), Color("e7f3f4"))
	draw_polyline(PackedVector2Array([
		pos + Vector2(-22, 16), pos + Vector2(-8, -20), pos + Vector2(6, -8), pos + Vector2(20, 16),
	]), PosterArt.INK, 2.0, false)

func _ship(craft: Dictionary) -> void:
	var pos := Vector2(float(craft["x"]), float(craft["y"]))
	var face := float(craft["facing"])
	var body: Color = PosterArt.swatch(str(craft["role"]))["body"]
	var damage := int(craft.get("damage", 0))
	draw_colored_polygon(PackedVector2Array([
		pos + Vector2(-34 * face, 8),
		pos + Vector2(34 * face, 8),
		pos + Vector2(24 * face, 18),
		pos + Vector2(-28 * face, 18),
	]), body)
	draw_rect(Rect2(pos + Vector2(-8 * face, -10), Vector2(16, 16)), body.darkened(0.25))
	var aim := float(craft["aim"])
	var muzzle := pos + Vector2(cos(aim) * 28.0 * face, -sin(aim) * 28.0)
	draw_line(pos + Vector2(0, -4), muzzle, PosterArt.INK, 3.0)
	if damage >= 3:
		PosterArt.draw_flame(self, pos + Vector2(-16 * face, -4), 0.8, float(sim.age))
	if damage >= 4:
		PosterArt.draw_flame(self, pos + Vector2(16 * face, -4), 0.9, float(sim.age) + 1.0)
