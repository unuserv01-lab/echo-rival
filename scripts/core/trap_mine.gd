# trap_mine.gd — SIDE SNARE / LURE trap mine (GDD §8 A1, A3).
# Amber diamond, 60 px trigger radius. Triggers when the player is inside
# the radius AND attacks: 12 damage + 0.8 s slow. Persists 12 s or until
# triggered. Mines are always visible (fair). The DECISION of when/where to
# place mines belongs to Swarm B — this node only exposes arm/trigger/fade.
class_name TrapMine
extends Node2D

signal triggered(mine: TrapMine)
signal expired(mine: TrapMine)

const TRIGGER_RADIUS := 60.0
const LIFETIME := 12.0
const DAMAGE := 12
const SLOW_DURATION := 0.8
const FADE_OUT_SECONDS := 1.0
const EXPLODE_FX_SECONDS := 0.25

const COLOR_MINE := Color(1.0, 0.65, 0.1)
const COLOR_TRIGGER := Color(1.0, 0.85, 0.3)

var armed := false

var _lifetime := LIFETIME
var _fading := false
var _fade_timer := 0.0
var _exploding := false
var _explode_timer := 0.0
var _elapsed := 0.0
var _player: Node = null

func _ready() -> void:
	add_to_group("trap_mine")

## Arm the mine at `pos` (world coordinates). Starts the 12 s lifetime.
func arm(pos: Vector2) -> void:
	global_position = pos
	armed = true
	_lifetime = LIFETIME
	_player = get_tree().get_first_node_in_group("player")
	if _player != null and _player.has_signal("slashed"):
		_player.slashed.connect(_on_player_slashed)

## Disarm fade (GDD §8 A1): when the trigger no longer holds, live mines
## fade out within 1 s and are not re-armed.
func fade_out() -> void:
	if _exploding:
		return
	armed = false
	_fading = true
	_fade_timer = FADE_OUT_SECONDS

func _process(delta: float) -> void:
	_elapsed += delta
	if _exploding:
		_explode_timer -= delta
		queue_redraw()
		if _explode_timer <= 0.0:
			queue_free()
		return
	if _fading:
		_fade_timer -= delta
		modulate.a = clampf(_fade_timer / FADE_OUT_SECONDS, 0.0, 1.0)
		queue_redraw()
		if _fade_timer <= 0.0:
			queue_free()
		return
	if armed:
		_lifetime -= delta
		queue_redraw()
		if _lifetime <= 0.0:
			armed = false
			expired.emit(self)
			queue_free()

func _on_player_slashed() -> void:
	if not armed or _fading or _exploding:
		return
	if _player == null or not is_instance_valid(_player) or not (_player is Node2D):
		return
	if global_position.distance_to((_player as Node2D).global_position) <= TRIGGER_RADIUS:
		_trigger()

func _trigger() -> void:
	armed = false
	_exploding = true
	_explode_timer = EXPLODE_FX_SECONDS
	triggered.emit(self)
	var gm := get_node_or_null("/root/GameManager")
	if _player != null and is_instance_valid(_player):
		var side := GameState.side_from_delta((_player as Node2D).global_position - global_position)
		if gm != null and gm.has_method("apply_damage"):
			gm.apply_damage(_player, DAMAGE, side, GameState.DamageSource.TRAP)
		elif _player.has_method("take_damage"):
			_player.take_damage(DAMAGE, GameState.DamageSource.TRAP)
		if _player.has_method("apply_slow"):
			_player.apply_slow(SLOW_DURATION)
	if gm != null and gm.has_method("shake"):
		gm.shake(6.0, 0.15)

func _draw() -> void:
	if _exploding:
		# Blast ring.
		var t := 1.0 - _explode_timer / EXPLODE_FX_SECONDS
		draw_arc(Vector2.ZERO, 10.0 + 60.0 * t, 0.0, TAU, 32, Color(1.0, 0.65, 0.1, 1.0 - t), 3.0)
		draw_circle(Vector2.ZERO, 14.0 * (1.0 - t) + 4.0, Color(1.0, 0.8, 0.3, 1.0 - t))
		return
	# Amber diamond, gently pulsing so it reads as live.
	var pulse := 1.0 + 0.12 * sin(_elapsed * 5.0)
	var r := 13.0 * pulse
	var diamond := PackedVector2Array([
		Vector2(0, -r), Vector2(r * 0.75, 0), Vector2(0, r), Vector2(-r * 0.75, 0),
	])
	draw_colored_polygon(diamond, Color(COLOR_MINE.r, COLOR_MINE.g, COLOR_MINE.b, 0.85))
	draw_polyline(PackedVector2Array([diamond[0], diamond[1], diamond[2], diamond[3], diamond[0]]), COLOR_TRIGGER, 2.0)
	# Trigger radius hint (faint — the player can see the danger zone).
	draw_arc(Vector2.ZERO, TRIGGER_RADIUS, 0.0, TAU, 48, Color(1.0, 0.65, 0.1, 0.10), 1.0)
	# Countdown blink in the last 3 s.
	if armed and _lifetime < 3.0 and int(_elapsed * 6.0) % 2 == 0:
		draw_circle(Vector2.ZERO, 4.0, COLOR_TRIGGER)
	else:
		draw_circle(Vector2.ZERO, 4.0, Color(1, 1, 1, 0.9))
