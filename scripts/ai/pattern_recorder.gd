# pattern_recorder.gd — PatternRecorder autoload (GDD §7).
#
# Records the player's actions as event Dictionaries (see GameEvents for the
# frozen schema), keeps the last 240 in a ring buffer, and recomputes the six
# habit metrics every 0.5 s:
#   side_bias, telegraph_dodge_rate, aggression_index, rhythm_cv,
#   retreat_share (+ dominant/rarest side, top combo, median dodge reaction).
#
# Decay (GDD §7.2): weight(event) = 0.5 ^ (current_round - event_round).
# Aggression is the exception: a rolling 10 s wall-clock window with NO decay.
#
# Time model: the recorder keeps its own monotonic clock `_now` (seconds since
# run start), advanced by _process in the real game and by advance_time() in
# tests. Event "t" is round time (used for rhythm intervals); "_wall" is the
# internal stamp (used for the aggression window). Do NOT rely on event "t"
# for anything spanning a round boundary — it resets each round.
#
# Autoload registration: PatternRecorder="*res://scripts/ai/pattern_recorder.gd"
# (see autoloads-needed.txt — Swarm C adds it to project.godot).
extends Node

const AGGRESSION_WINDOW_S := 10.0
const RHYTHM_MIN_ATTACKS := 12
const DODGE_MEDIAN_MIN_SAMPLES := 5

var _buffer: Array = []          # ring buffer, max GameEvents.BUFFER_SIZE
var _profile: HabitProfile = HabitProfile.new()
var _now: float = 0.0            # monotonic seconds since run start
var _tick_accum: float = 0.0
var _current_round: int = 1


func _ready() -> void:
	recompute_metrics()


func _process(delta: float) -> void:
	advance_time(delta)


# --- Time (public so tests can drive the clock deterministically) -----------
func advance_time(dt: float) -> void:
	if dt <= 0.0:
		return
	_now += dt
	_tick_accum += dt
	while _tick_accum >= GameEvents.METRIC_TICK_S:
		_tick_accum -= GameEvents.METRIC_TICK_S
		recompute_metrics()


func set_round(round_no: int) -> void:
	_current_round = clampi(round_no, 1, 5)
	recompute_metrics()


func get_round() -> int:
	return _current_round


func get_now() -> float:
	return _now


# --- Frozen interface (MODULES.md §4) --------------------------------------
func record_event(event: Dictionary) -> void:
	if event.is_empty() or not event.has("type"):
		push_warning("PatternRecorder: dropped event without a type")
		return
	var event_type: String = str(event["type"])
	if not GameEvents.is_valid_type(event_type):
		push_warning("PatternRecorder: dropped unknown event type '%s'" % event_type)
		return
	var e: Dictionary = event.duplicate()
	if not e.has("round"):
		e["round"] = _current_round
	if not e.has("t"):
		e["t"] = 0.0
	e["_wall"] = _now
	_buffer.append(e)
	while _buffer.size() > GameEvents.BUFFER_SIZE:
		_buffer.pop_front()
	# ROUND_END advances the round for decay purposes; the next round's first
	# event (or GameManager via set_round) confirms the new round number.
	if event_type == GameEvents.EVENT_ROUND_END:
		_current_round = clampi(int(e["round"]) + 1, 1, 5)


func get_profile() -> HabitProfile:
	return _profile.clone()


func get_event_count() -> int:
	return _buffer.size()


func get_buffer_fill() -> float:
	return float(_buffer.size()) / float(GameEvents.BUFFER_SIZE)


func reset_run() -> void:
	_buffer.clear()
	_now = 0.0
	_tick_accum = 0.0
	_current_round = 1
	_profile = HabitProfile.new()
	recompute_metrics()


func freeze_for_boss() -> HabitProfile:
	recompute_metrics()
	var frozen := _profile.clone()
	frozen.frozen = true
	return frozen


# --- Metrics (GDD §7.3) ----------------------------------------------------
func recompute_metrics() -> void:
	var p := HabitProfile.new()

	var side_weights: Dictionary = {
		GameEvents.SIDE_LEFT: 0.0, GameEvents.SIDE_RIGHT: 0.0,
		GameEvents.SIDE_ABOVE: 0.0, GameEvents.SIDE_BELOW: 0.0,
	}
	var weighted_attacks := 0.0
	var raw_attacks := 0
	var tele_num := 0.0   # weighted telegraph dodges with reaction in [0, 200]
	var tele_den := 0.0   # weighted telegraph-active dodges
	var raw_telegraphs := 0
	var raw_dodges := 0
	var raw_move_samples := 0
	var raw_damage := 0
	var raw_staggers := 0
	var retreat_num := 0.0
	var retreat_den := 0.0
	var dodge_reactions: Array[float] = []
	var action_sequence: Array[String] = []  # ATTACK->"SLASH", DODGE->"DASH" only
	var same_round_attack_times: Array[float] = []

	for e in _buffer:
		var w := _weight_for(e)
		var t: String = str(e["type"])
		match t:
			GameEvents.EVENT_ATTACK:
				raw_attacks += 1
				weighted_attacks += w
				var side: int = int(e.get("side", GameEvents.SIDE_LEFT))
				if side_weights.has(side):
					side_weights[side] = float(side_weights[side]) + w
				action_sequence.append("SLASH")
				if int(e.get("round", _current_round)) == _current_round:
					same_round_attack_times.append(float(e.get("t", 0.0)))
			GameEvents.EVENT_DODGE:
				raw_dodges += 1
				action_sequence.append("DASH")
				if bool(e.get("telegraph_active", false)):
					raw_telegraphs += 1
					tele_den += w
					var reaction: float = float(e.get("reaction_ms", -1.0))
					if reaction >= 0.0 and reaction <= 200.0:
						tele_num += w
				var r: float = float(e.get("reaction_ms", -1.0))
				if r >= 0.0:
					dodge_reactions.append(r)
			GameEvents.EVENT_MOVE_SAMPLE:
				raw_move_samples += 1
				# retreat_share needs echo distance + player x (see events.gd note).
				if e.has("echo_dist_px") and e.has("player_x"):
					if float(e["echo_dist_px"]) > 300.0:
						retreat_den += w
						if float(e["player_x"]) < GameEvents.MIDLINE_X:
							retreat_num += w
			GameEvents.EVENT_DAMAGE_TAKEN:
				raw_damage += 1
			GameEvents.EVENT_STAGGER:
				raw_staggers += 1

	# side_bias / dominant / rarest (weighted ATTACK shares, max over 4 sides).
	if weighted_attacks > 0.0:
		var best_side := GameEvents.SIDE_LEFT
		var best_share := -1.0
		var worst_side := GameEvents.SIDE_LEFT
		var worst_share := 2.0
		for side in side_weights:
			var share: float = float(side_weights[side]) / weighted_attacks
			if share > best_share:
				best_share = share
				best_side = side
			if share < worst_share:
				worst_share = share
				worst_side = side
		p.side_bias = best_share
		p.dominant_side = best_side
		p.rarest_side = worst_side

	# telegraph_dodge_rate: share of telegraph-active dodges with reaction [0,200].
	if tele_den > 0.0:
		p.telegraph_dodge_rate = tele_num / tele_den

	# aggression_index: rolling 10 s window, NO decay (GDD §7.3).
	p.aggression_index = _compute_aggression()

	# rhythm_cv: last 12 same-round ATTACKs, intervals only (GDD §7.3).
	if same_round_attack_times.size() >= RHYTHM_MIN_ATTACKS:
		var recent: Array[float] = same_round_attack_times.slice(-RHYTHM_MIN_ATTACKS)
		var intervals: Array[float] = []
		for i in range(1, recent.size()):
			var dt: float = recent[i] - recent[i - 1]
			if dt > 0.0:
				intervals.append(dt)
		if intervals.size() >= RHYTHM_MIN_ATTACKS - 1:
			var mean := _mean(intervals)
			if mean > 0.0:
				p.rhythm_cv = _stddev(intervals, mean) / mean
				p.mean_attack_interval = mean
				p.last_attack_t = recent[recent.size() - 1]

	# retreat_share: weighted share of far-echo MOVE_SAMPLEs in own half.
	if retreat_den > 0.0:
		p.retreat_share = retreat_num / retreat_den

	# median dodge reaction (all DODGEs with reaction_ms >= 0; <5 → -1.0).
	if dodge_reactions.size() >= DODGE_MEDIAN_MIN_SAMPLES:
		p.median_dodge_ms = _median(dodge_reactions)

	# top-1 3-action combo: sliding window over ATTACK/DODGE only, min freq 2,
	# ties → most recent (GDD §9.1). MOVE_SAMPLEs are not actions.
	p.top_combo = _mine_top_combo(action_sequence)

	p.sample_counts = {
		"attacks": raw_attacks,
		"weighted_attacks": weighted_attacks,
		"telegraphs": raw_telegraphs,
		"weighted_telegraphs": tele_den,
		"dodges": raw_dodges,
		"move_samples": raw_move_samples,
		"damage_taken": raw_damage,
		"staggers": raw_staggers,
	}

	_profile = p


func _weight_for(event: Dictionary) -> float:
	var event_round: int = int(event.get("round", _current_round))
	var age: int = maxi(0, _current_round - event_round)
	return pow(GameEvents.DECAY_BASE, float(age))


func _compute_aggression() -> float:
	var cutoff := _now - AGGRESSION_WINDOW_S
	var attacks := 0
	var toward := 0
	var samples := 0
	for e in _buffer:
		if float(e.get("_wall", 0.0)) < cutoff:
			continue
		var t: String = str(e["type"])
		if t == GameEvents.EVENT_ATTACK:
			attacks += 1
		elif t == GameEvents.EVENT_MOVE_SAMPLE:
			samples += 1
			if bool(e.get("moving_toward_echo", false)):
				toward += 1
	var toward_share := 0.0
	if samples > 0:
		toward_share = float(toward) / float(samples)
	return float(attacks) + 0.5 * toward_share


func _mine_top_combo(actions: Array[String]) -> Array:
	var fallback: Array = ["DASH", "SLASH", "SLASH"]
	if actions.size() < 3:
		return fallback
	var counts: Dictionary = {}
	var last_seen: Dictionary = {}
	for i in range(actions.size() - 2):
		var triple: Array = [actions[i], actions[i + 1], actions[i + 2]]
		var key := "%s/%s/%s" % [triple[0], triple[1], triple[2]]
		counts[key] = int(counts.get(key, 0)) + 1
		last_seen[key] = i
	var best_key := ""
	var best_count := 1  # minimum frequency 2 (GDD §9.1)
	var best_pos := -1
	for key in counts:
		var c: int = int(counts[key])
		var pos: int = int(last_seen[key])
		if c > best_count or (c == best_count and c >= 2 and pos > best_pos):
			best_key = key
			best_count = c
			best_pos = pos
	if best_count < 2:
		return fallback
	var out: Array = []
	out.append_array(best_key.split("/"))
	return out


# --- Small stats helpers ---------------------------------------------------
func _mean(values: Array[float]) -> float:
	if values.is_empty():
		return 0.0
	var s := 0.0
	for v in values:
		s += v
	return s / float(values.size())


func _stddev(values: Array[float], mean: float) -> float:
	if values.size() < 2:
		return 0.0
	var s := 0.0
	for v in values:
		var d: float = v - mean
		s += d * d
	return sqrt(s / float(values.size()))


func _median(values: Array[float]) -> float:
	var sorted := values.duplicate()
	sorted.sort()
	var n := sorted.size()
	if n % 2 == 1:
		return sorted[n / 2]
	return (sorted[n / 2 - 1] + sorted[n / 2]) / 2.0
