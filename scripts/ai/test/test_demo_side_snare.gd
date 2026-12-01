# test_demo_side_snare.gd — INTEGRATION demo-script proof (repo test, headless).
#
# Follows docs/demo-script.md in the REAL scene tree: loads scenes/main.tscn,
# drives the player to attack from the LEFT 20+ times, advances to Round 2,
# and asserts SIDE SNARE arms AND trap mines appear in the live game AND the
# ECHO'S NOTES entry shows it. Exits 0 when every check passes, 1 otherwise.
#
# Run from the repo root:
#   godot --headless --path . -s res://scripts/ai/test/test_demo_side_snare.gd
#
# Honest timing notes (GDD §7.2/§8 — this test does NOT fake them):
# - Round 1 caps armed adaptations at 0, so the R1 burst only RECORDS.
# - Round-1 events decay to weight 0.5 in Round 2, so 22 R1 attacks weigh
#   11 in R2 — below the 20 weighted-attack minimum. The player must top up
#   with ~9 more left attacks in R2 before the trigger holds again.
# - The R1 burst also spikes aggression, so A3 (LURE) arms first in R2 and
#   holds the single Round-2 slot. Attacking every 2 s pins
#   aggression_index at exactly 6.00 (verified by trace), so A3 NEVER
#   disarms while the player keeps mashing — the disarm needs 10 continuous
#   seconds below 5.9. The test therefore tops up rapidly and then STOPS
#   attacking: aggression falls to 0, A3 disarms after its 10 s hold, and
#   A1 (trigger still holds: side_bias 1.0, weighted 21) takes the slot.
#   A human following docs/demo-script.md literally would see LURE first
#   and SIDE SNARE only after pausing ~20 s — the doc's "fires at the
#   Round 2 start" timeline is optimistic; the live proof below is the
#   mechanic as shipped. Total runtime is ~30 s, inside the 60 s round.
# - ECHO is teleported to (400, 360) for the R2 top-up so the player stays
#   left of the midline (x < 640): an A3 midline-crossing counter mine would
#   otherwise pollute the mine count.
extends SceneTree

var _frame := 0
var _step := 0
var _wait_until_msec := 0
var _passed := 0
var _failed := 0
var _main: Node = null
var _gm: Node = null
var _pr: Node = null
var _player: Node = null
var _echo: Node = null
var _im: Node = null
var _hud: Node = null
var _done := false
var _next_attack_msec := 0
var _r2_deadline_msec := 0
var _r1_bias := -1.0
var _r1_weighted := 0.0
var _obs_armed := false
var _obs_mines := 0
var _obs_mines_delta := 0
var _baseline_mines := 0
var _obs_bias := -1.0
var _obs_weighted := 0.0
var _obs_notes := ""
var _obs_banner := ""

const ECHO_NOTES_SCRIPT = preload("res://scripts/ui/echo_notes.gd")


func _initialize() -> void:
	var packed: PackedScene = load("res://scenes/main.tscn")
	_main = packed.instantiate()
	root.add_child(_main)


func _check(label: String, cond: bool, detail: String = "") -> void:
	if cond:
		_passed += 1
		print("TEST PASS: %s %s" % [label, detail])
	else:
		_failed += 1
		print("TEST FAIL: %s %s" % [label, detail])


func _freeze_echo() -> void:
	_echo.set("speed", 0.0)
	_echo.set("slash_cd", 999.0)


func _heal_both() -> void:
	_echo.set("hp", 100)
	_player.set("hp", 100)


## One real left attack through the player: stand 80 px left of ECHO,
## face right, slash. Records a genuine ATTACK event (side LEFT).
func _left_slash(echo_pos: Vector2) -> void:
	_heal_both()
	_player.set("global_position", echo_pos + Vector2(-80, 0))
	_im.set("_facing", Vector2.RIGHT)
	_player.set("slash_cd", 0.0)
	_player.try_slash()
	_echo.set("hp", 100) # never let the scripted beating end the round early


func _ai_adaptations() -> Object:
	var ai: Object = _echo.get("_ai")
	if ai == null:
		return null
	return ai.get("adaptations")


func _a1_armed() -> bool:
	var adapt: Object = _ai_adaptations()
	if adapt == null or not adapt.has_method("is_armed"):
		return false
	return bool(adapt.is_armed("A1"))


func _mine_count() -> int:
	return get_nodes_in_group("trap_mine").size()


func _find_notes(node: Node) -> Node:
	if node.get_script() == ECHO_NOTES_SCRIPT:
		return node
	for child in node.get_children():
		var found := _find_notes(child)
		if found != null:
			return found
	return null


func _notes_side_bias_line() -> String:
	var notes := _find_notes(_hud)
	if notes == null:
		return ""
	notes.call("_refresh")
	for child in notes.get_child(0).get_children():
		if child is Label and String(child.text).begins_with("SIDE BIAS"):
			return String(child.text)
	return ""


func _process(_delta: float) -> bool:
	if _done:
		return true
	_frame += 1
	if _frame > 60000:
		print("TEST FAIL: timed out at step %d" % _step)
		_finish()
		return true
	if _wait_until_msec > 0:
		if Time.get_ticks_msec() < _wait_until_msec:
			return false
		_wait_until_msec = 0
	match _step:
		0:
			_wait_until_msec = Time.get_ticks_msec() + 300
			_step = 1
		1:
			_gm = root.get_node_or_null("GameManager")
			_pr = root.get_node_or_null("PatternRecorder")
			_player = get_first_node_in_group("player")
			_echo = get_first_node_in_group("echo")
			_im = get_first_node_in_group("input_manager")
			_hud = _main.get_node_or_null("HUD")
			_check("auto-start round 1", _gm != null and int(_gm.get("phase")) == GameState.RoundPhase.ROUND and int(_gm.get("round_no")) == 1)
			_check("HUD instanced in Main", _hud != null)
			_check("ECHO'S NOTES panel present", _hud != null and _find_notes(_hud) != null)
			_check("EchoAI loaded in echo body", _echo != null and _echo.get("_ai") != null)
			_step = 2
		2:
			# Round 1 burst: 22 real left slashes (demo script: 20+ times).
			_freeze_echo()
			var echo_pos: Vector2 = (_echo as Node2D).global_position
			for i in 22:
				_left_slash(echo_pos)
			_pr.recompute_metrics()
			var p = _pr.get_profile()
			_r1_bias = float(p.side_bias)
			_r1_weighted = float(p.sample_counts.get("weighted_attacks", 0.0))
			_check("R1: 22 left attacks recorded", _pr.get_event_count() >= 22, "events=%s" % str(_pr.get_event_count()))
			_check("R1: side_bias 1.0 (all LEFT)", _r1_bias > 0.99, "side_bias=%s" % str(_r1_bias))
			_check("R1: weighted attacks 22", _r1_weighted > 21.9, "weighted=%s" % str(_r1_weighted))
			_check("R1: nothing arms in round 1 (cap 0)", not _a1_armed())
			_wait_until_msec = Time.get_ticks_msec() + 700
			_step = 3
		3:
			# Round 2, in place: win R1 then start_next_round() in the SAME
			# frame — the deferred intermission scene change must be
			# cancelled by the in-place advance (GameManager pending-scene
			# guard), so Main must still be the current scene afterwards.
			_gm.on_echo_defeated()
			_check("win R1 -> INTERMISSION phase", int(_gm.get("phase")) == GameState.RoundPhase.INTERMISSION)
			_gm.start_next_round()
			_check("start_next_round -> round 2 in place", int(_gm.get("round_no")) == 2 and int(_gm.get("phase")) == GameState.RoundPhase.ROUND)
			_check("Main scene NOT swapped away", is_instance_valid(_main) and _main.is_inside_tree() and _main.get_node_or_null("HUD") != null, "inside_tree=%s" % str(_main.is_inside_tree()))
			# Teleport ECHO left so the player stays left of the midline
			# (avoids an A3 counter mine polluting the mine count).
			_echo.set("global_position", Vector2(400, 360))
			_player.set("global_position", Vector2(320, 360))
			_freeze_echo()
			_step = 4
		4:
			# Round 2 top-up: 10 rapid left slashes (11 decayed R1 + 10
			# fresh = 21 weighted >= 20, side_bias stays 1.0). A3 holds
			# the single R2 slot for now — that is expected.
			_freeze_echo()
			var echo_pos2: Vector2 = (_echo as Node2D).global_position
			for i in 10:
				_left_slash(echo_pos2)
			_pr.recompute_metrics()
			var pt = _pr.get_profile()
			_check("R2: top-up weighted >= 20", float(pt.sample_counts.get("weighted_attacks", 0.0)) >= 20.0, "weighted=%s" % str(float(pt.sample_counts.get("weighted_attacks", 0.0))))
			_check("R2: side_bias still 1.0", float(pt.side_bias) > 0.99, "side_bias=%s" % str(float(pt.side_bias)))
			var ad0: Object = _ai_adaptations()
			print("DEMO TRACE post-topup: round=%s aggr=%.2f armed=%s trig=%s" % [
				str(_gm.get_round()), float(pt.aggression_index),
				str(ad0.get_armed_names() if ad0 != null else []),
				str(ad0.get("_trigger_time") if ad0 != null else {})])
			# Baseline mine count before the idle wait: A1 has not armed yet
			# and A3 plants no mines without a midline crossing (avoided
			# by the teleport), so this must be 0 — the armed check below
			# asserts the DELTA, i.e. mines from THIS arming, not leftovers.
			_baseline_mines = _mine_count()
			_r2_deadline_msec = Time.get_ticks_msec() + 55000
			_next_attack_msec = Time.get_ticks_msec() + 2000
			_step = 5
		5:
			# Idle: STOP attacking. Aggression falls to 0, A3 disarms after
			# its 10 s hold, and A1 (trigger still holds) takes the slot
			# and places its mines. No attacks in flight, so the mines
			# cannot be triggered before they are counted.
			_freeze_echo()
			_heal_both()
			if Time.get_ticks_msec() >= _next_attack_msec:
				_next_attack_msec = Time.get_ticks_msec() + 2000
				_pr.recompute_metrics()
				var pd = _pr.get_profile()
				var ad: Object = _ai_adaptations()
				var dt: Dictionary = ad.get("_disarm_timer") if ad != null else {}
				print("DEMO TRACE t=%ds aggr=%.2f A3_armed=%s A1_armed=%s weighted=%.1f A3_disarm_timer=%.1f" % [
					int(Time.get_ticks_msec() / 1000) % 1000, float(pd.aggression_index),
					str(bool(ad.is_armed("A3")) if ad != null else false),
					str(bool(ad.is_armed("A1")) if ad != null else false),
					float(pd.sample_counts.get("weighted_attacks", 0.0)),
					float(dt.get("A3", -1.0))])
			if _a1_armed():
				# Capture everything NOW, before anything else can touch
				# the freshly placed mines.
				_pr.recompute_metrics()
				var p2 = _pr.get_profile()
				_obs_armed = _a1_armed()
				_obs_mines = _mine_count()
				_obs_mines_delta = _obs_mines - _baseline_mines
				_obs_bias = float(p2.side_bias)
				_obs_weighted = float(p2.sample_counts.get("weighted_attacks", 0.0))
				_obs_notes = _notes_side_bias_line()
				var banner: Label = _hud.get("_banner") as Label
				_obs_banner = String(banner.text) if banner != null else ""
				_check("R2: SIDE SNARE armed", _obs_armed)
				_check("R2: mines spawned by THIS arming", _obs_mines_delta >= 2, "mines=%d baseline=%d" % [_obs_mines, _baseline_mines])
				_check("R2: side_bias still >= 0.70", _obs_bias >= 0.70, "side_bias=%s" % str(_obs_bias))
				_check("R2: weighted attacks >= 20", _obs_weighted >= 20.0, "weighted=%s" % str(_obs_weighted))
				_check("R2: NOTES line shows ARMED", "ARMED" in _obs_notes, "notes='%s'" % _obs_notes)
				_check("R2: banner announced SIDE SNARE", "SIDE SNARE" in _obs_banner, "banner='%s'" % _obs_banner)
				_step = 6
			elif Time.get_ticks_msec() > _r2_deadline_msec:
				_pr.recompute_metrics()
				var p3 = _pr.get_profile()
				print("TEST FAIL: SIDE SNARE never armed in R2 (side_bias=%s weighted=%s armed=%s mines=%d)" % [
					str(float(p3.side_bias)), str(float(p3.sample_counts.get("weighted_attacks", 0.0))),
					str(_a1_armed()), _mine_count()])
				_failed += 1
				_finish()
				return true
		6:
			_finish()
			return true
	return false


func _finish() -> void:
	_done = true
	print("DEMO RESULT: %d passed, %d failed (frames=%d) | R1 side_bias=%s weighted=%s | R2 armed=%s mines=%d (baseline %d, delta %d) side_bias=%s weighted=%s notes='%s' banner='%s'" % [
		_passed, _failed, _frame, str(_r1_bias), str(_r1_weighted),
		str(_obs_armed), _obs_mines, _baseline_mines, _obs_mines_delta, str(_obs_bias), str(_obs_weighted), _obs_notes, _obs_banner])
	quit(0 if _failed == 0 else 1)
