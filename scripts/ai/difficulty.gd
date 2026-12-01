# difficulty.gd — Per-round difficulty table (GDD §4 / §6).
#
# Pure static lookups, no state. Round numbers are 1..5; out-of-range values
# clamp to the nearest valid round so a bad caller can never crash the game.
class_name Difficulty
extends RefCounted

const ECHO_SPEEDS: Dictionary = {1: 240, 2: 240, 3: 250, 4: 260, 5: 260}
const MAX_ARMED: Dictionary = {1: 0, 2: 1, 3: 2, 4: 3, 5: 3}
const ROUND_TIMERS: Dictionary = {1: 60.0, 2: 60.0, 3: 60.0, 4: 60.0, 5: 90.0}
const ECHO_HP: Dictionary = {1: 100, 2: 100, 3: 100, 4: 100, 5: 150}

static func _clamp_round(round_no: int) -> int:
	return clampi(round_no, 1, 5)

static func get_echo_speed(round_no: int) -> int:
	return ECHO_SPEEDS[_clamp_round(round_no)]

static func get_max_armed(round_no: int) -> int:
	return MAX_ARMED[_clamp_round(round_no)]

static func get_round_timer(round_no: int) -> float:
	return ROUND_TIMERS[_clamp_round(round_no)]

static func get_echo_hp(round_no: int) -> int:
	return ECHO_HP[_clamp_round(round_no)]

static func is_boss_round(round_no: int) -> bool:
	return round_no >= 5
