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
	draw_rect(Rect2(Vector2.ZERO, world), sky)
	var surface := PackedVector2Array()
	for step in 65:
		var px := float(step) * 20.0
		surface.append(Vector2(px, sim.wave_y(px)))
	var sea := surface.duplicate()
	sea.append(Vector2(world.x, world.y))
	sea.append(Vector2(0, world.y))
	draw_colored_polygon(sea, deep)
	if surface.size() >= 2:
		draw_polyline(surface, Color(0.9, 0.97, 0.98, 0.9), 3.0, false)
	PosterArt.draw_island(self, Rect2(548, 360, 184, 220), night, float(sim.age))
	for rock in sim.rocks:
		var pos: Vector2 = rock
		draw_circle(pos, 18, Color(0.25, 0.32, 0.38, 0.55))
		draw_circle(pos + Vector2(-6, -4), 8, Color(0.4, 0.48, 0.52, 0.4))
	for fish in sim.fish:
		_fish(fish["pos"], float(fish["dir"]))
	for shell in sim.shells:
		var vel: Vector2 = shell["vel"]
		PosterArt.draw_shell(self, shell["pos"], vel, str(shell.get("color", "vermilion")))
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

func _ship(craft: Dictionary) -> void:
	var pos := Vector2(float(craft["x"]), float(craft["y"]))
	PosterArt.draw_ship(
		self,
		pos,
		float(craft["facing"]),
		sim.wave_heel(pos.x),
		float(craft["aim"]),
		str(craft["role"]),
		str(craft.get("style", "stripes")),
		int(craft.get("damage", 0)),
		float(sim.age),
		float(craft.get("vx", 0.0))
	)
