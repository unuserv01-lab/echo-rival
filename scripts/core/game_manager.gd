# game_manager.gd — AUTOLOAD "GameManager" (Swarm A owns).
# Round flow, HP bookkeeping, score (GDD §10), win/lose/restart, hit-stop.
# Frozen interface (MODULES.md §4):
#   signals: round_started(round_no), round_ended(won, reason),
#            run_ended(victory, final_score), adaptation_announced(text)
#   apply_damage(target, base_amount, side) -> int
#   add_score(points), get_score(), get_round(), get_time_left()
# MIRROR defense weights (GDD §9.1) are applied in apply_damage() when
# Round 5 runs with a frozen HabitProfile; until Swarm B lands
# PatternRecorder.freeze_for_boss(), base damage is applied as-is.
# High-score persistence is Swarm C's high_score.gd — it listens to
# run_ended(); this file never touches user://highscore.save.
extends Node

signal round_started(round_no: int)
signal round_ended(won: bool, reason: String)
signal run_ended(victory: bool, final_score: int)
signal adaptation_announced(text: String)
signal score_changed(new_score: int)
signal phase_changed(new_phase: int)
signal proof_mode_changed(enabled: bool)

const ROUND_WIN_POINTS := 500
const NO_DAMAGE_BONUS := 250
const MIRROR_WIN_POINTS := 1000
const STREAK_MULTIPLIER := 1.5
const HIT_STOP_SECONDS := 0.06
const TOTAL_ROUNDS := 5

var phase: int = GameState.RoundPhase.TITLE
var round_no := 1
var score := 0
var win_streak := 0
var proof_mode := false
var player_hp := 100
var echo_hp := 100
## 0..1 fraction of dash readiness (1 = ready). Read by the HUD dash pip
## (hud.gd looks for "dash_cooldown_frac" / "dash_ready_frac").
var dash_cooldown_frac := 1.0

var _round_manager: Node = null
var _player: Node = null
var _echo: Node = null
var _mirror_profile: Variant = null # HabitProfile, frozen at Round 5 start
var _paused_phase: int = GameState.RoundPhase.ROUND
var _no_damage_taken := true
var _hit_stop_active := false
## Pending end-of-frame scene change (see _schedule_scene_change): the
## target scene + the phase it was scheduled for. Cancelled the moment the
## flow advances in place (start_round), so a same-frame start_next_round()
## — e.g. the headless sim driving win -> next round synchronously — never
## gets its scene yanked away underneath it.
var _pending_scene_path := ""
var _pending_scene_phase := -1

func _ready() -> void:
	# Must keep running while the tree is paused so P can resume.
	process_mode = Node.PROCESS_MODE_ALWAYS

func _physics_process(_delta: float) -> void:
	if _player != null and is_instance_valid(_player):
		var cd := float(_player.get("dash_cd"))
		dash_cooldown_frac = clampf(1.0 - cd / 1.2, 0.0, 1.0)
	var input := get_tree().get_first_node_in_group("input_manager")
	if input == null or not input.has_method("is_action_just_pressed"):
		return
	if input.is_action_just_pressed("pause"):
		toggle_pause()
	if input.is_action_just_pressed("proof_mode"):
		proof_mode = not proof_mode
		proof_mode_changed.emit(proof_mode)
	if input.is_action_just_pressed("restart"):
		request_restart()
	if phase == GameState.RoundPhase.INTERMISSION:
		# Intermission is skippable (GDD §6): R/Enter or a slash skips it.
		if input.is_action_just_pressed("slash"):
			if _round_manager != null and _round_manager.has_method("skip_intermission"):
				_round_manager.skip_intermission()

# --- registration (called by scene nodes in their _ready) ---

func register_round_manager(rm: Node) -> void:
	_round_manager = rm

func register_player(p: Node) -> void:
	_player = p
	player_hp = int(p.get("hp"))
	if p.has_signal("hp_changed") and not p.hp_changed.is_connected(_on_player_hp_changed):
		p.hp_changed.connect(_on_player_hp_changed)
	if p.has_signal("damaged") and not p.damaged.is_connected(_on_player_damaged):
		p.damaged.connect(_on_player_damaged)

func register_echo(e: Node) -> void:
	_echo = e
	echo_hp = int(e.get("hp"))
	if e.has_signal("hp_changed") and not e.hp_changed.is_connected(_on_echo_hp_changed):
		e.hp_changed.connect(_on_echo_hp_changed)

func _on_player_hp_changed(hp: int, _max_hp: int) -> void:
	player_hp = hp

func _on_echo_hp_changed(hp: int, _max_hp: int) -> void:
	echo_hp = hp

func _on_player_damaged(_amount: int, _source: int) -> void:
	_no_damage_taken = false

# --- run / round flow (GDD §2, §6, §11) ---

func start_run() -> void:
	get_tree().paused = false
	score = 0
	win_streak = 0
	round_no = 1
	_mirror_profile = null
	_reset_recorder()
	score_changed.emit(score)
	if get_node_or_null("/root/Main") == null:
		# Called from a menu scene (game over / victory / title): there is
		# no RoundManager to start a round with. Go to Main (deferred —
		# this can be reached from GameManager._physics_process) and let
		# main.gd auto-start the run there (it calls start_run() again once
		# the scene is loaded, and then Main IS present).
		_cancel_pending_scene()
		_schedule_scene_change("res://scenes/main.tscn")
		return
	start_round(1)

func start_round(n: int) -> void:
	_cancel_pending_scene()
	round_no = n
	_no_damage_taken = true
	phase = GameState.RoundPhase.ROUND
	phase_changed.emit(phase)
	# Keep the recorder's round (decay + event stamping) in sync.
	var recorder := get_node_or_null("/root/PatternRecorder")
	if recorder != null and recorder.has_method("set_round"):
		recorder.set_round(n)
	if n == TOTAL_ROUNDS:
		_freeze_mirror_profile()
	if _round_manager != null and _round_manager.has_method("start_round"):
		_round_manager.start_round(n)
	round_started.emit(n)

func end_round(won: bool, reason: String) -> void:
	if phase != GameState.RoundPhase.ROUND:
		return
	var score_before := score
	if won:
		var pts := ROUND_WIN_POINTS
		if win_streak >= 1:
			# Flat x1.5 on the +500 only, from the 2nd consecutive win.
			# Never stacks: x1.5 whether the streak is 2 or 5 (GDD §10).
			pts = int(round(float(pts) * STREAK_MULTIPLIER))
		win_streak += 1
		add_score(pts)
		if _no_damage_taken:
			add_score(NO_DAMAGE_BONUS)
	else:
		win_streak = 0
	# ROUND_END event (GDD §7.1). The recorder advances its round on this.
	var recorder := get_node_or_null("/root/PatternRecorder")
	if recorder != null and recorder.has_method("record_event"):
		recorder.record_event(GameEvents.make_round_end(round_no, float(player_hp), score - score_before))
	round_ended.emit(won, reason)
	if won:
		if round_no >= TOTAL_ROUNDS:
			add_score(MIRROR_WIN_POINTS)
			phase = GameState.RoundPhase.VICTORY
			phase_changed.emit(phase)
			run_ended.emit(true, score)
			_schedule_scene_change("res://scenes/menus/victory.tscn")
		else:
			phase = GameState.RoundPhase.INTERMISSION
			phase_changed.emit(phase)
			if _round_manager != null and _round_manager.has_method("start_intermission"):
				_round_manager.start_intermission()
			_schedule_scene_change("res://scenes/menus/intermission.tscn")
	else:
		# Lose a round = run over immediately (GDD §2).
		phase = GameState.RoundPhase.GAME_OVER
		phase_changed.emit(phase)
		run_ended.emit(false, score)
		_schedule_scene_change("res://scenes/menus/game_over.tscn")

func on_player_defeated() -> void:
	if phase == GameState.RoundPhase.ROUND:
		end_round(false, "hp")

func on_echo_defeated() -> void:
	if phase == GameState.RoundPhase.ROUND:
		end_round(true, "ko")

func on_timer_expired() -> void:
	if phase != GameState.RoundPhase.ROUND:
		return
	# Win the round by having MORE HP than ECHO at timeout (GDD §2).
	# A tie is not "more" — it is a loss.
	if player_hp > echo_hp:
		end_round(true, "timeout")
	else:
		end_round(false, "timeout")

func on_intermission_finished() -> void:
	if phase != GameState.RoundPhase.INTERMISSION:
		return
	if _round_manager != null and _round_manager.has_method("cancel_intermission"):
		_round_manager.cancel_intermission()
	start_round(round_no + 1)

## Advance from intermission to the next round. Called by Swarm C's
## intermission menu (CONTINUE button / its 8 s timer). Works in both
## intermission presentations: if the Main scene is still loaded, advance
## in place; if the menu replaced the scene, go back to Main and let
## main.gd continue the run from the INTERMISSION phase.
func start_next_round() -> void:
	if phase != GameState.RoundPhase.INTERMISSION:
		return
	if get_node_or_null("/root/Main") != null:
		on_intermission_finished()
	else:
		get_tree().change_scene_to_file("res://scenes/main.tscn")

## R restarts ONLY on game-over / victory / intermission / pause screens —
## never mid-round (GDD §11).
func request_restart() -> void:
	match phase:
		GameState.RoundPhase.GAME_OVER, GameState.RoundPhase.VICTORY, GameState.RoundPhase.INTERMISSION, GameState.RoundPhase.PAUSED:
			start_run()

func toggle_pause() -> void:
	if phase == GameState.RoundPhase.ROUND or phase == GameState.RoundPhase.INTERMISSION:
		if get_tree().paused:
			# Paused externally (e.g. the HUD pause button, which pauses
			# the tree without going through here): adopt it into
			# GameManager state so the next P resumes cleanly instead of
			# fighting it. (The pause menu's own visibility is C's side;
			# its RESUME button unpauses and this state self-heals.)
			_paused_phase = phase
			phase = GameState.RoundPhase.PAUSED
			phase_changed.emit(phase)
			return
		_paused_phase = phase
		phase = GameState.RoundPhase.PAUSED
		phase_changed.emit(phase)
		get_tree().paused = true
	elif phase == GameState.RoundPhase.PAUSED:
		phase = _paused_phase
		phase_changed.emit(phase)
		get_tree().paused = false

func quit_to_title() -> void:
	get_tree().paused = false
	phase = GameState.RoundPhase.TITLE
	phase_changed.emit(phase)
	_cancel_pending_scene()
	_schedule_scene_change("res://scenes/menus/title.tscn")

## Deferred scene change, guarded by the phase it was scheduled for.
## end_round() can fire from inside a physics callback (a slash resolving
## into a KO), where an immediate scene swap is unsafe — so the swap runs
## at end of frame, and only if the flow has not already advanced in place
## (start_next_round / start_round cancel it first).
func _schedule_scene_change(path: String) -> void:
	var current := get_tree().current_scene
	if current != null and current.scene_file_path == path:
		return
	_pending_scene_path = path
	_pending_scene_phase = phase
	call_deferred("_apply_pending_scene")

func _apply_pending_scene() -> void:
	if _pending_scene_path == "" or phase != _pending_scene_phase:
		_pending_scene_path = ""
		_pending_scene_phase = -1
		return
	var path := _pending_scene_path
	_pending_scene_path = ""
	_pending_scene_phase = -1
	get_tree().change_scene_to_file(path)

func _cancel_pending_scene() -> void:
	_pending_scene_path = ""
	_pending_scene_phase = -1

## The HabitProfile frozen at Round 5 start (GDD §9.2 "habits broken" needs
## this baseline). Null before Round 5 / after a run reset.
func get_frozen_profile() -> Variant:
	return _mirror_profile

# --- scoring (GDD §10) ---

func add_score(points: int) -> void:
	score += points
	score_changed.emit(score)

func get_score() -> int:
	return score

func get_round() -> int:
	return round_no

func get_time_left() -> float:
	if _round_manager != null and _round_manager.has_method("get_time_left"):
		return _round_manager.get_time_left()
	return 0.0

## Round time elapsed in seconds (for recorder event timestamps, GDD §7.1).
func get_round_time() -> float:
	if _round_manager != null and _round_manager.has_method("get_round_time"):
		return _round_manager.get_round_time()
	return 0.0

func get_player_hp() -> int:
	return player_hp

func get_echo_hp() -> int:
	return echo_hp

func is_mirror_round() -> bool:
	return round_no == TOTAL_ROUNDS

## Damage pipeline (frozen signature). `source` is an optional 4th argument
## (default SLASH) so the recorder can log DAMAGE_TAKEN correctly; calls
## with the 3 frozen arguments still match the contract.
## Returns the damage actually applied (0 if the target is i-framing/dead).
func apply_damage(target: Node, base_amount: int, side: int, source: int = GameState.DamageSource.SLASH) -> int:
	if target == null or not is_instance_valid(target):
		return 0
	if not target.has_method("take_damage"):
		return 0
	var amount := base_amount
	if round_no == TOTAL_ROUNDS and target == _echo and _mirror_profile != null:
		amount = _mirror_damage(base_amount, side)
	var dealt: int = target.take_damage(amount, source)
	if dealt > 0 and target == _echo:
		add_score(dealt * 10) # 10 points per damage point (GDD §10).
	return dealt

## MIRROR defense weights (GDD §9.1): damage from the player's dominant side
## is reduced 80% (x0.2); from the rarest side increased 50% (x1.5); minimum 1.
func _mirror_damage(base_amount: int, side: int) -> int:
	var profile: Variant = _mirror_profile
	if profile == null:
		return base_amount
	var dominant: int = int(profile.get("dominant_side"))
	var rarest: int = int(profile.get("rarest_side"))
	var modifier := 1.0
	if side == dominant:
		modifier = 0.2
	elif side == rarest:
		modifier = 1.5
	return maxi(1, int(round(float(base_amount) * modifier)))

func announce(text: String) -> void:
	adaptation_announced.emit(text)

## 60 ms hit-stop on a landed slash (GDD §4/§12).
func hit_stop() -> void:
	if _hit_stop_active:
		return
	_hit_stop_active = true
	Engine.time_scale = 0.0
	await get_tree().create_timer(HIT_STOP_SECONDS, true, false, true).timeout
	Engine.time_scale = 1.0
	_hit_stop_active = false

## Screen shake (juice, GDD §12) — forwarded to Main's camera.
func shake(strength: float, duration: float) -> void:
	var main := get_node_or_null("/root/Main")
	if main != null and main.has_method("shake"):
		main.shake(strength, duration)

func _reset_recorder() -> void:
	var recorder := get_node_or_null("/root/PatternRecorder")
	if recorder != null and recorder.has_method("reset_run"):
		recorder.reset_run()

func _freeze_mirror_profile() -> void:
	var recorder := get_node_or_null("/root/PatternRecorder")
	if recorder != null and recorder.has_method("freeze_for_boss"):
		_mirror_profile = recorder.freeze_for_boss()
	else:
		_mirror_profile = null
