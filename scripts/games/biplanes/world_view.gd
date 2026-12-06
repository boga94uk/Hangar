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
	if _soot_wait <= 0.0 and _soot.size() < 64:
		_soot_wait = 0.05
		for plane in sim.planes:
			if not bool(plane["alive"]):
				continue
			var harm := int(plane.get("damage", 0))
			if harm < 1:
				continue
			var back := Vector2.from_angle(float(plane["render_rot"])) * -1.0
			var side := Vector2(-back.y, back.x)
			var origin: Vector2 = plane["render_pos"] + back * (BiplaneTuning.HULL_TAIL * 0.4)
			for _n in 2:
				if _soot.size() >= 64:
					break
				var span := randf_range(0.8, 1.25)
				_soot.append({
					"pos": origin + side * randf_range(-7.0, 7.0) + back * randf_range(0.0, 10.0),
					"vel": back * randf_range(28.0, 60.0) + Vector2(randf_range(-14.0, 14.0), randf_range(-46.0, -16.0)),
					"life": span,
					"span": span,
					"radius": randf_range(11.0, 18.0) + float(harm) * 2.0,
				})
	var kept: Array[Dictionary] = []
	for puff in _soot:
		puff["life"] = float(puff["life"]) - delta
		puff["pos"] = (puff["pos"] as Vector2) + (puff["vel"] as Vector2) * delta
		puff["vel"] = (puff["vel"] as Vector2) + Vector2(0.0, -10.0) * delta
		puff["radius"] = float(puff["radius"]) + 16.0 * delta
		if float(puff["life"]) > 0.0:
			kept.append(puff)
	_soot = kept

func _role_for_slot(slot: int) -> String:
	if sim != null:
		for plane in sim.planes:
			if int(plane.get("slot", -1)) == slot:
				return str(plane.get("role", "vermilion"))
	return Room.color_for_slot(slot)

func _draw_trail(trail: PackedVector2Array, color: Color) -> void:
	var run := PackedVector2Array()
	for point in trail:
		if run.size() > 0 and run[run.size() - 1].distance_to(point) > 72.0:
			if run.size() >= 2:
				draw_polyline(run, color, 2.5, false)
			run = PackedVector2Array()
		run.append(point)
	if run.size() >= 2:
		draw_polyline(run, color, 2.5, false)

func _draw() -> void:
	if sim == null:
		return
	var world := BiplaneTuning.WORLD
	PosterArt.draw_field(self, Rect2(Vector2.ZERO, world), float(sim.age))
	for bird in sim.birds:
		if not bool(bird.get("alive", false)):
			continue
		PosterArt.draw_bird(self, bird["pos"], float(sim.age) * 9.0, str(bird.get("mode", "")) == "perch")
	var scale := BiplaneTuning.DRAW_SCALE
	for plane in sim.planes:
		if not bool(plane["alive"]):
			continue
		var pos: Vector2 = plane["render_pos"]
		PosterArt.draw_shadow(self, pos.x, scale)
	for slot in sim.trails.size():
		var trail: PackedVector2Array = sim.trails[slot]
		if trail.size() < 2:
			continue
		var tint: Color = PosterArt.swatch(_role_for_slot(int(slot)))["body"]
		_draw_trail(trail, Color(tint.r, tint.g, tint.b, 0.4))
	for bullet in sim.bullets:
		var pos: Vector2 = bullet["render_pos"]
		var vel: Vector2 = bullet["vel"]
		PosterArt.draw_bullet(self, pos, vel, _role_for_slot(int(bullet["owner"])))
	for puff in _soot:
		var soot_life := float(puff["life"])
		var soot_span := float(puff["span"])
		var soot_alpha := clampf(soot_life / soot_span, 0.0, 1.0)
		PosterArt.draw_smoke(self, puff["pos"], float(puff["radius"]), soot_alpha * 0.95, float(sim.age))
	var prop := int(float(sim.age) / 0.05)
	for plane in sim.planes:
		if not bool(plane["alive"]):
			continue
		var blinking := float(plane["invuln"]) > 0.0 and int(float(sim.age) * 14.0) % 2 == 0
		if not blinking:
			PosterArt.draw_biplane(
				self,
				plane["render_pos"],
				float(plane["render_rot"]),
				str(plane["role"]),
				prop,
				float(plane["flash"]) > 0.0,
				scale,
				str(plane.get("style", "stripes"))
			)
		var harm := int(plane.get("damage", 0))
		if harm >= 2:
			var burn := Vector2.from_angle(float(plane["render_rot"])) * (-BiplaneTuning.HULL_TAIL * 0.35)
			PosterArt.draw_flame(self, plane["render_pos"] + burn, 1.15, float(sim.age))
	for puff in sim.smokes:
		var life := float(puff["life"])
		var span := float(puff["span"])
		var alpha := clampf(life / span, 0.0, 1.0)
		var kind := str(puff.get("kind", "smoke"))
		var radius := float(puff["radius"]) * (1.15 - alpha * 0.4)
		if kind == "bang":
			PosterArt.draw_bang(self, puff["pos"], radius * 1.6, alpha)
		elif kind == "fire":
			PosterArt.draw_flame(self, puff["pos"], maxf(0.45, radius / 14.0), float(sim.age))
		else:
			PosterArt.draw_smoke(self, puff["pos"], radius, alpha)
	draw_rect(Rect2(10, 10, world.x - 20, world.y - 20), PosterArt.INK, false, 7.0)
