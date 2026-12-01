# UiInputActions — runtime InputMap setup for ECHO//RIVAL (Swarm C).
#
# Why runtime instead of project.godot [input]: Swarm A owns InputManager and
# may still reshape the action set; this helper only ADDS actions that are
# missing, so it never conflicts with project.godot entries or with A's work.
# Every C script calls UiInputActions.ensure() in _ready before reading input.
# Actions: move_left/right/up/down, slash, dash, pause, restart, proof_mode.
class_name UiInputActions


static func ensure() -> void:
	_add_key_action("move_left", [KEY_A, KEY_LEFT])
	_add_key_action("move_right", [KEY_D, KEY_RIGHT])
	_add_key_action("move_up", [KEY_W, KEY_UP])
	_add_key_action("move_down", [KEY_S, KEY_DOWN])
	_add_key_action("slash", [KEY_J, KEY_Z])
	_add_key_action("dash", [KEY_K, KEY_X, KEY_SPACE])
	_add_key_action("pause", [KEY_P, KEY_ESCAPE])
	_add_key_action("restart", [KEY_R])
	_add_key_action("proof_mode", [KEY_F3])


static func _add_key_action(action_name: String, keys: Array) -> void:
	if not InputMap.has_action(action_name):
		InputMap.add_action(action_name)
	for key in keys:
		var already := false
		for ev in InputMap.action_get_events(action_name):
			if ev is InputEventKey and ev.physical_keycode == key:
				already = true
				break
		if not already:
			var kev := InputEventKey.new()
			kev.physical_keycode = key
			InputMap.action_add_event(action_name, kev)


# Move vector from keyboard actions (touch joystick writes to the same
# actions via Input.action_press, so callers need only this one source).
static func get_move_vector() -> Vector2:
	var v := Vector2.ZERO
	v.x = Input.get_axis("move_left", "move_right")
	v.y = Input.get_axis("move_up", "move_down")
	return v.limit_length(1.0)
