# telegraph.gd — visible wind-up before ECHO's heavy slash (GDD §8.0).
# Real: red cone, 0.6 s wind-up, then ECHO commits a heavy slash (12 dmg,
# 110 px). Fake: amber, 0.45 s, then nothing happens. Visual only — pillars
# do not block telegraphs. Only one telegraph can be active at a time; that
# is enforced by EchoBase.start_telegraph().
class_name Telegraph
extends Node2D

signal windup_finished(kind: String)

const REAL_WINDUP := 0.6
const FAKE_WINDUP := 0.45
const CONE_RANGE := 110.0
const CONE_HALF_ANGLE_DEG := 25.0

const COLOR_REAL := Color(1.0, 0.15, 0.25)
const COLOR_FAKE := Color(1.0, 0.65, 0.1)

var kind := "REAL"
var source: Node2D = null

var _timer := 0.0
var _windup := REAL_WINDUP
var _finished := false
var _elapsed := 0.0

func _ready() -> void:
	add_to_group("telegraph")

func setup(p_kind: String, p_source: Node2D) -> void:
	kind = p_kind
	source = p_source
	_windup = REAL_WINDUP if kind == "REAL" else FAKE_WINDUP
	_timer = _windup
	if source != null:
		global_position = source.global_position

func _process(delta: float) -> void:
	if _finished:
		return
	if source == null or not is_instance_valid(source):
		queue_free()
		return
	global_position = source.global_position
	_timer -= delta
	_elapsed += delta
	queue_redraw()
	if _timer <= 0.0:
		_finished = true
		windup_finished.emit(kind)
		queue_free()

func get_progress() -> float:
	if _windup <= 0.0:
		return 1.0
	return clampf(1.0 - _timer / _windup, 0.0, 1.0)

func _aim_direction() -> Vector2:
	var player := get_tree().get_first_node_in_group("player")
	if player == null or not (player is Node2D):
		return Vector2.RIGHT
	var dir := (player as Node2D).global_position - global_position
	if dir.length() < 1.0:
		return Vector2.RIGHT
	return dir.normalized()

func _draw() -> void:
	var dir := _aim_direction()
	var half := deg_to_rad(CONE_HALF_ANGLE_DEG)
	var base_color := COLOR_REAL if kind == "REAL" else COLOR_FAKE
	# Alpha ramps up as the wind-up completes — the danger reads louder.
	var alpha := 0.30 + 0.45 * get_progress()
	var fill := Color(base_color.r, base_color.g, base_color.b, alpha * 0.55)
	var edge := Color(base_color.r, base_color.g, base_color.b, alpha)
	var left := dir.rotated(-half) * CONE_RANGE
	var right := dir.rotated(half) * CONE_RANGE
	draw_colored_polygon(PackedVector2Array([Vector2.ZERO, left, right]), fill)
	draw_line(Vector2.ZERO, left, edge, 2.5)
	draw_line(Vector2.ZERO, right, edge, 2.5)
	draw_arc(Vector2.ZERO, CONE_RANGE, dir.angle() - half, dir.angle() + half, 20, edge, 2.5)
	# Pulsing ring on the source while winding up.
	var pulse := 0.5 + 0.5 * sin(_elapsed * 18.0)
	draw_arc(Vector2.ZERO, 20.0 + 4.0 * pulse, 0.0, TAU, 24, Color(base_color.r, base_color.g, base_color.b, 0.35 + 0.4 * pulse), 2.0)
