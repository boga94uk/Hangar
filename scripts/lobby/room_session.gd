extends Node

signal updated
signal join_failed
signal disrupted(message: String, return_to_room: bool)
signal result_posted(summary: Dictionary)

const MAIN := "res://scenes/main.tscn"

var display_name := "Pilot"
var vehicle_color := "vermilion"
var vehicle_style := "stripes"
var preferred_transport := "lan"
var layout_theme := "day"
var friendly_fire := false
var ammo_limit := -1
var win_mode := "score"
var win_target := 3
var win_seconds := 180
var obstacle_count := 1
var players: Array = []
var seats: Array = []
const SEAT_COUNT := 4
const BOT_NAMES: PackedStringArray = ["Ridge", "Pebble", "Wren", "Gale"]
var selected_game_id := ""
var phase := "menu"
var banner := ""
var last_error := ""
var last_summary: Dictionary = {}
var matches_played := 0
var room_id := ""

var _join_time := 0.0
var _ad_time := 0.0
var _expect_local_close := false
var _departing := false
var _host_polite := false
var _polite := {}
var _rematch_block := 0

func _ready() -> void:
	_load_profile()
	Net.session_connected.connect(_on_session_connected)
	Net.session_failed.connect(_on_session_failed)
	Net.peer_left.connect(_on_peer_left)
	Net.host_gone.connect(_on_host_gone)

func _process(delta: float) -> void:
	if phase == "joining":
		_join_time += delta
		if _join_time > 6.5:
			_fail_join("Could not reach the room. Check the address and that both devices share a Wi-Fi network or a hotspot.")
	if Net.is_hosting():
		_ad_time += delta
		if _ad_time >= 0.4:
			_ad_time = 0.0
			Net.update_advertisement(_advertisement())

func set_display_name(raw: String) -> void:
	display_name = clean_name(raw)
	_save_profile()

func set_vehicle_color(color_id: String) -> void:
	vehicle_color = PosterArt.normalize_color(color_id)
	_save_profile()

func set_vehicle_style(style_id: String) -> void:
	vehicle_style = PosterArt.normalize_style(style_id)
	_save_profile()

func color_for_slot(slot: int) -> String:
	for player in players:
		if int(player.get("slot", -1)) == slot:
			var chosen := str(player.get("color", ""))
			if chosen != "":
				return PosterArt.normalize_color(chosen)
	if not is_online() and slot != 0:
		return PosterArt.other_than(vehicle_color)
	if slot == local_slot() or slot == 0:
		return PosterArt.normalize_color(vehicle_color)
	return PosterArt.other_than(vehicle_color)

func clean_name(raw: String) -> String:
	var text := raw.strip_edges().replace("\n", " ").replace("|", "").replace("\t", " ")
	if text.length() > 18:
		text = text.substr(0, 18).strip_edges()
	if text == "":
		return "Pilot"
	return text

func is_host() -> bool:
	return _online() and multiplayer.is_server()

func is_online() -> bool:
	return _online()

func local_id() -> int:
	if not _online():
		return 1
	return multiplayer.get_unique_id()

func local_slot() -> int:
	var mine := local_id()
	for player in players:
		if int(player["id"]) == mine:
			return int(player["slot"])
	return 0

func local_is_ready() -> bool:
	var mine := local_id()
	for player in players:
		if int(player["id"]) == mine:
			return bool(player["ready"])
	return false

func role_line() -> String:
	var paint := PosterArt.swatch(color_for_slot(local_slot()))
	return "You take the %s vehicle." % str(paint["label"]).to_lower()

func set_layout_theme(theme_id: String) -> void:
	layout_theme = "night" if theme_id == "night" else "day"
	_save_profile()
	updated.emit()

func set_match_rule(key: String, value) -> void:
	if is_online() and not is_host():
		return
	match key:
		"friendly":
			friendly_fire = bool(value)
		"ammo":
			ammo_limit = int(value)
		"win_mode":
			win_mode = "time" if str(value) == "time" else "score"
		"win_target":
			win_target = int(value)
		"win_seconds":
			win_seconds = int(value)
		"obstacles":
			obstacle_count = _clean_obstacles(int(value))
	_clear_ready()
	_save_profile()
	if is_online():
		_broadcast()
	else:
		updated.emit()

func cycle_win() -> void:
	if win_mode == "score" and win_target == 3:
		set_match_rule("win_target", 5)
	elif win_mode == "score" and win_target == 5:
		set_match_rule("win_target", 10)
	elif win_mode == "score":
		set_match_rule("win_mode", "time")
		set_match_rule("win_seconds", 60)
	elif win_seconds <= 60:
		set_match_rule("win_seconds", 180)
	elif win_seconds <= 180:
		set_match_rule("win_seconds", 300)
	else:
		set_match_rule("win_mode", "score")
		set_match_rule("win_target", 3)

func cycle_ammo() -> void:
	var order: Array[int] = [-1, 50, 20, 10]
	var index := order.find(ammo_limit)
	set_match_rule("ammo", order[(index + 1) % order.size()])

func cycle_obstacles() -> void:
	var order: Array[int] = [0, 1, 3, 5]
	var index := order.find(_clean_obstacles(obstacle_count))
	set_match_rule("obstacles", order[(index + 1) % order.size()])

func win_label() -> String:
	if win_mode == "time":
		return "Best of %d min" % maxi(1, int(round(float(win_seconds) / 60.0)))
	return "First to %d" % win_target

func ammo_label() -> String:
	if ammo_limit < 0:
		return "Unlimited rounds"
	return "%d rounds" % ammo_limit

func obstacle_label() -> String:
	if obstacle_count <= 0:
		return "Obstacles off"
	return "Obstacles %d" % obstacle_count

func friendly_label() -> String:
	return "Friendly fire on" if friendly_fire else "Friendly fire off"

func active_seats() -> Array:
	var found: Array = []
	for seat in seats:
		var kind := str(seat.get("kind", ""))
		if kind == "human" or kind == "bot":
			found.append(seat)
	return found

func cycle_seat_kind(slot: int) -> void:
	if is_online() and not is_host():
		return
	var seat: Dictionary = _seat(slot)
	if seat.is_empty() or str(seat.get("kind", "")) == "human":
		return
	var order: PackedStringArray = ["open", "bot", "closed"]
	var index := order.find(str(seat.get("kind", "open")))
	var kind := order[(index + 1) % order.size()]
	seat["kind"] = kind
	seat["id"] = 0
	seat["ready"] = kind == "bot"
	if kind == "bot":
		seat["name"] = BOT_NAMES[clampi(slot, 0, BOT_NAMES.size() - 1)]
		seat["color"] = _free_color()
		seat["style"] = _free_style()
	else:
		seat["name"] = ""
		seat["color"] = ""
		seat["style"] = ""
	_clear_ready()
	_sync_players()
	if is_online():
		_broadcast()
	else:
		updated.emit()

func cycle_team(slot: int) -> void:
	if is_online() and not is_host():
		return
	var seat: Dictionary = _seat(slot)
	if seat.is_empty() or str(seat.get("kind", "")) == "closed":
		return
	seat["team"] = 1 - int(seat.get("team", 0))
	_clear_ready()
	if is_online():
		_broadcast()
	else:
		updated.emit()

func can_start() -> bool:
	if not is_host() or phase != "lobby":
		return false
	if Games.get_game(selected_game_id).is_empty():
		return false
	var active := active_seats()
	if active.size() < 2:
		return false
	var teams := {}
	for seat in active:
		teams[int(seat.get("team", 0))] = true
	if teams.size() < 2:
		return false
	for seat in seats:
		if str(seat.get("kind", "")) == "human" and not bool(seat.get("ready", false)):
			return false
	return true

func start_hint() -> String:
	if selected_game_id == "":
		return "Choose a game."
	var active := active_seats()
	if active.size() < 2:
		return "Fill two seats."
	var teams := {}
	for seat in active:
		teams[int(seat.get("team", 0))] = true
	if teams.size() < 2:
		return "Put a vehicle on each team."
	for seat in seats:
		if str(seat.get("kind", "")) == "human" and not bool(seat.get("ready", false)):
			return "Every pilot marks ready."
	if is_host():
		return "Ready to start."
	return "Waiting for the host to start."

func host_room() -> Error:
	if not Net.available():
		last_error = Net.unavailable_reason()
		return ERR_UNAVAILABLE
	room_id = "%08x" % randi()
	_seat_host()
	var err := Net.host_room(_advertisement())
	if err != OK:
		seats.clear()
		players.clear()
		last_error = "Could not open the room. Port %d may already be in use on this device." % LanTransport.GAME_PORT
		phase = "menu"
		return err
	phase = "lobby"
	_seat_host()
	selected_game_id = "biplanes"
	banner = ""
	last_summary = {}
	matches_played = 0
	last_error = ""
	_host_polite = false
	_polite.clear()
	updated.emit()
	return OK

func join_address(host: String, port: int) -> Error:
	if not Net.available():
		last_error = Net.unavailable_reason()
		return ERR_UNAVAILABLE
	if host.strip_edges() == "":
		last_error = "Enter the address of the room."
		return ERR_INVALID_PARAMETER
	phase = "joining"
	_join_time = 0.0
	last_error = ""
	_host_polite = false
	var err := Net.join(host.strip_edges(), port)
	if err != OK:
		phase = "menu"
		last_error = "Could not start a connection to %s." % host
		return err
	return OK

func select_game(game_id: String) -> void:
	if not is_host() or phase != "lobby":
		return
	if Games.get_game(game_id).is_empty():
		return
	if selected_game_id == game_id:
		return
	selected_game_id = game_id
	_clear_ready()
	_broadcast()

func set_local_ready(value: bool) -> void:
	if phase != "lobby" or not _online():
		return
	if multiplayer.is_server():
		_mark_ready(local_id(), value)
	else:
		set_ready_rpc.rpc_id(1, value)

func request_start() -> void:
	if not can_start():
		return
	Flow.versus_bot = false
	var game := Games.get_game(selected_game_id)
	matches_played += 1
	phase = "playing"
	begin_match.rpc(selected_game_id, str(game["scene"]), matches_played)

func publish_result(summary: Dictionary) -> void:
	last_summary = summary.duplicate(true)
	if _online() and multiplayer.is_server():
		show_result.rpc(last_summary)
	else:
		result_posted.emit(last_summary)

func recover(back_to_room: bool) -> void:
	if back_to_room and _online() and multiplayer.is_server():
		phase = "lobby"
		_clear_ready()
		_broadcast()
		get_tree().change_scene_to_file.call_deferred(MAIN)
		return
	if _online():
		_expect_local_close = true
		Net.close()
		_expect_local_close = false
	players.clear()
	seats.clear()
	phase = "menu"
	selected_game_id = ""
	_load_profile()
	get_tree().change_scene_to_file.call_deferred(MAIN)

func request_rematch() -> void:
	if _online() and not multiplayer.is_server():
		ask_rematch.rpc_id(1)
		return
	if _online():
		_launch_rematch()
		return
	var now := Time.get_ticks_msec()
	if now < _rematch_block:
		return
	_rematch_block = now + 900
	get_tree().change_scene_to_file.call_deferred(_practice_scene())

func _launch_rematch() -> void:
	var now := Time.get_ticks_msec()
	if now < _rematch_block:
		return
	_rematch_block = now + 900
	var game := Games.get_game(selected_game_id)
	if game.is_empty():
		return
	matches_played += 1
	phase = "playing"
	begin_match.rpc(selected_game_id, str(game["scene"]), matches_played)

func request_return() -> void:
	if _online() and multiplayer.is_server():
		enter_lobby.rpc()
		return
	if _online() and not multiplayer.is_server():
		ask_return.rpc_id(1)
		return
	Flow.versus_bot = false
	phase = "menu"
	get_tree().change_scene_to_file.call_deferred(MAIN)

func depart() -> void:
	if _departing:
		return
	_departing = true
	Flow.versus_bot = false
	if _online():
		if multiplayer.is_server():
			host_closing.rpc()
		else:
			guest_leaving.rpc_id(1)
		await get_tree().create_timer(0.35).timeout
	_finish_depart()

func _finish_depart() -> void:
	_expect_local_close = true
	Net.close()
	_expect_local_close = false
	players.clear()
	seats.clear()
	phase = "menu"
	selected_game_id = ""
	_load_profile()
	_departing = false
	get_tree().change_scene_to_file.call_deferred(MAIN)

func _advertisement() -> Dictionary:
	var game := Games.get_game(selected_game_id)
	var game_title := str(game.get("title", "")) if not game.is_empty() else ""
	var ad_phase := "open"
	if phase == "playing":
		ad_phase = "duel"
	elif _first_open_seat() < 0:
		ad_phase = "full"
	return {
		"room_id": room_id,
		"host": display_name,
		"players": active_seats().size(),
		"max": SEAT_COUNT,
		"phase": ad_phase,
		"game": game_title,
		"ips": Net.local_addresses(),
	}

func _on_session_connected() -> void:
	if phase != "joining":
		return
	hello.rpc_id(1, display_name, vehicle_color, vehicle_style)

func _on_session_failed() -> void:
	_fail_join("Could not reach the room. Check the address and that both devices share a Wi-Fi network or a hotspot.")

func _on_peer_left(id: int) -> void:
	if _expect_local_close:
		return
	var pilot := "A pilot"
	for seat in seats:
		if int(seat.get("id", -1)) == id:
			pilot = str(seat.get("name", pilot))
	if _player_index(id) < 0 and pilot == "A pilot":
		return
	_release_seat(id)
	var polite := bool(_polite.get(id, false))
	if phase == "playing":
		var message := "%s left the duel." % pilot if polite else "%s lost the connection." % pilot
		banner = message
		disrupted.emit(message, true)
		return
	banner = "%s left the room." % pilot if polite else "%s lost the connection." % pilot
	_clear_ready()
	_broadcast()

func _on_host_gone() -> void:
	if _expect_local_close:
		return
	if phase == "menu":
		return
	var during := phase == "playing"
	var message := "The host left, so the room closed." if _host_polite else "The host lost the connection."
	banner = message
	_expect_local_close = true
	Net.close()
	_expect_local_close = false
	players.clear()
	seats.clear()
	phase = "menu"
	_load_profile()
	disrupted.emit(message, false)
	if not during:
		updated.emit()

@rpc("any_peer", "reliable")
func hello(player_name: String, color_id: String = "", style_id: String = "") -> void:
	if not multiplayer.is_server():
		return
	var sender := multiplayer.get_remote_sender_id()
	if _player_index(sender) >= 0:
		_broadcast()
		return
	if phase != "lobby":
		reject.rpc_id(sender, "That room is in a duel. Try again when they are back in the room.")
		_drop_later(sender)
		return
	var open_slot := _first_open_seat()
	if open_slot < 0:
		reject.rpc_id(sender, "That room is full.")
		_drop_later(sender)
		return
	var guest_color := PosterArt.normalize_color(color_id) if color_id != "" else _free_color()
	var seat := _seat(open_slot)
	seat["kind"] = "human"
	seat["id"] = sender
	seat["name"] = clean_name(player_name)
	seat["color"] = guest_color
	seat["style"] = PosterArt.normalize_style(style_id) if style_id != "" else "stripes"
	seat["ready"] = false
	_sync_players()
	banner = ""
	_broadcast()

@rpc("authority", "reliable")
func reject(reason: String) -> void:
	_fail_join(reason)

@rpc("any_peer", "reliable")
func set_ready_rpc(value: bool) -> void:
	if not multiplayer.is_server():
		return
	_mark_ready(multiplayer.get_remote_sender_id(), value)

@rpc("authority", "reliable", "call_local")
func apply_state(state: Dictionary) -> void:
	players = state.get("players", [])
	seats = state.get("seats", [])
	friendly_fire = bool(state.get("friendly", friendly_fire))
	ammo_limit = int(state.get("ammo", ammo_limit))
	win_mode = "time" if str(state.get("win_mode", win_mode)) == "time" else "score"
	win_target = int(state.get("win_target", win_target))
	win_seconds = int(state.get("win_seconds", win_seconds))
	obstacle_count = _clean_obstacles(int(state.get("obstacles", obstacle_count)))
	selected_game_id = str(state.get("game_id", ""))
	phase = str(state.get("phase", phase))
	banner = str(state.get("banner", ""))
	last_summary = state.get("summary", {})
	matches_played = int(state.get("played", matches_played))
	if str(state.get("room_id", "")) != "":
		room_id = str(state["room_id"])
	updated.emit()

@rpc("authority", "reliable", "call_local")
func begin_match(game_id: String, scene_path: String, played: int) -> void:
	selected_game_id = game_id
	matches_played = played
	phase = "playing"
	get_tree().change_scene_to_file.call_deferred(scene_path)

@rpc("authority", "reliable", "call_local")
func show_result(summary: Dictionary) -> void:
	last_summary = summary
	result_posted.emit(summary)

@rpc("any_peer", "reliable")
func ask_rematch() -> void:
	if multiplayer.is_server():
		_launch_rematch()

@rpc("any_peer", "reliable")
func ask_return() -> void:
	if multiplayer.is_server():
		enter_lobby.rpc()

@rpc("authority", "reliable", "call_local")
func enter_lobby() -> void:
	phase = "lobby"
	for player in players:
		player["ready"] = false
	get_tree().create_timer(0.05).timeout.connect(_open_hangar, CONNECT_ONE_SHOT)

@rpc("any_peer", "reliable")
func guest_leaving() -> void:
	if multiplayer.is_server():
		_polite[multiplayer.get_remote_sender_id()] = true

@rpc("authority", "reliable")
func host_closing() -> void:
	_host_polite = true

func _open_hangar() -> void:
	var err := get_tree().change_scene_to_file(MAIN)
	if err != OK:
		Flow.log_line("SCENE_CHANGE err=%s" % err)

func _mark_ready(id: int, value: bool) -> void:
	for seat in seats:
		if int(seat.get("id", -1)) == id and str(seat.get("kind", "")) == "human":
			seat["ready"] = value
	for player in players:
		if int(player["id"]) == id:
			player["ready"] = value
	_broadcast()

func _broadcast() -> void:
	if not _online() or not multiplayer.is_server():
		updated.emit()
		return
	apply_state.rpc(_state())

func _state() -> Dictionary:
	return {
		"players": players.duplicate(true),
		"seats": seats.duplicate(true),
		"friendly": friendly_fire,
		"ammo": ammo_limit,
		"win_mode": win_mode,
		"win_target": win_target,
		"win_seconds": win_seconds,
		"obstacles": obstacle_count,
		"game_id": selected_game_id,
		"phase": phase,
		"banner": banner,
		"summary": last_summary.duplicate(true),
		"played": matches_played,
		"room_id": room_id,
	}

func _fail_join(message: String) -> void:
	if phase != "joining" and phase != "lobby":
		last_error = message
		return
	_expect_local_close = true
	Net.close()
	_expect_local_close = false
	players.clear()
	seats.clear()
	phase = "menu"
	_load_profile()
	last_error = message
	join_failed.emit()

func _drop_later(id: int) -> void:
	get_tree().create_timer(0.25).timeout.connect(func() -> void:
		var peer := multiplayer.multiplayer_peer
		if peer != null:
			peer.disconnect_peer(id)
	)

func _player_index(id: int) -> int:
	for i in players.size():
		if int(players[i]["id"]) == id:
			return i
	return -1

func _practice_scene() -> String:
	var game := Games.get_game(selected_game_id)
	if not game.is_empty():
		return str(game.get("scene", ""))
	var current := get_tree().current_scene
	if current != null and str(current.scene_file_path) != "":
		return str(current.scene_file_path)
	return "res://scenes/biplanes.tscn"

func _seat_host() -> void:
	var uid := 1
	if _online():
		uid = multiplayer.get_unique_id()
	seats = [
		_blank_seat(0, 0, "human", uid, display_name, vehicle_color, vehicle_style),
		_blank_seat(1, 1, "open", 0, "", "", ""),
		_blank_seat(2, 0, "open", 0, "", "", ""),
		_blank_seat(3, 1, "open", 0, "", "", ""),
	]
	_sync_players()

func _blank_seat(slot: int, team: int, kind: String, id: int, pilot_name: String, color: String, style: String = "") -> Dictionary:
	return {
		"slot": slot,
		"team": team,
		"kind": kind,
		"id": id,
		"name": pilot_name,
		"color": color,
		"style": PosterArt.normalize_style(style) if style != "" else "",
		"ready": false,
	}

func _seat(slot: int) -> Dictionary:
	for seat in seats:
		if int(seat.get("slot", -1)) == slot:
			return seat
	return {}

func _first_open_seat() -> int:
	for seat in seats:
		if str(seat.get("kind", "")) == "open":
			return int(seat.get("slot", -1))
	return -1

func _sync_players() -> void:
	var next: Array = []
	for seat in seats:
		if str(seat.get("kind", "")) == "human":
			next.append(seat)
	players = next

func _release_seat(id: int) -> void:
	for seat in seats:
		if int(seat.get("id", -1)) == id:
			seat["kind"] = "open"
			seat["id"] = 0
			seat["name"] = ""
			seat["color"] = ""
			seat["style"] = ""
			seat["ready"] = false
	_sync_players()

func _clear_ready() -> void:
	for seat in seats:
		if str(seat.get("kind", "")) == "human":
			seat["ready"] = false
	for player in players:
		player["ready"] = false

func _free_color() -> String:
	var used := {}
	for seat in seats:
		var chosen := str(seat.get("color", ""))
		if chosen != "":
			used[chosen] = true
	if not used.has(vehicle_color):
		used[vehicle_color] = true
	for color_id in PosterArt.COLOR_IDS:
		if not used.has(color_id):
			return color_id
	return "teal"

func _free_style() -> String:
	var used := {}
	used[PosterArt.normalize_style(vehicle_style)] = true
	for seat in seats:
		var chosen := str(seat.get("style", ""))
		if chosen != "":
			used[PosterArt.normalize_style(chosen)] = true
	for style_id in PosterArt.STYLE_IDS:
		if not used.has(style_id):
			return style_id
	return PosterArt.other_style(vehicle_style)

func _clean_obstacles(count: int) -> int:
	if count >= 5:
		return 5
	if count >= 3:
		return 3
	if count >= 1:
		return 1
	return 0

func _everyone_ready() -> bool:
	if players.is_empty():
		return false
	for player in players:
		if not bool(player["ready"]):
			return false
	return true

func _online() -> bool:
	var peer := multiplayer.multiplayer_peer
	return peer != null and not (peer is OfflineMultiplayerPeer)

func _load_profile() -> void:
	var cfg := ConfigFile.new()
	if cfg.load("user://profile.cfg") != OK:
		return
	display_name = clean_name(str(cfg.get_value("player", "name", "Pilot")))
	vehicle_color = PosterArt.normalize_color(str(cfg.get_value("player", "color", "vermilion")))
	vehicle_style = PosterArt.normalize_style(str(cfg.get_value("player", "style", "stripes")))
	preferred_transport = str(cfg.get_value("player", "transport", "lan"))
	if preferred_transport != "lan" and preferred_transport != "hotspot":
		preferred_transport = "lan"
	layout_theme = "night" if str(cfg.get_value("player", "theme", "day")) == "night" else "day"
	friendly_fire = bool(cfg.get_value("player", "friendly", false))
	ammo_limit = int(cfg.get_value("player", "ammo", -1))
	win_mode = "time" if str(cfg.get_value("player", "win_mode", "score")) == "time" else "score"
	win_target = int(cfg.get_value("player", "win_target", 3))
	win_seconds = int(cfg.get_value("player", "win_seconds", 180))
	obstacle_count = _clean_obstacles(int(cfg.get_value("player", "obstacles", 1)))

func _save_profile() -> void:
	var cfg := ConfigFile.new()
	cfg.set_value("player", "name", display_name)
	cfg.set_value("player", "color", vehicle_color)
	cfg.set_value("player", "style", vehicle_style)
	cfg.set_value("player", "transport", Net.transport_id if Net.transport_id != "" else preferred_transport)
	cfg.set_value("player", "theme", layout_theme)
	cfg.set_value("player", "friendly", friendly_fire)
	cfg.set_value("player", "ammo", ammo_limit)
	cfg.set_value("player", "win_mode", win_mode)
	cfg.set_value("player", "win_target", win_target)
	cfg.set_value("player", "win_seconds", win_seconds)
	cfg.set_value("player", "obstacles", obstacle_count)
	cfg.save("user://profile.cfg")
