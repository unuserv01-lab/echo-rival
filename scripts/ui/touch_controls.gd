# touch_controls.gd — virtual joystick + SLASH/DASH buttons (Swarm C, GDD §3/§11).
#
# Bottom-left joystick, bottom-right SLASH / DASH buttons. Auto-hidden on
# keyboard/mouse: shown only once a touch input is seen (InputManager.
# is_touch_active() when Swarm A's autoload exists, else local detection of
# InputEventScreenTouch / InputEventScreenDrag). Touch feeds the SAME action
# events as keyboard via Input.action_press("slash"/"dash") and by writing the
# move actions, so PatternRecorder never knows which device was used.
extends CanvasLayer

var _joystick_base: Control
var _joystick_knob: Control
var _stick_center: Vector2 = Vector2.ZERO
var _stick_radius: float = 70.0
var _stick_touch_id: int = -1
var _stick_vector: Vector2 = Vector2.ZERO
var _stick_was_active: bool = false
var _touch_seen: bool = false
var _slash_btn: Button
var _dash_btn: Button


func _ready() -> void:
	UiInputActions.ensure()
	layer = 10
	visible = false
	_build_joystick()
	_build_buttons()


func _input(event: InputEvent) -> void:
	if event is InputEventScreenTouch or event is InputEventScreenDrag:
		if not _touch_seen:
			_touch_seen = true
			visible = true
		_handle_stick_event(event)


func _process(_delta: float) -> void:
	# Swarm A's InputManager is a node in the main scene (not an autoload);
	# it is the authority when present, wherever it lives in the tree.
	var im := get_node_or_null("/root/InputManager")
	if im == null:
		var scene := get_tree().current_scene
		if scene != null:
			im = scene.find_child("InputManager", true, false)
	if im != null and im.has_method("is_touch_active"):
		visible = bool(im.is_touch_active())
	elif _touch_seen:
		visible = true
	# Push the stick vector into the shared move actions every frame.
	# When the stick recentres after being used, RELEASE the actions —
	# otherwise the last pressed strength persists and the player keeps
	# drifting. Only release when the stick itself drove them: releasing
	# unconditionally every frame also clobbers keyboard / mouse /
	# scripted move presses (integration bug — the HUD is instanced in
	# Main now, so this ran during real keyboard play and stopped the
	# player dead while D was still held).
	if _stick_vector.length() <= 0.15:
		if _stick_was_active:
			for a in ["move_left", "move_right", "move_up", "move_down"]:
				Input.action_release(a)
			_stick_was_active = false
		return
	_stick_was_active = true
	if _stick_vector.length() > 0.15:
		if _stick_vector.x < -0.15:
			Input.action_press("move_left", -_stick_vector.x)
		if _stick_vector.x > 0.15:
			Input.action_press("move_right", _stick_vector.x)
		if _stick_vector.y < -0.15:
			Input.action_press("move_up", -_stick_vector.y)
		if _stick_vector.y > 0.15:
			Input.action_press("move_down", _stick_vector.y)


func _build_joystick() -> void:
	_joystick_base = Control.new()
	_joystick_base.set_anchors_preset(Control.PRESET_BOTTOM_LEFT)
	_joystick_base.position = Vector2(40, -190)
	_joystick_base.size = Vector2(160, 160)
	_joystick_base.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_joystick_base)

	var base := _StickDraw.new()
	base.kind = 0
	base.set_anchors_preset(Control.PRESET_FULL_RECT)
	_joystick_base.add_child(base)

	_joystick_knob = Control.new()
	_joystick_knob.size = Vector2(64, 64)
	_joystick_knob.position = Vector2(48, 48)
	_joystick_knob.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_joystick_base.add_child(_joystick_knob)
	var knob := _StickDraw.new()
	knob.kind = 1
	knob.set_anchors_preset(Control.PRESET_FULL_RECT)
	_joystick_knob.add_child(knob)


func _build_buttons() -> void:
	var row := HBoxContainer.new()
	row.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
	row.position = Vector2(-260, -120)
	row.size = Vector2(240, 90)
	row.add_theme_constant_override("separation", 16)
	add_child(row)

	_slash_btn = _make_action_button("SLASH", Color(0.0, 0.9, 0.9), "slash")
	row.add_child(_slash_btn)
	_dash_btn = _make_action_button("DASH", Color(1.0, 0.75, 0.2), "dash")
	row.add_child(_dash_btn)


func _make_action_button(label: String, color: Color, action: String) -> Button:
	var b := Button.new()
	b.text = label
	b.custom_minimum_size = Vector2(110, 88)
	b.add_theme_font_size_override("font_size", 20)
	b.add_theme_color_override("font_color", Color(0.04, 0.06, 0.10))
	var normal := StyleBoxFlat.new()
	normal.bg_color = color
	normal.set_corner_radius_all(12)
	normal.content_margin_left = 8
	normal.content_margin_right = 8
	b.add_theme_stylebox_override("normal", normal)
	var pressed := StyleBoxFlat.new()
	pressed.bg_color = color.darkened(0.3)
	pressed.set_corner_radius_all(12)
	b.add_theme_stylebox_override("pressed", pressed)
	b.button_down.connect(func() -> void: Input.action_press(action))
	b.button_up.connect(func() -> void: Input.action_release(action))
	return b


func _handle_stick_event(event: InputEvent) -> void:
	var base_rect := _joystick_base.get_global_rect()
	if event is InputEventScreenTouch:
		var touch := event as InputEventScreenTouch
		if touch.pressed:
			if base_rect.has_point(touch.position) and _stick_touch_id == -1:
				_stick_touch_id = touch.index
				_stick_center = base_rect.get_center()
				_update_stick(touch.position)
		elif touch.index == _stick_touch_id:
			_stick_touch_id = -1
			_stick_vector = Vector2.ZERO
			_joystick_knob.position = Vector2(48, 48)
	elif event is InputEventScreenDrag:
		var drag := event as InputEventScreenDrag
		if drag.index == _stick_touch_id:
			_update_stick(drag.position)


func _update_stick(pos: Vector2) -> void:
	var offset := pos - _stick_center
	if offset.length() > _stick_radius:
		offset = offset.normalized() * _stick_radius
	_stick_vector = offset / _stick_radius
	_joystick_knob.position = Vector2(48, 48) + offset


# Simple drawn circles for the stick (no external art).
class _StickDraw:
	extends Control

	var kind: int = 0  # 0 = base ring, 1 = knob

	func _draw() -> void:
		if kind == 0:
			draw_circle(size / 2.0, size.x / 2.0, Color(0.0, 0.9, 0.9, 0.12))
			draw_arc(size / 2.0, size.x / 2.0 - 2.0, 0, TAU, 48, Color(0.0, 0.9, 0.9, 0.6), 2.0)
		else:
			draw_circle(size / 2.0, size.x / 2.0, Color(0.0, 0.9, 0.9, 0.55))
