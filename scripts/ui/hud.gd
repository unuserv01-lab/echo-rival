# hud.gd — in-round HUD (Swarm C, GDD §11).
#
# Top-left: player HP bar (cyan) + dash cooldown pip. Top-right: ECHO/MIRROR
# HP bar (magenta / white). Top-center: round timer + round indicator + score.
# Right side: ECHO'S NOTES panel (echo_notes.gd). Center banners (2 s) for
# adaptation announcements via GameManager.adaptation_announced. PROOF MODE
# overlay (F3 / HUD button). Pause button. Touch controls (touch_controls.gd).
#
# READ-ONLY binding: this script reads GameManager and PatternRecorder every
# frame and never writes game state (MODULES.md §4). Until Swarm A/B land
# their autoloads it runs in MOCK mode — clearly labelled, with animated
# placeholder values — so the HUD is testable standalone. Mock mode ends
# automatically the moment the real autoloads appear.
extends CanvasLayer

const ARENA_W := 1280.0

var _mock := true
var _mock_t: float = 0.0

var _player_hp: ProgressBar
var _dash_pip: ProgressBar
var _enemy_hp: ProgressBar
var _enemy_label: Label
var _timer_bar: ProgressBar
var _timer_label: Label
var _round_label: Label
var _score_label: Label
var _banner: Label
var _banner_timer: float = 0.0
var _proof: Control
var _proof_btn: Button
var _mock_label: Label
var _sfx: EchoSfx
var _pause_menu: Control = null


func _ready() -> void:
	UiInputActions.ensure()
	_sfx = EchoSfx.shared(self)
	_build()
	_connect_game_manager()
	_update_mock_flag()


var _ui: Control


func _build() -> void:
	# Full-rect Control root for every UI Control. (Controls parented directly
	# under a CanvasLayer lay out against the viewport; routing them through
	# one full-rect Control makes anchor/offset behaviour unambiguous.)
	_ui = Control.new()
	_ui.set_anchors_preset(Control.PRESET_FULL_RECT)
	_ui.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_ui)
	# --- top-left: player HP + dash pip ---
	var tl := VBoxContainer.new()
	tl.set_anchors_preset(Control.PRESET_TOP_LEFT)
	tl.position = Vector2(16, 12)
	tl.add_theme_constant_override("separation", 4)
	_ui.add_child(tl)
	var pl := Label.new()
	pl.text = "YOU"
	pl.add_theme_color_override("font_color", Color(0.0, 0.9, 0.9))
	pl.add_theme_font_size_override("font_size", 14)
	tl.add_child(pl)
	_player_hp = _bar(Color(0.0, 0.9, 0.9), Vector2(260, 20))
	tl.add_child(_player_hp)
	_dash_pip = _bar(Color(0.4, 0.7, 1.0), Vector2(120, 8))
	tl.add_child(_dash_pip)
	var dl := Label.new()
	dl.text = "DASH"
	dl.add_theme_color_override("font_color", Color(0.5, 0.65, 0.85))
	dl.add_theme_font_size_override("font_size", 11)
	tl.add_child(dl)

	# --- top-right: enemy HP ---
	var tr := VBoxContainer.new()
	tr.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	tr.position = Vector2(-276, 12)
	tr.add_theme_constant_override("separation", 4)
	_ui.add_child(tr)
	_enemy_label = Label.new()
	_enemy_label.text = "ECHO"
	_enemy_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_enemy_label.add_theme_color_override("font_color", Color(1.0, 0.2, 0.6))
	_enemy_label.add_theme_font_size_override("font_size", 14)
	tr.add_child(_enemy_label)
	_enemy_hp = _bar(Color(1.0, 0.2, 0.6), Vector2(260, 20))
	tr.add_child(_enemy_hp)

	# --- top-center: timer, round, score ---
	var tc := VBoxContainer.new()
	tc.set_anchors_preset(Control.PRESET_CENTER_TOP)
	tc.position = Vector2(-160, 8)
	tc.size = Vector2(320, 90)
	tc.add_theme_constant_override("separation", 2)
	_ui.add_child(tc)
	_round_label = _center_label(tc, "ROUND 1/5", 15, Color(0.9, 0.93, 1.0))
	_timer_bar = _bar(Color(1.0, 0.75, 0.2), Vector2(320, 10))
	tc.add_child(_timer_bar)
	_timer_label = _center_label(tc, "60", 18, Color(1.0, 0.9, 0.5))
	_score_label = _center_label(tc, "SCORE 0", 16, Color(0.9, 0.93, 1.0))

	# --- right side: ECHO'S NOTES ---
	var notes := preload("res://scripts/ui/echo_notes.gd").new()
	notes.set_anchors_preset(Control.PRESET_CENTER_RIGHT)
	notes.position = Vector2(-320, -110)
	notes.size = Vector2(304, 220)
	_ui.add_child(notes)

	# --- center banner (2 s announcements) ---
	_banner = Label.new()
	_banner.set_anchors_preset(Control.PRESET_CENTER)
	_banner.position = Vector2(-400, -40)
	_banner.size = Vector2(800, 60)
	_banner.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_banner.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_banner.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_banner.add_theme_font_size_override("font_size", 26)
	_banner.add_theme_color_override("font_color", Color(1.0, 0.35, 0.35))
	_banner.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.9))
	_banner.add_theme_constant_override("shadow_offset_x", 2)
	_banner.add_theme_constant_override("shadow_offset_y", 2)
	_banner.visible = false
	_ui.add_child(_banner)

	# --- top-right corner buttons: PROOF + PAUSE ---
	var btns := HBoxContainer.new()
	btns.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	btns.position = Vector2(-276, 108)
	btns.add_theme_constant_override("separation", 8)
	_ui.add_child(btns)
	_proof_btn = Button.new()
	_proof_btn.text = "PROOF (F3)"
	_proof_btn.pressed.connect(_on_proof_button)
	btns.add_child(_proof_btn)
	var pause_btn := Button.new()
	pause_btn.text = "II PAUSE"
	pause_btn.pressed.connect(_on_pause_button)
	btns.add_child(pause_btn)

	# --- PROOF MODE overlay + touch controls ---
	_proof = preload("res://scripts/ui/proof_mode.gd").new()
	_ui.add_child(_proof)
	var touch := preload("res://scripts/ui/touch_controls.gd").new()
	add_child(touch)

	_mock_label = Label.new()
	_mock_label.set_anchors_preset(Control.PRESET_BOTTOM_LEFT)
	_mock_label.position = Vector2(16, -28)
	_mock_label.add_theme_font_size_override("font_size", 12)
	_mock_label.add_theme_color_override("font_color", Color(1.0, 0.75, 0.2))
	_mock_label.text = "MOCK DATA — GameManager / PatternRecorder not loaded yet"
	_ui.add_child(_mock_label)


func _bar(color: Color, bar_size: Vector2) -> ProgressBar:
	var b := ProgressBar.new()
	b.min_value = 0
	b.max_value = 100
	b.value = 100
	b.show_percentage = false
	b.custom_minimum_size = bar_size
	var bg := StyleBoxFlat.new()
	bg.bg_color = Color(0.08, 0.10, 0.16, 0.9)
	bg.set_corner_radius_all(4)
	var fill := StyleBoxFlat.new()
	fill.bg_color = color
	fill.set_corner_radius_all(4)
	b.add_theme_stylebox_override("background", bg)
	b.add_theme_stylebox_override("fill", fill)
	return b


func _center_label(parent: Control, text: String, font_size: int, color: Color) -> Label:
	var l := Label.new()
	l.text = text
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.add_theme_font_size_override("font_size", font_size)
	l.add_theme_color_override("font_color", color)
	parent.add_child(l)
	return l


func _connect_game_manager() -> void:
	var gm := get_node_or_null("/root/GameManager")
	if gm == null:
		return
	if gm.has_signal("adaptation_announced"):
		gm.adaptation_announced.connect(show_banner)
	if gm.has_signal("round_started"):
		gm.round_started.connect(_on_round_started)
	if gm.has_signal("proof_mode_changed"):
		# GameManager owns the F3 toggle (it reads the proof_mode action in
		# _physics_process); the overlay mirrors its state, never fights it.
		gm.proof_mode_changed.connect(_on_gm_proof_mode)
	if gm.has_signal("phase_changed"):
		# The pause menu follows GameManager phase: PAUSED shows it, any
		# other phase hides it (single pause path — see _on_pause_button).
		gm.phase_changed.connect(_on_phase_changed)


func _on_phase_changed(new_phase: int) -> void:
	if int(new_phase) == GameState.RoundPhase.PAUSED:
		_show_pause_menu()
	elif _pause_menu != null and is_instance_valid(_pause_menu):
		_pause_menu.queue_free()
		_pause_menu = null


func _show_pause_menu() -> void:
	if _pause_menu != null and is_instance_valid(_pause_menu):
		return
	var pause_scene: PackedScene = load("res://scenes/menus/pause.tscn")
	_pause_menu = pause_scene.instantiate() as Control
	# The tree is paused while this menu is up; it must keep processing
	# input (its own process_mode in pause.tscn is ALWAYS — set again here
	# so a scene edit can never silently break it).
	_pause_menu.process_mode = Node.PROCESS_MODE_ALWAYS
	add_child(_pause_menu)


func _on_gm_proof_mode(enabled: bool) -> void:
	_proof.set_enabled(enabled)


func _on_round_started(_round_no: int) -> void:
	if _sfx != null:
		_sfx.play("round_start")


func show_banner(text: String) -> void:
	_banner.text = text
	_banner.visible = true
	_banner_timer = 2.0


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("proof_mode"):
		# When GameManager exists it owns the F3 toggle (proof_mode_changed
		# signal, mirrored above). Toggle locally only in standalone mode.
		if get_node_or_null("/root/GameManager") == null:
			_proof.toggle()
	# NOTE: no pause handling here on purpose — P/Esc is owned by
	# GameManager._physics_process (single pause path). Handling it here too
	# double-toggled the pause state.


func _on_proof_button() -> void:
	_proof.toggle()
	_sync_proof_to_gm()


# Keep GameManager.proof_mode aligned when the overlay is toggled from a
# button (F3 presses are owned by GameManager itself — see _connect above).
func _sync_proof_to_gm() -> void:
	var gm := get_node_or_null("/root/GameManager")
	if gm != null:
		gm.set("proof_mode", _proof.enabled)


# Single pause path (integration fix): the HUD button goes through
# GameManager.toggle_pause() — the same path P/Esc takes — and the pause
# menu's visibility follows GameManager.phase_changed (_on_phase_changed).
# The button never pauses the tree directly any more.
func _on_pause_button() -> void:
	var gm := get_node_or_null("/root/GameManager")
	if gm != null and gm.has_method("toggle_pause"):
		gm.toggle_pause()


func _update_mock_flag() -> void:
	_mock = get_node_or_null("/root/GameManager") == null
	_mock_label.visible = _mock


func _process(delta: float) -> void:
	_mock_t += delta
	if _banner_timer > 0.0:
		_banner_timer -= delta
		if _banner_timer <= 0.0:
			_banner.visible = false
	_update_mock_flag()
	if _mock:
		_tick_mock()
	else:
		_tick_real()


func _tick_mock() -> void:
	# Animated placeholders so the layout can be inspected before A/B land.
	var hp := 70.0 + 30.0 * sin(_mock_t * 0.7)
	_player_hp.value = hp
	_dash_pip.value = 50.0 + 50.0 * sin(_mock_t * 2.0)
	_enemy_hp.value = 55.0 + 35.0 * sin(_mock_t * 0.5 + 1.0)
	_timer_bar.max_value = 60
	_timer_bar.value = 60.0 - fmod(_mock_t, 60.0)
	_timer_label.text = str(int(60.0 - fmod(_mock_t, 60.0)))
	_round_label.text = "ROUND 1/5"
	_score_label.text = "SCORE 0"


func _tick_real() -> void:
	var gm := get_node_or_null("/root/GameManager")
	if gm == null:
		return
	_player_hp.max_value = _gm_num(gm, ["player_hp_max", "max_hp"], 100.0)
	_player_hp.value = _gm_num(gm, ["player_hp", "hp"], 100.0)
	_dash_pip.max_value = 1.0
	_dash_pip.value = _gm_num(gm, ["dash_cooldown_frac", "dash_ready_frac"], 1.0)
	var round_no := int(gm.get_round()) if gm.has_method("get_round") else 1
	var is_mirror := round_no >= 5
	_enemy_label.text = "MIRROR" if is_mirror else "ECHO"
	_enemy_label.add_theme_color_override("font_color",
		Color(1, 1, 1) if is_mirror else Color(1.0, 0.2, 0.6))
	_enemy_hp.max_value = 150.0 if is_mirror else 100.0
	_enemy_hp.value = _gm_num(gm, ["enemy_hp", "echo_hp"], _enemy_hp.max_value)
	var fill := _bar_fill(_enemy_hp)
	fill.bg_color = Color(1, 1, 1) if is_mirror else Color(1.0, 0.2, 0.6)
	var time_left := float(gm.get_time_left()) if gm.has_method("get_time_left") else 60.0
	var total := 90.0 if is_mirror else 60.0
	_timer_bar.max_value = total
	_timer_bar.value = clampf(time_left, 0.0, total)
	_timer_label.text = str(int(ceil(time_left)))
	_round_label.text = "ROUND %d/5" % round_no
	_score_label.text = "SCORE %d" % (int(gm.get_score()) if gm.has_method("get_score") else 0)


func _gm_num(gm: Node, names: Array, default: float) -> float:
	for n in names:
		var v = gm.get(n)
		if v != null:
			return float(v)
		var getter := "get_" + String(n)
		if gm.has_method(getter):
			return float(gm.call(getter))
	return default


func _bar_fill(bar: ProgressBar) -> StyleBoxFlat:
	return bar.get_theme_stylebox("fill") as StyleBoxFlat
