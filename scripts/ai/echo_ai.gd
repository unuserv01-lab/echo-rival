# echo_ai.gd — EchoAI decision layer (GDD §6/§8, MODULES.md §4).
#
# Called by Swarm A's echo_base.gd every tick. Receives the live HabitProfile
# and returns one action Dictionary:
#   {"action": "APPROACH"|"RETREAT"|"SLASH"|"DASH"|"TELEGRAPH"|"FAKE_TELEGRAPH"
#            |"PARRY"|"PLACE_MINES"|"LURE"|"IDLE",
#    "target": Vector2, "telegraph_kind": "REAL"|"FAKE",
#    ...optional extras: "mine_positions", "counter", "spawn_mine_behind_player"}
#
# Expected state Dictionaries (missing keys fall back to safe defaults):
#   echo_state:   {"pos": Vector2, "hp": float, "round": int,
#                  "round_time": float, "slash_cooldown": float (opt),
#                  "pillars": Array[Rect2] (opt)}
#   player_state: {"pos": Vector2, "hp": float,
#                  "dodged_during_fake": bool (opt),
#                  "dodge_landing": Vector2 (opt)}
#
# Priority each tick (highest first):
#   1. A2 punish — player dodged during a fake telegraph: dash to the dodge
#      landing point, then slash.
#   2. A3 counter — player crossed the midline during a lure: counter slash
#      (18 dmg, applied by Swarm A) + trap mine behind the player.
#   3. A3 lure — retreat to / hold at the far edge point.
#   4. A1 mines — place 2 trap mines when Adaptations requests them.
#   5. A4 parry — raise the parry in the ±0.125 s window on the predicted beat.
#   6. Base behavior — approach, slash in range, telegraph at 4–6 s cadence
#      when within 220 px, retreat when low HP.
#
# Signals re-emit Adaptations' arm/disarm events so Swarm A/C only need to
# listen to EchoAI (the MODULES.md §4 contract).
class_name EchoAI
extends RefCounted

signal adaptation_armed(adaptation_name: String, detail: String)
signal adaptation_disarmed(adaptation_name: String)

const LOW_HP_RETREAT := 30.0
const SLASH_RANGE := 90.0  # GDD §4: body slash range is 90 px — decide at the same range or ECHO whiffs at 91–100 px and burns its cooldown.
const TELEGRAPH_RANGE := 220.0
const TELEGRAPH_CADENCE_MIN := 4.0
const TELEGRAPH_CADENCE_MAX := 6.0
const ARENA_MARGIN := 30.0

var adaptations: Adaptations

var _telegraph_timer: float = 4.0
var _punish_phase: int = 0  # 0 = none, 1 = dash to landing point, 2 = slash
var _punish_target: Vector2 = Vector2.ZERO
var _punish_timer: float = 0.0
const PUNISH_SLASH_RANGE := 50.0   # slash once ECHO is this close to the landing point
const PUNISH_TIMEOUT_S := 1.5     # give up the punish if it takes longer than this


func _init() -> void:
	adaptations = Adaptations.new()
	adaptations.adaptation_armed.connect(
		func(n: String, d: String) -> void: adaptation_armed.emit(n, d))
	adaptations.adaptation_disarmed.connect(
		func(n: String) -> void: adaptation_disarmed.emit(n))


func decide(delta: float, echo_state: Dictionary, player_state: Dictionary,
		profile: HabitProfile) -> Dictionary:
	var echo_pos: Vector2 = echo_state.get("pos", Vector2.ZERO)
	var echo_hp: float = float(echo_state.get("hp", 100.0))
	var round_no: int = int(echo_state.get("round", 1))
	var round_time: float = float(echo_state.get("round_time", 0.0))
	var player_pos: Vector2 = player_state.get("pos", Vector2.ZERO)
	var pillars: Array = echo_state.get("pillars", [])

	adaptations.update(delta, profile, round_no, echo_pos, player_pos, round_time, pillars)

	# A2 punish input: Swarm A flags a dodge that happened during a fake.
	if bool(player_state.get("dodged_during_fake", false)):
		var landing: Vector2 = player_state.get("dodge_landing", player_pos)
		adaptations.notify_player_dodged_during_fake(landing)

	# 1. A2 punish: dash to the dodge landing point, then slash once close.
	# The dash repeats each tick until ECHO arrives (Swarm A's echo_base
	# treats a repeated DASH to the same target as continuing the dash);
	# the slash only fires once ECHO is within PUNISH_SLASH_RANGE, so the
	# dash has real travel time instead of lasting a single tick.
	if _punish_phase == 0 and adaptations.has_punish_pending():
		_punish_target = adaptations.take_punish_target()
		if _punish_target != Vector2.INF:
			_punish_phase = 1
			_punish_timer = PUNISH_TIMEOUT_S
	if _punish_phase == 1:
		_punish_timer -= delta
		if _punish_timer <= 0.0:
			_punish_phase = 0  # gave up — do not chase forever
		elif echo_pos.distance_to(_punish_target) <= PUNISH_SLASH_RANGE:
			_punish_phase = 2
		else:
			return _action("DASH", _punish_target)
	if _punish_phase == 2:
		_punish_phase = 0
		return _action("SLASH", player_pos)

	# 2. A3 counter: player crossed the midline chasing the lure.
	if adaptations.is_armed("A3") and adaptations.take_lure_counter():
		return {"action": "SLASH", "target": player_pos, "telegraph_kind": "REAL",
			"counter": true, "spawn_mine_behind_player": true}

	# 3. A3 lure: retreat to / hold at the far edge point.
	if adaptations.is_armed("A3"):
		var lure_state: String = adaptations.get_lure_state()
		if lure_state == "RETREATING" or lure_state == "HOLDING":
			return _action("LURE", adaptations.get_lure_target())

	# 4. A1 mines: place 2 trap mines when requested.
	if adaptations.is_armed("A1") and adaptations.a1_mine_request_pending():
		adaptations.a1_take_mine_request()
		var positions: Array = adaptations.a1_get_mine_positions(echo_pos, profile.dominant_side)
		# Swarm A spawns the mines and calls adaptations.notify_mines_placed().
		var target: Vector2 = positions[0] if not positions.is_empty() else echo_pos
		return {"action": "PLACE_MINES", "target": target, "telegraph_kind": "REAL",
			"mine_positions": positions}

	# 5. A4 parry: raise the parry on the predicted beat.
	if adaptations.is_armed("A4") and adaptations.is_parry_window_open(round_time, profile):
		return _action("PARRY", echo_pos)

	# 6. Base behavior.
	var to_player: Vector2 = player_pos - echo_pos
	var dist := to_player.length()

	if echo_hp < LOW_HP_RETREAT and dist < 200.0:
		var away: Vector2 = echo_pos - to_player.normalized() * 140.0
		away.x = clampf(away.x, ARENA_MARGIN, GameEvents.ARENA_W - ARENA_MARGIN)
		away.y = clampf(away.y, ARENA_MARGIN, GameEvents.ARENA_H - ARENA_MARGIN)
		return _action("RETREAT", away)

	_telegraph_timer -= delta
	if dist <= TELEGRAPH_RANGE and _telegraph_timer <= 0.0:
		_telegraph_timer = randf_range(TELEGRAPH_CADENCE_MIN, TELEGRAPH_CADENCE_MAX)
		var kind := "REAL"
		if adaptations.is_armed("A2"):
			kind = adaptations.next_telegraph_kind()
		var action := "TELEGRAPH"
		if kind == "FAKE":
			action = "FAKE_TELEGRAPH"
		return {"action": action, "target": player_pos, "telegraph_kind": kind}

	if dist <= SLASH_RANGE:
		var slash_cd: float = float(echo_state.get("slash_cooldown", 0.0))
		if slash_cd <= 0.0:
			return _action("SLASH", player_pos)
		return _action("IDLE", echo_pos)

	return _action("APPROACH", player_pos)


func _action(action_name: String, target: Vector2) -> Dictionary:
	return {"action": action_name, "target": target, "telegraph_kind": "REAL"}


func get_armed_names() -> Array[String]:
	return adaptations.get_armed_names()
