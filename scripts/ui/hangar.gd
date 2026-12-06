extends Control

var _screen := "menu"
var _menu: PanelContainer
var _join: PanelContainer
var _room: PanelContainer
var _modal: ColorRect
var _note: Label
var _status: Label
var _hint: Label
var _banner: Label
var _summary: Label
var _address: Label
var _roster: VBoxContainer
var _room_list: VBoxContainer
var _name: LineEdit
var _color_caption: Label
var _style_caption: Label
var _address_field: LineEdit
var _start: Button
var _ready_button: Button
var _roster_sig := ""
var _rooms_sig := ""
var _game_buttons := {}
var _game_note: Label

func _ready() -> void:
	theme = PosterTheme.build()
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	if Flow.mode == "preview":
		get_tree().change_scene_to_file.call_deferred("res://scenes/biplanes.tscn")
		return
	_build()
	if not Room.is_online():
		var preferred := Room.preferred_transport
		if preferred == "":
			preferred = "lan"
		Net.select_transport(preferred)
	_name.text = Room.display_name
	_name.text_changed.connect(_on_name_edited)
	_paint_colors()
	Room.updated.connect(_on_room_updated)
	Room.join_failed.connect(_on_join_failed)
	_paint_transports()
	_paint_note()
	_apply_screen()
	_apply_chrome()

func _process(_delta: float) -> void:
	queue_redraw()
	if _join and _join.visible:
		_refresh_rooms()
		if _status:
			if Room.phase == "joining":
				_status.text = "Reaching the room..."
			else:
				var browse := Net.browse_note()
				_status.text = browse if browse != "" else "Rooms on this network appear here. Or type an address."
	if _room and _room.visible:
		_refresh_room()

func _draw() -> void:
	if size.x < 2.0 or size.y < 2.0:
		return
	PosterArt.draw_field(self, Rect2(Vector2.ZERO, size), Time.get_ticks_msec() / 1000.0)
	if _screen == "menu" and size.x > 1000.0:
		var frame := int(Time.get_ticks_msec() / 50.0)
		PosterArt.draw_biplane(self, Vector2(size.x - 220.0, size.y * 0.46), -0.08, Room.vehicle_color, frame, false, 0.62, Room.vehicle_style)

func _build() -> void:
	_menu = _panel()
	var menu_box := _column(_menu)
	var title_row := HBoxContainer.new()
	title_row.add_theme_constant_override("separation", 12)
	var heading := _heading("Hangar")
	heading.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title_row.add_child(heading)
	var theme_button := _action("Day layout", "ThemeButton", "ghost")
	theme_button.custom_minimum_size = Vector2(168, 46)
	theme_button.size_flags_horizontal = Control.SIZE_SHRINK_END
	theme_button.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	theme_button.pressed.connect(_toggle_theme)
	title_row.add_child(theme_button)
	menu_box.add_child(title_row)
	menu_box.add_child(_body("Up to four pilots on one Wi-Fi. Biplanes, ships, or submarines."))
	menu_box.add_child(_caption("Your name"))
	_name = LineEdit.new()
	_name.name = "NameField"
	_name.placeholder_text = "Pilot"
	_name.max_length = 18
	_name.custom_minimum_size = Vector2(0, 46)
	menu_box.add_child(_name)
	_color_caption = _caption("Vehicle color")
	_color_caption.name = "ColorCaption"
	menu_box.add_child(_color_caption)
	menu_box.add_child(_color_row())
	_style_caption = _caption("Vehicle style")
	_style_caption.name = "StyleCaption"
	menu_box.add_child(_style_caption)
	menu_box.add_child(_style_row())
	var practice := _action("Versus bot", "VersusBot", "vermilion")
	practice.pressed.connect(_versus_bot)
	menu_box.add_child(practice)
	menu_box.add_child(_caption("How you meet"))
	var transports := HBoxContainer.new()
	transports.add_theme_constant_override("separation", 8)
	menu_box.add_child(transports)
	for transport_id in TransportCatalog.ids():
		var sample: NetTransport = TransportCatalog.create(transport_id)
		var button := Button.new()
		button.name = "Transport_%s" % transport_id
		button.text = sample.title()
		button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		button.custom_minimum_size = Vector2(0, 46)
		button.set_meta("poster_kind", "ghost")
		button.pressed.connect(_choose_transport.bind(transport_id))
		transports.add_child(button)
	var meet := HBoxContainer.new()
	meet.add_theme_constant_override("separation", 8)
	var create := _action("Create room", "CreateRoom", "vermilion")
	create.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	create.pressed.connect(_create_room)
	meet.add_child(create)
	var join := _action("Join nearby room", "JoinNearby", "teal")
	join.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	join.pressed.connect(_open_join)
	meet.add_child(join)
	menu_box.add_child(meet)
	_note = _body("")
	_note.name = "MenuNote"
	_note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	menu_box.add_child(_note)
	menu_box.add_child(_caption("Match"))
	menu_box.add_child(_rules_box("Menu"))
	_join = _panel()
	var join_box := _column(_join)
	join_box.add_child(_heading("Nearby"))
	_status = _body("Rooms on this network appear here. Or type an address.")
	_status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	join_box.add_child(_status)
	_room_list = VBoxContainer.new()
	_room_list.add_theme_constant_override("separation", 8)
	join_box.add_child(_room_list)
	join_box.add_child(_caption("Address"))
	_address_field = LineEdit.new()
	_address_field.name = "AddressField"
	_address_field.placeholder_text = "192.168.0.20"
	_address_field.custom_minimum_size = Vector2(0, 48)
	join_box.add_child(_address_field)
	var join_address := _action("Join this address", "JoinAddress", "vermilion")
	join_address.pressed.connect(_join_typed)
	join_box.add_child(join_address)
	var back := _action("Back", "JoinBack", "ghost")
	back.pressed.connect(_close_join)
	join_box.add_child(back)
	_room = _panel()
	var room_box := _column(_room)
	room_box.add_child(_heading("Room"))
	_address = _body("")
	_address.name = "AddressLabel"
	_address.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	room_box.add_child(_address)
	room_box.add_child(_caption("Pilots"))
	_roster = VBoxContainer.new()
	_roster.add_theme_constant_override("separation", 4)
	room_box.add_child(_roster)
	room_box.add_child(_caption("Game"))
	for game in Games.list_games():
		var game_id := str(game["id"])
		var button := _action(str(game["title"]), "Game_%s" % game_id, "ghost")
		button.pressed.connect(_pick_game.bind(game_id))
		room_box.add_child(button)
		_game_buttons[game_id] = button
	_game_note = _body("")
	_game_note.name = "GameNote"
	room_box.add_child(_game_note)
	_ready_button = _action("Ready", "ReadyButton", "teal")
	_ready_button.pressed.connect(_toggle_ready)
	room_box.add_child(_ready_button)
	_start = _action("Start", "StartButton", "vermilion")
	_start.pressed.connect(func() -> void:
		Room.request_start()
	)
	room_box.add_child(_start)
	_hint = _body("")
	_hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	room_box.add_child(_hint)
	_banner = _body("")
	_banner.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	room_box.add_child(_banner)
	_summary = _body("")
	_summary.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	room_box.add_child(_summary)
	room_box.add_child(_caption("Match"))
	room_box.add_child(_rules_box("Room"))
	var leave := _action("Leave room", "LeaveRoom", "ink")
	leave.pressed.connect(func() -> void:
		Room.depart()
	)
	room_box.add_child(leave)
	_modal = ColorRect.new()
	_modal.color = Color(0.11, 0.14, 0.18, 0.35)
	_modal.mouse_filter = Control.MOUSE_FILTER_STOP
	_modal.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_modal.hide()
	var dialog := PanelContainer.new()
	dialog.set_anchors_preset(Control.PRESET_CENTER)
	dialog.offset_left = -260
	dialog.offset_top = -110
	dialog.offset_right = 260
	dialog.offset_bottom = 110
	_modal.add_child(dialog)
	var dialog_box := VBoxContainer.new()
	dialog_box.name = "Box"
	dialog_box.add_theme_constant_override("separation", 10)
	dialog.add_child(dialog_box)
	var modal_title := _heading("")
	modal_title.name = "ModalTitle"
	dialog_box.add_child(modal_title)
	var modal_body := _body("")
	modal_body.name = "ModalBody"
	modal_body.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	dialog_box.add_child(modal_body)
	var modal_button := _action("Back", "ModalButton", "vermilion")
	modal_button.pressed.connect(func() -> void:
		_modal.hide()
	)
	dialog_box.add_child(modal_button)
	add_child(_modal)

func _notification(what: int) -> void:
	if what == NOTIFICATION_RESIZED:
		_layout()

func _layout() -> void:
	if _menu == null:
		return
	var wide := size.x > 1000.0
	var column := minf(640.0 if wide else 680.0, maxf(280.0, size.x - 36.0))
	var left := 36.0 if wide else (size.x - column) * 0.5
	for panel in [_menu, _join, _room]:
		if panel == null:
			continue
		panel.position = Vector2(left, 12)
		panel.size = Vector2(column, maxf(120.0, size.y - 24.0))

func _versus_bot() -> void:
	_commit_name()
	Flow.versus_bot = true
	get_tree().change_scene_to_file("res://scenes/biplanes.tscn")

func _create_room() -> void:
	Flow.versus_bot = false
	_commit_name()
	var err := Room.host_room()
	if err != OK:
		_show_modal("Room not opened", Room.last_error)
		return
	_screen = "room"
	_apply_screen()

func _open_join() -> void:
	Flow.versus_bot = false
	_commit_name()
	if not Net.available():
		_show_modal("Cannot look for rooms", Net.unavailable_reason())
		return
	_screen = "join"
	_rooms_sig = ""
	Net.start_browse()
	_apply_screen()

func _close_join() -> void:
	Net.stop_browse()
	if Room.phase == "joining":
		Room.phase = "menu"
		Net.close()
	_screen = "menu"
	_apply_screen()

func _join_typed() -> void:
	_commit_name()
	var parsed := LanAddress.parse_host(_address_field.text)
	var err := Room.join_address(str(parsed["host"]), int(parsed["port"]))
	if err != OK:
		_show_modal("Could not join", Room.last_error)

func _join_listed(info: Dictionary) -> void:
	var address := str(info.get("address", ""))
	if address == "":
		address = "127.0.0.1"
	_address_field.text = address
	_commit_name()
	var err := Room.join_address(address, int(info.get("port", LanTransport.GAME_PORT)))
	if err != OK:
		_show_modal("Could not join", Room.last_error)

func _choose_transport(transport_id: String) -> void:
	if Room.phase != "menu":
		return
	Net.select_transport(transport_id)
	Room.preferred_transport = transport_id
	_commit_name()
	_paint_transports()
	_paint_note()

func _pick_game(game_id: String) -> void:
	if not Room.is_host():
		return
	Room.select_game(game_id)

func _toggle_ready() -> void:
	Room.set_local_ready(not Room.local_is_ready())

func _color_row() -> HBoxContainer:
	var row := HBoxContainer.new()
	row.name = "ColorRow"
	row.add_theme_constant_override("separation", 8)
	row.alignment = BoxContainer.ALIGNMENT_BEGIN
	for color_id in PosterArt.COLOR_IDS:
		var button := Button.new()
		button.name = "Color_%s" % color_id
		button.text = ""
		button.focus_mode = Control.FOCUS_NONE
		button.clip_text = true
		button.custom_minimum_size = Vector2(0, 44)
		button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		button.tooltip_text = str(PosterArt.swatch(color_id)["label"])
		button.pressed.connect(_choose_color.bind(color_id))
		row.add_child(button)
	return row

func _style_row() -> HBoxContainer:
	var row := HBoxContainer.new()
	row.name = "StyleRow"
	row.add_theme_constant_override("separation", 8)
	row.alignment = BoxContainer.ALIGNMENT_BEGIN
	for style_id in PosterArt.STYLE_IDS:
		var button := Button.new()
		button.name = "Style_%s" % style_id
		button.text = PosterArt.style_label(style_id)
		button.focus_mode = Control.FOCUS_NONE
		button.clip_text = true
		button.custom_minimum_size = Vector2(0, 44)
		button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		button.set_meta("poster_kind", "ghost")
		button.pressed.connect(_choose_style.bind(style_id))
		row.add_child(button)
	return row

func _rules_box(prefix: String) -> GridContainer:
	var box := GridContainer.new()
	box.columns = 2
	box.add_theme_constant_override("h_separation", 8)
	box.add_theme_constant_override("v_separation", 8)
	for key in ["win", "ammo", "obstacles", "friendly"]:
		var button := _rule_button(prefix, key)
		button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		button.custom_minimum_size = Vector2(0, 44)
		box.add_child(button)
	return box

func _rule_button(prefix: String, key: String) -> Button:
	var button := _action("", "Rule_%s_%s" % [prefix, key], "ghost")
	button.pressed.connect(_press_rule.bind(key))
	return button

func _press_rule(key: String) -> void:
	match key:
		"win":
			Room.cycle_win()
		"ammo":
			Room.cycle_ammo()
		"obstacles":
			Room.cycle_obstacles()
		"friendly":
			Room.set_match_rule("friendly", not Room.friendly_fire)
	_paint_rules()

func _toggle_theme() -> void:
	Room.set_layout_theme("day" if Room.layout_theme == "night" else "night")
	_apply_chrome()

func _apply_chrome() -> void:
	theme = PosterTheme.build()
	_tone(self)
	_repaint(self)
	_paint_transports()
	_paint_colors()
	_paint_styles()
	_paint_rules()

func _repaint(node: Node) -> void:
	if node is Button and node.has_meta("poster_kind"):
		PosterTheme.paint_button(node, str(node.get_meta("poster_kind")))
	for child in node.get_children():
		_repaint(child)

func _paint_rules() -> void:
	var texts := {
		"win": Room.win_label(),
		"ammo": Room.ammo_label(),
		"obstacles": Room.obstacle_label(),
		"friendly": Room.friendly_label(),
	}
	var locked := Room.is_online() and not Room.is_host()
	for prefix in ["Menu", "Room"]:
		for key in texts.keys():
			var button := find_child("Rule_%s_%s" % [prefix, key], true, false) as Button
			if button == null:
				continue
			button.text = str(texts[key])
			button.disabled = locked
	var theme_button := find_child("ThemeButton", true, false) as Button
	if theme_button:
		theme_button.text = "Night layout" if Room.layout_theme == "night" else "Day layout"

func _tone(node: Node) -> void:
	for child in node.get_children():
		if child is Label:
			var label := child as Label
			var size := label.get_theme_font_size("font_size")
			var color := PosterArt.ui_caption() if size > 0 and size <= 16 else PosterArt.ui_ink()
			label.add_theme_color_override("font_color", color)
		_tone(child)

func _choose_color(color_id: String) -> void:
	Room.set_vehicle_color(color_id)
	_paint_colors()

func _choose_style(style_id: String) -> void:
	Room.set_vehicle_style(style_id)
	_paint_styles()

func _paint_colors() -> void:
	if _color_caption:
		_color_caption.text = "Vehicle color: %s" % str(PosterArt.swatch(Room.vehicle_color)["label"])
	for color_id in PosterArt.COLOR_IDS:
		var button := find_child("Color_%s" % color_id, true, false) as Button
		if button == null:
			continue
		var body: Color = PosterArt.swatch(color_id)["body"]
		var selected := PosterArt.normalize_color(Room.vehicle_color) == color_id
		var box := StyleBoxFlat.new()
		box.bg_color = body
		box.border_color = PosterArt.ui_ink() if selected else body.darkened(0.35)
		box.set_border_width_all(4 if selected else 2)
		box.set_corner_radius_all(2)
		box.content_margin_left = 0
		box.content_margin_right = 0
		box.content_margin_top = 0
		box.content_margin_bottom = 0
		for state in ["normal", "hover", "pressed", "focus", "disabled"]:
			button.add_theme_stylebox_override(state, box)

func _paint_styles() -> void:
	if _style_caption:
		_style_caption.text = "Vehicle style: %s" % PosterArt.style_label(Room.vehicle_style)
	var chosen := PosterArt.normalize_style(Room.vehicle_style)
	for style_id in PosterArt.STYLE_IDS:
		var button := find_child("Style_%s" % style_id, true, false) as Button
		if button == null:
			continue
		var kind := "vermilion" if style_id == chosen else "ghost"
		button.set_meta("poster_kind", kind)
		PosterTheme.paint_button(button, kind)
		button.add_theme_font_size_override("font_size", 15)
		for state in ["normal", "hover", "pressed", "disabled"]:
			var box := button.get_theme_stylebox(state) as StyleBoxFlat
			if box == null:
				continue
			var tight := box.duplicate() as StyleBoxFlat
			tight.content_margin_left = 4
			tight.content_margin_right = 4
			tight.content_margin_top = 6
			tight.content_margin_bottom = 6
			button.add_theme_stylebox_override(state, tight)

func _on_name_edited(value: String) -> void:
	Room.set_display_name(value)

func _commit_name() -> void:
	if _name:
		Room.set_display_name(_name.text)

func _on_room_updated() -> void:
	if Room.phase == "lobby" and Room.is_online():
		_screen = "room"
	_apply_screen()

func _on_join_failed() -> void:
	_screen = "menu"
	_apply_screen()
	_show_modal("Could not join", Room.last_error)

func _apply_screen() -> void:
	if _menu == null:
		return
	if Room.phase == "lobby" and Room.is_online():
		_screen = "room"
		Net.stop_browse()
	_menu.visible = _screen == "menu"
	_join.visible = _screen == "join" or Room.phase == "joining"
	_room.visible = _screen == "room"
	_layout()
	_paint_rules()
	if _room.visible:
		_refresh_room()

func _refresh_room() -> void:
	_address.text = _address_line()
	var signature := _roster_signature()
	if signature != _roster_sig:
		_roster_sig = signature
		_rebuild_roster()
	for game_id in _game_buttons.keys():
		var button: Button = _game_buttons[game_id]
		var selected := Room.selected_game_id == str(game_id)
		var kind := "vermilion" if selected else "ghost"
		button.set_meta("poster_kind", kind)
		PosterTheme.paint_button(button, kind)
	if _game_note:
		var chosen := Games.get_game(Room.selected_game_id)
		_game_note.text = str(chosen.get("summary", ""))
	_ready_button.text = "Cancel ready" if Room.local_is_ready() else "Ready"
	_start.visible = Room.is_host()
	_start.disabled = not Room.can_start()
	_hint.text = "%s  %s" % [Room.role_line(), Room.start_hint()]
	_banner.text = Room.banner
	_summary.text = _summary_line()

func _refresh_rooms() -> void:
	var signature := ""
	for info in Net.rooms():
		signature += "%s:%s:%s|" % [str(info.get("room_id", "")), str(info.get("phase", "")), str(info.get("players", ""))]
	if signature == _rooms_sig:
		return
	_rooms_sig = signature
	for child in _room_list.get_children():
		_room_list.remove_child(child)
		child.free()
	var rooms: Array = Net.rooms()
	if rooms.is_empty():
		var empty := _body("No rooms yet.")
		_room_list.add_child(empty)
		return
	var listed := 0
	for info in rooms:
		var open := str(info.get("phase", "")) == "open"
		var label := "%s    %s/%s    %s" % [
			str(info.get("host", "Pilot")),
			str(info.get("players", 1)),
			str(info.get("max", 2)),
			str(info.get("phase", "open")),
		]
		if str(info.get("game", "")) != "":
			label += "    " + str(info.get("game"))
		var button := _action(label, "RoomRow", "teal" if open else "ghost")
		if open and listed == 0:
			button.name = "JoinDiscovered"
			listed += 1
		button.disabled = not open
		var copied := (info as Dictionary).duplicate(true)
		button.pressed.connect(_join_listed.bind(copied))
		_room_list.add_child(button)

func _rebuild_roster() -> void:
	for child in _roster.get_children():
		_roster.remove_child(child)
		child.free()
	var rows: Array = Room.seats if not Room.seats.is_empty() else Room.players
	for player in rows:
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 8)
		var slot := int(player.get("slot", 0))
		var kind := str(player.get("kind", "human"))
		var chosen := str(player.get("color", ""))
		if chosen == "":
			chosen = Room.color_for_slot(slot)
		var chip := ColorRect.new()
		chip.custom_minimum_size = Vector2(12, 36)
		chip.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		chip.mouse_filter = Control.MOUSE_FILTER_IGNORE
		chip.color = PosterArt.swatch(chosen)["body"] if kind == "human" or kind == "bot" else Color(PosterArt.ui_ink(), 0.28)
		row.add_child(chip)
		var line := Label.new()
		line.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		line.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		var team := "Team A" if int(player.get("team", 0)) == 0 else "Team B"
		if kind == "open":
			line.text = "Seat %d  ·  Open  ·  %s" % [slot + 1, team]
		elif kind == "closed":
			line.text = "Seat %d  ·  Closed" % [slot + 1]
		else:
			var role := str(PosterArt.swatch(chosen)["label"])
			var who := "Computer" if kind == "bot" else str(player.get("name", "Pilot"))
			var ready := "Ready" if bool(player.get("ready", false)) or kind == "bot" else "Waiting"
			line.text = "%s  ·  %s  ·  %s  ·  %s" % [who, team, role, ready]
		row.add_child(line)
		if Room.is_host() and kind != "closed":
			var team_button := Button.new()
			team_button.text = team
			team_button.custom_minimum_size = Vector2(96, 40)
			team_button.focus_mode = Control.FOCUS_NONE
			team_button.set_meta("poster_kind", "ghost")
			PosterTheme.paint_button(team_button, "ghost")
			team_button.pressed.connect(Room.cycle_team.bind(slot))
			row.add_child(team_button)
		if Room.is_host() and kind != "human":
			var kind_button := Button.new()
			kind_button.text = "Computer" if kind == "bot" else ("Closed" if kind == "closed" else "Open")
			kind_button.custom_minimum_size = Vector2(118, 40)
			kind_button.focus_mode = Control.FOCUS_NONE
			kind_button.set_meta("poster_kind", "ghost")
			PosterTheme.paint_button(kind_button, "ghost")
			kind_button.pressed.connect(Room.cycle_seat_kind.bind(slot))
			row.add_child(kind_button)
		_roster.add_child(row)

func _paint_transports() -> void:
	for transport_id in TransportCatalog.ids():
		var button := find_child("Transport_%s" % transport_id, true, false) as Button
		if button == null:
			continue
		var selected := Net.transport_id == transport_id
		var kind := "vermilion" if selected else "ghost"
		button.set_meta("poster_kind", kind)
		PosterTheme.paint_button(button, kind)

func _paint_note() -> void:
	if _note == null:
		return
	var transport := Net.current()
	if transport == null:
		_note.text = ""
	elif not transport.is_available():
		_note.text = transport.unavailable_reason()
	else:
		_note.text = transport.detail()

func _address_line() -> String:
	var parts: PackedStringArray = []
	for ip in Net.local_addresses():
		if ip.begins_with("127."):
			continue
		parts.append("%s:%d" % [ip, LanTransport.GAME_PORT])
	if parts.is_empty():
		parts.append("127.0.0.1:%d" % LanTransport.GAME_PORT)
	return "Other pilot joins at  " + ", ".join(parts)

func _summary_line() -> String:
	if Room.last_summary.is_empty():
		return ""
	return "Last duel   %s %s    %s %s" % [
		str(Room.last_summary.get("left_name", "")),
		str(Room.last_summary.get("left_score", 0)),
		str(Room.last_summary.get("right_score", 0)),
		str(Room.last_summary.get("right_name", "")),
	]

func _roster_signature() -> String:
	var bits: PackedStringArray = []
	var rows: Array = Room.seats if not Room.seats.is_empty() else Room.players
	for player in rows:
		bits.append("%s:%s:%s:%s:%s:%s:%s" % [str(player.get("id", "")), str(player.get("name", "")), str(player.get("slot", "")), str(player.get("ready", "")), str(player.get("color", "")), str(player.get("kind", "")), str(player.get("team", ""))])
	return "|".join(bits)

func _show_modal(title: String, body: String) -> void:
	if _modal == null:
		return
	var title_label := _modal.find_child("ModalTitle", true, false) as Label
	var body_label := _modal.find_child("ModalBody", true, false) as Label
	title_label.text = title
	body_label.text = body
	_modal.show()

func _panel() -> PanelContainer:
	var panel := PanelContainer.new()
	panel.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(panel)
	return panel

func _column(panel: PanelContainer) -> VBoxContainer:
	var scroll := ScrollContainer.new()
	scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	panel.add_child(scroll)
	var box := VBoxContainer.new()
	box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	box.add_theme_constant_override("separation", 4)
	scroll.add_child(box)
	return box

func _heading(text: String) -> Label:
	var label := Label.new()
	label.text = text
	label.add_theme_font_override("font", PosterTheme.display_font())
	label.add_theme_font_size_override("font_size", 40)
	label.add_theme_color_override("font_color", PosterArt.INK)
	return label

func _caption(text: String) -> Label:
	var label := Label.new()
	label.text = text
	label.add_theme_font_override("font", PosterTheme.text_font(true))
	label.add_theme_font_size_override("font_size", 16)
	label.add_theme_color_override("font_color", PosterArt.TEAL_DARK)
	return label

func _body(text: String) -> Label:
	var label := Label.new()
	label.text = text
	label.add_theme_font_size_override("font_size", 18)
	label.add_theme_color_override("font_color", PosterArt.INK)
	return label

func _action(text: String, node_name: String, kind: String) -> Button:
	var button := Button.new()
	button.name = node_name
	button.text = text
	button.custom_minimum_size = Vector2(0, 46)
	button.set_meta("poster_kind", kind)
	PosterTheme.paint_button(button, kind)
	return button
