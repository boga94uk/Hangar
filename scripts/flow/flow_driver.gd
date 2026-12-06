extends Node

var mode := ""
var bot := ""
var versus_bot := false
var phone_ui := false
var capture_frames := false
var log_path := ""

var _frame_i := 0
var _still_i := 0
var _next_frame_ms := 0
var _logged_size := false
var _capture_done := false
var _stills: Array[float] = [0.8, 2.5, 5.0, 8.0]

func _ready() -> void:
	_parse()
	_bind_keys()
	if phone_ui and OS.get_name() != "Android":
		Input.emulate_touch_from_mouse = true
	if mode == "preview" or capture_frames:
		DisplayServer.window_set_title("Hangar Capture")
	elif OS.has_feature("pc"):
		DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_FULLSCREEN)
	if mode != "":
		_drive()

func log_line(line: String) -> void:
	print(line)
	if mode == "":
		return
	DirAccess.make_dir_recursive_absolute(_runtime())
	var path := _log_file()
	var file := FileAccess.open(path, FileAccess.READ_WRITE)
	if file == null:
		file = FileAccess.open(path, FileAccess.WRITE)
	else:
		file.seek_end()
	if file:
		file.store_line(line)
		file.close()

func _parse() -> void:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--flow="):
			mode = arg.trim_prefix("--flow=")
		elif arg == "--phone-ui":
			phone_ui = true
		elif arg.begins_with("--bot="):
			bot = arg.trim_prefix("--bot=")
		elif arg == "--preview":
			mode = "preview"
		elif arg == "--capture-frames":
			capture_frames = true
		elif arg.begins_with("--log="):
			log_path = arg.trim_prefix("--log=")
	if OS.get_name() == "Android" or OS.has_feature("mobile"):
		phone_ui = true
	if mode == "preview":
		if bot == "":
			bot = "show"
	if mode == "host" or mode == "guest":
		if bot == "":
			bot = "play"

func _drive() -> void:
	await get_tree().process_frame
	DirAccess.make_dir_recursive_absolute(_runtime())
	DirAccess.remove_absolute(_log_file())
	log_line("FLOW %s bot=%s phone=%s" % [mode, bot, phone_ui])
	if capture_frames:
		_prepare_capture()
		RenderingServer.frame_post_draw.connect(_on_frame)
	if mode == "preview":
		await _wait_until(20.0, func() -> bool: return _capture_done)
		if not _capture_done:
			log_line("FAIL capture timeout")
			get_tree().quit(1)
		return
	if mode == "host":
		await _drive_host()
	elif mode == "guest":
		await _drive_guest()
	else:
		log_line("FAIL unknown flow")
		get_tree().quit(1)

func _drive_host() -> void:
	DirAccess.remove_absolute(_host_file())
	if not await _wait_node("CreateRoom", 8.0):
		_fail("menu missing")
		return
	_set_text("NameField", "Ada")
	_try_press("Transport_lan")
	await get_tree().create_timer(0.15).timeout
	if not _try_press("CreateRoom"):
		_fail("create not pressed")
		return
	if not await _wait_phase("lobby", 6.0):
		_fail("lobby did not open %s" % Room.last_error)
		return
	_write_host_file()
	var address := get_tree().root.find_child("AddressLabel", true, false) as Label
	log_line("HOST_UP %s" % (address.text if address else ""))
	if not await _wait_players(2, 30.0):
		_fail("guest did not arrive")
		return
	log_line("GUEST_JOINED")
	if not await _press_when("Game_biplanes", 5.0):
		_fail("game not pressed")
		return
	await get_tree().create_timer(0.25).timeout
	if not await _press_when("ReadyButton", 5.0):
		_fail("host ready not pressed")
		return
	if not await _wait_until(20.0, func() -> bool: return Room.can_start()):
		_fail("cannot start %s" % Room.start_hint())
		return
	await get_tree().process_frame
	await get_tree().process_frame
	if not _try_press("StartButton"):
		_fail("start disabled")
		return
	if not await _wait_node("BiplanesRoot", 8.0):
		_fail("duel missing")
		return
	log_line("MATCH1_BEGAN")
	if not await _wait_node("ResultButton", 100.0):
		_fail("match 1 had no winner")
		return
	log_line("MATCH1_RESULT")
	await get_tree().create_timer(0.2).timeout
	if not _try_press("ResultButton"):
		_fail("result button missing")
		return
	if not await _wait_fresh_duel(8.0):
		_fail("rematch missing")
		return
	var scores: Vector2i = _scores()
	log_line("MATCH2_SCORE %d-%d" % [scores.x, scores.y])
	if scores.x != 0 or scores.y != 0:
		_fail("scores were not reset")
		return
	log_line("MATCH2_ZERO")
	if not await _wait_node("DisruptTitle", 40.0):
		_fail("no disconnect notice")
		return
	var title := get_tree().root.find_child("DisruptTitle", true, false) as Label
	log_line("DISRUPT %s" % title.text)
	await get_tree().create_timer(0.3).timeout
	if not _try_press("RecoverButton"):
		_fail("recover missing")
		return
	if not await _wait_phase("lobby", 8.0):
		_fail("recover did not return to the room")
		return
	if not Room.is_host() or Room.players.size() != 1:
		_fail("room not intact after recover host=%s players=%d" % [Room.is_host(), Room.players.size()])
		return
	log_line("EVENING_HOST_OK")
	get_tree().quit(0)

func _drive_guest() -> void:
	if not await _wait_until(25.0, func() -> bool: return FileAccess.file_exists(_host_file())):
		_fail("host did not announce")
		return
	if not await _wait_node("JoinNearby", 8.0):
		_fail("menu missing")
		return
	_set_text("NameField", "Ben")
	_try_press("Transport_lan")
	await get_tree().create_timer(0.15).timeout
	if not _try_press("JoinNearby"):
		_fail("join screen missing")
		return
	var discovered := await _wait_node("JoinDiscovered", 4.0)
	if discovered:
		log_line("DISCOVERY_OK")
		_try_press("JoinDiscovered")
	else:
		log_line("DISCOVERY_MISS")
		_set_text("AddressField", "127.0.0.1")
		_try_press("JoinAddress")
	if not await _wait_phase("lobby", 8.0):
		log_line("JOIN_RETRY %s" % Room.last_error)
		_try_press("ModalButton")
		await get_tree().create_timer(0.2).timeout
		_try_press("JoinNearby")
		await get_tree().process_frame
		await get_tree().process_frame
		_set_text("AddressField", "127.0.0.1")
		if not _try_press("JoinAddress"):
			_fail("manual join unavailable")
			return
		if not await _wait_phase("lobby", 8.0):
			_fail("join failed %s" % Room.last_error)
			return
	log_line("IN_ROOM")
	if not await _wait_until(15.0, func() -> bool: return Room.selected_game_id == "biplanes"):
		_fail("game was not selected")
		return
	await get_tree().create_timer(0.2).timeout
	if not await _press_when("ReadyButton", 5.0):
		_fail("guest ready missing")
		return
	if not await _wait_node("BiplanesRoot", 25.0):
		_fail("match 1 missing")
		return
	log_line("MATCH1_BEGAN")
	if not await _wait_until(110.0, func() -> bool:
		var scores := _scores()
		return scores.x >= 3 or scores.y >= 3
	):
		_fail("match 1 had no winner")
		return
	log_line("MATCH1_RESULT")
	if not await _wait_fresh_duel(12.0):
		_fail("rematch missing")
		return
	var scores: Vector2i = _scores()
	log_line("MATCH2_SCORE %d-%d" % [scores.x, scores.y])
	await get_tree().create_timer(1.2).timeout
	if not _try_press("LeaveMatch"):
		_fail("could not leave the duel")
		return
	if not await _wait_node("CreateRoom", 8.0):
		_fail("did not get back to the hangar")
		return
	if Room.is_online():
		_fail("connection still open after leave")
		return
	log_line("EVENING_GUEST_OK")
	get_tree().quit(0)

func _prepare_capture() -> void:
	var frames := _runtime().path_join("frames")
	DirAccess.make_dir_recursive_absolute(frames)
	var dir := DirAccess.open(frames)
	if dir:
		dir.list_dir_begin()
		var file_name := dir.get_next()
		while file_name != "":
			if not dir.current_is_dir():
				dir.remove(file_name)
			file_name = dir.get_next()
	DirAccess.make_dir_recursive_absolute(_runtime().path_join("stills"))

func _on_frame() -> void:
	if _capture_done:
		return
	var root := get_tree().root.find_child("BiplanesRoot", true, false)
	if root == null:
		return
	var age := float(root.get("age"))
	if age < 0.05:
		return
	if age >= 10.12:
		_capture_done = true
		log_line("CAPTURE_DONE frames=%d" % _frame_i)
		get_tree().quit(0)
		return
	var now := Time.get_ticks_msec()
	if now < _next_frame_ms:
		return
	_next_frame_ms = now + 33
	var image := get_tree().root.get_viewport().get_texture().get_image()
	if image == null:
		return
	if not _logged_size:
		_logged_size = true
		log_line("FRAME %dx%d" % [image.get_width(), image.get_height()])
	_frame_i += 1
	image.save_png(_runtime().path_join("frames/f%04d.png" % _frame_i))
	if _still_i < _stills.size() and age >= _stills[_still_i]:
		image.save_png(_runtime().path_join("stills/t%d.png" % _still_i))
		_still_i += 1

func _wait_fresh_duel(seconds: float) -> bool:
	return await _wait_until(seconds, func() -> bool:
		var root := get_tree().root.find_child("BiplanesRoot", true, false)
		if root == null:
			return false
		var scores: Vector2i = root.call("score_pair")
		return scores == Vector2i.ZERO and float(root.get("age")) < 1.2
	)

func _scores() -> Vector2i:
	var root := get_tree().root.find_child("BiplanesRoot", true, false)
	if root == null:
		return Vector2i(-1, -1)
	return root.call("score_pair")

func _bind_keys() -> void:
	_bind_key("turn_left", [KEY_A, KEY_LEFT])
	_bind_key("turn_right", [KEY_D, KEY_RIGHT])
	_bind_key("throttle_up", [KEY_W, KEY_UP])
	_bind_key("throttle_down", [KEY_S, KEY_DOWN])
	_bind_key("fire", [KEY_SPACE, KEY_F])

func _bind_key(action: String, keys: Array) -> void:
	if not InputMap.has_action(action):
		InputMap.add_action(action)
	for key in keys:
		var event := InputEventKey.new()
		event.keycode = key
		event.physical_keycode = key
		if not InputMap.action_has_event(action, event):
			InputMap.action_add_event(action, event)

func _try_press(node_name: String) -> bool:
	var node := get_tree().root.find_child(node_name, true, false)
	if not (node is Button):
		return false
	var button := node as Button
	if button.disabled or not button.is_visible_in_tree():
		return false
	button.pressed.emit()
	log_line("PRESS %s" % node_name)
	return true

func _press_when(node_name: String, seconds: float) -> bool:
	var ok := await _wait_until(seconds, func() -> bool:
		return _try_press(node_name)
	)
	if not ok:
		var scene := ""
		if get_tree().current_scene:
			scene = str(get_tree().current_scene.scene_file_path)
		var node := get_tree().root.find_child(node_name, true, false)
		log_line("NO_PRESS %s scene=%s found=%s phase=%s" % [node_name, scene, node != null, Room.phase])
	return ok

func _set_text(node_name: String, value: String) -> void:
	var node := get_tree().root.find_child(node_name, true, false)
	if node is LineEdit:
		(node as LineEdit).text = value

func _wait_node(node_name: String, seconds: float) -> bool:
	return await _wait_until(seconds, func() -> bool:
		var node := get_tree().root.find_child(node_name, true, false)
		return node != null and node.is_inside_tree()
	)

func _wait_phase(phase: String, seconds: float) -> bool:
	return await _wait_until(seconds, func() -> bool:
		return Room.phase == phase
	)

func _wait_players(count: int, seconds: float) -> bool:
	return await _wait_until(seconds, func() -> bool:
		return Room.players.size() >= count
	)

func _wait_until(seconds: float, predicate: Callable) -> bool:
	var elapsed := 0.0
	while elapsed < seconds:
		if predicate.call():
			return true
		await get_tree().process_frame
		elapsed += get_process_delta_time()
	return false

func _fail(reason: String) -> void:
	log_line("FAIL %s" % reason)
	get_tree().quit(1)

func _runtime() -> String:
	return ProjectSettings.globalize_path("res://").path_join("runtime")

func _log_file() -> String:
	if log_path != "":
		return log_path
	return _runtime().path_join("flow-%s.log" % mode)

func _host_file() -> String:
	return _runtime().path_join("host_up")

func _write_host_file() -> void:
	var file := FileAccess.open(_host_file(), FileAccess.WRITE)
	if file:
		file.store_line("READY")
		file.store_line("127.0.0.1")
		file.close()
