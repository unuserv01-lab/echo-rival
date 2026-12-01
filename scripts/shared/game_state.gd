# game_state.gd — shared enums + small shared helpers (Swarm A owns).
# Frozen contract: RoundPhase, Side, DamageSource enums (MODULES.md §4).
class_name GameState
extends RefCounted

enum RoundPhase { TITLE, ROUND, INTERMISSION, GAME_OVER, VICTORY, PAUSED }
enum Side { LEFT, RIGHT, ABOVE, BELOW, NONE }
enum DamageSource { SLASH, HEAVY_SLASH, TRAP, COUNTER }

## Side of `delta` (a position relative to a reference point, e.g. player pos
## minus ECHO pos). Dominant axis wins; ties favour the horizontal axis.
static func side_from_delta(delta: Vector2) -> int:
	if delta.length() < 1.0:
		return Side.NONE
	if absf(delta.x) >= absf(delta.y):
		return Side.LEFT if delta.x < 0.0 else Side.RIGHT
	return Side.ABOVE if delta.y < 0.0 else Side.BELOW

static func side_vector(side: int) -> Vector2:
	match side:
		Side.LEFT:
			return Vector2.LEFT
		Side.RIGHT:
			return Vector2.RIGHT
		Side.ABOVE:
			return Vector2.UP
		Side.BELOW:
			return Vector2.DOWN
	return Vector2.ZERO

static func opposite_side(side: int) -> int:
	match side:
		Side.LEFT:
			return Side.RIGHT
		Side.RIGHT:
			return Side.LEFT
		Side.ABOVE:
			return Side.BELOW
		Side.BELOW:
			return Side.ABOVE
	return Side.NONE

static func side_name(side: int) -> String:
	match side:
		Side.LEFT:
			return "LEFT"
		Side.RIGHT:
			return "RIGHT"
		Side.ABOVE:
			return "ABOVE"
		Side.BELOW:
			return "BELOW"
	return "NONE"

## Floating combat text in world space. `parent` should be a Node2D at the
## arena origin (e.g. Main). Auto-frees after the tween.
static func spawn_floating_text(parent: Node, pos: Vector2, text: String, color: Color, font_size: int = 20) -> void:
	if parent == null:
		return
	var label := Label.new()
	label.text = text
	label.add_theme_font_size_override("font_size", font_size)
	label.add_theme_color_override("font_color", color)
	label.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.9))
	label.add_theme_constant_override("outline_size", 4)
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	label.z_index = 100
	# Centre the text roughly on the hit point.
	label.position = pos + Vector2(-12, -24)
	parent.add_child(label)
	var tween := label.create_tween()
	tween.set_parallel(true)
	tween.tween_property(label, "position:y", label.position.y - 44.0, 0.7).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	tween.tween_property(label, "modulate:a", 0.0, 0.7).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	tween.chain().tween_callback(label.queue_free)

## Floating damage number (GDD §4/§12: damage numbers float above the hit target).
static func spawn_damage_number(parent: Node, pos: Vector2, amount: int, color: Color) -> void:
	spawn_floating_text(parent, pos, str(amount), color, 20)
