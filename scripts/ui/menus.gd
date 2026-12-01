# menus.gd — all menu screens (Swarm C, GDD §11).
#
# One script drives every menu scene; the scene sets `menu_kind`:
#   title | how_to_play | intermission | game_over | victory | pause
# All widgets are built in code (the .tscn files are thin roots) so layout
# stays in one reviewable place and no external assets are needed.
#
# Data comes from the GameManager / PatternRecorder autoloads when they exist;
# every read is guarded, so the menus render standalone before Swarms A/B land.
# Flow notes (pending Swarm A integration, see README.md):
# - PLAY / RETRY change to res://scenes/main.tscn when it exists; until then
#   they show an honest "core not integrated yet" note instead of crashing.
# - Intermission auto-advances after 8 s (skippable); it asks GameManager for
#   a next-round method (start_next_round / advance_round / begin_round) and
#   falls back to reloading the main scene.
extends Control

@export var menu_kind: String = "title"

const ADAPTATIONS := [
	{"name": "SIDE SNARE", "tell": "Amber diamond mines on your favourite side.",
		"hint": "Attack from the other side."},
	{"name": "FALSE TELEGRAPH", "tell": "Amber flashes are fake — shorter than red.",
		"hint": "Do not dodge the amber flashes. Wait for red."},
	{"name": "LURE", "tell": "ECHO retreats to the far edge and waits.",
		"hint": "Stop chasing. Let ECHO come to you."},
	{"name": "RHYTHM PARRY", "tell": "Blue flash on your beat.",
		"hint": "Vary your attack timing — pause, double-tap, delay."},
]

var _intermission_timer: float = 8.0
var _sfx: EchoSfx


func _ready() -> void:
	UiInputActions.ensure()
	_sfx = EchoSfx.shared(self)
	set_anchors_preset(Control.PRESET_FULL_RECT)
	match menu_kind:
		"title":
			_build_title()
		"how_to_play":
			_build_how_to_play()
		"intermission":
			_build_intermission()
		"game_over":
			_build_game_over()
		"victory":
			_build_victory()
		"pause":
			_build_pause()


func _process(delta: float) -> void:
	if menu_kind == "intermission":
		_intermission_timer -= delta
		if _intermission_timer <= 0.0:
			_continue_after_intermission()


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("restart"):
		match menu_kind:
			"game_over", "victory":
				_start_run()
			"intermission":
				_continue_after_intermission()
			"pause":
				# R restarts the run from the pause screen (GDD §11) — not
				# resume. GameManager._physics_process also sees the restart
				# action, but by then the phase is ROUND again (or the scene
				# is reloading), so its request_restart() is a no-op there.
				_start_run()
	elif event.is_action_pressed("slash") and menu_kind == "intermission":
		# Intermission is skippable by slash too (GDD §6) — the in-Main
		# path is GameManager._physics_process; this scene has no
		# InputManager, so the menu owns the skip here.
		_continue_after_intermission()
	# NOTE: no pause handling here on purpose — P/Esc while the pause menu
	# is open is owned by GameManager._physics_process (single pause path).
	# Handling it here too double-toggled the pause state.


# --- shared builders ---------------------------------------------------------

func _bg() -> void:
	var bg := TitleBg.new()
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(bg)


func _center_panel(min_w: float) -> VBoxContainer:
	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(center)
	var panel := PanelContainer.new()
	panel.custom_minimum_size = Vector2(min_w, 0)
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.04, 0.06, 0.10, 0.92)
	style.border_color = Color(0.0, 0.9, 0.9, 0.7)
	style.set_border_width_all(1)
	style.set_corner_radius_all(8)
	style.content_margin_left = 28
	style.content_margin_right = 28
	style.content_margin_top = 22
	style.content_margin_bottom = 22
	panel.add_theme_stylebox_override("panel", style)
	center.add_child(panel)
	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 10)
	panel.add_child(vb)
	return vb


func _title_label(vb: VBoxContainer, text: String, size: int, color: Color) -> Label:
	var l := Label.new()
	l.text = text
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", color)
	vb.add_child(l)
	return l


func _body_label(vb: VBoxContainer, text: String, size: int = 15) -> Label:
	var l := Label.new()
	l.text = text
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", Color(0.85, 0.89, 0.96))
	vb.add_child(l)
	return l


func _button(vb: VBoxContainer, text: String, primary: bool = false) -> Button:
	var b := Button.new()
	b.text = text
	b.custom_minimum_size = Vector2(280, 48)
	b.add_theme_font_size_override("font_size", 18)
	var normal := StyleBoxFlat.new()
	normal.bg_color = Color(0.0, 0.85, 0.85) if primary else Color(0.10, 0.14, 0.22)
	normal.set_corner_radius_all(8)
	normal.border_color = Color(0.0, 0.9, 0.9, 0.9) if not primary else Color(0, 0, 0, 0)
	normal.set_border_width_all(1)
	b.add_theme_stylebox_override("normal", normal)
	b.add_theme_color_override("font_color",
		Color(0.04, 0.06, 0.10) if primary else Color(0.9, 0.93, 1.0))
	b.add_theme_stylebox_override("hover", normal)
	vb.add_child(b)
	return b


func _note_label(vb: VBoxContainer) -> Label:
	var l := Label.new()
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.add_theme_font_size_override("font_size", 13)
	l.add_theme_color_override("font_color", Color(1.0, 0.75, 0.2))
	l.visible = false
	vb.add_child(l)
	return l


# --- screens -----------------------------------------------------------------

func _build_title() -> void:
	_bg()
	var vb := _center_panel(520)
	_title_label(vb, "ECHO//RIVAL", 52, Color(0.0, 0.9, 0.9))
	_title_label(vb, "Your greatest opponent is your own intelligence.", 16, Color(1.0, 0.2, 0.6))
	var hs: Dictionary = EchoHighScore.load_high_score()
	_body_label(vb, "HIGH SCORE: %d%s" % [int(hs["score"]),
		("   (" + String(hs["date"]) + ")") if String(hs["date"]) != "" else ""])
	var play := _button(vb, "PLAY", true)
	var note := _note_label(vb)
	play.pressed.connect(func() -> void: _on_title_play(note))
	var how := _button(vb, "HOW TO PLAY")
	how.pressed.connect(func() -> void: _goto("res://scenes/menus/how_to_play.tscn"))
	_body_label(vb, "Move, slash, dash. ECHO records everything — and adapts.", 13)


func _build_how_to_play() -> void:
	_bg()
	var vb := _center_panel(640)
	_title_label(vb, "HOW TO PLAY", 32, Color(0.0, 0.9, 0.9))
	_body_label(vb, "Move: WASD / Arrows / left joystick / hold mouse\nSlash: J or Z / left click / SLASH button\nDash: K, X or Space / right click / DASH button\nPause: P or Esc   •   Proof mode: F3", 15)
	_title_label(vb, "ECHO LEARNS — VARY YOUR PLAY", 18, Color(1.0, 0.2, 0.6))
	_body_label(vb, "Same move, same side, same rhythm — ECHO notices.\nChange, or ECHO will use your habits against you.\nMIRROR (Round 5) IS your habits, fighting back.", 15)
	for a in ADAPTATIONS:
		_body_label(vb, "%s — %s Counter: %s" % [a["name"], a["tell"], a["hint"]], 14)
	var back := _button(vb, "BACK")
	back.pressed.connect(func() -> void: _goto("res://scenes/menus/title.tscn"))


func _build_intermission() -> void:
	_bg()
	var vb := _center_panel(640)
	_title_label(vb, "WHAT ECHO LEARNED", 32, Color(1.0, 0.2, 0.6))
	var prof := _profile()
	if prof.is_empty():
		_body_label(vb, "No habits recorded yet — the recorder is not loaded.\n(Standalone preview: play Round 1 and ECHO starts learning.)")
	else:
		var lines := _habit_lines(prof)
		for line in lines:
			_body_label(vb, line, 15)
		_body_label(vb, "Counter-play is on the HOW TO PLAY screen — and in ECHO'S NOTES.", 13)
	var skip := _button(vb, "CONTINUE  (8 s, skippable — R / Enter)", true)
	skip.pressed.connect(_continue_after_intermission)


func _build_game_over() -> void:
	_bg()
	var vb := _center_panel(520)
	_title_label(vb, "GAME OVER", 40, Color(1.0, 0.35, 0.35))
	var gm := get_node_or_null("/root/GameManager")
	var score := int(gm.get_score()) if gm != null and gm.has_method("get_score") else 0
	var round_no := int(gm.get_round()) if gm != null and gm.has_method("get_round") else 1
	var is_best := EchoHighScore.record_score(score)
	var hs: Dictionary = EchoHighScore.load_high_score()
	_body_label(vb, "SCORE: %d" % score, 20)
	_body_label(vb, "HIGH SCORE: %d%s" % [int(hs["score"]),
		("   (" + String(hs["date"]) + ")") if String(hs["date"]) != "" else ""], 16)
	if is_best:
		_title_label(vb, "★ NEW BEST ★", 22, Color(1.0, 0.8, 0.2))
	_body_label(vb, "ROUNDS SURVIVED: %d / 5" % maxi(round_no - 1, 0))
	_body_label(vb, "TOP HABIT: %s" % _top_habit())
	var retry := _button(vb, "RETRY  (R)", true)
	retry.pressed.connect(_start_run)
	var title_btn := _button(vb, "TITLE")
	title_btn.pressed.connect(_quit_to_title)


func _build_victory() -> void:
	_bg()
	var vb := _center_panel(560)
	_title_label(vb, "VICTORY", 44, Color(0.0, 0.9, 0.9))
	_title_label(vb, "You beat MIRROR — you beat yourself.", 16, Color(1.0, 0.2, 0.6))
	var gm := get_node_or_null("/root/GameManager")
	var score := int(gm.get_score()) if gm != null and gm.has_method("get_score") else 0
	var is_best := EchoHighScore.record_score(score)
	var hs: Dictionary = EchoHighScore.load_high_score()
	_body_label(vb, "FINAL SCORE: %d" % score, 20)
	_body_label(vb, "HIGH SCORE: %d" % int(hs["score"]), 16)
	if is_best:
		_title_label(vb, "★ NEW BEST ★", 22, Color(1.0, 0.8, 0.2))
	_body_label(vb, "HABITS BROKEN IN ROUND 5:", 16)
	for line in _habits_broken_lines():
		_body_label(vb, line, 15)
	var again := _button(vb, "PLAY AGAIN  (R)", true)
	again.pressed.connect(_start_run)
	var title_btn := _button(vb, "TITLE")
	title_btn.pressed.connect(_quit_to_title)


func _build_pause() -> void:
	var dim := ColorRect.new()
	dim.color = Color(0.02, 0.03, 0.06, 0.75)
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(dim)
	var vb := _center_panel(420)
	_title_label(vb, "PAUSED", 32, Color(0.9, 0.93, 1.0))
	var resume := _button(vb, "RESUME", true)
	resume.pressed.connect(_resume)
	var restart := _button(vb, "RESTART RUN")
	restart.pressed.connect(func() -> void: _resume(); _start_run())
	var quit := _button(vb, "QUIT TO TITLE")
	quit.pressed.connect(_quit_to_title)
	var proof_btn := _button(vb, "PROOF MODE: OFF")
	proof_btn.pressed.connect(func() -> void: _toggle_proof_from_pause(proof_btn))
	var mute_btn := _button(vb, "SOUND: ON" if _sfx == null or not _sfx.muted else "SOUND: MUTED")
	mute_btn.pressed.connect(func() -> void:
		var m: bool = _sfx.toggle_mute()
		mute_btn.text = "SOUND: MUTED" if m else "SOUND: ON")


# --- data helpers --------------------------------------------------------------

func _profile() -> Dictionary:
	var pr := get_node_or_null("/root/PatternRecorder")
	if pr == null or not pr.has_method("get_profile"):
		return {}
	var prof = pr.get_profile()
	if prof == null:
		return {}
	return {
		"side_bias": float(prof.get("side_bias")),
		"dominant_side": int(prof.get("dominant_side")),
		"telegraph_dodge_rate": float(prof.get("telegraph_dodge_rate")),
		"aggression_index": float(prof.get("aggression_index")),
		"rhythm_cv": float(prof.get("rhythm_cv")),
		"retreat_share": float(prof.get("retreat_share")),
		"sample_counts": prof.get("sample_counts") if prof.get("sample_counts") != null else {},
	}


func _habit_lines(prof: Dictionary) -> Array:
	var side_names := ["LEFT", "RIGHT", "ABOVE", "BELOW"]
	var counts: Dictionary = prof.get("sample_counts", {})
	var lines: Array = []
	if float(prof["side_bias"]) >= 0.70 and int(counts.get("attacks", 0)) >= 20:
		lines.append("• You attack from the %s %.0f%% of the time — SIDE SNARE armed. Counter: attack from the other side." % [
			side_names[int(prof["dominant_side"]) % 4], float(prof["side_bias"]) * 100.0])
	if float(prof["telegraph_dodge_rate"]) >= 0.60 and int(counts.get("telegraphs", 0)) >= 8:
		lines.append("• You dodge on %.0f%% of telegraphs — FALSE TELEGRAPHS armed. Counter: do not dodge amber flashes." % [
			float(prof["telegraph_dodge_rate"]) * 100.0])
	if float(prof["aggression_index"]) >= 6.0:
		lines.append("• Aggression %.1f — LURE armed. Counter: stop chasing; let ECHO come to you." % float(prof["aggression_index"]))
	if float(prof["rhythm_cv"]) >= 0.0 and float(prof["rhythm_cv"]) <= 0.15 and int(counts.get("attacks", 0)) >= 12:
		lines.append("• Your attacks have a beat (CV %.2f) — RHYTHM PARRY armed. Counter: vary your timing." % float(prof["rhythm_cv"]))
	if lines.is_empty():
		lines.append("• No habit crossed its trigger yet. Keep playing the same way — ECHO is watching.")
		lines.append("• Vary your side, your dodges and your rhythm to stay unpredictable.")
	return lines


func _top_habit() -> String:
	var prof := _profile()
	if prof.is_empty():
		return "no data yet"
	var lines := _habit_lines(prof)
	if lines.is_empty():
		return "none detected"
	return String(lines[0]).trim_prefix("• ")


func _habits_broken_lines() -> Array:
	# "Habits broken" (GDD §9.2) = metric above its trigger threshold at the
	# start of Round 5 and below it at the end of Round 5. The Round-5-start
	# snapshot is GameManager's frozen HabitProfile (frozen by
	# PatternRecorder.freeze_for_boss() when Round 5 starts); the "end"
	# values are the live profile. A metric with no data at either end
	# (sentinel -1.0, e.g. rhythm with <12 same-round attacks) is not
	# counted as broken — absence of evidence is not a broken habit.
	var frozen: Variant = null
	var gm := get_node_or_null("/root/GameManager")
	if gm != null and gm.has_method("get_frozen_profile"):
		frozen = gm.get_frozen_profile()
	var prof := _profile()
	if frozen == null:
		# Standalone preview (victory scene without a run): fall back to
		# listing the metrics currently below their triggers, labelled so.
		var lines: Array = []
		if prof.is_empty():
			lines.append("• No recorder data — play a full run to see habits broken.")
			return lines
		if float(prof["side_bias"]) >= 0.0 and float(prof["side_bias"]) < 0.70:
			lines.append("• LEFT/RIGHT attack habit: below trigger (side bias %.0f%%)." % (float(prof["side_bias"]) * 100.0))
		if float(prof["telegraph_dodge_rate"]) >= 0.0 and float(prof["telegraph_dodge_rate"]) < 0.60:
			lines.append("• Telegraph-dodge habit: below trigger (%.0f%%)." % (float(prof["telegraph_dodge_rate"]) * 100.0))
		if float(prof["aggression_index"]) < 6.0:
			lines.append("• Aggression habit: below trigger (%.1f)." % float(prof["aggression_index"]))
		if float(prof["rhythm_cv"]) > 0.15:
			lines.append("• Rhythm habit: broken — your beat is unpredictable now.")
		if lines.is_empty():
			lines.append("• None — MIRROR still reads you. Vary everything next run.")
		return lines
	var broken: Array = []
	var side_names := ["LEFT", "RIGHT", "ABOVE", "BELOW"]
	var f_side := float(frozen.get("side_bias"))
	var c_side := float(prof.get("side_bias", -1.0)) if not prof.is_empty() else -1.0
	if f_side >= 0.70 and c_side >= 0.0 and c_side < 0.70:
		broken.append("• %s-ATTACK HABIT BROKEN — side bias %.0f%% → %.0f%%." % [
			side_names[int(frozen.get("dominant_side", 0)) % 4], f_side * 100.0, c_side * 100.0])
	var f_tele := float(frozen.get("telegraph_dodge_rate"))
	var c_tele := float(prof.get("telegraph_dodge_rate", -1.0)) if not prof.is_empty() else -1.0
	if f_tele >= 0.60 and c_tele >= 0.0 and c_tele < 0.60:
		broken.append("• TELEGRAPH-DODGE HABIT BROKEN — dodge rate %.0f%% → %.0f%%." % [f_tele * 100.0, c_tele * 100.0])
	var f_aggr := float(frozen.get("aggression_index"))
	var c_aggr := float(prof.get("aggression_index", 0.0)) if not prof.is_empty() else 0.0
	if f_aggr >= 6.0 and c_aggr < 6.0:
		broken.append("• AGGRESSION HABIT BROKEN — aggression %.1f → %.1f." % [f_aggr, c_aggr])
	var f_rhy := float(frozen.get("rhythm_cv"))
	var c_rhy := float(prof.get("rhythm_cv", -1.0)) if not prof.is_empty() else -1.0
	if f_rhy >= 0.0 and f_rhy <= 0.15 and c_rhy > 0.15:
		broken.append("• RHYTHM HABIT BROKEN — your beat is unpredictable now (CV %.2f → %.2f)." % [f_rhy, c_rhy])
	if broken.is_empty():
		var any_above := f_side >= 0.70 or f_tele >= 0.60 or f_aggr >= 6.0 or (f_rhy >= 0.0 and f_rhy <= 0.15)
		if any_above:
			broken.append("• None — MIRROR still reads you. Vary everything next run.")
		else:
			broken.append("• No strong habits at Round 5 start — MIRROR had nothing to copy.")
	return broken


# --- navigation ------------------------------------------------------------------

func _goto(scene_path: String) -> void:
	get_tree().paused = false
	get_tree().change_scene_to_file(scene_path)


func _start_run() -> void:
	var pr := get_node_or_null("/root/PatternRecorder")
	if pr != null and pr.has_method("reset_run"):
		pr.reset_run()
	if ResourceLoader.exists("res://scenes/main.tscn"):
		_goto("res://scenes/main.tscn")
	else:
		_goto("res://scenes/menus/title.tscn")


func _on_title_play(note: Label) -> void:
	if ResourceLoader.exists("res://scenes/main.tscn"):
		_start_run()
	else:
		note.text = "Core gameplay (Swarm A main scene) is not integrated yet.\nTitle / HUD preview only — PLAY returns here for now."
		note.visible = true


func _continue_after_intermission() -> void:
	var gm := get_node_or_null("/root/GameManager")
	if gm != null:
		for m in ["start_next_round", "advance_round", "begin_round", "next_round"]:
			if gm.has_method(m):
				gm.call(m)
				return
	_start_run()


func _resume() -> void:
	# Single pause path (integration fix): resume goes through
	# GameManager.toggle_pause(), which restores the pre-pause phase and
	# unpauses the tree; the HUD then removes this menu on phase_changed.
	# Standalone preview (no GameManager) keeps the old direct behaviour.
	var gm := get_node_or_null("/root/GameManager")
	if gm != null and gm.has_method("toggle_pause") and int(gm.get("phase")) == GameState.RoundPhase.PAUSED:
		gm.toggle_pause()
	elif gm == null:
		# Standalone preview only: no GameManager owns the pause state.
		get_tree().paused = false
	# NOTE: when a GameManager exists and the phase is NOT PAUSED, do
	# nothing here — unpausing unconditionally would fight a toggle that
	# already ran (e.g. GameManager._physics_process on the same P press).
	queue_free()


func _quit_to_title() -> void:
	# Quit goes through GameManager so the phase is TITLE (not left as
	# PAUSED / GAME_OVER) and the scene swap is the deferred one.
	var gm := get_node_or_null("/root/GameManager")
	if gm != null and gm.has_method("quit_to_title"):
		gm.quit_to_title()
	else:
		_goto("res://scenes/menus/title.tscn")
	queue_free()


func _toggle_proof_from_pause(btn: Button) -> void:
	var proof: Node = null
	var parent := get_parent()
	if parent != null:
		proof = _find_with_toggle(parent)
	if proof != null:
		proof.call("toggle")
		btn.text = "PROOF MODE: ON" if bool(proof.get("enabled")) else "PROOF MODE: OFF"
		var gm := get_node_or_null("/root/GameManager")
		if gm != null:
			gm.set("proof_mode", bool(proof.get("enabled")))
	else:
		btn.text = "PROOF MODE: N/A (no HUD)"


# Recursive: the proof overlay lives inside the HUD's full-rect UI root.
func _find_with_toggle(node: Node) -> Node:
	if node.has_method("toggle") and node != self:
		return node
	for child in node.get_children():
		var found := _find_with_toggle(child)
		if found != null:
			return found
	return null


# --- title background: idle arena, ECHO drifting (drawn, no assets) -------------
class TitleBg:
	extends Control

	var _t: float = 0.0

	func _process(delta: float) -> void:
		_t += delta
		queue_redraw()

	func _draw() -> void:
		draw_rect(Rect2(Vector2.ZERO, size), Color(0.04, 0.06, 0.10))
		var step := 64.0
		var x := 0.0
		while x < size.x:
			draw_line(Vector2(x, 0), Vector2(x, size.y), Color(0.1, 0.14, 0.22, 0.5), 1.0)
			x += step
		var y := 0.0
		while y < size.y:
			draw_line(Vector2(0, y), Vector2(size.x, y), Color(0.1, 0.14, 0.22, 0.5), 1.0)
			y += step
		# Arena border.
		draw_rect(Rect2(40, 40, size.x - 80, size.y - 80), Color(0.0, 0.9, 0.9, 0.8), false, 2.0)
		# Pillars (4, symmetric).
		for px in [0.25, 0.75]:
			for py in [0.25, 0.75]:
				var r := Rect2(size.x * px - 30, size.y * py - 30, 60, 60)
				draw_rect(r, Color(0.08, 0.10, 0.16))
				draw_rect(r, Color(0.0, 0.9, 0.9, 0.5), false, 2.0)
		# ECHO drifting (magenta) + player ghost (cyan) circling the center.
		var c := size / 2.0
		var e := c + Vector2(cos(_t * 0.4), sin(_t * 0.4)) * 120.0
		draw_circle(e, 26, Color(1.0, 0.2, 0.6, 0.9))
		draw_arc(e, 34, 0, TAU, 32, Color(1.0, 0.2, 0.6, 0.5), 2.0)
		var p := c + Vector2(cos(_t * 0.4 + PI), sin(_t * 0.4 + PI)) * 180.0
		draw_circle(p, 22, Color(0.0, 0.9, 0.9, 0.9))
		draw_circle(c, 6, Color(0.9, 0.93, 1.0, 0.7))
