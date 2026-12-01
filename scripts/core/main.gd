# main.gd — bootstrap for the Main scene (arena + player + echo + managers).
# Day-1 behaviour: auto-starts a run so the game is playable before Swarm C
# lands the title menu. When the title menu exists (a node in group
# "title_menu"), it owns the start and this auto-start stands down —
# Swarm C calls GameManager.start_run() from PLAY instead.
extends Node2D

var _camera: Camera2D = null
var _shake_time := 0.0
var _shake_duration := 0.01
var _shake_strength := 0.0

func _ready() -> void:
	_camera = get_node_or_null("Camera2D") as Camera2D
	if _camera != null:
		_camera.make_current()
	call_deferred("_auto_start")

func _auto_start() -> void:
	if get_tree().get_first_node_in_group("title_menu") != null:
		return
	var gm := get_node_or_null("/root/GameManager")
	if gm == null:
		return
	if int(gm.get("phase")) == GameState.RoundPhase.INTERMISSION:
		# Continuing a run: the intermission menu sent us back to Main
		# (see GameManager.start_next_round). Advance, don't restart.
		if gm.has_method("on_intermission_finished"):
			gm.on_intermission_finished()
		return
	if gm.has_method("start_run"):
		gm.start_run()

## Screen shake (juice, GDD §12): small, 0.15 s, on trap/counter hits.
func shake(strength: float, duration: float) -> void:
	_shake_strength = maxf(_shake_strength, strength)
	_shake_time = duration
	_shake_duration = maxf(duration, 0.01)

func _process(delta: float) -> void:
	if _camera == null:
		return
	if _shake_time > 0.0:
		_shake_time -= delta
		var falloff := clampf(_shake_time / _shake_duration, 0.0, 1.0)
		_camera.offset = Vector2(
			randf_range(-_shake_strength, _shake_strength),
			randf_range(-_shake_strength, _shake_strength)
		) * falloff
		if _shake_time <= 0.0:
			_camera.offset = Vector2.ZERO
			_shake_strength = 0.0
