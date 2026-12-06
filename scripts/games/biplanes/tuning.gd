extends Object
class_name BiplaneTuning

# Knobs for the duel. The room does not own flight, scoring, or round length.
# Raise WIN_SCORE for a longer chase. Lower RESPAWN_SEC to put a pilot back sooner.

const WIN_SCORE := 3
const HITS_TO_KILL := 3
const RESPAWN_SEC := 1.35
const INVULN_SEC := 0.7
const HIT_INVULN := 0.22
const SPEED := 210.0
const MIN_SPEED := 78.0
const MAX_SPEED := 360.0
const TAKEOFF_SPEED := 148.0
const STALL_SPEED := 120.0
const SINK_RATE := 240.0
const THRUST := 140.0
const THROTTLE_START := 0.62
const THROTTLE_RATE := 1.15
const CLEARANCE := 64.0
const DIVE_ACCEL := 160.0
const TURN_RATE := 2.15
const FIRE_COOLDOWN := 0.38
const BULLET_SPEED := 520.0
const BULLET_LIFE := 3.1
const PLANE_RADIUS := 12.0
const BULLET_RADIUS := 3.5
const DRAW_SCALE := 0.36
const HULL_NOSE := 78.0 * DRAW_SCALE
const HULL_TAIL := 100.0 * DRAW_SCALE
const HULL_RADIUS := 14.0 * DRAW_SCALE
const WING_FORWARD := 20.0 * DRAW_SCALE
const WING_UP := 54.0 * DRAW_SCALE
const WING_DOWN := 22.0 * DRAW_SCALE
const WING_RADIUS := 8.0 * DRAW_SCALE
const GEAR_DROP := 56.0 * DRAW_SCALE
const WORLD := Vector2(1280, 720)
const SKY_TOP := 120.0
const SKY_BOTTOM := 560.0

static func runway_y() -> float:
	return SKY_BOTTOM - 4.0 - GEAR_DROP

static func hangar_rect() -> Rect2:
	return Rect2(590, SKY_BOTTOM - 72.0, 116, 86)

static func spawn_for(slot: int) -> Dictionary:
	var y := runway_y()
	match slot:
		0:
			return {"pos": Vector2(160, y), "rot": 0.0}
		1:
			return {"pos": Vector2(980, y), "rot": PI}
		2:
			return {"pos": Vector2(300, y), "rot": 0.0}
		_:
			return {"pos": Vector2(1140, y), "rot": PI}
