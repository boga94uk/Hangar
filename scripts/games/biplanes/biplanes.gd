extends Node

var age := 0.0
var planes: Array[Dictionary] = []
var bullets: Array[Dictionary] = []
var smokes: Array[Dictionary] = []
var trails: Array[PackedVector2Array] = []
var win_score := BiplaneTuning.WIN_SCORE

var _world: Node2D
var _hud: Control
var _frozen := false
var _finish_in := -1.0
var _finished := false
var _seq := 0
var _bullet_ids := 1
var _trail_wait := 0.0
var _remote_shots := -1

func score_pair() -> Vector2i:
	if planes.size() < 2:
		return Vector2i.ZERO
	return Vector2i(int(planes[0]["score"]), int(planes[1]["score"]))

func _ready() -> void:
	if Flow.capture_frames:
		win_score = 99
	_world = Node2D.new()
	_world.name = "World"
	_world.set_script(load("res://scripts/games/biplanes/world_view.gd"))
	_world.sim = self
	add_child(_world)
	_hud = Control.new()
	_hud.set_script(load("res://scripts/games/biplanes/hud.gd"))
	_hud.name = "Hud"
	add_child(_hud)
	for slot in 2:
		planes.append(_make_plane(slot))
		trails.append(PackedVector2Array())
	Sfx.engine(true)
	Room.disrupted.connect(_on_disrupted)
	Flow.log_line("DUEL_READY played=%d scores=%d-%d" % [Room.matches_played, 0, 0])

func _exit_tree() -> void:
	Sfx.engine(false)

func _process(delta: float) -> void:
	age += delta
	_layout()
	_animate_smoke(delta)
	_trails(delta)
	_render_lerp(delta)
	if _hud:
		_hud.planes = planes
		_hud.hint = "Tap fires. Drag one axis, then let go." if Flow.phone_ui else "A D turn    W S power    Space fires"
		_hud.phone = Flow.phone_ui
		_engine_note()
	if _finish_in >= 0.0 and not _finished:
		_finish_in -= delta
		if _finish_in <= 0.0:
			_finished = true
			Room.publish_result(_summary())

func _physics_process(delta: float) -> void:
	if planes.size() < 2 or _hud == null:
		return
	_read_inputs(delta)
	if _frozen:
		return
	if _authority():
		for plane in planes:
			if bool(plane["alive"]):
				_integrate(plane, delta)
			else:
				_tick_respawn(plane, delta)
			_tick_weapon(plane, delta)
		_move_bullets(delta)
		_hits()
		_check_win()
		_send_snapshot()
	else:
		var slot := Room.local_slot()
		if slot >= 0 and slot < planes.size():
			var plane: Dictionary = planes[slot]
			if bool(plane["alive"]):
				_integrate(plane, delta)
			_tick_weapon(plane, delta)
		_move_bullets(delta)

func _read_inputs(delta: float) -> void:
	if _frozen:
		return
	for slot in _local_slots():
		var stick := _stick_for(slot, delta)
		var plane: Dictionary = planes[slot]
		plane["turn"] = float(stick["turn"])
		plane["firing"] = bool(stick["firing"])
		plane["throttle"] = float(stick["throttle"])
		if bool(stick["tap"]):
			plane["latch"] = true
			if Room.is_online() and multiplayer != null and not multiplayer.is_server():
				net_tap.rpc_id(1)
		if Room.is_online() and multiplayer != null and not multiplayer.is_server():
			net_stick.rpc_id(1, float(plane["turn"]), bool(plane["firing"]), float(plane["throttle"]))

func _stick_for(slot: int, delta: float) -> Dictionary:
	if Flow.bot != "":
		return _bot_stick(slot)
	if Flow.versus_bot and slot == 1:
		return _bot_stick(slot)
	return _hud.stick(delta)

func _local_slots() -> Array[int]:
	if not Room.is_online():
		if Flow.bot != "" or Flow.versus_bot:
			return [0, 1]
		return [0]
	return [Room.local_slot()]

func _bot_stick(slot: int) -> Dictionary:
	var me: Dictionary = planes[slot]
	if bool(me.get("grounded", false)):
		var rolling := float(me.get("speed", 0.0))
		if rolling >= BiplaneTuning.TAKEOFF_SPEED * 0.72:
			var facing_right := absf(wrapf(float(me["rot"]), -PI, PI)) <= PI * 0.5
			var lift := -1.0 if facing_right else 1.0
			return {"turn": lift, "firing": false, "tap": false, "throttle": 1.0}
		return {"turn": 0.0, "firing": false, "tap": false, "throttle": 1.0}
	var other: Dictionary = planes[1 - slot]
	var dist_now: float = _wrap_delta(other["pos"], me["pos"]).length()
	var lead: float = dist_now / BiplaneTuning.BULLET_SPEED
	var other_speed := float(other.get("speed", BiplaneTuning.SPEED))
	var future: Vector2 = other["pos"] + Vector2.from_angle(float(other["rot"])) * other_speed * lead
	var aim: Vector2 = _wrap_delta(future, me["pos"])
	var diff: float = wrapf(aim.angle() - float(me["rot"]), -PI, PI)
	var turn: float = clampf(diff / 0.25, -1.0, 1.0)
	var firing: bool = bool(other["alive"]) and absf(diff) < 0.26 and dist_now < 680.0
	if Flow.bot == "show":
		var lane := 215.0 if slot == 0 else 355.0
		var altitude: float = (me["pos"] as Vector2).y
		var pitch := clampf((lane - altitude) / 120.0, -0.2, 0.2)
		if sin(age * 0.85) > 0.78:
			pitch += 0.42 if slot == 0 else -0.42
		var heading := pitch if slot == 0 else PI - pitch
		turn = clampf(wrapf(heading - float(me["rot"]), -PI, PI) / 0.28, -1.0, 1.0)
		firing = sin(age * 3.2 + float(slot) * 1.4) > 0.62
	elif Flow.bot == "play" and slot == 1:
		turn = sin(age * 0.55) * 0.45
		firing = bool(other["alive"]) and absf(diff) < 0.7 and dist_now < 760.0
	var tap: bool = firing and not bool(me["firing"])
	return {"turn": turn, "firing": firing, "tap": tap, "throttle": 1.0}

func _wrap_delta(target: Vector2, from: Vector2) -> Vector2:
	var dx := target.x - from.x
	var half := BiplaneTuning.WORLD.x * 0.5
	if dx > half:
		dx -= BiplaneTuning.WORLD.x
	elif dx < -half:
		dx += BiplaneTuning.WORLD.x
	return Vector2(dx, target.y - from.y)

func _make_plane(slot: int) -> Dictionary:
	var spawn := BiplaneTuning.spawn_for(slot)
	var pos: Vector2 = spawn["pos"]
	var rot: float = float(spawn["rot"])
	return {
		"slot": slot,
		"role": "teal" if slot == 1 else "vermilion",
		"name": _pilot_name(slot),
		"pos": pos,
		"prev": pos,
		"rot": rot,
		"render_pos": pos,
		"render_rot": rot,
		"alive": true,
		"respawn": 0.0,
		"invuln": 0.35,
		"cooldown": 0.0,
		"flash": 0.0,
		"score": 0,
		"damage": 0,
		"speed": 0.0,
		"throttle": BiplaneTuning.THROTTLE_START,
		"grounded": true,
		"flying": false,
		"fx": 0.0,
		"turn": 0.0,
		"firing": false,
		"latch": false,
	}

func _pilot_name(slot: int) -> String:
	if Flow.versus_bot and not Room.is_online():
		if slot == 0:
			return Room.display_name
		return "Rival"
	for player in Room.players:
		if int(player.get("slot", -1)) == slot:
			return str(player["name"])
	if slot == 0:
		return "Ada"
	return "Ben"

func _integrate(plane: Dictionary, delta: float) -> void:
	var grounded := bool(plane.get("grounded", false))
	var flying := bool(plane.get("flying", false))
	var rot := wrapf(float(plane["rot"]) + float(plane["turn"]) * BiplaneTuning.TURN_RATE * delta, -PI, PI)
	if grounded:
		rot = _clamp_ground_rot(rot)
	plane["rot"] = rot
	var forward := Vector2.from_angle(rot)
	var throttle := clampf(float(plane.get("throttle", BiplaneTuning.THROTTLE_START)), 0.0, 1.0)
	var speed := float(plane.get("speed", 0.0))
	var target := BiplaneTuning.MAX_SPEED * throttle
	speed = move_toward(speed, target, BiplaneTuning.THRUST * delta)
	var pos: Vector2 = plane["pos"]
	var hit_ceiling := not grounded and forward.y < 0.0 and pos.y + forward.y * speed * delta < BiplaneTuning.SKY_TOP
	if not grounded and not hit_ceiling:
		speed += forward.y * BiplaneTuning.DIVE_ACCEL * delta
		speed = clampf(speed, 0.0, BiplaneTuning.MAX_SPEED)
	plane["speed"] = speed
	plane["prev"] = pos
	var runway := BiplaneTuning.runway_y()
	if grounded:
		pos.x += forward.x * speed * delta
		pos.y = runway
		if speed >= BiplaneTuning.TAKEOFF_SPEED and forward.y < -0.16:
			grounded = false
	else:
		var step := forward * speed * delta
		if speed < BiplaneTuning.STALL_SPEED:
			var weakness := (BiplaneTuning.STALL_SPEED - speed) / BiplaneTuning.STALL_SPEED
			step.y += BiplaneTuning.SINK_RATE * weakness * delta
		pos += step
		if pos.y < BiplaneTuning.SKY_TOP:
			pos.y = BiplaneTuning.SKY_TOP
		# Clearance ends the takeoff. Until then the runway can still catch the wheels.
		if not flying and pos.y <= runway - BiplaneTuning.CLEARANCE:
			flying = true
		if not flying and pos.y >= runway:
			pos.y = runway
			grounded = true
			speed = minf(speed, target)
			plane["speed"] = speed
		elif flying and (_hits_ground(pos, rot) or _hits_hangar(pos, rot)):
			pos = _seal_wrap(plane, pos)
			plane["pos"] = pos
			plane["grounded"] = false
			plane["flying"] = true
			plane["speed"] = 0.0
			if _authority():
				_crash(plane)
			return
	pos = _seal_wrap(plane, pos)
	plane["grounded"] = grounded
	plane["flying"] = flying
	plane["pos"] = pos
	if float(plane["invuln"]) > 0.0:
		plane["invuln"] = maxf(0.0, float(plane["invuln"]) - delta)

func _seal_wrap(plane: Dictionary, pos: Vector2) -> Vector2:
	if pos.x < 0.0 or pos.x >= BiplaneTuning.WORLD.x:
		pos.x = fposmod(pos.x, BiplaneTuning.WORLD.x)
		trails[int(plane["slot"])] = PackedVector2Array()
	return pos

func _hits_ground(pos: Vector2, rot: float) -> bool:
	var limit := BiplaneTuning.SKY_BOTTOM - 2.0
	for point in _hull_points(pos, rot):
		if point.y >= limit:
			return true
	return false

func _hits_hangar(pos: Vector2, rot: float) -> bool:
	for point in _hull_points(pos, rot):
		if _in_hangar(point):
			return true
	return false

func _hull_points(pos: Vector2, rot: float) -> Array[Vector2]:
	var forward := Vector2.from_angle(rot)
	var down := Vector2.from_angle(rot + PI * 0.5)
	var points: Array[Vector2] = []
	points.append(pos)
	points.append(pos + forward * BiplaneTuning.HULL_NOSE)
	points.append(pos - forward * BiplaneTuning.HULL_TAIL)
	points.append(pos + down * BiplaneTuning.GEAR_DROP)
	points.append(pos - down * BiplaneTuning.WING_UP)
	points.append(pos + down * BiplaneTuning.WING_DOWN)
	return points

func _in_hangar(point: Vector2) -> bool:
	var wall := BiplaneTuning.hangar_rect()
	if wall.has_point(point):
		return true
	var left := wall.position + Vector2(-wall.size.x * 0.08, 0)
	var peak := wall.position + Vector2(wall.size.x * 0.5, -wall.size.y * 0.42)
	var right := wall.position + Vector2(wall.size.x * 1.08, 0)
	return _in_triangle(point, left, peak, right)

func _in_triangle(point: Vector2, a: Vector2, b: Vector2, c: Vector2) -> bool:
	var v0 := c - a
	var v1 := b - a
	var v2 := point - a
	var dot00 := v0.dot(v0)
	var dot01 := v0.dot(v1)
	var dot02 := v0.dot(v2)
	var dot11 := v1.dot(v1)
	var dot12 := v1.dot(v2)
	var denom := dot00 * dot11 - dot01 * dot01
	if absf(denom) < 0.001:
		return false
	var inv := 1.0 / denom
	var u := (dot11 * dot02 - dot01 * dot12) * inv
	var v := (dot00 * dot12 - dot01 * dot02) * inv
	return u >= 0.0 and v >= 0.0 and u + v <= 1.0

func _clamp_ground_rot(rot: float) -> float:
	var heading := wrapf(rot, -PI, PI)
	var facing_right := absf(heading) <= PI * 0.5
	var level := 0.0 if facing_right else PI
	var signed := wrapf(heading - level, -PI, PI)
	if facing_right:
		signed = clampf(signed, -0.52, 0.05)
	else:
		signed = clampf(signed, -0.05, 0.52)
	return wrapf(level + signed, -PI, PI)

func _tick_respawn(plane: Dictionary, delta: float) -> void:
	plane["respawn"] = float(plane["respawn"]) - delta
	if float(plane["respawn"]) > 0.0:
		return
	var spawn := BiplaneTuning.spawn_for(int(plane["slot"]))
	var pos: Vector2 = spawn["pos"]
	plane["pos"] = pos
	plane["prev"] = pos
	plane["render_pos"] = pos
	plane["rot"] = float(spawn["rot"])
	plane["render_rot"] = float(spawn["rot"])
	plane["alive"] = true
	plane["damage"] = 0
	plane["speed"] = 0.0
	plane["grounded"] = true
	plane["flying"] = false
	plane["invuln"] = BiplaneTuning.INVULN_SEC
	plane["cooldown"] = 0.15
	plane["respawn"] = 0.0

func _tick_weapon(plane: Dictionary, delta: float) -> void:
	if float(plane["cooldown"]) > 0.0:
		plane["cooldown"] = maxf(0.0, float(plane["cooldown"]) - delta)
	if float(plane["flash"]) > 0.0:
		plane["flash"] = maxf(0.0, float(plane["flash"]) - delta)
	if not bool(plane["alive"]) or float(plane["cooldown"]) > 0.0:
		return
	if bool(plane.get("grounded", false)):
		plane["latch"] = false
		return
	if not bool(plane["latch"]) and not bool(plane["firing"]):
		return
	plane["latch"] = false
	plane["cooldown"] = BiplaneTuning.FIRE_COOLDOWN
	plane["flash"] = 0.08
	if _authority():
		_spawn_bullet(plane)
	Sfx.shot()

func _spawn_bullet(plane: Dictionary) -> void:
	var direction := Vector2.from_angle(float(plane["rot"]))
	var origin: Vector2 = plane["pos"] + direction * (BiplaneTuning.HULL_NOSE + 12.0)
	if not _inside_field(origin):
		return
	bullets.append({
		"id": _bullet_ids,
		"pos": origin,
		"prev": origin,
		"render_pos": origin,
		"vel": direction * BiplaneTuning.BULLET_SPEED,
		"life": BiplaneTuning.BULLET_LIFE,
		"owner": int(plane["slot"]),
	})
	_bullet_ids += 1

func _move_bullets(delta: float) -> void:
	var authoritative := _authority()
	var kept: Array[Dictionary] = []
	for bullet in bullets:
		var pos: Vector2 = bullet["pos"]
		bullet["prev"] = pos
		pos += (bullet["vel"] as Vector2) * delta
		if authoritative:
			bullet["life"] = float(bullet["life"]) - delta
			if float(bullet["life"]) <= 0.0 or not _inside_field(pos):
				continue
		elif not _inside_field(pos):
			continue
		bullet["pos"] = pos
		bullet["render_pos"] = pos
		kept.append(bullet)
	bullets = kept

func _inside_field(pos: Vector2) -> bool:
	return pos.x >= 0.0 and pos.x <= BiplaneTuning.WORLD.x and pos.y >= 0.0 and pos.y <= BiplaneTuning.WORLD.y

func _hits() -> void:
	var spent: Array[int] = []
	for i in bullets.size():
		var bullet: Dictionary = bullets[i]
		var owner := int(bullet["owner"])
		var start: Vector2 = bullet["prev"]
		var finish: Vector2 = bullet["pos"]
		for plane in planes:
			if int(plane["slot"]) == owner or not bool(plane["alive"]) or bool(plane.get("grounded", false)) or float(plane["invuln"]) > 0.0:
				continue
			if _strikes(start, finish, plane):
				_hurt(plane, owner)
				spent.append(i)
				break
	spent.reverse()
	for index in spent:
		bullets.remove_at(index)

func _strikes(a0: Vector2, a1: Vector2, plane: Dictionary) -> bool:
	var pos: Vector2 = plane["pos"]
	var rot := float(plane["rot"])
	var forward := Vector2.from_angle(rot)
	var down := Vector2.from_angle(rot + PI * 0.5)
	var nose := pos + forward * BiplaneTuning.HULL_NOSE
	var tail := pos - forward * BiplaneTuning.HULL_TAIL
	var body := BiplaneTuning.HULL_RADIUS + BiplaneTuning.BULLET_RADIUS
	if _segment_hits(a0, a1, tail, nose, body):
		return true
	var mid := pos + forward * BiplaneTuning.WING_FORWARD
	return _segment_hits(
		a0,
		a1,
		mid - down * BiplaneTuning.WING_UP,
		mid + down * BiplaneTuning.WING_DOWN,
		BiplaneTuning.WING_RADIUS + BiplaneTuning.BULLET_RADIUS
	)

func _segment_hits(a0: Vector2, a1: Vector2, b0: Vector2, b1: Vector2, radius: float) -> bool:
	if _point_segment(a0, b0, b1) <= radius or _point_segment(a1, b0, b1) <= radius:
		return true
	if _point_segment(b0, a0, a1) <= radius or _point_segment(b1, a0, a1) <= radius:
		return true
	for step in 3:
		var point := a0.lerp(a1, float(step + 1) / 4.0)
		if _point_segment(point, b0, b1) <= radius:
			return true
	return false

func _point_segment(point: Vector2, a: Vector2, b: Vector2) -> float:
	var span := b - a
	var denom := span.length_squared()
	var t := 0.0
	if denom > 0.001:
		t = clampf((point - a).dot(span) / denom, 0.0, 1.0)
	return point.distance_to(a + span * t)

func _hurt(victim: Dictionary, owner: int) -> void:
	var damage := int(victim.get("damage", 0)) + 1
	victim["damage"] = damage
	victim["invuln"] = BiplaneTuning.HIT_INVULN
	if damage >= BiplaneTuning.HITS_TO_KILL:
		_kill(victim, owner)
		return
	_puff(victim["pos"], "smoke" if damage == 1 else "fire")
	Sfx.hit()
	Flow.log_line("HIT %s damage=%d" % [str(victim["name"]), damage])

func _crash(plane: Dictionary) -> void:
	if not bool(plane["alive"]):
		return
	var other := 1 - int(plane["slot"])
	_kill(plane, other)
	Flow.log_line("CRASH %s" % str(plane["name"]))

func _kill(victim: Dictionary, owner: int) -> void:
	victim["alive"] = false
	victim["damage"] = 0
	victim["respawn"] = BiplaneTuning.RESPAWN_SEC
	victim["firing"] = false
	victim["latch"] = false
	victim["speed"] = 0.0
	var scorer: Dictionary = planes[owner]
	scorer["score"] = int(scorer["score"]) + 1
	_bang(victim["pos"])
	trails[int(victim["slot"])] = PackedVector2Array()
	Sfx.hit()
	Sfx.score()
	Flow.log_line("SCORE %s %d-%d" % [
		str(scorer["name"]),
		int(planes[0]["score"]),
		int(planes[1]["score"]),
	])

func _check_win() -> void:
	if _finish_in >= 0.0:
		return
	for plane in planes:
		if int(plane["score"]) >= win_score:
			_frozen = true
			_finish_in = 0.55
			Flow.log_line("WIN %s" % str(plane["name"]))
			return

func _summary() -> Dictionary:
	var winner: Dictionary = planes[0]
	if int(planes[1]["score"]) > int(planes[0]["score"]):
		winner = planes[1]
	return {
		"winner_name": str(winner["name"]),
		"winner_slot": int(winner["slot"]),
		"left_name": str(planes[0]["name"]),
		"right_name": str(planes[1]["name"]),
		"left_score": int(planes[0]["score"]),
		"right_score": int(planes[1]["score"]),
	}

func _puff(at: Vector2, kind: String = "smoke") -> void:
	var count := 4 if kind == "smoke" else 6
	for _i in count:
		var span := randf_range(0.45, 0.8)
		smokes.append({
			"pos": at + Vector2(randf_range(-6, 6), randf_range(-5, 5)),
			"vel": Vector2(randf_range(-22, 22), randf_range(-16, 8)),
			"life": span,
			"span": span,
			"radius": randf_range(5, 9),
			"kind": kind,
		})

func _bang(at: Vector2) -> void:
	_puff(at, "fire")
	_puff(at, "smoke")
	var span := 0.55
	smokes.append({
		"pos": at,
		"vel": Vector2.ZERO,
		"life": span,
		"span": span,
		"radius": 22.0,
		"kind": "bang",
	})

func _animate_smoke(delta: float) -> void:
	var kept: Array[Dictionary] = []
	for puff in smokes:
		puff["life"] = float(puff["life"]) - delta
		puff["pos"] = (puff["pos"] as Vector2) + (puff["vel"] as Vector2) * delta
		puff["radius"] = float(puff["radius"]) + 8.0 * delta
		if float(puff["life"]) > 0.0:
			kept.append(puff)
	smokes = kept

func _trails(delta: float) -> void:
	_trail_wait -= delta
	if _trail_wait > 0.0:
		return
	_trail_wait = 0.05
	for plane in planes:
		if not bool(plane["alive"]):
			continue
		var slot := int(plane["slot"])
		var trail := trails[slot]
		var point: Vector2 = plane["render_pos"]
		if trail.size() > 0 and (trail[trail.size() - 1] as Vector2).distance_to(point) > 72.0:
			trail = PackedVector2Array()
		trail.append(point)
		if trail.size() > 12:
			trail = trail.slice(trail.size() - 12)
		trails[slot] = trail

func _render_lerp(delta: float) -> void:
	var blend := clampf(delta * 16.0, 0.0, 1.0)
	var local := Room.local_slot() if Room.is_online() else -1
	for plane in planes:
		if _authority() or int(plane["slot"]) == local:
			plane["render_pos"] = plane["pos"]
			plane["render_rot"] = plane["rot"]
		else:
			var shown: Vector2 = plane["render_pos"]
			var goal: Vector2 = plane["pos"]
			if shown.distance_to(goal) > 72.0:
				plane["render_pos"] = goal
				trails[int(plane["slot"])] = PackedVector2Array()
			else:
				plane["render_pos"] = shown.lerp(goal, blend)
			plane["render_rot"] = lerp_angle(float(plane["render_rot"]), float(plane["rot"]), blend)

func _engine_note() -> void:
	if planes.is_empty():
		return
	var slot := 0
	if Room.is_online():
		slot = maxi(Room.local_slot(), 0)
	if slot >= planes.size():
		return
	Sfx.engine_power(float(planes[slot].get("throttle", BiplaneTuning.THROTTLE_START)))

func _layout() -> void:
	var screen := get_viewport().get_visible_rect().size
	var bar := clampf(screen.y * 0.11, 46.0, 84.0)
	_hud.bar_h = bar
	var available := Rect2(0, bar, screen.x, maxf(40.0, screen.y - bar))
	var fitted := _fit(available, BiplaneTuning.WORLD)
	var scale := fitted.size.x / BiplaneTuning.WORLD.x
	_world.position = fitted.position
	_world.scale = Vector2(scale, scale)
	var sky := fitted.position.y + BiplaneTuning.SKY_BOTTOM * scale
	_hud.layout_controls(sky, screen)

func _fit(available: Rect2, world: Vector2) -> Rect2:
	var aspect := world.x / world.y
	var wide := available.size.x / maxf(available.size.y, 1.0)
	if wide > aspect:
		var width := available.size.y * aspect
		return Rect2(available.position.x + (available.size.x - width) * 0.5, available.position.y, width, available.size.y)
	var height := available.size.x / aspect
	return Rect2(available.position.x, available.position.y + (available.size.y - height) * 0.5, available.size.x, height)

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

func _send_snapshot() -> void:
	if not _authority() or not Room.is_online():
		return
	var guest := _peer_for_slot(1)
	if guest <= 0:
		return
	_seq += 1
	net_snapshot.rpc_id(guest, _pack())

func _pack() -> PackedFloat32Array:
	var data := PackedFloat32Array()
	data.append(float(_seq))
	for plane in planes:
		var pos: Vector2 = plane["pos"]
		data.append(pos.x)
		data.append(pos.y)
		data.append(float(plane["rot"]))
		data.append(1.0 if bool(plane["alive"]) else 0.0)
		data.append(float(plane["invuln"]))
		data.append(float(int(plane["score"])))
		data.append(float(plane["flash"]))
		data.append(float(plane.get("speed", 0.0)))
		data.append(float(int(plane.get("damage", 0))))
		data.append(float(plane.get("throttle", BiplaneTuning.THROTTLE_START)))
		data.append(1.0 if bool(plane.get("grounded", false)) else 0.0)
		data.append(1.0 if bool(plane.get("flying", false)) else 0.0)
	data.append(float(bullets.size()))
	for bullet in bullets:
		var pos: Vector2 = bullet["pos"]
		var vel: Vector2 = bullet["vel"]
		data.append(pos.x)
		data.append(pos.y)
		data.append(vel.x)
		data.append(vel.y)
		data.append(float(int(bullet["owner"])))
		data.append(float(int(bullet.get("id", 0))))
	return data

func _apply_snapshot(data: PackedFloat32Array) -> void:
	if data.size() < 26:
		return
	var index := 1
	var local := Room.local_slot()
	for slot in 2:
		var server_pos := Vector2(data[index], data[index + 1])
		var server_rot := data[index + 2]
		var server_alive := data[index + 3] > 0.5
		var server_inv := data[index + 4]
		var server_score := int(data[index + 5])
		var server_flash := data[index + 6]
		var server_speed := data[index + 7]
		var server_damage := int(data[index + 8])
		var server_throttle := data[index + 9]
		var server_grounded := data[index + 10] > 0.5
		var server_flying := data[index + 11] > 0.5
		index += 12
		var plane: Dictionary = planes[slot]
		var was_alive := bool(plane["alive"])
		var previous_damage := int(plane.get("damage", 0))
		if slot == local:
			if not server_alive or not was_alive:
				plane["pos"] = server_pos
				plane["render_pos"] = server_pos
				plane["rot"] = server_rot
				plane["render_rot"] = server_rot
				trails[slot] = PackedVector2Array()
			else:
				var error := (plane["pos"] as Vector2).distance_to(server_pos)
				if error > 160.0:
					plane["pos"] = server_pos
					plane["render_pos"] = server_pos
					plane["rot"] = server_rot
					plane["render_rot"] = server_rot
					trails[slot] = PackedVector2Array()
				elif error > 14.0:
					plane["pos"] = (plane["pos"] as Vector2).lerp(server_pos, 0.2)
					plane["rot"] = lerp_angle(float(plane["rot"]), server_rot, 0.2)
			plane["alive"] = server_alive
			plane["invuln"] = server_inv
			plane["score"] = server_score
			plane["speed"] = server_speed
			plane["damage"] = server_damage
			plane["grounded"] = server_grounded
			plane["flying"] = server_flying
		else:
			var shown: Vector2 = plane["render_pos"]
			if shown.distance_to(server_pos) > 72.0:
				plane["render_pos"] = server_pos
				trails[slot] = PackedVector2Array()
			plane["pos"] = server_pos
			plane["rot"] = server_rot
			plane["alive"] = server_alive
			plane["invuln"] = server_inv
			plane["score"] = server_score
			plane["flash"] = server_flash
			plane["speed"] = server_speed
			plane["damage"] = server_damage
			plane["throttle"] = server_throttle
			plane["grounded"] = server_grounded
			plane["flying"] = server_flying
		if server_alive and server_damage > previous_damage:
			Sfx.hit()
		if was_alive and not server_alive:
			_bang(server_pos)
			trails[slot] = PackedVector2Array()
			Sfx.hit()
			Sfx.score()
	var count := int(data[index])
	index += 1
	var foreign := 0
	var next: Array[Dictionary] = []
	for _n in count:
		if index + 6 > data.size():
			break
		var pos := Vector2(data[index], data[index + 1])
		var vel := Vector2(data[index + 2], data[index + 3])
		var owner := int(data[index + 4])
		var id := int(data[index + 5])
		index += 6
		if owner != local:
			foreign += 1
		next.append({
			"id": id,
			"pos": pos,
			"prev": pos,
			"render_pos": pos,
			"vel": vel,
			"life": BiplaneTuning.BULLET_LIFE,
			"owner": owner,
		})
	bullets = next
	if _remote_shots >= 0 and foreign > _remote_shots:
		Sfx.shot()
	_remote_shots = foreign

func _peer_for_slot(slot: int) -> int:
	for player in Room.players:
		if int(player.get("slot", -1)) == slot:
			return int(player["id"])
	return -1

func _slot_of_sender() -> int:
	for player in Room.players:
		if int(player.get("id", -1)) == multiplayer.get_remote_sender_id():
			return int(player["slot"])
	return -1

@rpc("authority", "unreliable")
func net_snapshot(data: PackedFloat32Array) -> void:
	if _authority():
		return
	_apply_snapshot(data)

@rpc("any_peer", "unreliable")
func net_stick(turn: float, firing: bool, throttle: float) -> void:
	if not _authority():
		return
	var slot := _slot_of_sender()
	if slot < 0:
		return
	planes[slot]["turn"] = clampf(turn, -1.0, 1.0)
	planes[slot]["firing"] = firing
	planes[slot]["throttle"] = clampf(throttle, 0.0, 1.0)

@rpc("any_peer", "reliable")
func net_tap() -> void:
	if not _authority():
		return
	var slot := _slot_of_sender()
	if slot < 0:
		return
	planes[slot]["latch"] = true
