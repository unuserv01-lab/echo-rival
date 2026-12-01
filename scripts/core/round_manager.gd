# round_manager.gd — round timer, round setup, intermission (GDD §2, §6).
# Owned by Swarm A; GameManager owns the flow decisions (win/lose/score),
# this node owns the clock and the per-round setup.
class_name RoundManager
extends Node

signal timer_ticked(time_left: float)
signal intermission_ticked(time_left: float)

const ROUND_DURATION := 60.0
const ROUND5_DURATION := 90.0
const INTERMISSION_DURATION := 8.0

var round_no := 1
var time_left := 0.0
var intermission_left := 0.0
var in_intermission := false

var _running := false
var _gm: Node = null
var _player: Node = null
var _echo: Node = null
var _arena: Arena = null

func _ready() -> void:
	add_to_group("round_manager")
	_gm = get_node_or_null("/root/GameManager")
	# Group lookups are refreshed in _setup_round (not here): _ready fires
	# in tree order, so siblings may not have joined their groups yet.
	if _gm != null and _gm.has_method("register_round_manager"):
		_gm.register_round_manager(self)

func _ensure_refs() -> void:
	if _player == null or not is_instance_valid(_player):
		_player = get_tree().get_first_node_in_group("player")
	if _echo == null or not is_instance_valid(_echo):
		_echo = get_tree().get_first_node_in_group("echo")
	if _arena == null or not is_instance_valid(_arena):
		_arena = get_tree().get_first_node_in_group("arena") as Arena

func get_duration_for_round(n: int) -> float:
	return ROUND5_DURATION if n == 5 else ROUND_DURATION

func start_round(n: int) -> void:
	round_no = n
	time_left = get_duration_for_round(n)
	in_intermission = false
	_running = true
	_setup_round(n)

func start_intermission() -> void:
	in_intermission = true
	intermission_left = INTERMISSION_DURATION
	_running = false
	intermission_ticked.emit(intermission_left)

func skip_intermission() -> void:
	if not in_intermission:
		return
	in_intermission = false
	intermission_left = 0.0
	if _gm != null and _gm.has_method("on_intermission_finished"):
		_gm.on_intermission_finished()

## Called by GameManager when the intermission ends via any path (timer,
## skip, or the menu's CONTINUE) so the round timer is not stuck behind a
## stale intermission flag.
func cancel_intermission() -> void:
	in_intermission = false
	intermission_left = 0.0

func _process(delta: float) -> void:
	if in_intermission:
		intermission_left -= delta
		intermission_ticked.emit(maxf(0.0, intermission_left))
		if intermission_left <= 0.0:
			in_intermission = false
			if _gm != null and _gm.has_method("on_intermission_finished"):
				_gm.on_intermission_finished()
		return
	if not _running:
		return
	time_left -= delta
	timer_ticked.emit(maxf(0.0, time_left))
	if time_left <= 0.0:
		_running = false
		time_left = 0.0
		if _gm != null and _gm.has_method("on_timer_expired"):
			_gm.on_timer_expired()

## Per-round setup (GDD §2/§6): player HP refills to 100, ECHO 100,
## MIRROR 150; positions reset; live mines/telegraphs cleared.
func _setup_round(n: int) -> void:
	_ensure_refs()
	_clear_round_nodes()
	if _player != null and _player.has_method("reset_for_round"):
		_player.reset_for_round(Arena.PLAYER_SPAWN)
	if _echo != null and _echo.has_method("reset_for_round"):
		_echo.reset_for_round(Arena.ECHO_SPAWN, n, n == 5)

func _clear_round_nodes() -> void:
	get_tree().call_group("trap_mine", "queue_free")
	get_tree().call_group("telegraph", "queue_free")

func get_time_left() -> float:
	return time_left if _running else 0.0

func get_round_time() -> float:
	return get_duration_for_round(round_no) - time_left

func get_intermission_left() -> float:
	return intermission_left if in_intermission else 0.0
