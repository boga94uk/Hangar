extends Node

var _games: Array[Dictionary] = []

func _ready() -> void:
	register({
		"id": "biplanes",
		"title": "Biplanes",
		"players": 2,
		"scene": "res://scenes/biplanes.tscn",
		"summary": "First to three. Turn, fly, and fire.",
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
