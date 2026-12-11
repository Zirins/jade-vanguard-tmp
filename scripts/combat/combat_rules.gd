class_name CombatRules
extends RefCounted

const REVIVE_SECONDS := 10.0
const TELEGRAPH_SECONDS := 1.1
const EXP_PER_LEVEL := 100

const STANCE_FIGHT := 0
const STANCE_RETREAT := 1
const STANCE_DOWN := 2

const SWORD_ATTACK_COOLDOWN := 1.0
const GUQIN_ATTACK_COOLDOWN := 2.0
const CLAW_ATTACK_COOLDOWN := 0.5

const MELEE_STOP_GAP := 112.0
const ENEMY_QUEUE_GAP := 84.0
const GATE_STOP_GAP := 124.0
const DROP_GRAVITY := 1600.0

const TANK_GAP := 165.0
const SWIPE_REACH := 470.0
const BREATH_REACH := 600.0
const SAFE_GAP := 700.0
const CAMERA_LEAD := 200.0

static func danger_zone(boss_x: float, kind: String) -> Rect2:
	var reach := SWIPE_REACH
	if kind == "breath":
		reach = BREATH_REACH
	var left := boss_x - reach
	var right := boss_x - 48.0
	return Rect2(left, 0.0, right - left, 1.0)


static func aoe_hits(unit_x: float, zone: Rect2, is_down: bool) -> bool:
	if is_down:
		return false
	var left := zone.position.x
	var right := zone.position.x + zone.size.x
	return unit_x >= left and unit_x <= right


static func button_caption(stance: int, revive_seconds_left: int, slot_key: int) -> String:
	var key := "[%d]" % slot_key
	match stance:
		STANCE_FIGHT:
			return "RUN\n%s" % key
		STANCE_RETREAT:
			return "FIGHT\n%s" % key
		_:
			return "REVIVE (%ds)\n%s" % [maxi(revive_seconds_left, 0), key]


static func telegraph_title(kind: String) -> String:
	if kind == "breath":
		return "FROST BREATH"
	return "HEAVY SWIPE"


static func add_exp(level: int, current: int, amount: int) -> Dictionary:
	var next_level := level
	var next_current := current + maxi(amount, 0)
	while next_current >= EXP_PER_LEVEL:
		next_current -= EXP_PER_LEVEL
		next_level += 1
	return {"level": next_level, "current": next_current, "needed": EXP_PER_LEVEL}
