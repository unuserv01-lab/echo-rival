# echo_notes.gd — ECHO'S NOTES panel (Swarm C, GDD §10).
#
# Always-visible right-side HUD panel. One line per metric: name, live value,
# threshold, and whether its adaptation is armed. Reads ONLY:
# PatternRecorder.get_profile() every 0.5 s. NEVER writes game state, never
# calls record_event() or decide() (MODULES.md §4 contract).
#
# "ARMED?" display: the frozen PatternRecorder interface exposes no armed list,
# so the panel shows the trigger condition (metric vs threshold + sample
# minimum) as TRIGGER MET / watching / INSUFFICIENT DATA. If an EchoAI node is
# present in the tree it ALSO listens to its adaptation_armed /
# adaptation_disarmed signals, and a signalled adaptation overrides the
# derived display with ARMED. No armed state is ever invented.
extends PanelContainer

const SIDE_NAMES := ["LEFT", "RIGHT", "ABOVE", "BELOW"]

# metric key, label, threshold text, adaptation name, sample key, sample min
const ROWS := [
	{"key": "side_bias", "label": "SIDE BIAS", "thresh": ">= 0.70", "adapt": "SIDE SNARE", "samples": "attacks", "min": 20, "invert": false},
	{"key": "telegraph_dodge_rate", "label": "TELEGRAPH DODGE", "thresh": ">= 0.60", "adapt": "FALSE TELEGRAPH", "samples": "telegraphs", "min": 8, "invert": false},
	{"key": "aggression_index", "label": "AGGRESSION", "thresh": ">= 6.0", "adapt": "LURE", "samples": "attacks", "min": 1, "invert": false},
	{"key": "rhythm_cv", "label": "RHYTHM CV", "thresh": "<= 0.15", "adapt": "RHYTHM PARRY", "samples": "attacks", "min": 12, "invert": true},
	{"key": "retreat_share", "label": "RETREAT SHARE", "thresh": "info only", "adapt": "-", "samples": "move_samples", "min": 0, "invert": false},
]

var _labels: Dictionary = {}
var _armed_signalled: Dictionary = {}
# Adaptation codes ("A1") -> display names used in ROWS ("SIDE SNARE").
# The adaptation_armed signal carries the code; the panel looks armed state
# up by display name, so the signal handler must translate (integration fix).
const CODE_TO_DISPLAY := {"A1": "SIDE SNARE", "A2": "FALSE TELEGRAPH",
	"A3": "OVEREXTENSION LURE", "A4": "RHYTHM PARRY"}
var _timer: float = 0.0
var _ai_connected: bool = false


func _ready() -> void:
	custom_minimum_size = Vector2(300, 0)
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.04, 0.06, 0.10, 0.82)
	style.border_color = Color(1.0, 0.2, 0.6, 0.8)
	style.set_border_width_all(1)
	style.set_corner_radius_all(6)
	style.content_margin_left = 10
	style.content_margin_right = 10
	style.content_margin_top = 8
	style.content_margin_bottom = 8
	add_theme_stylebox_override("panel", style)

	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 2)
	add_child(vb)

	var title := Label.new()
	title.text = "ECHO'S NOTES"
	title.add_theme_color_override("font_color", Color(1.0, 0.2, 0.6))
	title.add_theme_font_size_override("font_size", 16)
	vb.add_child(title)

	var sub := Label.new()
	sub.text = "What ECHO has learned about you."
	sub.add_theme_color_override("font_color", Color(0.65, 0.7, 0.8))
	sub.add_theme_font_size_override("font_size", 12)
	vb.add_child(sub)

	for row in ROWS:
		var l := Label.new()
		l.add_theme_font_size_override("font_size", 13)
		l.add_theme_color_override("font_color", Color(0.9, 0.93, 1.0))
		l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		vb.add_child(l)
		_labels[row["key"]] = l
	_refresh()
	_connect_echo_ai()


func _process(delta: float) -> void:
	_timer += delta
	if _timer >= 0.5:
		_timer = 0.0
		_refresh()
		if not _ai_connected:
			_connect_echo_ai()


func _profile() -> Dictionary:
	var pr := get_node_or_null("/root/PatternRecorder")
	if pr == null or not pr.has_method("get_profile"):
		return {}
	var prof = pr.get_profile()
	if prof == null:
		return {}
	var d := {}
	for key in ["side_bias", "dominant_side", "rarest_side", "telegraph_dodge_rate",
			"aggression_index", "rhythm_cv", "retreat_share", "sample_counts"]:
		d[key] = prof.get(key)
	if d["sample_counts"] == null:
		d["sample_counts"] = {}
	return d


func _refresh() -> void:
	var prof := _profile()
	if prof.is_empty():
		for row in ROWS:
			(_labels[row["key"]] as Label).text = "%s: -- (no recorder yet)" % row["label"]
		return
	var counts: Dictionary = prof.get("sample_counts", {})
	for row in ROWS:
		var l: Label = _labels[row["key"]]
		var value = prof.get(row["key"])
		var samples: int = int(counts.get(row["samples"], 0))
		if value == null or (row["key"] == "rhythm_cv" and float(value) < 0.0):
			l.text = "%s: INSUFFICIENT DATA (%s %d)" % [row["label"], row["thresh"], row["min"]]
			l.add_theme_color_override("font_color", Color(0.65, 0.7, 0.8))
			continue
		var v := float(value)
		# Sentinel: HabitProfile uses -1.0 for "INSUFFICIENT DATA" on every
		# metric except aggression_index (0.0 there is a real value).
		if v < 0.0 and row["key"] != "aggression_index":
			l.text = "%s: INSUFFICIENT DATA (%s %d)" % [row["label"], row["thresh"], row["min"]]
			l.add_theme_color_override("font_color", Color(0.65, 0.7, 0.8))
			continue
		var meets_samples: bool = samples >= int(row["min"])
		var meets: bool = (v <= 0.15) if bool(row["invert"]) else (v >= _threshold_value(row))
		var status := "watching"
		var col := Color(0.9, 0.93, 1.0)
		if row["adapt"] != "-" and _armed_signalled.get(row["adapt"], false):
			status = "ARMED"
			col = Color(1.0, 0.35, 0.35)
		elif row["adapt"] != "-" and meets and meets_samples:
			status = "TRIGGER MET"
			col = Color(1.0, 0.75, 0.2)
		elif not meets_samples:
			status = "need %d samples (%d)" % [int(row["min"]), samples]
		var extra := ""
		if row["key"] == "side_bias":
			extra = " %s" % SIDE_NAMES[int(prof.get("dominant_side", 0)) % 4]
		l.text = "%s%s: %.2f (%s -> %s) %s" % [row["label"], extra, v, row["thresh"], row["adapt"], status]
		l.add_theme_color_override("font_color", col)


func _threshold_value(row: Dictionary) -> float:
	match row["key"]:
		"side_bias":
			return 0.70
		"telegraph_dodge_rate":
			return 0.60
		"aggression_index":
			return 6.0
	return 0.0


# Best-effort hookup to EchoAI's adaptation signals, if that node exists yet.
func _connect_echo_ai() -> void:
	var ai := _find_echo_ai(get_tree().root)
	if ai != null:
		if ai.has_signal("adaptation_armed"):
			ai.adaptation_armed.connect(_on_adaptation_armed)
		if ai.has_signal("adaptation_disarmed"):
			ai.adaptation_disarmed.connect(_on_adaptation_disarmed)
		_ai_connected = true


func _find_echo_ai(node: Node) -> Node:
	if node.has_signal("adaptation_armed"):
		return node
	for child in node.get_children():
		var found := _find_echo_ai(child)
		if found != null:
			return found
	return null


func _on_adaptation_armed(adapt_name: String, _detail: String) -> void:
	_armed_signalled[CODE_TO_DISPLAY.get(adapt_name, adapt_name)] = true
	_refresh()


func _on_adaptation_disarmed(adapt_name: String) -> void:
	_armed_signalled[CODE_TO_DISPLAY.get(adapt_name, adapt_name)] = false
	_refresh()
