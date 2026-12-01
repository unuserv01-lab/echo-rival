# input_manager.gd — one funnel for keyboard + mouse + touch (GDD §3).
# Actions use the PLAIN names from Swarm C's UiInputActions (move_left/right/
# up/down, slash, dash, pause, restart, proof_mode) — the same InputMap
# actions touch_controls.gd writes via Input.action_press(), so keyboard,
# mouse and touch all feed the same action events and the pattern recorder
# never knows which device was used. Actions are built at runtime here (and
# in UiInputActions.ensure()); both only ADD missing actions/events, so the
# two setups never conflict and project.godot needs no [input] entries.
# Frozen interface (MODULES.md §4):
#   get_move_vector() -> Vector2
#   is_action_just_pressed(action: String) -> bool
#     actions: "move" | "slash" | "dash" | "pause" | "restart" | "proof_mode"
#   is_touch_active() -> bool
class_name InputManager
extends Node

# Virtual (touch) button state — a second feed route if a touch UI calls
# these methods directly instead of Input.action_press().
var _touch_move := Vector2.ZERO
var _touch_active := false
var _virt_held: Dictionary = {}
var _virt_just: Dictionary = {}
var _facing := Vector2.RIGHT
var _prev_move_nonzero := false

func _ready() -> void:
	add_to_group("input_manager")
	_ensure_input_actions()

func _ensure_input_actions() -> void:
	_add_action("move_left", [KEY_A, KEY_LEFT])
	_add_action("move_right", [KEY_D, KEY_RIGHT])
	_add_action("move_up", [KEY_W, KEY_UP])
	_add_action("move_down", [KEY_S, KEY_DOWN])
	_add_action("slash", [KEY_J, KEY_Z], [MOUSE_BUTTON_LEFT])
	_add_action("dash", [KEY_K, KEY_X, KEY_SPACE], [MOUSE_BUTTON_RIGHT])
	_add_action("pause", [KEY_P, KEY_ESCAPE])
	_add_action("restart", [KEY_R, KEY_ENTER])
	_add_action("proof_mode", [KEY_F3])

func _add_action(action_name: String, keys: Array, mouse_buttons: Array = []) -> void:
	if not InputMap.has_action(action_name):
		InputMap.add_action(action_name)
	for key in keys:
		var ev := InputEventKey.new()
		# Physical keycode throughout (matches UiInputActions.ensure()).
		ev.physical_keycode = key
		if not _action_has_event(action_name, ev):
			InputMap.action_add_event(action_name, ev)
	for button in mouse_buttons:
		var mev := InputEventMouseButton.new()
		mev.button_index = button
		if not _action_has_event(action_name, mev):
			InputMap.action_add_event(action_name, mev)

func _action_has_event(action_name: String, ev: InputEvent) -> bool:
	for existing in InputMap.action_get_events(action_name):
		if existing.as_text() == ev.as_text():
			return true
	return false

func _input(event: InputEvent) -> void:
	if event is InputEventScreenTouch or event is InputEventScreenDrag:
		_touch_active = true

## --- Touch API (called by scripts/ui/touch_controls.gd, Swarm C) ---

func set_touch_move(v: Vector2) -> void:
	_touch_active = true
	_touch_move = v.limit_length(1.0)

func touch_press(action: String) -> void:
	_touch_active = true
	_virt_held[action] = true
	_virt_just[action] = true

func touch_release(action: String) -> void:
	_virt_held[action] = false

func is_touch_active() -> bool:
	return _touch_active

## --- Polling API (used by Player / EchoBase / GameManager) ---

## Mouse position in WORLD coordinates (not viewport coords — the camera
## shakes, so a raw viewport position would jitter the aim).
func _mouse_world_pos() -> Vector2:
	return get_viewport().get_canvas_transform().affine_inverse() * get_viewport().get_mouse_position()

func get_move_vector() -> Vector2:
	var v := Vector2.ZERO
	# 1. Touch joystick wins when active.
	if _touch_move.length() > 0.05:
		v = _touch_move
	else:
		# 2. Keyboard.
		var x := Input.get_axis("move_left", "move_right")
		var y := Input.get_axis("move_up", "move_down")
		v = Vector2(x, y)
		if v.length() > 1.0:
			v = v.normalized()
		# 3. Hold left mouse button = move toward cursor (GDD §3).
		if v == Vector2.ZERO and Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT):
			var player := get_tree().get_first_node_in_group("player")
			if player != null and player is Node2D:
				var to_cursor := _mouse_world_pos() - (player as Node2D).global_position
				if to_cursor.length() > 24.0:
					v = to_cursor.normalized()
	if v != Vector2.ZERO:
		_facing = v.normalized()
	return v

func is_action_pressed(action: String) -> bool:
	if action == "move":
		return get_move_vector() != Vector2.ZERO
	if bool(_virt_held.get(action, false)):
		return true
	return Input.is_action_pressed(action)

func is_action_just_pressed(action: String) -> bool:
	if action == "move":
		var now := get_move_vector() != Vector2.ZERO
		var just := now and not _prev_move_nonzero
		_prev_move_nonzero = now
		return just
	if _consume_virt_just(action):
		return true
	return Input.is_action_just_pressed(action)

func _consume_virt_just(action: String) -> bool:
	if bool(_virt_just.get(action, false)):
		_virt_just[action] = false
		return true
	return false

## Aim direction for a slash/dash from `from_pos`. Mouse (button currently
## held — a click is a slash/dash toward the cursor) wins; otherwise the
## current facing / movement direction.
func get_slash_direction(from_pos: Vector2) -> Vector2:
	if Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT):
		var to_cursor := _mouse_world_pos() - from_pos
		if to_cursor.length() > 4.0:
			return to_cursor.normalized()
	return _facing

func get_dash_direction(from_pos: Vector2) -> Vector2:
	if Input.is_mouse_button_pressed(MOUSE_BUTTON_RIGHT):
		var to_cursor := _mouse_world_pos() - from_pos
		if to_cursor.length() > 4.0:
			return to_cursor.normalized()
	var move := get_move_vector()
	if move != Vector2.ZERO:
		return move.normalized()
	return _facing

func get_facing() -> Vector2:
	return _facing
