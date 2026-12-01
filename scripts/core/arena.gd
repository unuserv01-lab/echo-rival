# arena.gd — 1280x720 arena: bounds, 4 pillars, 3x3 zone lookup (GDD §5).
# Pillars block movement (StaticBody2D, built in _ready from the constants
# below so physics and visuals can never drift apart) and slashes
# (blocks_slash segment test — slash resolution is manual, not physics).
@tool
class_name Arena
extends Node2D

const SIZE := Vector2(1280, 720)
const PILLAR_SIZE := 80.0
const PILLAR_HALF := 40.0
const PILLAR_POSITIONS: Array[Vector2] = [
	Vector2(320, 180), Vector2(960, 180),
	Vector2(320, 540), Vector2(960, 540),
]
const PLAYER_SPAWN := Vector2(320, 360)
const ECHO_SPAWN := Vector2(960, 360)
const CENTER := Vector2(640, 360)

const BG_COLOR := Color(0.039, 0.055, 0.102) # #0A0E1A
const GRID_COLOR := Color(1, 1, 1, 0.045)
const BORDER_COLOR := Color(0.18, 0.88, 1.0, 0.9)
const PILLAR_FILL := Color(0.08, 0.10, 0.18)
const PILLAR_EDGE := Color(0.18, 0.88, 1.0, 0.85)
const CENTER_COLOR := Color(1, 1, 1, 0.35)

func _ready() -> void:
	add_to_group("arena")
	if Engine.is_editor_hint():
		return
	# One source of truth: pillar physics bodies built from PILLAR_POSITIONS.
	for pillar_pos in PILLAR_POSITIONS:
		var body := StaticBody2D.new()
		body.name = "Pillar"
		body.position = pillar_pos
		body.collision_layer = 1
		body.collision_mask = 0
		var shape := CollisionShape2D.new()
		var rect := RectangleShape2D.new()
		rect.size = Vector2(PILLAR_SIZE, PILLAR_SIZE)
		shape.shape = rect
		body.add_child(shape)
		add_child(body)

## 3x3 zone lookup for the pattern recorder (GDD §5/§7). Zones are
## (col, row) with col 0=left, 2=right; row 0=top, 2=bottom.
func zone_of(pos: Vector2) -> Vector2i:
	var col := clampi(int(pos.x / (SIZE.x / 3.0)), 0, 2)
	var row := clampi(int(pos.y / (SIZE.y / 3.0)), 0, 2)
	return Vector2i(col, row)

func zone_rect(zone: Vector2i) -> Rect2:
	var cell := Vector2(SIZE.x / 3.0, SIZE.y / 3.0)
	return Rect2(Vector2(zone) * cell, cell)

func get_pillar_rects() -> Array[Rect2]:
	var rects: Array[Rect2] = []
	for pillar_pos in PILLAR_POSITIONS:
		rects.append(Rect2(pillar_pos - Vector2(PILLAR_HALF, PILLAR_HALF), Vector2(PILLAR_SIZE, PILLAR_SIZE)))
	return rects

## True if a point is inside the arena and at least `margin` px clear of every
## pillar (used when placing trap mines — GDD §8 A1).
func is_point_clear(pos: Vector2, margin: float = 0.0) -> bool:
	if pos.x < margin or pos.x > SIZE.x - margin or pos.y < margin or pos.y > SIZE.y - margin:
		return false
	for rect in get_pillar_rects():
		if rect.grow(margin).has_point(pos):
			return false
	return true

## Clamp a position (circle of `radius`) inside the arena bounds.
func clamp_to_arena(pos: Vector2, radius: float = 0.0) -> Vector2:
	return Vector2(
		clampf(pos.x, radius, SIZE.x - radius),
		clampf(pos.y, radius, SIZE.y - radius)
	)

## True if the segment from->to crosses any pillar (slashes are blocked).
func blocks_slash(from_pos: Vector2, to_pos: Vector2) -> bool:
	for rect in get_pillar_rects():
		if _segment_intersects_rect(from_pos, to_pos, rect):
			return true
	return false

# Liang-Barsky segment vs axis-aligned rect test.
func _segment_intersects_rect(a: Vector2, b: Vector2, rect: Rect2) -> bool:
	var d := b - a
	var t0 := 0.0
	var t1 := 1.0
	var p := [-d.x, d.x, -d.y, d.y]
	var q := [a.x - rect.position.x, rect.end.x - a.x, a.y - rect.position.y, rect.end.y - a.y]
	for i in 4:
		if absf(p[i]) < 0.00001:
			if q[i] < 0.0:
				return false
		else:
			var t: float = float(q[i]) / float(p[i])
			if p[i] < 0.0:
				t0 = maxf(t0, t)
			else:
				t1 = minf(t1, t)
			if t0 > t1:
				return false
	return true

func _draw() -> void:
	# Background.
	draw_rect(Rect2(Vector2.ZERO, SIZE), BG_COLOR)
	# Faint grid lines.
	var step := 160.0
	var x := step
	while x < SIZE.x:
		draw_line(Vector2(x, 0), Vector2(x, SIZE.y), GRID_COLOR, 1.0)
		x += step
	var y := step
	while y < SIZE.y:
		draw_line(Vector2(0, y), Vector2(SIZE.x, y), GRID_COLOR, 1.0)
		y += step
	# Neon border.
	draw_rect(Rect2(Vector2.ZERO, SIZE), BORDER_COLOR, false, 3.0)
	# Center mark (visual anchor for the LURE, GDD §5).
	draw_arc(CENTER, 10.0, 0.0, TAU, 24, CENTER_COLOR, 2.0)
	draw_circle(CENTER, 2.5, CENTER_COLOR)
	# Pillars: dark slabs with neon edges.
	for pillar_pos in PILLAR_POSITIONS:
		var rect := Rect2(pillar_pos - Vector2(PILLAR_HALF, PILLAR_HALF), Vector2(PILLAR_SIZE, PILLAR_SIZE))
		draw_rect(rect, PILLAR_FILL)
		draw_rect(rect, PILLAR_EDGE, false, 2.0)
