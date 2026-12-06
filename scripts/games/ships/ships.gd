extends Node

const WORLD := Vector2(1280, 720)
const WATER := 468.0
const GRAVITY := 360.0
const SHELL_SPEED := 640.0
const WAVE_AMP := 18.0
const WAVE_K := 0.02
const WAVE_W := 1.15
const MAX_VX := 160.0
const ACCEL := 70.0
const HITS := 5
const ISLAND := Rect2(548, 360, 184, 220)

var age := 0.0
var planes: Array[Dictionary] = []
var shells: Array[Dictionary] = []
var fish: Array[Dictionary] = []
var icebergs: Array[Dictionary] = []
var rocks: Array[Vector2] = []
var _hud: Control
var _world: Node2D
var _frozen := false
var _finish_in := -1.0
var _finished := false
var _match_time := 0.0
var _win_target := 3
var _timed := false
var _seq := 0
var _ids := 1

func _ready() -> void:
	_win_target = 99 if Flow.capture_frames else Room.win_target
	_timed = Room.win_mode == "time" and not Flow.capture_frames
	_world = Node2D.new()
	_world.name = "World"
	_world.set_script(load("res://scripts/games/ships/world_view.gd"))
	_world.sim = self
	add_child(_world)
	_hud = Control.new()
	_hud.set_script(load("res://scripts/games/biplanes/hud.gd"))
	_hud.name = "Hud"
	_hud.drive = "axis"
	add_child(_hud)
	for entry in preload("res://scripts/games/roster.gd").entries():
		planes.append(_craft(entry))
	_obstacles()
	var beds := [140.0, 300.0, 460.0, 860.0, 1020.0, 1160.0]
	for i in beds.size():
		rocks.append(Vector2(beds[i], 548.0 + float(i % 3) * 36.0))
	Sfx.engine(true)
	Room.disrupted.connect(_on_disrupted)

func _exit_tree() -> void:
	Sfx.engine(false)

func wave_y(x: float) -> float:
	return WATER + sin(age * WAVE_W + x * WAVE_K) * WAVE_AMP

func wave_heel(x: float) -> float:
	return cos(age * WAVE_W + x * WAVE_K) * WAVE_AMP * WAVE_K

func _process(delta: float) -> void:
	age += delta
	_layout()
	if _hud:
		_hud.planes = planes
		_hud.phone = Flow.phone_ui
		_hud.hint = "Tap fires. Drag sideways to sail, up or down to aim." if Flow.phone_ui else "A D sail    W S aim    Space fires"
		_hud.clock = _clock()
		_hud.rounds = _rounds()
		var mine := _by_slot(Room.local_slot() if Room.is_online() else 0)
		if not mine.is_empty():
			_hud._throttle = clampf(float(mine["aim"]) / 1.15, 0.0, 1.0)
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
		for craft in planes:
			if bool(craft["alive"]):
				_sail(craft, delta)
			else:
				_respawn(craft, delta)
			_gun(craft, delta)
		_shells(delta)
		_fish(delta)
		_rams()
		_refill_if_spent()
		_check_win()
		_send()
	else:
		var craft := _by_slot(Room.local_slot())
		if not craft.is_empty() and bool(craft["alive"]):
			_sail(craft, delta)
		_shells(delta)
		_fish(delta)

func _craft(entry: Dictionary) -> Dictionary:
	var slot := int(entry.get("slot", 0))
	var team := int(entry.get("team", 0 if slot % 2 == 0 else 1))
	var x := 150.0 if slot == 0 else 280.0 if slot == 2 else 1120.0 if slot == 1 else 980.0
	var color_id := str(entry.get("color", "vermilion"))
	return {
		"slot": slot,
		"team": team,
		"kind": str(entry.get("kind", "human")),
		"role": PosterArt.normalize_color(color_id),
		"style": PosterArt.normalize_style(str(entry.get("style", ""))),
		"name": str(entry.get("name", "Pilot")),
		"x": x,
		"y": WATER,
		"vx": 0.0,
		"aim": 0.72,
		"facing": 1.0 if team == 0 else -1.0,
		"alive": true,
		"damage": 0,
		"score": 0,
		"ammo": Room.ammo_limit,
		"cooldown": 0.0,
		"respawn": 0.0,
		"invuln": 0.6,
		"latch": false,
		"firing": false,
		"move": 0.0,
		"aim_input": 0.0,
		"patrol": 1.0 if team == 0 else -1.0,
	}

func _obstacles() -> void:
	var count := Room.obstacle_count
	if count != 1 and count != 3 and count != 5:
		return
	for i in count:
		var dir := 36.0 if i % 2 == 0 else -36.0
		fish.append({"pos": Vector2(240.0 + float(i) * 70.0, WATER + 22.0), "dir": dir, "phase": float(i) * 1.7, "pitch": 0.0})
		fish.append({"pos": Vector2(1040.0 - float(i) * 70.0, WATER + 22.0), "dir": -dir, "phase": float(i) * 1.7 + 2.4, "pitch": 0.0})

func _read(delta: float) -> void:
	for craft in planes:
		var slot := int(craft["slot"])
		if not _drives(slot):
			continue
		var stick: Dictionary = _bot(craft) if _is_bot(slot) else _hud.stick(delta)
		craft["move"] = float(stick["turn"])
		craft["aim_input"] = float(stick.get("aim", 0.0))
		craft["firing"] = bool(stick["firing"])
		if bool(stick["tap"]):
			craft["latch"] = true
			if Room.is_online() and multiplayer != null and not multiplayer.is_server():
				ship_tap.rpc_id(1)
		if Room.is_online() and multiplayer != null and not multiplayer.is_server():
			ship_stick.rpc_id(1, float(craft["move"]), float(craft["aim_input"]), bool(craft["firing"]))

func _drives(slot: int) -> bool:
	if not Room.is_online():
		return true
	if _authority():
		return _is_bot(slot) or slot == Room.local_slot()
	return slot == Room.local_slot()

func _is_bot(slot: int) -> bool:
	var craft := _by_slot(slot)
	if craft.is_empty():
		return false
	if str(craft.get("kind", "")) == "bot" or Flow.bot != "":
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

func _gap_to_span(x: float, dir: float, left: float, right: float) -> float:
	x = fposmod(x, WORLD.x)
	if x > left and x < right:
		return 0.0
	if dir > 0.0:
		if x <= left:
			return left - x
		return WORLD.x - x + left
	if x >= right:
		return x - right
	return x + WORLD.x - right

func _bot(craft: Dictionary) -> Dictionary:
	var x := float(craft["x"])
	var dir := float(craft["patrol"])
	var speed := absf(float(craft["vx"]))
	var look := maxf(160.0, speed * speed / ACCEL + 180.0)
	var island_left := ISLAND.position.x - 48.0
	var island_right := ISLAND.end.x + 48.0
	var gap := _gap_to_span(x, dir, island_left, island_right)
	var away := _gap_to_span(x, -dir, island_left, island_right)
	if gap < look and away > gap:
		dir = -dir
	for other in planes:
		if int(other["slot"]) == int(craft["slot"]) or not bool(other["alive"]):
			continue
		var dx := _wrap_dx(float(other["x"]), x)
		if absf(dx) < 110.0:
			dir = -1.0 if dx >= 0.0 else 1.0
		elif dir > 0.0 and dx > 0.0 and dx < look:
			dir = -1.0
		elif dir < 0.0 and dx < 0.0 and -dx < look:
			dir = 1.0
	for swimmer in fish:
		var fish_pos: Vector2 = swimmer["pos"]
		if fish_pos.y > WATER + 30.0:
			continue
		var fx := _wrap_dx(fish_pos.x, x)
		if dir > 0.0 and fx > 0.0 and fx < 80.0:
			dir = -1.0
		elif dir < 0.0 and fx < 0.0 and -fx < 80.0:
			dir = 1.0
	craft["patrol"] = dir
	var fire := sin(age * 0.55 + float(craft["slot"])) > 0.35
	return {"turn": dir, "aim": 0.0, "firing": fire, "tap": fire}

func _sail(craft: Dictionary, delta: float) -> void:
	var damage := int(craft["damage"])
	var vx := float(craft["vx"])
	if damage >= 4:
		vx = move_toward(vx, 0.0, 220.0 * delta)
	else:
		var cap := MAX_VX * (0.5 if damage >= 3 else 1.0)
		vx = move_toward(vx, float(craft["move"]) * cap, ACCEL * (0.45 if damage >= 3 else 1.0) * delta)
	var x := fposmod(float(craft["x"]) + vx * delta, WORLD.x)
	var left := ISLAND.position.x - 30.0
	var right := ISLAND.end.x + 30.0
	if x > left and x < right:
		craft["x"] = x
		craft["vx"] = 0.0
		craft["y"] = wave_y(x)
		craft["heel"] = wave_heel(x)
		if _authority():
			_destroy(craft, -1)
		else:
			craft["alive"] = false
		return
	if absf(vx) > 12.0:
		craft["facing"] = 1.0 if vx > 0.0 else -1.0
	craft["x"] = x
	craft["vx"] = vx
	craft["y"] = wave_y(x)
	craft["heel"] = wave_heel(x)
	craft["aim"] = clampf(float(craft["aim"]) + (-float(craft["aim_input"])) * 0.85 * delta, 0.25, 1.2)
	if float(craft["invuln"]) > 0.0:
		craft["invuln"] = maxf(0.0, float(craft["invuln"]) - delta)
	if not _authority():
		return
	for berg in icebergs:
		if Vector2(x, float(craft["y"])).distance_to(berg["pos"]) < 34.0:
			_destroy(craft, -1)
			return
	for swimmer in fish:
		if Vector2(x, float(craft["y"])).distance_to(swimmer["pos"]) < 26.0:
			craft["vx"] = float(craft["vx"]) * 0.62

func _gun(craft: Dictionary, delta: float) -> void:
	craft["cooldown"] = maxf(0.0, float(craft["cooldown"]) - delta)
	if not bool(craft["alive"]) or float(craft["cooldown"]) > 0.0:
		return
	var ammo := int(craft.get("ammo", -1))
	if ammo == 0:
		craft["latch"] = false
		return
	if not bool(craft["latch"]) and not bool(craft["firing"]):
		return
	craft["latch"] = false
	craft["cooldown"] = BiplaneTuning.FIRE_COOLDOWN * 3.0
	if not _authority():
		Sfx.shot()
		return
	if ammo > 0:
		craft["ammo"] = ammo - 1
	var aim := float(craft["aim"])
	var face := float(craft["facing"])
	var heel := float(craft.get("heel", wave_heel(float(craft["x"]))))
	var local := Vector2(cos(aim) * face, -sin(aim))
	var dir := local.rotated(heel).normalized()
	var muzzle := Vector2(30.0 * face, -12.0) + local * 22.0
	var origin := Vector2(float(craft["x"]), float(craft["y"])) + muzzle.rotated(heel)
	shells.append({
		"id": _ids,
		"pos": origin,
		"vel": dir * SHELL_SPEED,
		"life": 4.4,
		"owner": int(craft["slot"]),
		"color": str(craft["role"]),
	})
	_ids += 1
	Sfx.shot()

func _shells(delta: float) -> void:
	var kept: Array[Dictionary] = []
	for shell in shells:
		var vel: Vector2 = shell["vel"]
		vel.y += GRAVITY * delta
		var prev: Vector2 = shell["pos"]
		var pos: Vector2 = prev + vel * delta
		shell["vel"] = vel
		shell["pos"] = pos
		shell["life"] = float(shell["life"]) - delta
		if float(shell["life"]) <= 0.0 or pos.y > WORLD.y or pos.x < -20.0 or pos.x > WORLD.x + 20.0:
			continue
		if _hits_island(prev, pos):
			continue
		if _authority() and _shell_hit(shell, pos):
			continue
		kept.append(shell)
	shells = kept

func _hits_island(prev: Vector2, pos: Vector2) -> bool:
	for step in 5:
		var point := prev.lerp(pos, float(step) / 4.0)
		if PosterArt.island_blocks(point, ISLAND):
			return true
	return false

func _shell_hit(shell: Dictionary, pos: Vector2) -> bool:
	var owner := int(shell["owner"])
	var killer := _by_slot(owner)
	for craft in planes:
		if int(craft["slot"]) == owner or not bool(craft["alive"]) or float(craft["invuln"]) > 0.0:
			continue
		if not killer.is_empty() and int(craft["team"]) == int(killer["team"]) and not Room.friendly_fire:
			continue
		if pos.distance_to(Vector2(float(craft["x"]), float(craft["y"]))) > 30.0:
			continue
		_hurt(craft, owner)
		return true
	return false

func _fish(delta: float) -> void:
	for swimmer in fish:
		var pos: Vector2 = swimmer["pos"]
		var prev_x := pos.x
		var prev_y := pos.y
		pos.x += float(swimmer["dir"]) * delta
		pos.x = fposmod(pos.x, WORLD.x)
		var phase := float(swimmer.get("phase", 0.0))
		var cycle := fmod(age * 0.42 + phase, 5.2)
		var base := WATER + 22.0
		if cycle < 1.25:
			var arc := sin(cycle / 1.25 * PI)
			pos.y = base - arc * 88.0
		else:
			pos.y = base + sin(age * 1.6 + phase) * 6.0
		if PosterArt.island_blocks(pos, ISLAND):
			swimmer["dir"] = -float(swimmer["dir"])
			pos.x = fposmod(prev_x + float(swimmer["dir"]) * delta, WORLD.x)
			pos.y = base
		var face := 1.0 if float(swimmer["dir"]) >= 0.0 else -1.0
		var vy := (pos.y - prev_y) / maxf(delta, 0.001)
		swimmer["pitch"] = clampf(vy / 140.0, -0.7, 0.7) * face
		swimmer["pos"] = pos

func _rams() -> void:
	for i in planes.size():
		for j in range(i + 1, planes.size()):
			var a: Dictionary = planes[i]
			var b: Dictionary = planes[j]
			if not bool(a["alive"]) or not bool(b["alive"]):
				continue
			var gap := Vector2(float(a["x"]), float(a["y"])).distance_to(Vector2(float(b["x"]), float(b["y"])))
			if gap < 46.0:
				_destroy(a, -1)
				_destroy(b, -1)

func _hurt(craft: Dictionary, owner: int) -> void:
	var damage := int(craft["damage"]) + 1
	craft["damage"] = damage
	craft["invuln"] = 0.25
	if damage >= HITS:
		_destroy(craft, owner)
		return
	Sfx.hit()

func _destroy(craft: Dictionary, owner: int) -> void:
	if not bool(craft["alive"]):
		return
	craft["alive"] = false
	craft["damage"] = 0
	craft["vx"] = 0.0
	craft["respawn"] = 1.5
	_point(craft, owner)
	Sfx.hit()
	Sfx.score()

func _respawn(craft: Dictionary, delta: float) -> void:
	craft["respawn"] = float(craft["respawn"]) - delta
	if float(craft["respawn"]) > 0.0:
		return
	_place(craft)

func _place(craft: Dictionary) -> void:
	var fresh := _craft({
		"slot": craft["slot"],
		"team": craft["team"],
		"kind": craft["kind"],
		"color": craft["role"],
		"style": str(craft.get("style", "")),
		"name": craft["name"],
	})
	var score := int(craft["score"])
	craft["x"] = fresh["x"]
	craft["y"] = fresh["y"]
	craft["vx"] = 0.0
	craft["aim"] = fresh["aim"]
	craft["facing"] = fresh["facing"]
	craft["alive"] = true
	craft["damage"] = 0
	craft["score"] = score
	craft["ammo"] = Room.ammo_limit
	craft["cooldown"] = 0.0
	craft["invuln"] = 1.1
	craft["respawn"] = 0.0
	craft["patrol"] = fresh["patrol"]

func _refill_if_spent() -> void:
	if Room.ammo_limit < 0:
		return
	var living := 0
	for craft in planes:
		if not bool(craft["alive"]):
			continue
		living += 1
		if int(craft.get("ammo", -1)) != 0:
			return
	if living < 1:
		return
	for craft in planes:
		if bool(craft["alive"]):
			_place(craft)

func _point(victim: Dictionary, owner: int) -> void:
	if owner >= 0:
		var killer := _by_slot(owner)
		if not killer.is_empty() and int(killer["team"]) != int(victim["team"]):
			killer["score"] = int(killer["score"]) + 1
			return
	var team := 1 - int(victim["team"])
	for craft in planes:
		if int(craft["team"]) == team:
			craft["score"] = int(craft["score"]) + 1
			return

func _check_win() -> void:
	if _finish_in >= 0.0:
		return
	var left := _score(0)
	var right := _score(1)
	if _timed:
		if _match_time >= float(Room.win_seconds):
			_end()
		return
	if left >= _win_target or right >= _win_target:
		_end()

func _end() -> void:
	_frozen = true
	_finish_in = 0.55

func _score(team: int) -> int:
	var total := 0
	for craft in planes:
		if int(craft["team"]) == team:
			total += int(craft["score"])
	return total

func _summary() -> Dictionary:
	var left := _score(0)
	var right := _score(1)
	var winner := "Draw"
	if left > right:
		winner = _names(0)
	elif right > left:
		winner = _names(1)
	return {"winner_name": winner, "winner_slot": 0 if left >= right else 1, "left_name": _names(0), "right_name": _names(1), "left_score": left, "right_score": right}

func _names(team: int) -> String:
	var text := ""
	for craft in planes:
		if int(craft["team"]) != team:
			continue
		if text != "":
			text += ", "
		text += str(craft["name"])
	return text if text != "" else ("Team B" if team == 1 else "Team A")

func _clock() -> String:
	if not _timed:
		return ""
	var left := maxi(0, int(ceil(float(Room.win_seconds) - _match_time)))
	return "%d:%02d" % [int(left / 60.0), left % 60]

func _rounds() -> String:
	var craft := _by_slot(Room.local_slot() if Room.is_online() else 0)
	if craft.is_empty():
		return ""
	var ammo := int(craft.get("ammo", -1))
	if ammo < 0:
		return ""
	return "Rounds %d" % ammo

func _by_slot(slot: int) -> Dictionary:
	for craft in planes:
		if int(craft["slot"]) == slot:
			return craft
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
	_seq += 1
	var data := PackedFloat32Array()
	data.append(float(planes.size()))
	for craft in planes:
		data.append(float(craft["x"]))
		data.append(float(craft["y"]))
		data.append(float(craft["vx"]))
		data.append(float(craft["aim"]))
		data.append(float(craft["facing"]))
		data.append(1.0 if bool(craft["alive"]) else 0.0)
		data.append(float(int(craft["damage"])))
		data.append(float(int(craft["score"])))
		data.append(float(int(craft["ammo"])))
	data.append(float(shells.size()))
	for shell in shells:
		var pos: Vector2 = shell["pos"]
		var vel: Vector2 = shell["vel"]
		data.append(pos.x)
		data.append(pos.y)
		data.append(vel.x)
		data.append(vel.y)
		data.append(float(int(shell["owner"])))
	for peer_id in multiplayer.get_peers():
		ship_snapshot.rpc_id(peer_id, data)

func _apply(data: PackedFloat32Array) -> void:
	if data.size() < 2:
		return
	var count := int(data[0])
	if count != planes.size():
		return
	var index := 1
	if data.size() < 1 + count * 9 + 1:
		return
	var local := Room.local_slot()
	for craft in planes:
		var slot := int(craft["slot"])
		var x := data[index]
		var alive := data[index + 5] > 0.5
		if slot != local or not bool(craft["alive"]) or not alive:
			craft["x"] = x
			craft["y"] = data[index + 1]
			craft["vx"] = data[index + 2]
		craft["aim"] = data[index + 3]
		craft["facing"] = data[index + 4]
		craft["alive"] = alive
		craft["damage"] = int(data[index + 6])
		craft["score"] = int(data[index + 7])
		craft["ammo"] = int(data[index + 8])
		index += 9
	var shell_count := int(data[index])
	index += 1
	var next: Array[Dictionary] = []
	for _n in shell_count:
		if index + 5 > data.size():
			break
		var pos := Vector2(data[index], data[index + 1])
		next.append({
			"pos": pos,
			"vel": Vector2(data[index + 2], data[index + 3]),
			"owner": int(data[index + 4]),
			"life": 3.4,
			"color": "vermilion",
		})
		index += 5
	shells = next

func _sender_slot() -> int:
	if multiplayer == null:
		return -1
	for player in Room.players:
		if int(player.get("id", -1)) == multiplayer.get_remote_sender_id():
			return int(player.get("slot", -1))
	return -1

@rpc("authority", "unreliable")
func ship_snapshot(data: PackedFloat32Array) -> void:
	if not _authority():
		_apply(data)

@rpc("any_peer", "unreliable")
func ship_stick(move: float, aim: float, firing: bool) -> void:
	if not _authority():
		return
	var craft := _by_slot(_sender_slot())
	if craft.is_empty():
		return
	craft["move"] = clampf(move, -1.0, 1.0)
	craft["aim_input"] = clampf(aim, -1.0, 1.0)
	craft["firing"] = firing

@rpc("any_peer", "reliable")
func ship_tap() -> void:
	if not _authority():
		return
	var craft := _by_slot(_sender_slot())
	if not craft.is_empty():
		craft["latch"] = true
