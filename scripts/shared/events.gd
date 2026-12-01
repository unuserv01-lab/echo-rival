# events.gd — Event Dictionary schema + constants (FROZEN per GDD §7.1 / MODULES.md §4)
#
# Swarm B owns this file. The event Dictionary shape is a frozen cross-swarm
# contract: Swarm A records events, Swarm B reads them, Swarm C displays them.
# Do not rename keys or change a field's meaning without coordinator approval.
#
# Event Dictionary schema:
#   {"type": "ATTACK"|"DODGE"|"MOVE_SAMPLE"|"DAMAGE_TAKEN"|"STAGGER"|"ROUND_END",
#    "t": float,            # round time in seconds (0.0 at round start)
#    "round": int,          # 1..5 — stamped by PatternRecorder if absent
#    ...type-specific fields...}
#
# Type-specific fields (GDD §7.1):
#   ATTACK:       "side" (int, SIDE_*), "range_px" (float), "hit" (bool)
#   DODGE:        "telegraph_active" (bool), "reaction_ms" (float, -1 if none),
#                 "direction" (Vector2)
#   MOVE_SAMPLE:  "zone" (Vector2i, 3x3 grid cell 0..2), "moving_toward_echo" (bool),
#                 "echo_dist_px" (float, optional — needed for retreat_share),
#                 "player_x" (float, optional — needed for retreat_share)
#   DAMAGE_TAKEN: "source" (String: "SLASH"|"TRAP"|"COUNTER")
#   STAGGER:      "source" (String: "PARRY")
#   ROUND_END:    "hp_left" (float), "score_gained" (int)
#
# NOTE on MOVE_SAMPLE extras: GDD §7.3 defines retreat_share as "weighted share
# of MOVE_SAMPLEs in the player's own half while ECHO is > 300 px away". The two
# base fields (zone, moving_toward_echo) cannot express that, so Swarm A should
# also record "echo_dist_px" and "player_x" on MOVE_SAMPLE. Samples missing
# those fields are EXCLUDED from retreat_share (never guessed). Player's own
# half = x < MIDLINE_X (640) — the player spawns on the left.
class_name GameEvents
extends RefCounted

# --- Event types -----------------------------------------------------------
const EVENT_ATTACK := "ATTACK"
const EVENT_DODGE := "DODGE"
const EVENT_MOVE_SAMPLE := "MOVE_SAMPLE"
const EVENT_DAMAGE_TAKEN := "DAMAGE_TAKEN"
const EVENT_STAGGER := "STAGGER"
const EVENT_ROUND_END := "ROUND_END"

const EVENT_TYPES: Array[String] = [
	EVENT_ATTACK, EVENT_DODGE, EVENT_MOVE_SAMPLE,
	EVENT_DAMAGE_TAKEN, EVENT_STAGGER, EVENT_ROUND_END,
]

# --- Sides (player position relative to ECHO at attack moment) -------------
const SIDE_LEFT := 0
const SIDE_RIGHT := 1
const SIDE_ABOVE := 2
const SIDE_BELOW := 3

const SIDE_NAMES: Dictionary = {
	SIDE_LEFT: "LEFT",
	SIDE_RIGHT: "RIGHT",
	SIDE_ABOVE: "ABOVE",
	SIDE_BELOW: "BELOW",
}

# Unit vector pointing from ECHO toward the given side (used by A1 mine placement).
const SIDE_VECTORS: Dictionary = {
	SIDE_LEFT: Vector2(-1, 0),
	SIDE_RIGHT: Vector2(1, 0),
	SIDE_ABOVE: Vector2(0, -1),
	SIDE_BELOW: Vector2(0, 1),
}

static func side_name(side: int) -> String:
	return SIDE_NAMES.get(side, "UNKNOWN")

static func side_vector(side: int) -> Vector2:
	return SIDE_VECTORS.get(side, Vector2.ZERO)

# --- Arena constants (GDD §5) ---------------------------------------------
const ARENA_W := 1280.0
const ARENA_H := 720.0
const MIDLINE_X := 640.0

# --- Recorder constants (GDD §7) ------------------------------------------
const BUFFER_SIZE := 240
const DECAY_BASE := 0.5
const METRIC_TICK_S := 0.5

# --- Adaptation thresholds (GDD §8) ---------------------------------------
const A1_THRESHOLD := 0.70
const A1_MIN_WEIGHTED_ATTACKS := 20.0
const A2_THRESHOLD := 0.60
const A2_MIN_TELEGRAPHS := 8.0
const A3_THRESHOLD := 6.0
const A4_THRESHOLD := 0.15
const A4_MIN_ATTACKS := 12
const DISARM_HYSTERESIS := 0.10
const DISARM_HOLD_S := 10.0

# --- Event factory helpers (Swarm A + tests) -------------------------------
static func make_attack(t: float, side: int, range_px: float, hit: bool, round_no: int = 1) -> Dictionary:
	return {"type": EVENT_ATTACK, "t": t, "round": round_no,
		"side": side, "range_px": range_px, "hit": hit}

static func make_dodge(t: float, telegraph_active: bool, reaction_ms: float,
		direction: Vector2, round_no: int = 1) -> Dictionary:
	return {"type": EVENT_DODGE, "t": t, "round": round_no,
		"telegraph_active": telegraph_active, "reaction_ms": reaction_ms,
		"direction": direction}

static func make_move_sample(t: float, zone: Vector2i, moving_toward_echo: bool,
		echo_dist_px: float = -1.0, player_x: float = -1.0, round_no: int = 1) -> Dictionary:
	var e := {"type": EVENT_MOVE_SAMPLE, "t": t, "round": round_no,
		"zone": zone, "moving_toward_echo": moving_toward_echo}
	if echo_dist_px >= 0.0:
		e["echo_dist_px"] = echo_dist_px
	if player_x >= 0.0:
		e["player_x"] = player_x
	return e

static func make_damage_taken(t: float, source: String, round_no: int = 1) -> Dictionary:
	return {"type": EVENT_DAMAGE_TAKEN, "t": t, "round": round_no, "source": source}

static func make_stagger(t: float, source: String = "PARRY", round_no: int = 1) -> Dictionary:
	return {"type": EVENT_STAGGER, "t": t, "round": round_no, "source": source}

static func make_round_end(round_no: int, hp_left: float, score_gained: int) -> Dictionary:
	return {"type": EVENT_ROUND_END, "t": 0.0, "round": round_no,
		"hp_left": hp_left, "score_gained": score_gained}

static func is_valid_type(event_type: String) -> bool:
	return event_type in EVENT_TYPES
