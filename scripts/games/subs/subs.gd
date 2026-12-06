extends Node

const WORLD := Vector2(1280, 720)
const BOTTOM := 688.0
const MAX_SPEED := 78.0
const ACCEL := 34.0
const TORPEDO_SPEED := 95.0
const TORPEDO_COOLDOWN := 5.0

var age := 0.0
var planes: Array[Dictionary] = []
var shots: Array[Dictionary] = []
var bubbles: Array[Dictionary] = []
var fish: Array[Dictionary] = []
var rocks: Array[Dictionary] = []
var bergs: Array[Dictionary] = []
var plants: Array[Vector2] = []
var _hud: Control
var _world: Node2D
var _frozen := false
var _finish_in := -1.0
var _finished := false
var _match_time := 0.0
var _win_target := 3
var _timed := false

func _ready() -> void:
	_win_target = 99 if Flow.capture_frames else Room.win_target
	_timed = Room.win_mode == "time" and not Flow.capture_frames
	_world = Node2D.new()
	_world.name = "World"
	_world.set_script(load("res://scripts/games/subs/world_view.gd"))
	_world.sim = self
	add_child(_world)
	_hud = Control.new()
	_hud.set_script(load("res://scripts/games/biplanes/hud.gd"))
	_hud.name = "Hud"
	_hud.drive = "axis"
	add_child(_hud)
	for entry in preload("res://scripts/games/roster.gd").entries():
		planes.append(_sub(entry))
	_course()
	Sfx.engine(true)
	Room.disrupted.connect(_on_disrupted)

func _exit_tree() -> void:
	Sfx.engine(false)

func _course() -> void:
	bergs = [
		{"pos": Vector2(110, 172), "radius": 46.0},
		{"pos": Vector2(210, 156), "radius": 42.0},
		{"pos": Vector2(640, 160), "radius": 70.0},
		{"pos": Vector2(1070, 156), "radius": 42.0},
		{"pos": Vector2(1170, 172), "radius": 46.0},
	]
	rocks = [
		{"pos": Vector2(260, 540), "radius": 28.0},
		{"pos": Vector2(520, 610), "radius": 34.0},
		{"pos": Vector2(780, 570), "radius": 30.0},
		{"pos": Vector2(1040, 630), "radius": 32.0},
	]
	plants = []
	for i in 18:
		plants.append(Vector2(48.0 + float(i) * 68.0, 624.0 + float(i % 4) * 16.0))
	for i in 9:
		plants.append(Vector2(80.0 + float(i) * 136.0, 548.0 + float(i % 3) * 18.0))
	var count := Room.obstacle_count
	if count != 1 and count != 3 and count != 5:
		return
	if count >= 3:
		rocks.append({"pos": Vector2(400, 480), "radius": 24.0})
		rocks.append({"pos": Vector2(900, 500), "radius": 26.0})
	if count >= 5:
		rocks.append({"pos": Vector2(640, 640), "radius": 36.0})
		rocks.append({"pos": Vector2(180, 600), "radius": 22.0})
	for i in count:
		fish.append({"pos": Vector2(220.0 + float(i) * 140.0, 420.0 + float(i % 2) * 80.0), "dir": 28.0 if i % 2 == 0 else -28.0})

func _sub(entry: Dictionary) -> Dictionary:
	var slot := int(entry.get("slot", 0))
	var team := int(entry.get("team", 0 if slot % 2 == 0 else 1))
	var x := 390.0 if slot == 0 else 900.0 if slot == 1 else 300.0 if slot == 2 else 990.0
	return {
		"slot": slot,
		"team": team,
		"kind": str(entry.get("kind", "human")),
		"role": PosterArt.normalize_color(str(entry.get("color", "vermilion"))),
		"style": PosterArt.normalize_style(str(entry.get("style", ""))),
		"name": str(entry.get("name", "Pilot")),
		"pos": Vector2(x, 188.0),
		"vel": Vector2.ZERO,
		"facing": 1.0 if team == 0 else -1.0,
		"alive": true,
		"score": 0,
		"ammo": Room.ammo_limit,
		"cooldown": 0.0,
		"respawn": 0.0,
		"invuln": 0.8,
		"latch": false,
		"firing": false,
		"move": Vector2.ZERO,
	}

func _process(delta: float) -> void:
	age += delta
	_layout()
	if _hud:
		_hud.planes = planes
		_hud.phone = Flow.phone_ui
		_hud.hint = "Tap fires forward. Drag to drift." if Flow.phone_ui else "A D and W S drift    Space fires forward"
		_hud.clock = _clock()
		_hud.rounds = _rounds()
	if _finish_in >= 0.0 and not _finished:
		_finish_in -= delta
		if _finish_in <= 0.0:
			_finished = true
			Room.publish_result(_summary())

func _physics_process(delta: float) -> void:
	if planes.is_empty() or _hud == null:
		return
	_read(delta)
	if _frozen:
		return
	if _authority():
		_match_time += delta
		for sub in planes:
			if bool(sub["alive"]):
				_drift(sub, delta)
			else:
				_respawn(sub, delta)
			_gun(sub, delta)
		_shots(delta)
		_fish(delta)
		_bubbles(delta)
		_bump()
		_refill_if_spent()
		_check_win()
		_send()
	else:
		var sub := _by_slot(Room.local_slot())
		if not sub.is_empty() and bool(sub["alive"]):
			_drift(sub, delta)
		_shots(delta)
		_fish(delta)
		_bubbles(delta)

func _read(delta: float) -> void:
	for sub in planes:
		var slot := int(sub["slot"])
		if not _drives(slot):
			continue
		var stick: Dictionary = _bot(sub) if _is_bot(slot) else _hud.stick(delta)
		sub["move"] = Vector2(float(stick["turn"]), float(stick.get("aim", 0.0)))
		sub["firing"] = bool(stick["firing"])
		if bool(stick["tap"]):
			sub["latch"] = true
			if Room.is_online() and multiplayer != null and not multiplayer.is_server():
				sub_tap.rpc_id(1)
		if Room.is_online() and multiplayer != null and not multiplayer.is_server():
			sub_stick.rpc_id(1, float(stick["turn"]), float(stick.get("aim", 0.0)), bool(stick["firing"]))

func _drives(slot: int) -> bool:
	if not Room.is_online():
		return true
	if _authority():
		return _is_bot(slot) or slot == Room.local_slot()
	return slot == Room.local_slot()

func _is_bot(slot: int) -> bool:
	var sub := _by_slot(slot)
	if sub.is_empty():
		return false
	if str(sub.get("kind", "")) == "bot" or Flow.bot != "":
		return true
	return Flow.versus_bot and slot != 0

func _wrap_dx(target_x: float, from_x: float) -> float:
	var dx := target_x - from_x
	var half := WORLD.x * 0.5
	if dx > half:
		dx -= WORLD.x
	elif dx < -half:
		dx += WORLD.x
	return dx

func _bot(sub: Dictionary) -> Dictionary:
	var pos: Vector2 = sub["pos"]
	var other := _nearest(int(sub["slot"]))
	var move := Vector2(float(sub["facing"]), 0.35)
	var fire := false
	if not other.is_empty():
		var other_pos: Vector2 = other["pos"]
		var aim := Vector2(_wrap_dx(other_pos.x, pos.x), other_pos.y - pos.y)
		move = Vector2(clampf(aim.x / 180.0, -1.0, 1.0), clampf(aim.y / 180.0, -1.0, 1.0))
		fire = absf(aim.y) < 36.0 and absf(aim.x) < 420.0 and absf(aim.x) > 40.0
		if fire and _segment_hits_berg(pos, other_pos):
			fire = false
	var avoid := Vector2.ZERO
	for berg in bergs:
		var berg_pos: Vector2 = berg["pos"]
		var berg_away := pos - berg_pos
		var berg_reach := float(berg["radius"]) + 78.0
		var berg_dist := berg_away.length()
		if pos.y < berg_pos.y + float(berg["radius"]) + 24.0 and berg_dist < berg_reach:
			if berg_dist < 1.0:
				berg_away = Vector2(0, 1)
			avoid += berg_away.normalized() * (berg_reach - berg_dist) / berg_reach
	for rock in rocks:
		var rock_pos: Vector2 = rock["pos"]
		var rock_clear := pos - rock_pos
		var rock_reach := float(rock["radius"]) + 130.0
		var rock_dist := rock_clear.length()
		if rock_dist < rock_reach:
			if rock_dist < 1.0:
				rock_clear = Vector2(0, -1)
			avoid += rock_clear.normalized() * 1.35 * (rock_reach - rock_dist) / rock_reach
	for mate in planes:
		if int(mate["slot"]) == int(sub["slot"]) or not bool(mate["alive"]):
			continue
		var mate_pos: Vector2 = mate["pos"]
		var mate_clear := Vector2(_wrap_dx(pos.x, mate_pos.x), pos.y - mate_pos.y)
		var mate_dist := mate_clear.length()
		if mate_dist < 170.0 and mate_dist > 0.1:
			avoid += mate_clear.normalized() * (170.0 - mate_dist) / 170.0
	if pos.y < 190.0:
		avoid.y += 0.45
	if avoid.length() > 0.2:
		move = (move * 0.4 + avoid.normalized()).limit_length(1.0)
		if avoid.length() > 0.85:
			fire = false
	return {"turn": move.x, "aim": move.y, "firing": fire, "tap": fire}

func _nearest(slot: int) -> Dictionary:
	var me := _by_slot(slot)
	var best := {}
	var best_d := 100000.0
	for sub in planes:
		if int(sub["slot"]) == slot or int(sub["team"]) == int(me["team"]) or not bool(sub["alive"]):
			continue
		var dist := (sub["pos"] as Vector2).distance_to(me["pos"])
		if dist < best_d:
			best_d = dist
			best = sub
	return best

func _drift(sub: Dictionary, delta: float) -> void:
	var vel: Vector2 = sub["vel"]
	var wish: Vector2 = sub["move"]
	vel += wish * ACCEL * delta
	vel = vel.lerp(Vector2.ZERO, clampf(0.12 * delta, 0.0, 1.0))
	if vel.length() > MAX_SPEED:
		vel = vel.limit_length(MAX_SPEED)
	for swimmer in fish:
		if (sub["pos"] as Vector2).distance_to(swimmer["pos"]) < 24.0:
			vel *= 0.55
	var pos: Vector2 = sub["pos"] + vel * delta
	pos.x = fposmod(pos.x, WORLD.x)
	if pos.y < 150.0:
		pos.y = 150.0
		vel.y = maxf(vel.y, 0.0)
	if absf(vel.x) > 8.0:
		sub["facing"] = 1.0 if vel.x > 0.0 else -1.0
	for berg in bergs:
		var berg_pos: Vector2 = berg["pos"]
		var reach := float(berg["radius"]) + 16.0
		if pos.y < berg_pos.y + float(berg["radius"]) and pos.distance_to(berg_pos) < reach:
			pos.x = sub["pos"].x
			vel.x = 0.0
	sub["pos"] = pos
	sub["vel"] = vel
	if float(sub["invuln"]) > 0.0:
		sub["invuln"] = maxf(0.0, float(sub["invuln"]) - delta)
		return
	if not _authority():
		return
	if pos.y >= BOTTOM:
		_sink(sub, -1)
		return
	for rock in rocks:
		if pos.distance_to(rock["pos"]) <= float(rock["radius"]) + 12.0:
			_sink(sub, -1)
			return

func _gun(sub: Dictionary, delta: float) -> void:
	sub["cooldown"] = maxf(0.0, float(sub["cooldown"]) - delta)
	if not bool(sub["alive"]) or float(sub["cooldown"]) > 0.0:
		return
	var ammo := int(sub.get("ammo", -1))
	if ammo == 0:
		sub["latch"] = false
		return
	if not bool(sub["latch"]) and not bool(sub["firing"]):
		return
	sub["latch"] = false
	sub["cooldown"] = TORPEDO_COOLDOWN
	if not _authority():
		Sfx.shot()
		return
	if ammo > 0:
		sub["ammo"] = ammo - 1
	var face := float(sub["facing"])
	var origin: Vector2 = sub["pos"] + Vector2(50.0 * face, 0.0)
	shots.append({
		"pos": origin,
		"vel": Vector2(TORPEDO_SPEED * face, 0.0) + (sub["vel"] as Vector2) * 0.08,
		"life": 12.0,
		"owner": int(sub["slot"]),
	})
	Sfx.shot()

func _segment_hits_berg(a: Vector2, b: Vector2) -> bool:
	for berg in bergs:
		var center: Vector2 = berg["pos"]
		var radius := float(berg["radius"])
		var span := b - a
		var length_sq := span.length_squared()
		var along := 0.0
		if length_sq > 0.001:
			along = clampf((center - a).dot(span) / length_sq, 0.0, 1.0)
		var closest := a + span * along
		if closest.y < center.y + radius and closest.distance_to(center) < radius:
			return true
	return false

func _shots(delta: float) -> void:
	var kept: Array[Dictionary] = []
	for shot in shots:
		var prev: Vector2 = shot["pos"]
		var pos: Vector2 = prev + (shot["vel"] as Vector2) * delta
		shot["pos"] = pos
		shot["life"] = float(shot["life"]) - delta
		if float(shot["life"]) <= 0.0 or pos.x < 0.0 or pos.x > WORLD.x or pos.y < 0.0 or pos.y > WORLD.y:
			continue
		if _segment_hits_berg(prev, pos):
			continue
		if _authority() and _shot_hit(shot):
			continue
		kept.append(shot)
	shots = kept

func _shot_hit(shot: Dictionary) -> bool:
	var owner := int(shot["owner"])
	var killer := _by_slot(owner)
	for sub in planes:
		if int(sub["slot"]) == owner or not bool(sub["alive"]) or float(sub["invuln"]) > 0.0:
			continue
		if not killer.is_empty() and int(sub["team"]) == int(killer["team"]) and not Room.friendly_fire:
			continue
		if (shot["pos"] as Vector2).distance_to(sub["pos"]) > 22.0:
			continue
		_sink(sub, owner)
		return true
	return false

func _fish(delta: float) -> void:
	for swimmer in fish:
		var pos: Vector2 = swimmer["pos"]
		pos.x += float(swimmer["dir"]) * delta
		pos.x = fposmod(pos.x, WORLD.x)
		pos.y += sin(age * 0.8 + pos.x * 0.02) * 8.0 * delta
		pos.y = clampf(pos.y, 360.0, 660.0)
		swimmer["pos"] = pos

func _bubbles(delta: float) -> void:
	var kept: Array[Dictionary] = []
	for bubble in bubbles:
		var pos: Vector2 = bubble["pos"] + (bubble["vel"] as Vector2) * delta
		bubble["life"] = float(bubble["life"]) - delta
		bubble["pos"] = pos
		if float(bubble["life"]) <= 0.0 or pos.y < 80.0:
			continue
		var popped := false
		if _authority():
			for sub in planes:
				if not bool(sub["alive"]):
					continue
				if pos.distance_to(sub["pos"]) < 20.0:
					sub["pos"] = (sub["pos"] as Vector2) + Vector2(0, 18)
					popped = true
					break
		if not popped:
			kept.append(bubble)
	bubbles = kept

func _bump() -> void:
	for i in planes.size():
		for j in range(i + 1, planes.size()):
			var a: Dictionary = planes[i]
			var b: Dictionary = planes[j]
			if not bool(a["alive"]) or not bool(b["alive"]):
				continue
			if (a["pos"] as Vector2).distance_to(b["pos"]) < 36.0:
				_sink(a, -1)
				_sink(b, -1)

func _sink(sub: Dictionary, owner: int) -> void:
	if not bool(sub["alive"]):
		return
	sub["alive"] = false
	sub["vel"] = Vector2.ZERO
	sub["respawn"] = 1.6
	for _i in 7:
		bubbles.append({
			"pos": (sub["pos"] as Vector2) + Vector2(randf_range(-8, 8), randf_range(-4, 6)),
			"vel": Vector2(randf_range(-16, 16), randf_range(-90, -40)),
			"life": randf_range(2.2, 3.4),
			"radius": randf_range(3.0, 6.0),
		})
	_point(sub, owner)
	Sfx.hit()
	Sfx.score()

func _respawn(sub: Dictionary, delta: float) -> void:
	sub["respawn"] = float(sub["respawn"]) - delta
	if float(sub["respawn"]) > 0.0:
		return
	_place(sub)

func _place(sub: Dictionary) -> void:
	var fresh := _sub({
		"slot": sub["slot"],
		"team": sub["team"],
		"kind": sub["kind"],
		"color": sub["role"],
		"style": str(sub.get("style", "")),
		"name": sub["name"],
	})
	var score := int(sub["score"])
	sub["pos"] = fresh["pos"]
	sub["vel"] = Vector2.ZERO
	sub["facing"] = fresh["facing"]
	sub["alive"] = true
	sub["score"] = score
	sub["ammo"] = Room.ammo_limit
	sub["cooldown"] = 0.0
	sub["invuln"] = 1.2
	sub["respawn"] = 0.0

func _refill_if_spent() -> void:
	if Room.ammo_limit < 0:
		return
	var living := 0
	for sub in planes:
		if not bool(sub["alive"]):
			continue
		living += 1
		if int(sub.get("ammo", -1)) != 0:
			return
	if living < 1:
		return
	for sub in planes:
		if bool(sub["alive"]):
			_place(sub)

func _point(victim: Dictionary, owner: int) -> void:
	if owner >= 0:
		var killer := _by_slot(owner)
		if not killer.is_empty() and int(killer["team"]) != int(victim["team"]):
			killer["score"] = int(killer["score"]) + 1
			return
	var team := 1 - int(victim["team"])
	for sub in planes:
		if int(sub["team"]) == team:
			sub["score"] = int(sub["score"]) + 1
			return

func _check_win() -> void:
	if _finish_in >= 0.0:
		return
	if _timed and _match_time >= float(Room.win_seconds):
		_end()
		return
	if not _timed and (_score(0) >= _win_target or _score(1) >= _win_target):
		_end()

func _end() -> void:
	_frozen = true
	_finish_in = 0.55

func _score(team: int) -> int:
	var total := 0
	for sub in planes:
		if int(sub["team"]) == team:
			total += int(sub["score"])
	return total

func _names(team: int) -> String:
	var text := ""
	for sub in planes:
		if int(sub["team"]) != team:
			continue
		if text != "":
			text += ", "
		text += str(sub["name"])
	return text if text != "" else ("Team B" if team == 1 else "Team A")

func _summary() -> Dictionary:
	var left := _score(0)
	var right := _score(1)
	var winner := "Draw"
	if left > right:
		winner = _names(0)
	elif right > left:
		winner = _names(1)
	return {"winner_name": winner, "winner_slot": 0 if left >= right else 1, "left_name": _names(0), "right_name": _names(1), "left_score": left, "right_score": right}

func _clock() -> String:
	if not _timed:
		return ""
	var left := maxi(0, int(ceil(float(Room.win_seconds) - _match_time)))
	return "%d:%02d" % [int(left / 60.0), left % 60]

func _rounds() -> String:
	var sub := _by_slot(Room.local_slot() if Room.is_online() else 0)
	if sub.is_empty():
		return ""
	var ammo := int(sub.get("ammo", -1))
	if ammo < 0:
		return ""
	return "Rounds %d" % ammo

func _by_slot(slot: int) -> Dictionary:
	for sub in planes:
		if int(sub["slot"]) == slot:
			return sub
	return {}

func _layout() -> void:
	var screen := get_viewport().get_visible_rect().size
	var bar := clampf(screen.y * 0.11, 46.0, 84.0)
	_hud.bar_h = bar
	var available := Rect2(0, bar, screen.x, maxf(40.0, screen.y - bar))
	var aspect := WORLD.x / WORLD.y
	var wide := available.size.x / maxf(available.size.y, 1.0)
	var fitted := available
	if wide > aspect:
		var width := available.size.y * aspect
		fitted = Rect2(available.position.x + (available.size.x - width) * 0.5, available.position.y, width, available.size.y)
	else:
		var height := available.size.x / aspect
		fitted = Rect2(available.position.x, available.position.y + (available.size.y - height) * 0.5, available.size.x, height)
	var scale := fitted.size.x / WORLD.x
	_world.position = fitted.position
	_world.scale = Vector2(scale, scale)
	_hud.layout_controls(fitted.end.y, screen)

func _on_disrupted(message: String, back_to_room: bool) -> void:
	_frozen = true
	_finish_in = -1.0
	_hud.show_disrupt(message, back_to_room)

func _authority() -> bool:
	if not Room.is_online():
		return true
	if multiplayer == null:
		return false
	return multiplayer.is_server()

func _send() -> void:
	if not _authority() or not Room.is_online() or multiplayer == null:
		return
	var data := PackedFloat32Array()
	data.append(float(planes.size()))
	for sub in planes:
		var pos: Vector2 = sub["pos"]
		var vel: Vector2 = sub["vel"]
		data.append(pos.x)
		data.append(pos.y)
		data.append(vel.x)
		data.append(vel.y)
		data.append(float(sub["facing"]))
		data.append(1.0 if bool(sub["alive"]) else 0.0)
		data.append(float(int(sub["score"])))
		data.append(float(int(sub["ammo"])))
	data.append(float(shots.size()))
	for shot in shots:
		var pos: Vector2 = shot["pos"]
		var vel: Vector2 = shot["vel"]
		data.append(pos.x)
		data.append(pos.y)
		data.append(vel.x)
		data.append(vel.y)
		data.append(float(int(shot["owner"])))
	for peer_id in multiplayer.get_peers():
		sub_snapshot.rpc_id(peer_id, data)

func _apply(data: PackedFloat32Array) -> void:
	if data.size() < 2:
		return
	var count := int(data[0])
	if count != planes.size() or data.size() < 1 + count * 8 + 1:
		return
	var index := 1
	var local := Room.local_slot()
	for sub in planes:
		var alive := data[index + 5] > 0.5
		if int(sub["slot"]) != local or not bool(sub["alive"]) or not alive:
			sub["pos"] = Vector2(data[index], data[index + 1])
			sub["vel"] = Vector2(data[index + 2], data[index + 3])
		sub["facing"] = data[index + 4]
		sub["alive"] = alive
		sub["score"] = int(data[index + 6])
		sub["ammo"] = int(data[index + 7])
		index += 8
	var shot_count := int(data[index])
	index += 1
	var next: Array[Dictionary] = []
	for _n in shot_count:
		if index + 5 > data.size():
			break
		next.append({
			"pos": Vector2(data[index], data[index + 1]),
			"vel": Vector2(data[index + 2], data[index + 3]),
			"owner": int(data[index + 4]),
			"life": 1.6,
		})
		index += 5
	shots = next

func _sender_slot() -> int:
	if multiplayer == null:
		return -1
	for player in Room.players:
		if int(player.get("id", -1)) == multiplayer.get_remote_sender_id():
			return int(player.get("slot", -1))
	return -1

@rpc("authority", "unreliable")
func sub_snapshot(data: PackedFloat32Array) -> void:
	if not _authority():
		_apply(data)

@rpc("any_peer", "unreliable")
func sub_stick(move_x: float, move_y: float, firing: bool) -> void:
	if not _authority():
		return
	var sub := _by_slot(_sender_slot())
	if sub.is_empty():
		return
	sub["move"] = Vector2(clampf(move_x, -1.0, 1.0), clampf(move_y, -1.0, 1.0))
	sub["firing"] = firing

@rpc("any_peer", "reliable")
func sub_tap() -> void:
	if not _authority():
		return
	var sub := _by_slot(_sender_slot())
	if not sub.is_empty():
		sub["latch"] = true
