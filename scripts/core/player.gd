# player.gd — the player fighter (GDD §4 numbers are locked).
# Move 260 px/s, slash 8 dmg / 90 px / 90 deg / 0.35 s cd, dash 140 px /
# 1.2 s cd / 0.18 s i-frames, HP 100, 60 ms hit-stop on a landed slash,
# floating damage numbers. Damage intake, slow (trap) and stagger (parry).
class_name Player
extends CharacterBody2D

signal hp_changed(hp: int, max_hp: int)
signal died
signal slashed
signal dashed
signal damaged(amount: int, source: int)

const SPEED := 260.0
const MAX_HP := 100
const BODY_RADIUS := 16.0
const SLASH_DAMAGE := 8
const SLASH_RANGE := 90.0
const SLASH_ARC_DEG := 90.0
const SLASH_COOLDOWN := 0.35
const DASH_DISTANCE := 140.0
const DASH_COOLDOWN := 1.2
const DASH_IFRAMES := 0.18
const DASH_TIME := 0.12
const SLOW_FACTOR := 0.5

const COLOR_BODY := Color(0.18, 0.88, 1.0)
const COLOR_BODY_DARK := Color(0.05, 0.35, 0.45)
const COLOR_DAMAGE := Color(1.0, 0.35, 0.4)
const COLOR_SLASH_FX := Color(0.18, 0.88, 1.0, 0.55)

var hp: int = MAX_HP
var facing := Vector2.RIGHT
var alive := true
var slash_cd := 0.0
var dash_cd := 0.0
var dash_time := 0.0
var dash_dir := Vector2.ZERO
var iframes := 0.0
var slow_timer := 0.0
var stagger_timer := 0.0
## Engine-time (seconds) of the most recent slash — TrapMine reads this via
## the `slashed` signal instead; kept for debug/proof surfaces.
var last_attack_time := 0.0

var _input: InputManager
var _arena: Arena
var _echo: Node
var _gm: Node
var _slash_fx_timer := 0.0
var _slash_fx_angle := 0.0
var _blink_phase := 0.0
var _move_sample_timer := 0.0

func _ready() -> void:
	add_to_group("player")
	_ensure_refs()
	_gm = get_node_or_null("/root/GameManager")
	if _gm != null and _gm.has_method("register_player"):
		_gm.register_player(self)

## Group lookups cannot run once in _ready: _ready fires in tree order, so
## a node whose _ready runs before its sibling's has not joined its group
## yet (Player._ready runs before Echo._ready — _echo would stay null
## forever). Refresh lazily wherever the refs are used.
func _ensure_refs() -> void:
	if _input == null or not is_instance_valid(_input):
		_input = get_tree().get_first_node_in_group("input_manager") as InputManager
	if _arena == null or not is_instance_valid(_arena):
		_arena = get_tree().get_first_node_in_group("arena") as Arena
	if _echo == null or not is_instance_valid(_echo):
		_echo = get_tree().get_first_node_in_group("echo")

func reset_for_round(spawn_pos: Vector2) -> void:
	hp = MAX_HP
	global_position = spawn_pos
	velocity = Vector2.ZERO
	facing = Vector2.RIGHT
	alive = true
	slash_cd = 0.0
	dash_cd = 0.0
	dash_time = 0.0
	iframes = 0.0
	slow_timer = 0.0
	stagger_timer = 0.0
	_slash_fx_timer = 0.0
	hp_changed.emit(hp, MAX_HP)

func _physics_process(delta: float) -> void:
	_ensure_refs()
	if _gm != null and int(_gm.get("phase")) != GameState.RoundPhase.ROUND:
		velocity = Vector2.ZERO
		return
	if not alive:
		velocity = Vector2.ZERO
		return
	slash_cd = maxf(0.0, slash_cd - delta)
	dash_cd = maxf(0.0, dash_cd - delta)
	iframes = maxf(0.0, iframes - delta)
	slow_timer = maxf(0.0, slow_timer - delta)
	stagger_timer = maxf(0.0, stagger_timer - delta)
	_slash_fx_timer = maxf(0.0, _slash_fx_timer - delta)
	_blink_phase += delta
	_tick_move_sample(delta)

	if stagger_timer > 0.0:
		# Parry stagger: cannot move or attack (GDD §8 A4).
		velocity = Vector2.ZERO
		move_and_slide()
		global_position = _arena.clamp_to_arena(global_position, BODY_RADIUS) if _arena != null else global_position
		queue_redraw()
		return

	if dash_time > 0.0:
		dash_time -= delta
		velocity = dash_dir * (DASH_DISTANCE / DASH_TIME)
		move_and_slide()
	else:
		var dir := Vector2.ZERO
		if _input != null:
			dir = _input.get_move_vector()
		if dir != Vector2.ZERO:
			facing = dir.normalized()
		var speed := SPEED * (SLOW_FACTOR if slow_timer > 0.0 else 1.0)
		velocity = dir * speed
		move_and_slide()
		if _input != null:
			if _input.is_action_just_pressed("slash"):
				try_slash()
			if _input.is_action_just_pressed("dash"):
				try_dash()
	if _arena != null:
		global_position = _arena.clamp_to_arena(global_position, BODY_RADIUS)
	queue_redraw()

func try_slash() -> void:
	_ensure_refs()
	if not alive or slash_cd > 0.0 or stagger_timer > 0.0:
		return
	if _gm != null and int(_gm.get("phase")) != GameState.RoundPhase.ROUND:
		return
	slash_cd = SLASH_COOLDOWN
	if _input != null:
		facing = _input.get_slash_direction(global_position)
	_slash_fx_timer = 0.15
	_slash_fx_angle = facing.angle()
	last_attack_time = Time.get_ticks_msec() / 1000.0
	slashed.emit()
	# Resolve the hit FIRST so the ATTACK event carries the true `hit`
	# value (GDD §7.1) — the recorder must never see a pre-resolution guess.
	var would_hit := false
	var parried := false
	if _echo != null and bool(_echo.get("alive")):
		var to_echo: Vector2 = (_echo as Node2D).global_position - global_position
		var dist := to_echo.length()
		if dist <= SLASH_RANGE and dist >= 0.001:
			var angle := absf(wrapf(to_echo.angle() - facing.angle(), -PI, PI))
			if angle <= deg_to_rad(SLASH_ARC_DEG * 0.5):
				if _arena == null or not _arena.blocks_slash(global_position, (_echo as Node2D).global_position):
					would_hit = true
					if _echo.has_method("is_parry_active") and _echo.is_parry_active():
						parried = true
	_record_event(GameEvents.make_attack(
		_round_time(), _attack_side(), _distance_to_echo(), would_hit and not parried, _current_round()
	))
	if parried:
		# A4 RHYTHM PARRY: attack lands in the parry window — 0 damage,
		# player staggered 0.8 s (GDD §8 A4).
		apply_stagger(0.8)
		GameState.spawn_floating_text(get_parent(), (_echo as Node2D).global_position + Vector2(0, -30), "PARRIED", Color(0.4, 0.7, 1.0), 18)
		_record_event(GameEvents.make_stagger(_round_time(), "PARRY", _current_round()))
		return
	if not would_hit:
		return
	var to_echo2: Vector2 = (_echo as Node2D).global_position - global_position
	var side := GameState.side_from_delta(-to_echo2) # player pos relative to ECHO
	var dealt := 0
	if _gm != null and _gm.has_method("apply_damage"):
		dealt = _gm.apply_damage(_echo, SLASH_DAMAGE, side, GameState.DamageSource.SLASH)
	else:
		dealt = _echo.take_damage(SLASH_DAMAGE, GameState.DamageSource.SLASH)
	if dealt > 0 and _gm != null and _gm.has_method("hit_stop"):
		_gm.hit_stop()

func try_dash() -> void:
	_ensure_refs()
	if not alive or dash_cd > 0.0 or stagger_timer > 0.0:
		return
	if _gm != null and int(_gm.get("phase")) != GameState.RoundPhase.ROUND:
		return
	dash_cd = DASH_COOLDOWN
	dash_dir = facing
	if _input != null:
		dash_dir = _input.get_dash_direction(global_position)
	if dash_dir == Vector2.ZERO:
		dash_dir = facing
	dash_dir = dash_dir.normalized()
	dash_time = DASH_TIME
	iframes = maxf(iframes, DASH_IFRAMES)
	dashed.emit()
	_record_event(GameEvents.make_dodge(
		_round_time(), _telegraph_active(), _telegraph_reaction_ms(), dash_dir, _current_round()
	))

## Damage intake. Returns the damage actually applied (0 while i-frames are up
## or when already dead).
func take_damage(amount: int, source: int) -> int:
	if not alive or iframes > 0.0 or amount <= 0:
		return 0
	hp = maxi(0, hp - amount)
	hp_changed.emit(hp, MAX_HP)
	damaged.emit(amount, source)
	GameState.spawn_damage_number(get_parent(), global_position + Vector2(0, -28), amount, COLOR_DAMAGE)
	_record_event(GameEvents.make_damage_taken(_round_time(), _damage_source_name(source), _current_round()))
	if hp <= 0:
		alive = false
		died.emit()
		if _gm != null and _gm.has_method("on_player_defeated"):
			_gm.on_player_defeated()
	return amount

func apply_slow(duration: float) -> void:
	slow_timer = maxf(slow_timer, duration)

func apply_stagger(duration: float) -> void:
	stagger_timer = maxf(stagger_timer, duration)

func is_dashing() -> bool:
	return dash_time > 0.0

func get_hp_fraction() -> float:
	return float(hp) / float(MAX_HP)

# --- recorder plumbing (no-ops until Swarm B's PatternRecorder lands) ---

## MOVE_SAMPLE every 0.5 s (GDD §7.1). Swarm A owns the sampling — the
## recorder only stores what it is given. The echo_dist_px / player_x
## extras are required for retreat_share (see events.gd).
func _tick_move_sample(delta: float) -> void:
	_move_sample_timer -= delta
	if _move_sample_timer > 0.0:
		return
	_move_sample_timer = GameEvents.METRIC_TICK_S
	if _echo == null or not (_echo is Node2D) or _arena == null:
		return
	var to_echo: Vector2 = (_echo as Node2D).global_position - global_position
	var dist := to_echo.length()
	var move := Vector2.ZERO
	if _input != null:
		move = _input.get_move_vector()
	var moving_toward := false
	if move != Vector2.ZERO and dist > 1.0:
		moving_toward = move.normalized().dot(to_echo.normalized()) > 0.0
	_record_event(GameEvents.make_move_sample(
		_round_time(), _arena.zone_of(global_position), moving_toward,
		dist, global_position.x, _current_round()
	))

func _record_event(event: Dictionary) -> void:
	var recorder := get_node_or_null("/root/PatternRecorder")
	if recorder != null and recorder.has_method("record_event"):
		recorder.record_event(event)

func _round_time() -> float:
	if _gm != null and _gm.has_method("get_round_time"):
		return _gm.get_round_time()
	return 0.0

func _current_round() -> int:
	if _gm != null and _gm.has_method("get_round"):
		return _gm.get_round()
	return 1

func _distance_to_echo() -> float:
	if _echo == null or not (_echo is Node2D):
		return -1.0
	return global_position.distance_to((_echo as Node2D).global_position)

func _attack_side() -> int:
	if _echo == null or not (_echo is Node2D):
		return GameState.Side.NONE
	return GameState.side_from_delta(global_position - (_echo as Node2D).global_position)

func _telegraph_active() -> bool:
	if _echo != null and _echo.has_method("get_telegraph_info"):
		return bool(_echo.get_telegraph_info().get("active", false))
	return false

func _telegraph_reaction_ms() -> float:
	if _echo == null or not _echo.has_method("get_telegraph_info"):
		return -1.0
	var info: Dictionary = _echo.get_telegraph_info()
	if not bool(info.get("active", false)):
		return -1.0
	var appeared_at: float = float(info.get("appeared_at", -1.0))
	if appeared_at < 0.0:
		return -1.0
	return (Time.get_ticks_msec() / 1000.0 - appeared_at) * 1000.0

func _damage_source_name(source: int) -> String:
	match source:
		GameState.DamageSource.SLASH:
			return "SLASH"
		GameState.DamageSource.HEAVY_SLASH:
			return "SLASH"
		GameState.DamageSource.TRAP:
			return "TRAP"
		GameState.DamageSource.COUNTER:
			return "COUNTER"
	return "SLASH"

func _draw() -> void:
	# I-frame blink.
	if iframes > 0.0 and int(_blink_phase * 20.0) % 2 == 0:
		return
	# Body: cyan circle + direction wedge.
	draw_circle(Vector2.ZERO, BODY_RADIUS, COLOR_BODY_DARK)
	draw_arc(Vector2.ZERO, BODY_RADIUS, 0.0, TAU, 32, COLOR_BODY, 2.5)
	var tip := facing * (BODY_RADIUS + 8.0)
	var left := facing.rotated(deg_to_rad(140.0)) * BODY_RADIUS * 0.7
	var right := facing.rotated(deg_to_rad(-140.0)) * BODY_RADIUS * 0.7
	draw_colored_polygon(PackedVector2Array([tip, left, right]), COLOR_BODY)
	# Slow tint ring (trap slow, GDD §8 A1).
	if slow_timer > 0.0:
		draw_arc(Vector2.ZERO, BODY_RADIUS + 5.0, 0.0, TAU, 32, Color(1.0, 0.65, 0.1, 0.8), 2.0)
	# Stagger stars (parry stagger).
	if stagger_timer > 0.0:
		draw_arc(Vector2.ZERO, BODY_RADIUS + 5.0, 0.0, TAU, 32, Color(0.4, 0.7, 1.0, 0.9), 2.0)
	# Slash arc swipe effect.
	if _slash_fx_timer > 0.0:
		var half := deg_to_rad(SLASH_ARC_DEG * 0.5)
		var pts := PackedVector2Array([Vector2.ZERO])
		for i in range(13):
			var a := _slash_fx_angle - half + (2.0 * half) * float(i) / 12.0
			pts.append(Vector2(cos(a), sin(a)) * SLASH_RANGE)
		draw_colored_polygon(pts, COLOR_SLASH_FX)
		draw_arc(Vector2.ZERO, SLASH_RANGE, _slash_fx_angle - half, _slash_fx_angle + half, 24, Color(0.7, 1.0, 1.0, 0.9), 3.0)
