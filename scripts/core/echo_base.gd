# echo_base.gd — ECHO / MIRROR body (GDD §4 numbers are locked).
# Same kit as the player; speed from the difficulty table (Swarm B's
# scripts/ai/difficulty.gd if it exists yet, else the hardcoded table below).
# Brain: calls EchoAI.decide() when scripts/ai/echo_ai.gd + PatternRecorder
# exist; otherwise a stub ("approach + slash", real telegraphs on the 4-6 s
# cadence) so the game is playable on day 1. The stub and the real AI share
# one action-dict format (MODULES.md §4) so the swap is a no-op for the body.
# Swarm B owns the DECISION of when to telegraph / place mines / parry /
# lure — this file only exposes the body verbs: start_telegraph(),
# spawn_mine_at(), raise_parry(), perform_counter_slash().
class_name EchoBase
extends CharacterBody2D

signal hp_changed(hp: int, max_hp: int)
signal died
signal slashed
signal dashed
signal telegraph_started(kind: String)
signal telegraph_finished(kind: String)
## Forwarded from EchoAI (Swarm B): an adaptation armed/disarmed. The HUD
## banner (via GameManager.announce) and ECHO'S NOTES listen to these —
## EchoAI itself is a RefCounted, not a tree node, so nothing in the scene
## tree could hear it until this body re-emits it (integration fix).
signal adaptation_armed(adaptation_name: String, detail: String)
signal adaptation_disarmed(adaptation_name: String)

const MAX_HP := 100
const MIRROR_MAX_HP := 150
const BODY_RADIUS := 16.0
const SLASH_DAMAGE := 8
const MIRROR_SLASH_DAMAGE := 10
const SLASH_RANGE := 90.0
const SLASH_ARC_DEG := 90.0
const SLASH_COOLDOWN := 0.45
const MIRROR_SLASH_COOLDOWN := 0.40
const DASH_DISTANCE := 140.0
const DASH_COOLDOWN := 1.5
const MIRROR_DASH_COOLDOWN := 1.2
const DASH_IFRAMES := 0.18
const DASH_TIME := 0.12
const HEAVY_SLASH_DAMAGE := 12
const HEAVY_SLASH_RANGE := 110.0
const COUNTER_SLASH_DAMAGE := 18
const TELEGRAPH_MIN_INTERVAL := 4.0
const TELEGRAPH_MAX_INTERVAL := 6.0
const TELEGRAPH_RANGE := 220.0
# Hardcoded speed table (GDD §4) — used until Swarm B's difficulty.gd lands.
const SPEED_TABLE: Array[int] = [240, 240, 250, 260]
const MIRROR_SPEED := 260

const COLOR_BODY := Color(1.0, 0.25, 0.65)
const COLOR_BODY_DARK := Color(0.45, 0.05, 0.30)
const COLOR_MIRROR := Color(1, 1, 1)
const COLOR_DAMAGE := Color(1.0, 0.85, 0.3)
const COLOR_SLASH_FX := Color(1.0, 0.25, 0.65, 0.55)

var is_mirror := false
var hp: int = MAX_HP
var max_hp: int = MAX_HP
var speed := 240.0
var facing := Vector2.LEFT
var alive := true
var slash_cd := 0.0
var dash_cd := 0.0
var dash_time := 0.0
var dash_dir := Vector2.ZERO
var iframes := 0.0
var parry_timer := 0.0
var active_telegraph: Telegraph = null
## Engine-time (seconds) the most recent telegraph appeared; -1 if none yet.
## The player reads this for DODGE reaction_ms (GDD §7.1).
var last_telegraph_appeared_at := -1.0

var _player: Node
var _arena: Arena
var _gm: Node
var _ai: Object = null # EchoAI instance, when Swarm B lands it
var _difficulty: Object = null # Difficulty instance, when Swarm B lands it
var _telegraph_timer := 3.0
var _slash_fx_timer := 0.0
var _slash_fx_angle := 0.0
var _rng := RandomNumberGenerator.new()
# A2 punish input (EchoAI reads this via player_state): the player dashed
# while a FAKE telegraph was active. One-shot — cleared after each decide().
var _dodged_during_fake := false
var _dodge_landing := Vector2.ZERO

func _ready() -> void:
	add_to_group("echo")
	_rng.randomize()
	_ensure_refs()
	_gm = get_node_or_null("/root/GameManager")
	if _gm != null and _gm.has_method("register_echo"):
		_gm.register_echo(self)
	_load_difficulty()
	_load_ai()

## See Player._ensure_refs: group lookups must refresh lazily because
## _ready fires in tree order. The `dashed` connection lives here too so a
## reordered scene can never silently lose the A2 punish input.
func _ensure_refs() -> void:
	if _player == null or not is_instance_valid(_player):
		_player = get_tree().get_first_node_in_group("player")
	if _arena == null or not is_instance_valid(_arena):
		_arena = get_tree().get_first_node_in_group("arena") as Arena
	if _player != null and _player.has_signal("dashed"):
		if not (_player as Object).dashed.is_connected(_on_player_dashed):
			(_player as Object).dashed.connect(_on_player_dashed)

## Swarm B's difficulty.gd (scripts/ai/difficulty.gd) — picked up live when
## it appears. Falls back to the hardcoded SPEED_TABLE; never crashes if
## the script exists but lacks the expected method.
func _load_difficulty() -> void:
	if not ResourceLoader.exists("res://scripts/ai/difficulty.gd"):
		return
	var script: GDScript = load("res://scripts/ai/difficulty.gd")
	if script == null or not script.can_instantiate():
		return
	var instance: Object = script.new()
	if instance.has_method("get_echo_speed"):
		_difficulty = instance

func _load_ai() -> void:
	if not ResourceLoader.exists("res://scripts/ai/echo_ai.gd"):
		return
	var script: GDScript = load("res://scripts/ai/echo_ai.gd")
	if script == null or not script.can_instantiate():
		return
	var instance: Object = script.new()
	if instance.has_method("decide"):
		_ai = instance
		# Forward EchoAI's adaptation signals into the scene tree (see the
		# signal declarations above): HUD banner + ECHO'S NOTES listen here.
		if instance.has_signal("adaptation_armed"):
			instance.adaptation_armed.connect(_on_ai_adaptation_armed)
		if instance.has_signal("adaptation_disarmed"):
			instance.adaptation_disarmed.connect(_on_ai_adaptation_disarmed)

func _on_ai_adaptation_armed(adaptation_name: String, detail: String) -> void:
	adaptation_armed.emit(adaptation_name, detail)
	if _gm != null and _gm.has_method("announce"):
		_gm.announce(detail)

func _on_ai_adaptation_disarmed(adaptation_name: String) -> void:
	adaptation_disarmed.emit(adaptation_name)

func speed_for_round(round_no: int) -> float:
	if is_mirror:
		return float(MIRROR_SPEED)
	if _difficulty != null:
		return float(_difficulty.get_echo_speed(round_no))
	return float(SPEED_TABLE[clampi(round_no - 1, 0, 3)])

func reset_for_round(spawn_pos: Vector2, round_no: int, mirror: bool) -> void:
	is_mirror = mirror
	max_hp = MIRROR_MAX_HP if mirror else MAX_HP
	hp = max_hp
	global_position = spawn_pos
	velocity = Vector2.ZERO
	facing = Vector2.LEFT
	alive = true
	speed = speed_for_round(round_no)
	slash_cd = 0.0
	dash_cd = 0.0
	dash_time = 0.0
	iframes = 0.0
	parry_timer = 0.0
	_clear_telegraph()
	last_telegraph_appeared_at = -1.0
	_telegraph_timer = randf_range(2.0, 4.0)
	_slash_fx_timer = 0.0
	hp_changed.emit(hp, max_hp)

func _physics_process(delta: float) -> void:
	_ensure_refs()
	if _gm != null and int(_gm.get("phase")) != GameState.RoundPhase.ROUND:
		velocity = Vector2.ZERO
		return
	if not alive or _player == null or not (_player is Node2D):
		velocity = Vector2.ZERO
		return
	slash_cd = maxf(0.0, slash_cd - delta)
	dash_cd = maxf(0.0, dash_cd - delta)
	iframes = maxf(0.0, iframes - delta)
	parry_timer = maxf(0.0, parry_timer - delta)
	_slash_fx_timer = maxf(0.0, _slash_fx_timer - delta)

	if dash_time > 0.0:
		dash_time -= delta
		velocity = dash_dir * (DASH_DISTANCE / DASH_TIME)
		move_and_slide()
	else:
		var action := _decide(delta)
		_execute_action(action, delta)
	if _arena != null:
		global_position = _arena.clamp_to_arena(global_position, BODY_RADIUS)
	queue_redraw()

## One decision per physics frame, in the frozen EchoAI dict format.
## Returns {"action": ..., "target": Vector2, "telegraph_kind": "REAL"|"FAKE"}.
func _decide(delta: float) -> Dictionary:
	if _ai != null:
		var recorder := get_node_or_null("/root/PatternRecorder")
		if recorder != null and recorder.has_method("get_profile"):
			var profile: Variant = recorder.get_profile()
			var result: Variant = _ai.decide(delta, _echo_state(), _player_state(), profile)
			_dodged_during_fake = false
			if result is Dictionary:
				return result
	return _decide_stub(delta)

func _on_player_dashed() -> void:
	# A2 punish input: a dash that happened while a FAKE telegraph was up.
	# EchoAI dashes to the dodge landing point and slashes (GDD §8 A2).
	if active_telegraph != null and active_telegraph.kind == "FAKE":
		_dodged_during_fake = true
		if _player is Node2D:
			_dodge_landing = (_player as Node2D).global_position

func _decide_stub(delta: float) -> Dictionary:
	var player_pos: Vector2 = (_player as Node2D).global_position
	var to_player := player_pos - global_position
	var dist := to_player.length()
	# Telegraph cadence (GDD §8.0): real telegraph every 4-6 s while within
	# 220 px and not retreating. Stub mode owns the cadence; when Swarm B
	# plugs in, decide() returns TELEGRAPH actions and this block is skipped.
	if active_telegraph == null:
		if dist <= TELEGRAPH_RANGE:
			_telegraph_timer -= delta
			if _telegraph_timer <= 0.0:
				_telegraph_timer = randf_range(TELEGRAPH_MIN_INTERVAL, TELEGRAPH_MAX_INTERVAL)
				return {"action": "TELEGRAPH", "target": player_pos, "telegraph_kind": "REAL"}
		else:
			_telegraph_timer = randf_range(TELEGRAPH_MIN_INTERVAL, TELEGRAPH_MAX_INTERVAL)
	if dist > 70.0:
		return {"action": "APPROACH", "target": player_pos, "telegraph_kind": "REAL"}
	if slash_cd <= 0.0:
		return {"action": "SLASH", "target": player_pos, "telegraph_kind": "REAL"}
	# Crowded: sometimes dash away to keep the stub from face-hugging.
	if dist < 60.0 and dash_cd <= 0.0 and _rng.randf() < delta * 0.6:
		return {"action": "DASH", "target": global_position - to_player.normalized() * 100.0, "telegraph_kind": "REAL"}
	return {"action": "IDLE", "target": player_pos, "telegraph_kind": "REAL"}

func _execute_action(action: Dictionary, delta: float) -> void:
	var kind := String(action.get("action", "IDLE"))
	var target: Vector2 = action.get("target", Vector2.ZERO)
	match kind:
		"APPROACH":
			_move_toward(target, delta)
		"RETREAT":
			_move_toward(global_position * 2.0 - target, delta)
		"LURE":
			# A3: retreat to / hold at the far edge point B computed.
			_move_toward(target, delta)
		"SLASH":
			_move_toward(target, delta) # keep closing while slashing
			if bool(action.get("counter", false)):
				perform_counter_slash()
			else:
				try_slash()
			if bool(action.get("spawn_mine_behind_player", false)):
				_spawn_mine_behind_player()
		"DASH":
			try_dash((target - global_position).normalized() if target != global_position else -facing)
		"TELEGRAPH":
			start_telegraph("REAL")
		"FAKE_TELEGRAPH":
			start_telegraph("FAKE")
		"PARRY":
			raise_parry(0.25)
		"PLACE_MINES":
			_place_mines(action.get("mine_positions", []))
		_:
			velocity = Vector2.ZERO
			move_and_slide()

## A1 mine placement (EchoAI decides, this body spawns). After spawning,
## B's Adaptations is told so it can re-arm on its 5 s cadence.
func _place_mines(positions: Array) -> void:
	var placed: Array = []
	for pos in positions:
		var mine := spawn_mine_at(pos)
		if mine != null:
			placed.append(mine.global_position)
	if _ai != null and _ai.get("adaptations") != null:
		var adaptations: Object = _ai.get("adaptations")
		if adaptations.has_method("notify_mines_placed"):
			adaptations.notify_mines_placed(placed)

## A3 counter follow-up: a trap mine 120 px behind the player, opposite the
## player's movement direction (GDD §8 A3).
func _spawn_mine_behind_player() -> void:
	if _player == null or not (_player is Node2D):
		return
	var dir: Vector2 = _player.get("facing")
	if dir == Vector2.ZERO:
		dir = Vector2.LEFT
	spawn_mine_at((_player as Node2D).global_position - dir.normalized() * 120.0)

func _move_toward(target: Vector2, _delta: float) -> void:
	var dir := target - global_position
	if dir.length() < 4.0:
		velocity = Vector2.ZERO
		move_and_slide()
		return
	facing = dir.normalized()
	velocity = facing * speed
	move_and_slide()

func try_slash() -> void:
	if not alive or slash_cd > 0.0:
		return
	slash_cd = MIRROR_SLASH_COOLDOWN if is_mirror else SLASH_COOLDOWN
	var player_pos: Vector2 = (_player as Node2D).global_position
	var to_player := player_pos - global_position
	if to_player.length() > 0.001:
		facing = to_player.normalized()
	_slash_fx_timer = 0.15
	_slash_fx_angle = facing.angle()
	slashed.emit()
	if _player == null or not bool(_player.get("alive")):
		return
	var dist := to_player.length()
	if dist > SLASH_RANGE or dist < 0.001:
		return
	var angle := absf(wrapf(to_player.angle() - facing.angle(), -PI, PI))
	if angle > deg_to_rad(SLASH_ARC_DEG * 0.5):
		return
	if _arena != null and _arena.blocks_slash(global_position, player_pos):
		return
	var side := GameState.side_from_delta(to_player) # ECHO pos relative to player
	var dmg := MIRROR_SLASH_DAMAGE if is_mirror else SLASH_DAMAGE
	if _gm != null and _gm.has_method("apply_damage"):
		_gm.apply_damage(_player, dmg, side, GameState.DamageSource.SLASH)

func try_dash(dir: Vector2) -> void:
	if not alive or dash_cd > 0.0:
		return
	dash_cd = MIRROR_DASH_COOLDOWN if is_mirror else DASH_COOLDOWN
	dash_dir = dir.normalized() if dir != Vector2.ZERO else -facing
	dash_time = DASH_TIME
	iframes = maxf(iframes, DASH_IFRAMES)
	dashed.emit()

## Heavy slash committed when a REAL telegraph finishes its wind-up
## (GDD §8.0): 12 dmg, 110 px range.
func perform_heavy_slash() -> void:
	if not alive or _player == null or not bool(_player.get("alive")):
		return
	var player_pos: Vector2 = (_player as Node2D).global_position
	var to_player := player_pos - global_position
	if to_player.length() > 0.001:
		facing = to_player.normalized()
	_slash_fx_timer = 0.15
	_slash_fx_angle = facing.angle()
	slashed.emit()
	if to_player.length() > HEAVY_SLASH_RANGE:
		return
	var angle := absf(wrapf(to_player.angle() - facing.angle(), -PI, PI))
	if angle > deg_to_rad(SLASH_ARC_DEG * 0.5):
		return
	if _arena != null and _arena.blocks_slash(global_position, player_pos):
		return
	var side := GameState.side_from_delta(to_player)
	if _gm != null and _gm.has_method("apply_damage"):
		_gm.apply_damage(_player, HEAVY_SLASH_DAMAGE, side, GameState.DamageSource.HEAVY_SLASH)

## A3 counter slash (GDD §8 A3): 18 damage.
func perform_counter_slash() -> void:
	if not alive or _player == null or not bool(_player.get("alive")):
		return
	var player_pos: Vector2 = (_player as Node2D).global_position
	var to_player := player_pos - global_position
	if to_player.length() > 0.001:
		facing = to_player.normalized()
	_slash_fx_timer = 0.15
	_slash_fx_angle = facing.angle()
	slashed.emit()
	if to_player.length() > SLASH_RANGE:
		return
	var angle := absf(wrapf(to_player.angle() - facing.angle(), -PI, PI))
	if angle > deg_to_rad(SLASH_ARC_DEG * 0.5):
		return
	if _arena != null and _arena.blocks_slash(global_position, player_pos):
		return
	var side := GameState.side_from_delta(to_player)
	if _gm != null and _gm.has_method("apply_damage"):
		_gm.apply_damage(_player, COUNTER_SLASH_DAMAGE, side, GameState.DamageSource.COUNTER)

## Telegraph (GDD §8.0). Only one can be active at a time; a new one never
## overlaps an active one. Returns the node, or null if one is already up.
func start_telegraph(kind: String) -> Telegraph:
	if not alive or active_telegraph != null:
		return null
	var telegraph := Telegraph.new()
	get_parent().add_child(telegraph)
	telegraph.setup(kind, self)
	telegraph.windup_finished.connect(_on_telegraph_finished)
	active_telegraph = telegraph
	last_telegraph_appeared_at = Time.get_ticks_msec() / 1000.0
	telegraph_started.emit(kind)
	return telegraph

func _on_telegraph_finished(kind: String) -> void:
	active_telegraph = null
	telegraph_finished.emit(kind)
	if kind == "REAL":
		perform_heavy_slash()
	# FAKE: nothing happens (GDD §8.0).

func _clear_telegraph() -> void:
	if active_telegraph != null and is_instance_valid(active_telegraph):
		active_telegraph.queue_free()
	active_telegraph = null

## A4 parry window (GDD §8 A4): attacks landing while active deal 0 damage
## and stagger the attacker. The player checks is_parry_active() in try_slash().
func raise_parry(window_seconds: float) -> void:
	parry_timer = maxf(parry_timer, window_seconds)

func is_parry_active() -> bool:
	return parry_timer > 0.0

## A1 trap mine placement (GDD §8 A1). Arms a mine at `pos`, nudged to the
## nearest clear spot (<= 80 px search) if it would land on a pillar or
## outside the arena. Returns the mine, or null if no clear spot exists.
func spawn_mine_at(pos: Vector2) -> TrapMine:
	if not alive or _arena == null:
		return null
	var clear_pos := _nearest_clear_spot(pos)
	if clear_pos == Vector2.INF:
		return null
	var mine := TrapMine.new()
	get_parent().add_child(mine)
	mine.arm(clear_pos)
	return mine

func _nearest_clear_spot(pos: Vector2) -> Vector2:
	if _arena.is_point_clear(pos, 40.0):
		return _arena.clamp_to_arena(pos, 16.0)
	# Search outward in 8 directions, 20 px steps, up to 80 px (GDD §8 A1).
	var dirs: Array[Vector2] = [
		Vector2(1, 0), Vector2(-1, 0), Vector2(0, 1), Vector2(0, -1),
		Vector2(1, 1).normalized(), Vector2(-1, 1).normalized(),
		Vector2(1, -1).normalized(), Vector2(-1, -1).normalized(),
	]
	for step in range(1, 5):
		for dir in dirs:
			var candidate := pos + dir * (20.0 * step)
			if _arena.is_point_clear(candidate, 40.0):
				return _arena.clamp_to_arena(candidate, 16.0)
	return Vector2.INF

## Damage intake. Returns the damage actually applied.
func take_damage(amount: int, source: int) -> int:
	if not alive or iframes > 0.0 or amount <= 0:
		return 0
	hp = maxi(0, hp - amount)
	hp_changed.emit(hp, max_hp)
	GameState.spawn_damage_number(get_parent(), global_position + Vector2(0, -28), amount, COLOR_DAMAGE)
	if hp <= 0:
		alive = false
		_clear_telegraph()
		died.emit()
		if _gm != null and _gm.has_method("on_echo_defeated"):
			_gm.on_echo_defeated()
	return amount

func get_telegraph_info() -> Dictionary:
	return {
		"active": active_telegraph != null,
		"appeared_at": last_telegraph_appeared_at,
		"kind": active_telegraph.kind if active_telegraph != null else "",
	}

func is_dashing() -> bool:
	return dash_time > 0.0

func get_hp_fraction() -> float:
	return float(hp) / float(max_hp)

## State dicts use Swarm B's EchoAI keys (echo_ai.gd header) — EchoAI reads
## them with .get() defaults, so a wrong key silently means "zero", not an
## error. Keep these keys in sync with B.
func _echo_state() -> Dictionary:
	return {
		"pos": global_position,
		"hp": float(hp),
		"round": _current_round(),
		"round_time": _round_time(),
		"slash_cooldown": slash_cd,
		"pillars": _arena.get_pillar_rects() if _arena != null else [],
	}

func _player_state() -> Dictionary:
	if _player == null or not (_player is Node2D):
		return {}
	var p := _player as Node2D
	return {
		"pos": p.global_position,
		"hp": float(int(_player.get("hp"))),
		"dodged_during_fake": _dodged_during_fake,
		"dodge_landing": _dodge_landing,
	}

func _current_round() -> int:
	if _gm != null and _gm.has_method("get_round"):
		return _gm.get_round()
	return 1

func _round_time() -> float:
	if _gm != null and _gm.has_method("get_round_time"):
		return _gm.get_round_time()
	return 0.0

func _draw() -> void:
	# Body: magenta ECHO, white ghost outline for MIRROR (GDD §9.1).
	if is_mirror:
		draw_circle(Vector2.ZERO, BODY_RADIUS, Color(1, 1, 1, 0.12))
		draw_arc(Vector2.ZERO, BODY_RADIUS, 0.0, TAU, 32, COLOR_MIRROR, 2.5)
		var tip := facing * (BODY_RADIUS + 8.0)
		var left := facing.rotated(deg_to_rad(140.0)) * BODY_RADIUS * 0.7
		var right := facing.rotated(deg_to_rad(-140.0)) * BODY_RADIUS * 0.7
		draw_colored_polygon(PackedVector2Array([tip, left, right]), Color(1, 1, 1, 0.85))
		draw_string(ThemeDB.fallback_font, Vector2(-30, -26), "MIRROR", HORIZONTAL_ALIGNMENT_CENTER, -1.0, 13, COLOR_MIRROR)
	else:
		draw_circle(Vector2.ZERO, BODY_RADIUS, COLOR_BODY_DARK)
		draw_arc(Vector2.ZERO, BODY_RADIUS, 0.0, TAU, 32, COLOR_BODY, 2.5)
		var tip2 := facing * (BODY_RADIUS + 8.0)
		var left2 := facing.rotated(deg_to_rad(140.0)) * BODY_RADIUS * 0.7
		var right2 := facing.rotated(deg_to_rad(-140.0)) * BODY_RADIUS * 0.7
		draw_colored_polygon(PackedVector2Array([tip2, left2, right2]), COLOR_BODY)
	# Parry flash (blue, GDD §8 A4).
	if is_parry_active():
		draw_arc(Vector2.ZERO, BODY_RADIUS + 5.0, 0.0, TAU, 32, Color(0.4, 0.7, 1.0, 0.95), 3.0)
	# Slash arc swipe effect.
	if _slash_fx_timer > 0.0:
		var half := deg_to_rad(SLASH_ARC_DEG * 0.5)
		var pts := PackedVector2Array([Vector2.ZERO])
		for i in range(13):
			var a := _slash_fx_angle - half + (2.0 * half) * float(i) / 12.0
			pts.append(Vector2(cos(a), sin(a)) * SLASH_RANGE)
		draw_colored_polygon(pts, COLOR_SLASH_FX)
		draw_arc(Vector2.ZERO, SLASH_RANGE, _slash_fx_angle - half, _slash_fx_angle + half, 24, Color(1.0, 0.7, 0.85, 0.9), 3.0)
