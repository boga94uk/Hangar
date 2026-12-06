extends Node2D

var sim: Node

func _process(_delta: float) -> void:
	queue_redraw()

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
	if damage >= 1:
		PosterArt.draw_smoke(self, pos + Vector2(-16 * face, -6), 8, 0.8)
	if damage >= 2:
		PosterArt.draw_smoke(self, pos + Vector2(16 * face, -6), 8, 0.75)
	if damage >= 3:
		PosterArt.draw_flame(self, pos + Vector2(-16 * face, -4), 0.8, float(sim.age))
		draw_circle(pos + Vector2(-30 * face, 16), 10, Color(0.08, 0.08, 0.07, 0.55))
	if damage >= 4:
		PosterArt.draw_flame(self, pos + Vector2(16 * face, -4), 0.9, float(sim.age) + 1.0)
