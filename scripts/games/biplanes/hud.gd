extends Control

var bar_h := 64.0
var phone := false
var planes: Array = []
var hint := "First to 3"
var clock := ""
var rounds := ""
var drive := "plane"

var _throttle := BiplaneTuning.THROTTLE_START
var _touches := {}
var _joy_active := false
var _joy_x := 0.0
var _joy_y := 0.0
var _tap_arm := false
var _return_in := -1.0
var _back_to_room := true

func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	theme = PosterTheme.build()
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_build_leave()
	Room.result_posted.connect(_on_result)

func stick(delta: float) -> Dictionary:
	var power := 0.0
	if Input.is_action_pressed("throttle_up"):
		power += 1.0
	if Input.is_action_pressed("throttle_down"):
		power -= 1.0
	var aim := 0.0
	if drive == "axis":
		if Input.is_action_pressed("throttle_up"):
			aim -= 1.0
		if Input.is_action_pressed("throttle_down"):
			aim += 1.0
	else:
		_throttle = clampf(_throttle + power * BiplaneTuning.THROTTLE_RATE * delta, 0.0, 1.0)
	_read_stick(delta)
	var turn := 0.0
	if Input.is_action_pressed("turn_left"):
		turn -= 1.0
	if Input.is_action_pressed("turn_right"):
		turn += 1.0
	if phone and _joy_active:
		turn = _joy_x
		if drive == "axis":
			aim = _joy_y
	var firing := Input.is_action_pressed("fire")
	var tap := Input.is_action_just_pressed("fire") or _tap_arm
	_tap_arm = false
	return {"turn": clampf(turn, -1.0, 1.0), "aim": clampf(aim, -1.0, 1.0), "firing": firing, "tap": tap, "throttle": _throttle}

func layout_controls(_sky_bottom: float, screen: Vector2) -> void:
	var leave := get_node_or_null("LeaveMatch") as Button
	if leave:
		leave.position = Vector2(screen.x - 132, 8)
		leave.size = Vector2(116, maxf(36.0, bar_h - 16.0))
	queue_redraw()

func show_disrupt(message: String, back_to_room: bool) -> void:
	_return_in = -1.0
	_back_to_room = back_to_room
	var existing := get_node_or_null("ResultPanel")
	if existing:
		existing.hide()
	var panel := get_node_or_null("DisruptPanel")
	if panel == null:
		panel = _overlay("DisruptPanel")
		var title := panel.find_child("Title", true, false) as Label
		title.name = "DisruptTitle"
		var button := panel.find_child("Action", true, false) as Button
		button.name = "RecoverButton"
		button.pressed.connect(func() -> void:
			Room.recover(_back_to_room)
		)
	var title_label := panel.find_child("DisruptTitle", true, false) as Label
	var action := panel.find_child("RecoverButton", true, false) as Button
	title_label.text = message
	action.text = "Back to the room" if back_to_room else "Back to hangar"
	var note := panel.find_child("Note", true, false) as Label
	note.text = "The room is still open." if back_to_room else "The room has closed."
	panel.show()
	var leave := get_node_or_null("LeaveMatch")
	if leave:
		leave.hide()

func _process(delta: float) -> void:
	queue_redraw()
	if _return_in < 0.0:
		return
	_return_in -= delta
	if _return_in <= 0.0:
		_return_in = -1.0
		Room.request_return()

func _draw() -> void:
	draw_rect(Rect2(0, 0, size.x, bar_h), PosterArt.INK)
	draw_rect(Rect2(0, bar_h - 4, size.x, 4), _local_body())
	var font := PosterTheme.text_font(true)
	var left_name := _side_names(0)
	var right_name := _side_names(1)
	var left_score := _side_score(0)
	var right_score := _side_score(1)
	var baseline := bar_h * 0.68
	var left_tint := PosterArt.on_ink(_side_color(0))
	var right_tint := PosterArt.on_ink(_side_color(1))
	draw_string(font, Vector2(22, baseline), "%s   %d" % [left_name, left_score], HORIZONTAL_ALIGNMENT_LEFT, -1, int(bar_h * 0.42), left_tint)
	var center := hint if phone else "A and D turn     Space fires"
	var center_size := 18
	var center_w := font.get_string_size(center, HORIZONTAL_ALIGNMENT_LEFT, -1, center_size).x
	if clock != "":
		center = clock + "   " + center
		center_w = font.get_string_size(center, HORIZONTAL_ALIGNMENT_LEFT, -1, center_size).x
	draw_string(font, Vector2((size.x - center_w) * 0.5, baseline - 2), center, HORIZONTAL_ALIGNMENT_LEFT, -1, center_size, PosterArt.IVORY)
	var right := "%d   %s" % [right_score, right_name]
	var right_size := int(bar_h * 0.42)
	var right_w := font.get_string_size(right, HORIZONTAL_ALIGNMENT_LEFT, -1, right_size).x
	draw_string(font, Vector2(size.x - right_w - 150, baseline), right, HORIZONTAL_ALIGNMENT_LEFT, -1, right_size, right_tint)
	_draw_power()
	if not phone:
		return
	var radius := _stick_radius()
	for key in _touches.keys():
		var info: Dictionary = _touches[key]
		if not bool(info["dragging"]):
			continue
		var origin: Vector2 = info["origin"]
		var offset: Vector2 = (info["pos"] as Vector2) - origin
		offset = _lock_axis(offset, str(info.get("axis", "turn")))
		var knob := origin + offset.limit_length(radius)
		draw_arc(origin, radius, 0.0, TAU, 36, Color(PosterArt.IVORY, 0.92), 4.0)
		draw_circle(origin, 5.0, PosterArt.IVORY)
		draw_circle(knob, radius * 0.36, _local_body())
		draw_arc(knob, radius * 0.36, 0.0, TAU, 20, PosterArt.INK, 3.0)

func _side_names(team: int) -> String:
	var text := ""
	for plane in planes:
		if int(plane.get("team", 0 if int(plane.get("slot", 0)) % 2 == 0 else 1)) != team:
			continue
		if text != "":
			text += ", "
		text += str(plane.get("name", "Pilot"))
	if text == "":
		return "Team B" if team == 1 else "Team A"
	return text

func _side_score(team: int) -> int:
	var total := 0
	var any := false
	for plane in planes:
		var plane_team := int(plane.get("team", 0 if int(plane.get("slot", 0)) % 2 == 0 else 1))
		if plane_team != team:
			continue
		any = true
		total += int(plane.get("score", 0))
	if not any and planes.size() > team:
		return int(planes[team].get("score", 0))
	return total

func _side_color(team: int) -> String:
	for plane in planes:
		var plane_team := int(plane.get("team", 0 if int(plane.get("slot", 0)) % 2 == 0 else 1))
		if plane_team == team:
			return str(plane.get("role", "vermilion"))
	return "teal" if team == 1 else "vermilion"

func _local_body() -> Color:
	var slot := Room.local_slot()
	if slot >= 0 and slot < planes.size():
		return PosterArt.swatch(str(planes[slot].get("role", Room.vehicle_color)))["body"]
	return PosterArt.swatch(Room.vehicle_color)["body"]

func _draw_power() -> void:
	var width := 168.0
	var origin := Vector2((size.x - width) * 0.5, bar_h + 10.0)
	draw_rect(Rect2(origin, Vector2(width, 12)), Color(PosterArt.INK, 0.55))
	draw_rect(Rect2(origin, Vector2(width * _throttle, 12)), _local_body())
	var font := PosterTheme.text_font(true)
	var power_label := rounds if rounds != "" else "Power"
	draw_string(font, origin + Vector2(6, 11), power_label, HORIZONTAL_ALIGNMENT_LEFT, -1, 12, PosterArt.IVORY)

func _input(event: InputEvent) -> void:
	if not phone or not visible or _overlay_open():
		return
	if event is InputEventScreenTouch:
		var touch := event as InputEventScreenTouch
		if _on_leave(touch.position):
			return
		if touch.pressed:
			var shot := _dragging()
			_touches[touch.index] = {"origin": touch.position, "pos": touch.position, "dragging": false, "shot": shot}
			if shot:
				_tap_arm = true
			get_viewport().set_input_as_handled()
		else:
			var known: Dictionary = _touches.get(touch.index, {})
			_touches.erase(touch.index)
			if not known.is_empty() and not bool(known.get("dragging", false)) and not bool(known.get("shot", false)):
				_tap_arm = true
			get_viewport().set_input_as_handled()
	elif event is InputEventScreenDrag:
		var drag := event as InputEventScreenDrag
		if not _touches.has(drag.index):
			return
		var info: Dictionary = _touches[drag.index]
		if bool(info.get("shot", false)):
			get_viewport().set_input_as_handled()
			return
		info["pos"] = drag.position
		var pulled: Vector2 = drag.position - (info["origin"] as Vector2)
		if not bool(info["dragging"]) and pulled.length() >= _tap_slop():
			info["dragging"] = true
			info["axis"] = "turn" if absf(pulled.x) >= absf(pulled.y) else "speed"
		_touches[drag.index] = info
		get_viewport().set_input_as_handled()

func _read_stick(delta: float) -> void:
	_joy_active = false
	_joy_x = 0.0
	_joy_y = 0.0
	if not phone:
		return
	var radius := _stick_radius()
	for key in _touches.keys():
		var info: Dictionary = _touches[key]
		if not bool(info["dragging"]):
			continue
		var offset: Vector2 = (info["pos"] as Vector2) - (info["origin"] as Vector2)
		offset = _lock_axis(offset, str(info.get("axis", "turn"))).limit_length(radius)
		_joy_active = true
		_joy_x = clampf(offset.x / radius, -1.0, 1.0)
		_joy_y = clampf(offset.y / radius, -1.0, 1.0)
		if absf(_joy_x) < 0.12:
			_joy_x = 0.0
		if drive == "plane" and absf(_joy_y) > 0.2:
			var target := clampf(0.5 - _joy_y * 0.5, 0.0, 1.0)
			_throttle = move_toward(_throttle, target, BiplaneTuning.THROTTLE_RATE * delta)
		break

func _lock_axis(offset: Vector2, axis: String) -> Vector2:
	if axis == "speed":
		return Vector2(0.0, offset.y)
	return Vector2(offset.x, 0.0)

func _dragging() -> bool:
	for key in _touches.keys():
		if bool(_touches[key]["dragging"]):
			return true
	return false

func _stick_radius() -> float:
	return clampf(minf(size.x, size.y) * 0.14, 72.0, 120.0)

func _tap_slop() -> float:
	return maxf(28.0, size.y * 0.04)

func _overlay_open() -> bool:
	for node_name in ["ResultPanel", "DisruptPanel"]:
		var panel := get_node_or_null(node_name) as CanvasItem
		if panel and panel.visible:
			return true
	return false

func _on_leave(point: Vector2) -> bool:
	var leave := get_node_or_null("LeaveMatch") as Button
	if leave == null or not leave.visible:
		return false
	return Rect2(leave.position, leave.size).has_point(point)

func _build_leave() -> void:
	var button := Button.new()
	button.name = "LeaveMatch"
	button.text = "Leave"
	button.focus_mode = Control.FOCUS_NONE
	button.mouse_filter = Control.MOUSE_FILTER_STOP
	PosterTheme.paint_button(button, "ghost")
	button.pressed.connect(func() -> void:
		Room.depart()
	)
	add_child(button)

func _on_result(summary: Dictionary) -> void:
	if get_node_or_null("DisruptPanel") and get_node("DisruptPanel").visible:
		return
	var panel := _overlay("ResultPanel")
	var title := panel.find_child("Title", true, false) as Label
	var note := panel.find_child("Note", true, false) as Label
	var action := panel.find_child("Action", true, false) as Button
	action.name = "ResultButton"
	var winner := str(summary.get("winner_name", "A pilot"))
	title.text = "The round is a draw" if winner == "Draw" else "%s takes the round" % winner
	note.text = "%s %s    %s %s" % [
		str(summary.get("left_name", "")),
		str(summary.get("left_score", 0)),
		str(summary.get("right_score", 0)),
		str(summary.get("right_name", "")),
	]
	action.text = "Fly again"
	if not action.pressed.is_connected(Room.request_rematch):
		action.pressed.connect(Room.request_rematch)
	var quit := panel.find_child("LeaveAction", true, false) as Button
	if quit == null:
		quit = Button.new()
		quit.name = "LeaveAction"
		quit.custom_minimum_size = Vector2(0, 48)
		quit.focus_mode = Control.FOCUS_NONE
		PosterTheme.paint_button(quit, "ghost")
		quit.pressed.connect(func() -> void:
			Room.depart()
		)
		var box := panel.find_child("Box", true, false)
		box.add_child(quit)
	quit.text = "Leave"
	panel.show()
	var leave := get_node_or_null("LeaveMatch")
	if leave:
		leave.hide()
	_return_in = -1.0

func _overlay(node_name: String) -> Control:
	var found := get_node_or_null(node_name)
	if found:
		return found
	var dim := ColorRect.new()
	dim.name = node_name
	dim.color = Color(0.11, 0.14, 0.18, 0.28)
	dim.mouse_filter = Control.MOUSE_FILTER_STOP
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var panel := PanelContainer.new()
	panel.set_anchors_preset(Control.PRESET_CENTER)
	panel.offset_left = -280
	panel.offset_top = -120
	panel.offset_right = 280
	panel.offset_bottom = 120
	dim.add_child(panel)
	var box := VBoxContainer.new()
	box.name = "Box"
	box.add_theme_constant_override("separation", 12)
	panel.add_child(box)
	var title := Label.new()
	title.name = "Title"
	title.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	title.add_theme_font_override("font", PosterTheme.display_font())
	title.add_theme_font_size_override("font_size", 36)
	title.add_theme_color_override("font_color", PosterArt.INK)
	box.add_child(title)
	var note := Label.new()
	note.name = "Note"
	note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	box.add_child(note)
	var action := Button.new()
	action.name = "Action"
	action.custom_minimum_size = Vector2(0, 52)
	PosterTheme.paint_button(action, "vermilion")
	box.add_child(action)
	add_child(dim)
	return dim
