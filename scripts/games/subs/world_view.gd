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
		PosterArt.draw_iceberg(self, berg["pos"], float(berg["radius"]), float(sim.age))
	for rock in sim.rocks:
		_rock(rock["pos"], float(rock["radius"]))
	for plant in sim.plants:
		var base: Vector2 = plant
		var shown := 0.85 if _revealed(base) else 0.5
		var height := 36.0 + fmod(base.x, 22.0)
		PosterArt.draw_kelp(self, base, float(sim.age), height, shown)
	for fish in sim.fish:
		PosterArt.draw_fish(self, fish["pos"], float(fish["dir"]), float(sim.age))
	for bubble in sim.bubbles:
		var alpha := clampf(float(bubble["life"]) / 3.0, 0.0, 1.0)
		draw_circle(bubble["pos"], float(bubble["radius"]), Color(0.85, 0.93, 0.96, alpha * 0.65))
	for shot in sim.shots:
		PosterArt.draw_torpedo(self, shot["pos"], shot["vel"])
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
	PosterArt.draw_boulder(self, pos, radius, float(sim.age))

func _sub(sub: Dictionary) -> void:
	var pos: Vector2 = sub["pos"]
	PosterArt.draw_submarine(self, pos, float(sub["facing"]), str(sub["role"]), str(sub.get("style", "stripes")), float(sim.age))
	if pos.y >= 360.0:
		draw_circle(pos, 150, Color(1, 0.95, 0.8, 0.045))

