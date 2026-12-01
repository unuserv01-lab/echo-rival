# adaptations.gd — A1–A4 adaptation triggers, arming, behavior state (GDD §8).
#
# Owned by Swarm B. EchoAI calls update() every tick and reads behavior state
# through the query methods below; Swarm A (echo_base.gd / trap_mine.gd /
# telegraph.gd) performs the visible effects (mines, telegraphs, parry flash)
# from the action Dictionary EchoAI returns.
#
# Global rules (GDD §8):
#   * Max armed at once: 0/1/2/3 in Rounds 1/2/3/4 (Difficulty table).
#     Priority by trigger time (earliest-triggered stay armed).
#   * Disarm (hysteresis): metric stays continuously below (threshold - 0.10)
#     for 10 s (checked on the 0.5 s metric tick via update()). The timer
#     resets the instant the metric rises back above that line. A4 is the
#     mirror image: it triggers on a LOW rhythm_cv, so it disarms when the
#     metric stays ABOVE (threshold + 0.10) = 0.25 for 10 s.
#   * No hidden adaptations: every arm/disarm emits a signal AND is visible
#     via is_armed() / get_armed_names() for ECHO'S NOTES.
#
# Missing metric data (sentinel -1.0) always counts as "below the disarm line",
# so an adaptation whose evidence has evaporated (e.g. new round) disarms
# after the 10 s hold instead of sticking forever.
class_name Adaptations
extends RefCounted

signal adaptation_armed(adaptation_name: String, detail: String)
signal adaptation_disarmed(adaptation_name: String)

const NAMES: Array[String] = ["A1", "A2", "A3", "A4"]
const DISPLAY: Dictionary = {
	"A1": "SIDE SNARE",
	"A2": "FALSE TELEGRAPH",
	"A3": "OVEREXTENSION LURE",
	"A4": "RHYTHM PARRY",
}
const THRESHOLDS: Dictionary = {
	"A1": GameEvents.A1_THRESHOLD,
	"A2": GameEvents.A2_THRESHOLD,
	"A3": GameEvents.A3_THRESHOLD,
	"A4": GameEvents.A4_THRESHOLD,
}
# A1 mines (GDD §8 A1): 2 mines, 12 s life, re-arm 5 s after expiry/trigger.
const MINE_LIFE_S := 12.0
const MINE_REARM_S := 5.0
const MINE_OFFSETS: Array[float] = [120.0, 200.0]
const MINE_CLEAR_PILLAR_PX := 40.0
const MINE_MAX_SHIFT_PX := 80.0
# A2 fake:real ratio 1:2, fixed (GDD §8 A2).
const TELEGRAPH_CYCLE: Array[String] = ["REAL", "REAL", "FAKE"]
# A3 lure (GDD §8 A3): hold up to 3 s, 8 s cooldown between lures.
const LURE_HOLD_S := 3.0
const LURE_COOLDOWN_S := 8.0
# A4 parry (GDD §8 A4): window ±0.125 s, max once per 3 s.
const PARRY_HALF_WINDOW_S := 0.125
const PARRY_COOLDOWN_S := 3.0

var _now: float = 0.0
var _armed: Dictionary = {"A1": false, "A2": false, "A3": false, "A4": false}
var _trigger_time: Dictionary = {"A1": -1.0, "A2": -1.0, "A3": -1.0, "A4": -1.0}
var _disarm_timer: Dictionary = {"A1": 0.0, "A2": 0.0, "A3": 0.0, "A4": 0.0}
var _last_metric: Dictionary = {"A1": -1.0, "A2": -1.0, "A3": 0.0, "A4": -1.0}
var _last_profile: HabitProfile = null
var _pillars: Array = []  # Array[Rect2], set by update()

# A1 mine lifecycle.
var _mine_state: String = "NONE"  # NONE | ACTIVE | WAIT_REARM
var _mine_timer: float = 0.0
var _mine_request_pending: bool = false
var _mine_positions: Array = []

# A2 telegraph cycle + punish.
var _telegraph_idx: int = 0
var _punish_target: Vector2 = Vector2.ZERO
var _punish_pending: bool = false

# A3 lure state machine.
var _lure_state: String = "IDLE"  # IDLE | RETREATING | HOLDING | COOLDOWN
var _lure_timer: float = 0.0
var _lure_target: Vector2 = Vector2.ZERO
var _lure_counter_ready: bool = false
var _player_was_left_of_midline: bool = true

# A4 parry.
var _parry_cooldown: float = 0.0
var _last_parry_beat: float = -1.0


# --- Main tick (called by EchoAI every decide, and by tests directly) -------
func update(delta: float, profile: HabitProfile, round_no: int,
		echo_pos: Vector2, player_pos: Vector2, round_time: float,
		pillars: Array = []) -> void:
	_now += delta
	_last_profile = profile
	_pillars = pillars
	if _parry_cooldown > 0.0:
		_parry_cooldown = maxf(0.0, _parry_cooldown - delta)

	var metrics := _metrics_for(profile)
	for n in NAMES:
		_last_metric[n] = metrics[n]

	# Track trigger times + disarm hysteresis.
	for n in NAMES:
		var holds: bool = _trigger_holds(n, profile)
		if holds and float(_trigger_time[n]) < 0.0:
			_trigger_time[n] = _now
		elif not holds and not bool(_armed[n]):
			_trigger_time[n] = -1.0
		# Disarm timer: only armed adaptations accumulate it. A1–A3 trigger on a
		# HIGH metric, so they disarm when it stays below (threshold - 0.10).
		# A4 triggers on a LOW metric (tight rhythm), so it disarms when the
		# metric stays ABOVE (threshold + 0.10) — i.e. the player broke the beat.
		if bool(_armed[n]):
			if _is_below_disarm_line(n, float(metrics[n])):
				_disarm_timer[n] = float(_disarm_timer[n]) + delta
			else:
				_disarm_timer[n] = 0.0

	# Disarm expired adaptations first.
	for n in NAMES:
		if bool(_armed[n]) and float(_disarm_timer[n]) >= GameEvents.DISARM_HOLD_S:
			_disarm(n)

	# Arm: candidates = armed ∪ trigger-holding, earliest trigger time first.
	var max_armed: int = Difficulty.get_max_armed(round_no)
	var candidates: Array[String] = []
	for n in NAMES:
		if bool(_armed[n]) or _trigger_holds(n, profile):
			candidates.append(n)
	candidates.sort_custom(func(a: String, b: String) -> bool:
		return float(_trigger_time[a]) < float(_trigger_time[b]))
	var slots := max_armed
	for n in candidates:
		if slots <= 0:
			break
		slots -= 1
		if not bool(_armed[n]):
			_arm(n, profile)

	_update_behaviors(delta, profile, echo_pos, player_pos, round_time)


func _metrics_for(profile: HabitProfile) -> Dictionary:
	return {
		"A1": profile.side_bias,
		"A2": profile.telegraph_dodge_rate,
		"A3": profile.aggression_index,
		"A4": profile.rhythm_cv,
	}


func _is_below_disarm_line(adaptation_name: String, metric: float) -> bool:
	# Missing data (sentinel -1.0) counts as "below the line" for A1–A3 (the
	# evidence evaporated) and for A4 too (no rhythm = no beat to parry).
	if adaptation_name == "A4":
		return metric < 0.0 or metric > float(THRESHOLDS["A4"]) + GameEvents.DISARM_HYSTERESIS
	return metric < float(THRESHOLDS[adaptation_name]) - GameEvents.DISARM_HYSTERESIS


func _trigger_holds(adaptation_name: String, profile: HabitProfile) -> bool:
	match adaptation_name:
		"A1":
			return profile.side_bias >= GameEvents.A1_THRESHOLD and float(
				profile.sample_counts.get("weighted_attacks", 0.0)) >= GameEvents.A1_MIN_WEIGHTED_ATTACKS
		"A2":
			return profile.telegraph_dodge_rate >= GameEvents.A2_THRESHOLD and float(
				profile.sample_counts.get("weighted_telegraphs", 0.0)) >= GameEvents.A2_MIN_TELEGRAPHS
		"A3":
			return profile.aggression_index >= GameEvents.A3_THRESHOLD
		"A4":
			return profile.rhythm_cv >= 0.0 and profile.rhythm_cv <= GameEvents.A4_THRESHOLD
	return false


func _arm(adaptation_name: String, profile: HabitProfile) -> void:
	_armed[adaptation_name] = true
	_disarm_timer[adaptation_name] = 0.0
	match adaptation_name:
		"A1":
			_mine_state = "NONE"
			_mine_request_pending = true
			_mine_positions = []
		"A2":
			_telegraph_idx = 0
		"A3":
			_lure_state = "IDLE"
			_lure_timer = 0.0
			_lure_counter_ready = false
		"A4":
			_parry_cooldown = 0.0
			_last_parry_beat = -1.0
	adaptation_armed.emit(adaptation_name, get_adaptation_detail(adaptation_name, profile))


func _disarm(adaptation_name: String) -> void:
	_armed[adaptation_name] = false
	_trigger_time[adaptation_name] = -1.0
	_disarm_timer[adaptation_name] = 0.0
	match adaptation_name:
		"A1":
			# Live mines fade out within 1 s — Swarm A fades them on this signal.
			_mine_state = "NONE"
			_mine_request_pending = false
			_mine_positions = []
		"A3":
			_lure_state = "IDLE"
			_lure_counter_ready = false
	adaptation_disarmed.emit(adaptation_name)


# --- Queries (EchoAI, HUD, tests) -------------------------------------------
func is_armed(adaptation_name: String) -> bool:
	return bool(_armed.get(adaptation_name, false))


func get_armed_names() -> Array[String]:
	var out: Array[String] = []
	for n in NAMES:
		if bool(_armed[n]):
			out.append(n)
	return out


func get_metric(adaptation_name: String) -> float:
	return float(_last_metric.get(adaptation_name, -1.0))


func get_adaptation_detail(adaptation_name: String, profile: HabitProfile = null) -> String:
	var p: HabitProfile = profile if profile != null else _last_profile
	if p == null:
		return DISPLAY.get(adaptation_name, adaptation_name)
	match adaptation_name:
		"A1":
			return "SIDE SNARE ARMED — you attack from the %s %d%% of the time." % [
				GameEvents.side_name(p.dominant_side), int(round(p.side_bias * 100.0))]
		"A2":
			return "FALSE TELEGRAPHS — you dodge on every flash. Not every flash is real."
		"A3":
			return "LURE — you chase everything. ECHO is waiting at the edge."
		"A4":
			return "RHYTHM PARRY — your attacks have a beat. ECHO is counting it."
	return DISPLAY.get(adaptation_name, adaptation_name)


# --- A1: trap mines ---------------------------------------------------------
func a1_mine_request_pending() -> bool:
	return _mine_request_pending


func a1_take_mine_request() -> bool:
	if not _mine_request_pending:
		return false
	_mine_request_pending = false
	return true


func a1_get_mine_positions(echo_pos: Vector2, dominant_side: int) -> Array:
	var dir: Vector2 = GameEvents.side_vector(dominant_side)
	var perp := Vector2(-dir.y, dir.x)
	var out: Array = []
	for offset in MINE_OFFSETS:
		var pos := echo_pos + dir * offset
		pos.x = clampf(pos.x, 20.0, GameEvents.ARENA_W - 20.0)
		pos.y = clampf(pos.y, 20.0, GameEvents.ARENA_H - 20.0)
		pos = _shift_clear_of_pillars(pos, perp)
		if pos != Vector2.INF:
			out.append(pos)
	return out


func _shift_clear_of_pillars(pos: Vector2, perp: Vector2) -> Vector2:
	if _pillars.is_empty():
		return pos
	if not _near_pillar(pos):
		return pos
	var step := 20.0
	var shift := 0.0
	while shift <= MINE_MAX_SHIFT_PX:
		shift += step
		for sign in [1.0, -1.0]:
			var cand: Vector2 = pos + perp * shift * sign
			if not _near_pillar(cand):
				return cand
	return Vector2.INF  # skipped: no clear spot within 80 px (GDD §8 A1)


func _near_pillar(pos: Vector2) -> bool:
	for r in _pillars:
		var rect: Rect2 = r
		if rect.grow(MINE_CLEAR_PILLAR_PX).has_point(pos):
			return true
	return false


func notify_mines_placed(positions: Array) -> void:
	_mine_positions = positions.duplicate()
	_mine_state = "ACTIVE"
	_mine_timer = MINE_LIFE_S


func notify_mine_triggered() -> void:
	if _mine_state == "ACTIVE":
		_mine_state = "WAIT_REARM"
		_mine_timer = MINE_REARM_S
		_mine_positions = []


func get_mine_positions() -> Array:
	return _mine_positions.duplicate()


# --- A2: fake telegraphs + punish -------------------------------------------
func next_telegraph_kind() -> String:
	# Fixed 1 fake : 2 real cycle (GDD §8 A2). Only meaningful while A2 armed.
	var kind: String = TELEGRAPH_CYCLE[_telegraph_idx % TELEGRAPH_CYCLE.size()]
	_telegraph_idx += 1
	return kind


func notify_player_dodged_during_fake(landing_pos: Vector2) -> void:
	# Swarm A calls this when the player dodges while a FAKE telegraph is up.
	_punish_target = landing_pos
	_punish_pending = true


func take_punish_target() -> Vector2:
	if not _punish_pending:
		return Vector2.INF
	_punish_pending = false
	return _punish_target


func has_punish_pending() -> bool:
	return _punish_pending


# --- A3: overextension lure --------------------------------------------------
func get_lure_state() -> String:
	return _lure_state


func get_lure_target() -> Vector2:
	return _lure_target


func take_lure_counter() -> bool:
	# True once, the moment the player crosses the midline during a lure.
	if not _lure_counter_ready:
		return false
	_lure_counter_ready = false
	_lure_state = "COOLDOWN"
	_lure_timer = LURE_COOLDOWN_S
	return true


func a3_pick_lure_target(echo_pos: Vector2, player_pos: Vector2) -> Vector2:
	var candidates: Array[Vector2] = []
	var m := 40.0
	candidates.append(Vector2(m, m))
	candidates.append(Vector2(GameEvents.ARENA_W - m, m))
	candidates.append(Vector2(m, GameEvents.ARENA_H - m))
	candidates.append(Vector2(GameEvents.ARENA_W - m, GameEvents.ARENA_H - m))
	candidates.append(Vector2(GameEvents.MIDLINE_X, m))
	candidates.append(Vector2(GameEvents.MIDLINE_X, GameEvents.ARENA_H - m))
	candidates.append(Vector2(m, GameEvents.ARENA_H / 2.0))
	candidates.append(Vector2(GameEvents.ARENA_W - m, GameEvents.ARENA_H / 2.0))
	var best := Vector2.INF
	var best_dist := -1.0
	for c in candidates:
		if _line_blocked(echo_pos, c):
			continue
		var d: float = c.distance_to(player_pos)
		if d > best_dist:
			best_dist = d
			best = c
	if best != Vector2.INF:
		return best
	# No clear point: nearest arena corner (GDD §8 A3).
	var corners: Array[Vector2] = [Vector2(m, m), Vector2(GameEvents.ARENA_W - m, m),
		Vector2(m, GameEvents.ARENA_H - m), Vector2(GameEvents.ARENA_W - m, GameEvents.ARENA_H - m)]
	var nearest := corners[0]
	var nd := nearest.distance_to(echo_pos)
	for c in corners:
		var d: float = c.distance_to(echo_pos)
		if d < nd:
			nd = d
			nearest = c
	return nearest


func _line_blocked(from: Vector2, to: Vector2) -> bool:
	for r in _pillars:
		var rect: Rect2 = r
		if _segment_intersects_rect(from, to, rect):
			return true
	return false


func _segment_intersects_rect(a: Vector2, b: Vector2, rect: Rect2) -> bool:
	# Slab method: segment vs axis-aligned rect.
	var dir := b - a
	var tmin := 0.0
	var tmax := 1.0
	for axis in [Vector2(1, 0), Vector2(0, 1)]:
		var origin: float = a.x if axis.x > 0.0 else a.y
		var d: float = dir.x if axis.x > 0.0 else dir.y
		var lo: float = rect.position.x if axis.x > 0.0 else rect.position.y
		var hi: float = rect.end.x if axis.x > 0.0 else rect.end.y
		if absf(d) < 0.0001:
			if origin < lo or origin > hi:
				return false
		else:
			var t1 := (lo - origin) / d
			var t2 := (hi - origin) / d
			if t1 > t2:
				var tmp := t1
				t1 = t2
				t2 = tmp
			tmin = maxf(tmin, t1)
			tmax = minf(tmax, t2)
			if tmin > tmax:
				return false
	return true


# --- A4: rhythm parry --------------------------------------------------------
func get_next_parry_time(profile: HabitProfile) -> float:
	if profile.mean_attack_interval <= 0.0 or profile.last_attack_t < 0.0:
		return -1.0
	return profile.last_attack_t + profile.mean_attack_interval


func is_parry_window_open(round_time: float, profile: HabitProfile) -> bool:
	if not is_armed("A4"):
		return false
	if _parry_cooldown > 0.0:
		return false
	var predicted := get_next_parry_time(profile)
	if predicted < 0.0:
		return false
	if absf(round_time - predicted) > PARRY_HALF_WINDOW_S:
		return false
	if absf(predicted - _last_parry_beat) < 0.001:
		return false  # already raised a parry for this beat
	_last_parry_beat = predicted
	_parry_cooldown = PARRY_COOLDOWN_S
	return true


func is_parry_window_active(round_time: float, profile: HabitProfile) -> bool:
	# Passive check for attack resolution (Swarm A): is round_time inside the
	# parry window of the predicted beat, regardless of cooldown bookkeeping?
	# Only true if a parry was actually raised for this beat.
	if not is_armed("A4"):
		return false
	var predicted := get_next_parry_time(profile)
	if predicted < 0.0:
		return false
	return absf(round_time - predicted) <= PARRY_HALF_WINDOW_S and absf(predicted - _last_parry_beat) < 0.001


# --- Per-tick behavior state --------------------------------------------------
func _update_behaviors(delta: float, profile: HabitProfile,
		echo_pos: Vector2, player_pos: Vector2, _round_time: float) -> void:
	# A1 mine lifecycle.
	if is_armed("A1"):
		match _mine_state:
			"ACTIVE":
				_mine_timer -= delta
				if _mine_timer <= 0.0:
					_mine_state = "WAIT_REARM"
					_mine_timer = MINE_REARM_S
					_mine_positions = []
			"WAIT_REARM":
				_mine_timer -= delta
				if _mine_timer <= 0.0 and _trigger_holds("A1", profile):
					_mine_request_pending = true
					_mine_state = "NONE"
	else:
		_mine_state = "NONE"
		_mine_request_pending = false

	# A3 lure state machine.
	if is_armed("A3"):
		match _lure_state:
			"IDLE":
				_lure_target = a3_pick_lure_target(echo_pos, player_pos)
				_lure_state = "RETREATING"
				_player_was_left_of_midline = player_pos.x < GameEvents.MIDLINE_X
			"RETREATING":
				if echo_pos.distance_to(_lure_target) < 30.0:
					_lure_state = "HOLDING"
					_lure_timer = LURE_HOLD_S
				_check_midline_cross(player_pos)
			"HOLDING":
				_lure_timer -= delta
				_check_midline_cross(player_pos)
				if _lure_timer <= 0.0:
					_lure_state = "COOLDOWN"
					_lure_timer = LURE_COOLDOWN_S
			"COOLDOWN":
				_lure_timer -= delta
				if _lure_timer <= 0.0:
					_lure_state = "IDLE"
	else:
		_lure_state = "IDLE"
		_lure_counter_ready = false


func _check_midline_cross(player_pos: Vector2) -> void:
	if _player_was_left_of_midline and player_pos.x >= GameEvents.MIDLINE_X:
		_lure_counter_ready = true
	_player_was_left_of_midline = player_pos.x < GameEvents.MIDLINE_X
