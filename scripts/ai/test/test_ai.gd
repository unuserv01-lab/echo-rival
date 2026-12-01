# test_ai.gd — Headless fake-player test for Swarm B (GDD §7–§9).
#
# Run from a scratch project that links scripts/ai + scripts/shared:
#   godot --headless --path <proj> --import
#   godot --headless --path <proj> -s res://scripts/ai/test/test_ai.gd
# Exits 0 when every check passes, 1 otherwise. Prints one PASS/FAIL line
# per check. Drives PatternRecorder / Adaptations / EchoAI / MirrorBoss
# directly (no autoload, no scene tree) with synthetic events.
extends SceneTree

var _failures := 0
var _checks := 0

const PR = preload("res://scripts/ai/pattern_recorder.gd")
const AD = preload("res://scripts/ai/adaptations.gd")
const AI = preload("res://scripts/ai/echo_ai.gd")
const MB = preload("res://scripts/ai/mirror_boss.gd")


func _init() -> void:
	_check("recorder basics + decay", _test_recorder_basics())
	_check("recorder metrics (rhythm/median/combo)", _test_recorder_metrics())
	_check("A1 arm + mines + re-arm", _test_a1())
	_check("A1 disarm (hysteresis)", _test_a1_disarm())
	_check("A2 arm + fake ratio", _test_a2())
	_check("A2 disarm (hysteresis)", _test_a2_disarm())
	_check("A3 arm + lure + counter", _test_a3())
	_check("A3 disarm (hysteresis)", _test_a3_disarm())
	_check("A4 arm + parry window", _test_a4())
	_check("A4 disarm (hysteresis)", _test_a4_disarm())
	_check("max-armed cap (round 2 = 1)", _test_max_armed())
	_check("mirror boss (strong + balanced)", _test_mirror())
	print("TEST RESULT: %d/%d checks passed" % [_checks - _failures, _checks])
	quit(0 if _failures == 0 else 1)


func _check(label: String, ok: bool) -> void:
	_checks += 1
	if ok:
		print("PASS: " + label)
	else:
		_failures += 1
		print("FAIL: " + label)


func _approx(a: float, b: float, eps: float = 0.01) -> bool:
	return absf(a - b) <= eps


func _tick(adapt, profile, round_no: int, seconds: float,
		echo_pos: Vector2 = Vector2(640, 360), player_pos: Vector2 = Vector2(200, 360)) -> void:
	# Advance time in 0.5 s steps, calling update() each step (the 0.5 s metric tick).
	var remaining := seconds
	while remaining > 0.0:
		var dt := minf(0.5, remaining)
		adapt.update(dt, profile, round_no, echo_pos, player_pos, 0.0)
		remaining -= dt


func _feed_attacks(rec, count: int, side: int, t0: float, dt_t: float,
		dt_wall: float, round_no: int = 2) -> float:
	rec.set_round(round_no)
	var t := t0
	for i in count:
		rec.record_event(GameEvents.make_attack(t, side, 80.0, true, round_no))
		t += dt_t
		rec.advance_time(dt_wall)
	rec.recompute_metrics()
	return t


# --- Recorder ----------------------------------------------------------------
func _test_recorder_basics() -> bool:
	var rec = PR.new()
	if rec.get_event_count() != 0 or rec.get_buffer_fill() != 0.0:
		return false
	# Fill the ring buffer past 240.
	for i in 300:
		rec.record_event(GameEvents.make_attack(float(i) * 0.1, GameEvents.SIDE_LEFT, 80.0, true, 1))
	if rec.get_event_count() != 240 or not _approx(rec.get_buffer_fill(), 1.0):
		return false
	# Decay: round 1 LEFT attacks weigh 0.5 in round 2.
	var rec2 = PR.new()
	for i in 10:
		rec2.record_event(GameEvents.make_attack(float(i), GameEvents.SIDE_LEFT, 80.0, true, 1))
	rec2.set_round(2)
	for i in 10:
		rec2.record_event(GameEvents.make_attack(float(i), GameEvents.SIDE_RIGHT, 80.0, true, 2))
	rec2.recompute_metrics()
	var p := rec2.get_profile()
	# Weighted: LEFT 10*0.5=5, RIGHT 10 → bias 10/15 = 0.667, dominant RIGHT.
	if not _approx(p.side_bias, 10.0 / 15.0) or p.dominant_side != GameEvents.SIDE_RIGHT:
		print("  decay: side_bias=%s dominant=%s" % [p.side_bias, p.dominant_side])
		return false
	# reset_run blanks everything.
	rec2.reset_run()
	if rec2.get_event_count() != 0 or rec2.get_profile().side_bias != -1.0:
		return false
	return true


func _test_recorder_metrics() -> bool:
	var rec = PR.new()
	# Rhythm: <12 attacks → -1.0.
	for i in 5:
		rec.record_event(GameEvents.make_attack(float(i), GameEvents.SIDE_LEFT, 80.0, true, 1))
	rec.recompute_metrics()
	if rec.get_profile().rhythm_cv != -1.0:
		return false
	# Median dodge: <5 samples → -1.0; 5 samples → median.
	for ms in [100.0, 120.0, 140.0, 160.0]:
		rec.record_event(GameEvents.make_dodge(1.0, true, ms, Vector2.LEFT, 1))
	rec.recompute_metrics()
	if rec.get_profile().median_dodge_ms != -1.0:
		return false
	rec.record_event(GameEvents.make_dodge(1.0, true, 200.0, Vector2.LEFT, 1))
	rec.recompute_metrics()
	if not _approx(rec.get_profile().median_dodge_ms, 140.0):
		print("  median=%s" % rec.get_profile().median_dodge_ms)
		return false
	# Combo mining: DASH,SLASH,SLASH repeated → top combo.
	var rec3 = PR.new()
	for i in 3:
		rec3.record_event(GameEvents.make_dodge(float(i), false, -1.0, Vector2.LEFT, 1))
		rec3.record_event(GameEvents.make_attack(float(i) + 0.1, GameEvents.SIDE_LEFT, 80.0, true, 1))
		rec3.record_event(GameEvents.make_attack(float(i) + 0.2, GameEvents.SIDE_LEFT, 80.0, true, 1))
	rec3.recompute_metrics()
	var combo: Array = rec3.get_profile().top_combo
	if combo != ["DASH", "SLASH", "SLASH"]:
		print("  combo=%s" % str(combo))
		return false
	# Telegraph dodge rate: 3 in-window of 4 telegraph dodges → 0.75.
	var rec4 = PR.new()
	rec4.record_event(GameEvents.make_dodge(1.0, true, 100.0, Vector2.LEFT, 1))
	rec4.record_event(GameEvents.make_dodge(2.0, true, 150.0, Vector2.LEFT, 1))
	rec4.record_event(GameEvents.make_dodge(3.0, true, 199.0, Vector2.LEFT, 1))
	rec4.record_event(GameEvents.make_dodge(4.0, true, 250.0, Vector2.LEFT, 1))  # too slow
	rec4.record_event(GameEvents.make_dodge(5.0, false, -1.0, Vector2.LEFT, 1))  # no telegraph
	rec4.recompute_metrics()
	if not _approx(rec4.get_profile().telegraph_dodge_rate, 0.75):
		print("  tele_rate=%s" % rec4.get_profile().telegraph_dodge_rate)
		return false
	return true


# --- A1 -----------------------------------------------------------------------
func _test_a1() -> bool:
	var rec = PR.new()
	var adapt = AD.new()
	var ai = AI.new()
	ai.adaptations = adapt
	# 20 LEFT + 5 RIGHT, spread over time so aggression stays low.
	_feed_attacks(rec, 20, GameEvents.SIDE_LEFT, 0.0, 1.0, 2.5)
	_feed_attacks(rec, 5, GameEvents.SIDE_RIGHT, 20.0, 1.0, 2.5)
	var p := rec.get_profile()
	if not _approx(p.side_bias, 0.8):
		print("  A1 bias=%s" % p.side_bias)
		return false
	_tick(adapt, p, 2, 2.0)
	if not adapt.is_armed("A1"):
		return false
	# EchoAI should request mine placement.
	var echo_state := {"pos": Vector2(640, 360), "hp": 100.0, "round": 2, "round_time": 1.0}
	var player_state := {"pos": Vector2(200, 360), "hp": 100.0}
	var d: Dictionary = ai.decide(0.1, echo_state, player_state, rec.get_profile())
	if d.get("action") != "PLACE_MINES":
		print("  A1 action=%s" % d.get("action"))
		return false
	var positions: Array = d.get("mine_positions", [])
	if positions.size() != 2:
		print("  A1 mines=%d" % positions.size())
		return false
	# Mines at 120/200 px left of ECHO (dominant side LEFT).
	if not _approx(positions[0].x, 520.0) or not _approx(positions[1].x, 440.0):
		print("  A1 mine pos=%s" % str(positions))
		return false
	adapt.notify_mines_placed(positions)
	# Mines expire after 12 s, re-arm 5 s later while the trigger holds.
	_tick(adapt, rec.get_profile(), 2, 13.0)
	if adapt.a1_mine_request_pending():
		return false  # still in WAIT_REARM
	_tick(adapt, rec.get_profile(), 2, 6.0)
	if not adapt.a1_mine_request_pending():
		return false
	return true


func _test_a1_disarm() -> bool:
	var rec = PR.new()
	var adapt = AD.new()
	_feed_attacks(rec, 20, GameEvents.SIDE_LEFT, 0.0, 1.0, 2.5)
	_feed_attacks(rec, 5, GameEvents.SIDE_RIGHT, 20.0, 1.0, 2.5)
	_tick(adapt, rec.get_profile(), 2, 2.0)
	if not adapt.is_armed("A1"):
		return false
	# Balance the sides: 20L/20R/10A/10B → max share 0.333 < 0.60 disarm line.
	_feed_attacks(rec, 15, GameEvents.SIDE_RIGHT, 25.0, 1.0, 2.5)
	_feed_attacks(rec, 10, GameEvents.SIDE_ABOVE, 40.0, 1.0, 2.5)
	_feed_attacks(rec, 10, GameEvents.SIDE_BELOW, 50.0, 1.0, 2.5)
	if not _approx(rec.get_profile().side_bias, 20.0 / 60.0, 0.02):
		print("  A1 disarm bias=%s" % rec.get_profile().side_bias)
		return false
	# 9 s below the line: still armed. 11 s: disarmed.
	_tick(adapt, rec.get_profile(), 2, 9.0)
	if not adapt.is_armed("A1"):
		print("  A1 disarmed too early")
		return false
	_tick(adapt, rec.get_profile(), 2, 2.0)
	if adapt.is_armed("A1"):
		print("  A1 failed to disarm after 11 s")
		return false
	return true


# --- A2 -----------------------------------------------------------------------
func _test_a2() -> bool:
	var rec = PR.new()
	var adapt = AD.new()
	rec.set_round(2)
	for i in 8:
		rec.record_event(GameEvents.make_dodge(float(i), true, 100.0, Vector2.LEFT, 2))
		rec.advance_time(0.5)
	rec.recompute_metrics()
	if not _approx(rec.get_profile().telegraph_dodge_rate, 1.0):
		return false
	_tick(adapt, rec.get_profile(), 2, 2.0)
	if not adapt.is_armed("A2"):
		return false
	# Fixed 1 fake : 2 real cycle.
	var kinds: Array = []
	for i in 6:
		kinds.append(adapt.next_telegraph_kind())
	if kinds != ["REAL", "REAL", "FAKE", "REAL", "REAL", "FAKE"]:
		print("  A2 cycle=%s" % str(kinds))
		return false
	# Punish: dodge during a fake → DASH to landing point, SLASH once close.
	var ai = AI.new()
	ai.adaptations = adapt
	var echo_state := {"pos": Vector2(640, 360), "hp": 100.0, "round": 2, "round_time": 1.0}
	var d: Dictionary = ai.decide(0.1, echo_state,
		{"pos": Vector2(200, 360), "hp": 100.0, "dodged_during_fake": true, "dodge_landing": Vector2(300, 360)},
		rec.get_profile())
	if d.get("action") != "DASH" or d.get("target") != Vector2(300, 360):
		print("  A2 punish dash=%s" % str(d))
		return false
	echo_state["pos"] = Vector2(300, 360)
	d = ai.decide(0.1, echo_state, {"pos": Vector2(200, 360), "hp": 100.0}, rec.get_profile())
	if d.get("action") != "SLASH":
		print("  A2 punish slash=%s" % str(d))
		return false
	return true


func _test_a2_disarm() -> bool:
	var rec = PR.new()
	var adapt = AD.new()
	rec.set_round(2)
	for i in 8:
		rec.record_event(GameEvents.make_dodge(float(i), true, 100.0, Vector2.LEFT, 2))
		rec.advance_time(0.5)
	rec.recompute_metrics()
	_tick(adapt, rec.get_profile(), 2, 2.0)
	if not adapt.is_armed("A2"):
		return false
	# 9 slow dodges → rate 8/17 ≈ 0.47 < 0.50 disarm line.
	for i in 9:
		rec.record_event(GameEvents.make_dodge(10.0 + float(i), true, 500.0, Vector2.LEFT, 2))
		rec.advance_time(0.5)
	rec.recompute_metrics()
	if not _approx(rec.get_profile().telegraph_dodge_rate, 8.0 / 17.0, 0.02):
		print("  A2 disarm rate=%s" % rec.get_profile().telegraph_dodge_rate)
		return false
	_tick(adapt, rec.get_profile(), 2, 11.0)
	if adapt.is_armed("A2"):
		return false
	return true


# --- A3 -----------------------------------------------------------------------
func _test_a3() -> bool:
	var rec = PR.new()
	var adapt = AD.new()
	var ai = AI.new()
	ai.adaptations = adapt
	rec.set_round(2)
	# 7 attacks + toward-echo move samples inside 10 s → aggression 7.5.
	for i in 7:
		rec.record_event(GameEvents.make_attack(float(i), GameEvents.SIDE_LEFT, 80.0, true, 2))
		rec.record_event(GameEvents.make_move_sample(float(i) + 0.5, Vector2i(1, 1), true, 400.0, 200.0, 2))
		rec.advance_time(1.0)
	rec.recompute_metrics()
	if rec.get_profile().aggression_index < 6.0:
		print("  A3 aggression=%s" % rec.get_profile().aggression_index)
		return false
	_tick(adapt, rec.get_profile(), 2, 2.0, Vector2(640, 360), Vector2(200, 360))
	if not adapt.is_armed("A3"):
		return false
	var echo_state := {"pos": Vector2(640, 360), "hp": 100.0, "round": 2, "round_time": 1.0}
	var player_state := {"pos": Vector2(200, 360), "hp": 100.0}
	var d: Dictionary = ai.decide(0.1, echo_state, player_state, rec.get_profile())
	if d.get("action") != "LURE":
		print("  A3 action=%s" % d.get("action"))
		return false
	# Player crosses the midline → counter slash + mine behind player.
	adapt.update(0.5, rec.get_profile(), 2, Vector2(640, 360), Vector2(700, 360), 1.0)
	d = ai.decide(0.1, echo_state, {"pos": Vector2(700, 360), "hp": 100.0}, rec.get_profile())
	if d.get("action") != "SLASH" or not bool(d.get("counter", false)):
		print("  A3 counter=%s" % str(d))
		return false
	if not bool(d.get("spawn_mine_behind_player", false)):
		return false
	return true


func _test_a3_disarm() -> bool:
	var rec = PR.new()
	var adapt = AD.new()
	rec.set_round(2)
	for i in 7:
		rec.record_event(GameEvents.make_attack(float(i), GameEvents.SIDE_LEFT, 80.0, true, 2))
		rec.advance_time(1.0)
	rec.recompute_metrics()
	_tick(adapt, rec.get_profile(), 2, 2.0)
	if not adapt.is_armed("A3"):
		return false
	# Idle: the 10 s window empties, aggression → 0, disarm after 10 s below 5.9.
	rec.advance_time(15.0)
	rec.recompute_metrics()
	_tick(adapt, rec.get_profile(), 2, 15.0)
	if adapt.is_armed("A3"):
		print("  A3 still armed, aggression=%s" % rec.get_profile().aggression_index)
		return false
	return true


# --- A4 -----------------------------------------------------------------------
func _test_a4() -> bool:
	var rec = PR.new()
	var adapt = AD.new()
	var ai = AI.new()
	ai.adaptations = adapt
	rec.set_round(3)
	# 12 attacks at a steady 1.0 s rhythm; wall time advances 2 s each so
	# aggression stays < 6 (rhythm uses round time "t", aggression uses _wall).
	for i in 12:
		rec.record_event(GameEvents.make_attack(float(i + 1), GameEvents.SIDE_LEFT, 80.0, true, 3))
		rec.advance_time(2.0)
	rec.recompute_metrics()
	var p := rec.get_profile()
	if not _approx(p.rhythm_cv, 0.0):
		print("  A4 cv=%s" % p.rhythm_cv)
		return false
	_tick(adapt, p, 3, 2.0)
	if not adapt.is_armed("A4"):
		print("  A4 not armed (aggression=%s)" % p.aggression_index)
		return false
	# Predicted beat = last_attack_t (12) + mean (1.0) = 13.0 → PARRY.
	var echo_state := {"pos": Vector2(640, 360), "hp": 100.0, "round": 3, "round_time": 13.0}
	var d: Dictionary = ai.decide(0.1, echo_state, {"pos": Vector2(200, 360), "hp": 100.0}, rec.get_profile())
	if d.get("action") != "PARRY":
		print("  A4 action=%s" % d.get("action"))
		return false
	return true


func _test_a4_disarm() -> bool:
	var rec = PR.new()
	var adapt = AD.new()
	rec.set_round(3)
	for i in 12:
		rec.record_event(GameEvents.make_attack(float(i + 1), GameEvents.SIDE_LEFT, 80.0, true, 3))
		rec.advance_time(2.0)
	rec.recompute_metrics()
	_tick(adapt, rec.get_profile(), 3, 2.0)
	if not adapt.is_armed("A4"):
		return false
	# 12 irregular attacks (alternating 0.5 / 1.5 s) → CV 0.5 > 0.05 disarm line.
	var t := 13.0
	for i in 12:
		t += 0.5 if i % 2 == 0 else 1.5
		rec.record_event(GameEvents.make_attack(t, GameEvents.SIDE_LEFT, 80.0, true, 3))
		rec.advance_time(2.0)
	rec.recompute_metrics()
	if rec.get_profile().rhythm_cv < 0.25:
		print("  A4 disarm cv=%s" % rec.get_profile().rhythm_cv)
		return false
	_tick(adapt, rec.get_profile(), 3, 11.0)
	if adapt.is_armed("A4"):
		return false
	return true


# --- Caps + boss ---------------------------------------------------------------
func _test_max_armed() -> bool:
	# Round 2 caps at 1: trigger A1 and A2 at once; only the earliest stays armed.
	var rec = PR.new()
	var adapt = AD.new()
	_feed_attacks(rec, 20, GameEvents.SIDE_LEFT, 0.0, 1.0, 2.5)
	_feed_attacks(rec, 5, GameEvents.SIDE_RIGHT, 20.0, 1.0, 2.5)
	for i in 8:
		rec.record_event(GameEvents.make_dodge(60.0 + float(i), true, 100.0, Vector2.LEFT, 2))
		rec.advance_time(0.5)
	rec.recompute_metrics()
	_tick(adapt, rec.get_profile(), 2, 2.0)
	var armed := adapt.get_armed_names()
	if armed.size() != 1:
		print("  max-armed: %s" % str(armed))
		return false
	# Round 3 caps at 2: both arm.
	var adapt3 = AD.new()
	_tick(adapt3, rec.get_profile(), 3, 2.0)
	if adapt3.get_armed_names().size() != 2:
		print("  round-3 armed: %s" % str(adapt3.get_armed_names()))
		return false
	return true


func _test_mirror() -> bool:
	# Strong habits: dominant LEFT, rarest ABOVE (0 share), median dodge 140 ms.
	var rec = PR.new()
	_feed_attacks(rec, 20, GameEvents.SIDE_LEFT, 0.0, 1.0, 2.5)
	_feed_attacks(rec, 5, GameEvents.SIDE_RIGHT, 20.0, 1.0, 2.5)
	for ms in [100.0, 120.0, 140.0, 160.0, 200.0]:
		rec.record_event(GameEvents.make_dodge(60.0, true, ms, Vector2.LEFT, 2))
	rec.recompute_metrics()
	var frozen := rec.freeze_for_boss()
	if not frozen.frozen:
		return false
	if not _approx(MB.get_damage_modifier(GameEvents.SIDE_LEFT, frozen), 0.2):
		return false
	if not _approx(MB.get_damage_modifier(GameEvents.SIDE_ABOVE, frozen), 1.5):
		return false
	if not _approx(MB.get_damage_modifier(GameEvents.SIDE_RIGHT, frozen), 1.0):
		return false
	if not _approx(MB.get_dodge_delay_ms(frozen), 140.0):
		return false
	var cfg: Dictionary = MB.build(frozen)
	if cfg.get("hp") != 150 or cfg.get("speed") != 260 or cfg.get("timer") != 90.0:
		return false
	if bool(cfg.get("balanced", true)):
		return false
	# Balanced mirror: no habits at all.
	var rec2 = PR.new()
	var flat := rec2.freeze_for_boss()
	if not MB.is_balanced(flat):
		return false
	if not _approx(MB.get_damage_modifier(GameEvents.SIDE_LEFT, flat), 1.0):
		return false
	if not _approx(MB.get_dodge_delay_ms(flat), 150.0):
		return false
	if MB.get_combo(flat) != ["DASH", "SLASH", "SLASH"]:
		return false
	return true
