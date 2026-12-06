extends Node2D

var sim: Node

func _process(_delta: float) -> void:
	queue_redraw()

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
				scale
			)
		var harm := int(plane.get("damage", 0))
		if harm >= 1:
			var aft := Vector2.from_angle(float(plane["render_rot"])) * (-BiplaneTuning.HULL_TAIL)
			PosterArt.draw_smoke(self, plane["render_pos"] + aft, 8.0 + float(harm) * 3.0, 0.9)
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
