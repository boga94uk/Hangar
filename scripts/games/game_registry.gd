extends Node

var _games: Array[Dictionary] = []

func _ready() -> void:
	register({
		"id": "biplanes",
		"title": "Biplanes",
		"players": 4,
		"scene": "res://scenes/biplanes.tscn",
		"summary": "Turn, fly, and fire.",
	})
	register({
		"id": "ships",
		"title": "Ships",
		"players": 4,
		"scene": "res://scenes/ships.tscn",
		"summary": "Sail, aim, and lob a shell.",
	})
	register({
		"id": "submarines",
		"title": "Submarines",
		"players": 4,
		"scene": "res://scenes/subs.tscn",
		"summary": "Dive, drift, and fire forward.",
	})

func register(game: Dictionary) -> void:
	for existing in _games:
		if existing["id"] == game["id"]:
			return
	_games.append(game)

func list_games() -> Array[Dictionary]:
	return _games

func get_game(game_id: String) -> Dictionary:
	for game in _games:
		if game["id"] == game_id:
			return game
	return {}
