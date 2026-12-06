extends RefCounted
class_name MatchRoster

static func entries() -> Array:
	if Room.is_online() and not Room.active_seats().is_empty():
		return Room.active_seats()
	if Flow.bot != "":
		return [
			{"slot": 0, "team": 0, "kind": "bot", "name": "Ada", "color": "vermilion", "style": "stripes"},
			{"slot": 1, "team": 1, "kind": "bot", "name": "Ben", "color": "teal", "style": "roundel"},
		]
	return [
		{"slot": 0, "team": 0, "kind": "human", "name": Room.display_name, "color": Room.vehicle_color, "style": Room.vehicle_style},
		{"slot": 1, "team": 1, "kind": "bot", "name": "Rival", "color": PosterArt.other_than(Room.vehicle_color), "style": PosterArt.other_style(Room.vehicle_style)},
	]
