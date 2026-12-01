# proof_mode.gd — PROOF MODE overlay (Swarm C, GDD §10).
#
# Debug overlay, toggled with F3 or the HUD button. Shows the raw live numbers
# (side_bias, telegraph_dodge_rate, aggression_index, rhythm_cv, event count,
# buffer fill) plus the 3x3 zone grid. Read-only: it never affects balance and
# never writes game state. Hidden by default.
extends Control

var enabled: bool = false

var _panel: PanelContainer
var _text: Label
var _grid: ProofGrid
var _timer: float = 0.0


# Inner drawing control: the 3x3 arena zone grid (recording zones, GDD §5).
class ProofGrid:
	extends Control

	var move_counts: Array = [0, 0, 0, 0, 0, 0, 0, 0, 0]
	var player_zone: int = 4

	func _draw() -> void:
		var w := size.x / 3.0
		var h := size.y / 3.0
		for i in range(9):
			var col := i % 3
			var row := i / 3
			var rect := Rect2(col * w, row * h, w, h)
			var fill := Color(0.1, 0.3, 0.5, 0.25)
			if i == player_zone:
				fill = Color(0.0, 0.9, 0.9, 0.45)
			draw_rect(rect, fill, true)
			draw_rect(rect, Color(0.5, 0.7, 1.0, 0.8), false, 1.0)
			draw_string(ThemeDB.fallback_font, rect.position + Vector2(6, 18),
				"Z%d: %d" % [i, move_counts[i]], HORIZONTAL_ALIGNMENT_LEFT, -1, 13,
				Color(0.9, 0.93, 1.0))


func _ready() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	visible = false

	_panel = PanelContainer.new()
	_panel.set_anchors_preset(Control.PRESET_CENTER_LEFT)
	_panel.position = Vector2(16, 120)
	_panel.custom_minimum_size = Vector2(330, 0)
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.02, 0.03, 0.06, 0.88)
	style.border_color = Color(0.0, 0.9, 0.9, 0.9)
	style.set_border_width_all(1)
	style.set_corner_radius_all(6)
	style.content_margin_left = 10
	style.content_margin_right = 10
	style.content_margin_top = 8
	style.content_margin_bottom = 8
	_panel.add_theme_stylebox_override("panel", style)
	add_child(_panel)

	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 2)
	_panel.add_child(vb)

	var title := Label.new()
	title.text = "PROOF MODE — raw recorder numbers (F3 to hide)"
	title.add_theme_color_override("font_color", Color(0.0, 0.9, 0.9))
	title.add_theme_font_size_override("font_size", 14)
	title.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	vb.add_child(title)

	_text = Label.new()
	_text.add_theme_font_size_override("font_size", 13)
	_text.add_theme_color_override("font_color", Color(0.9, 0.93, 1.0))
	vb.add_child(_text)

	_grid = ProofGrid.new()
	_grid.custom_minimum_size = Vector2(300, 200)
	vb.add_child(_grid)
	_refresh()


func _process(delta: float) -> void:
	if not enabled:
		return
	_timer += delta
	if _timer >= 0.25:
		_timer = 0.0
		_refresh()


func set_enabled(value: bool) -> void:
	enabled = value
	visible = value
	if enabled:
		_refresh()


func toggle() -> void:
	set_enabled(not enabled)


func _refresh() -> void:
	var lines: Array[String] = []
	var pr := get_node_or_null("/root/PatternRecorder")
	if pr == null:
		lines.append("PatternRecorder: NOT LOADED (Swarm B autoload pending)")
		lines.append("side_bias: --   telegraph_dodge_rate: --")
		lines.append("aggression_index: --   rhythm_cv: --")
		lines.append("event count: 0   buffer fill: 0% (0/240)")
	else:
		var prof = pr.get_profile() if pr.has_method("get_profile") else null
		if prof == null:
			lines.append("PatternRecorder: no profile yet")
		else:
			lines.append("side_bias: %.3f (dominant %s, rarest %s)" % [
				float(prof.get("side_bias")),
				["LEFT", "RIGHT", "ABOVE", "BELOW"][int(prof.get("dominant_side")) % 4],
				["LEFT", "RIGHT", "ABOVE", "BELOW"][int(prof.get("rarest_side")) % 4]])
			lines.append("telegraph_dodge_rate: %.3f" % float(prof.get("telegraph_dodge_rate")))
			lines.append("aggression_index: %.2f" % float(prof.get("aggression_index")))
			var cv: float = float(prof.get("rhythm_cv"))
			lines.append("rhythm_cv: %s" % ("INSUFFICIENT DATA" if cv < 0.0 else "%.3f" % cv))
			lines.append("retreat_share: %.3f" % float(prof.get("retreat_share")))
			lines.append("top_combo: %s" % str(prof.get("top_combo")))
			lines.append("median_dodge_ms: %.0f" % float(prof.get("median_dodge_ms")))
		var events := int(pr.get_event_count()) if pr.has_method("get_event_count") else 0
		var fill := float(pr.get_buffer_fill()) if pr.has_method("get_buffer_fill") else 0.0
		lines.append("event count: %d   buffer fill: %.0f%% (%d/240)" % [events, fill * 100.0, int(fill * 240.0)])
	var gm := get_node_or_null("/root/GameManager")
	if gm != null:
		lines.append("round: %s   score: %s" % [str(gm.get_round()) if gm.has_method("get_round") else "?",
			str(gm.get_score()) if gm.has_method("get_score") else "?"])
	else:
		lines.append("GameManager: NOT LOADED (Swarm A autoload pending)")
	_text.text = "\n".join(lines)
	if _grid != null:
		_grid.queue_redraw()
