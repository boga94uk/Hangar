extends Node

signal updated
signal join_failed
signal disrupted(message: String, return_to_room: bool)
signal result_posted(summary: Dictionary)

const MAIN := "res://scenes/main.tscn"

var display_name := "Pilot"
var vehicle_color := "vermilion"
var preferred_transport := "lan"
var players: Array = []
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
	return "You fly the %s plane." % str(paint["label"]).to_lower()

func can_start() -> bool:
	if not is_host() or phase != "lobby":
		return false
	var game := Games.get_game(selected_game_id)
	if game.is_empty():
		return false
	if players.size() != int(game["players"]):
		return false
	for player in players:
		if not bool(player["ready"]):
			return false
	return true

func start_hint() -> String:
	if selected_game_id == "":
		return "Choose a game."
	if players.size() < 2:
		return "Waiting for a second pilot."
	if not _everyone_ready():
		return "Both pilots mark ready."
	if is_host():
		return "Ready to start."
	return "Waiting for the host to start."

func host_room() -> Error:
	if not Net.available():
		last_error = Net.unavailable_reason()
		return ERR_UNAVAILABLE
	room_id = "%08x" % randi()
	var err := Net.host_room(_advertisement())
	if err != OK:
		last_error = "Could not open the room. Port %d may already be in use on this device." % LanTransport.GAME_PORT
		phase = "menu"
		return err
	phase = "lobby"
	players = [{
		"id": multiplayer.get_unique_id(),
		"name": display_name,
		"ready": false,
		"slot": 0,
		"color": vehicle_color,
	}]
	selected_game_id = ""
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
	for player in players:
		player["ready"] = false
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
		for player in players:
			player["ready"] = false
		_broadcast()
		get_tree().change_scene_to_file.call_deferred(MAIN)
		return
	if _online():
		_expect_local_close = true
		Net.close()
		_expect_local_close = false
	players.clear()
	phase = "menu"
	selected_game_id = ""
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
	get_tree().change_scene_to_file.call_deferred("res://scenes/biplanes.tscn")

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
	phase = "menu"
	selected_game_id = ""
	_departing = false
	get_tree().change_scene_to_file.call_deferred(MAIN)

func _advertisement() -> Dictionary:
	var game := Games.get_game(selected_game_id)
	var game_title := str(game.get("title", "")) if not game.is_empty() else ""
	var ad_phase := "open"
	if phase == "playing":
		ad_phase = "duel"
	elif players.size() >= 2:
		ad_phase = "full"
	return {
		"room_id": room_id,
		"host": display_name,
		"players": players.size(),
		"max": 2,
		"phase": ad_phase,
		"game": game_title,
		"ips": Net.local_addresses(),
	}

func _on_session_connected() -> void:
	if phase != "joining":
		return
	hello.rpc_id(1, display_name, vehicle_color)

func _on_session_failed() -> void:
	_fail_join("Could not reach the room. Check the address and that both devices share a Wi-Fi network or a hotspot.")

func _on_peer_left(id: int) -> void:
	if _expect_local_close:
		return
	var index := _player_index(id)
	if index < 0:
		return
	var pilot := str(players[index]["name"])
	players.remove_at(index)
	var polite := bool(_polite.get(id, false))
	if phase == "playing":
		var message := "%s left the duel." % pilot if polite else "%s lost the connection." % pilot
		banner = message
		disrupted.emit(message, true)
		return
	banner = "%s left the room." % pilot if polite else "%s lost the connection." % pilot
	for player in players:
		player["ready"] = false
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
	phase = "menu"
	disrupted.emit(message, false)
	if not during:
		updated.emit()

@rpc("any_peer", "reliable")
func hello(player_name: String, color_id: String = "") -> void:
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
	if players.size() >= 2:
		reject.rpc_id(sender, "That room is full.")
		_drop_later(sender)
		return
	var guest_color := PosterArt.normalize_color(color_id) if color_id != "" else PosterArt.other_than(vehicle_color)
	players.append({
		"id": sender,
		"name": clean_name(player_name),
		"ready": false,
		"slot": 1,
		"color": guest_color,
	})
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
	phase = "menu"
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
	preferred_transport = str(cfg.get_value("player", "transport", "lan"))

func _save_profile() -> void:
	var cfg := ConfigFile.new()
	cfg.set_value("player", "name", display_name)
	cfg.set_value("player", "color", vehicle_color)
	cfg.set_value("player", "transport", Net.transport_id)
	cfg.save("user://profile.cfg")
