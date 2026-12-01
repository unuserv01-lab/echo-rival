# habit_profile.gd — Snapshot of the player's weighted habit metrics (GDD §7.3).
#
# Produced by PatternRecorder.get_profile() every 0.5 s and frozen by
# freeze_for_boss() at Round 5 start for MIRROR. Consumers (EchoAI,
# Adaptations, MirrorBoss, HUD) read it; nobody mutates a profile in place —
# use clone() to take a private copy.
#
# Sentinel values ("INSUFFICIENT DATA", GDD §7.3):
#   side_bias = -1.0            → fewer than 1 weighted ATTACK
#   telegraph_dodge_rate = -1.0 → fewer than 1 telegraph-active DODGE
#   rhythm_cv = -1.0            → fewer than 12 same-round ATTACKs
#   retreat_share = -1.0        → no MOVE_SAMPLE with echo_dist_px/player_x
#   median_dodge_ms = -1.0      → fewer than 5 DODGEs with reaction_ms >= 0
#   mean_attack_interval = -1.0 → fewer than 12 same-round ATTACKs
#   last_attack_t = -1.0        → no ATTACK recorded yet
# aggression_index is a rolling-window count, so 0.0 is a real value (no data
# in the last 10 s), never a sentinel.
class_name HabitProfile
extends RefCounted

# --- Metrics (GDD §7.3) ----------------------------------------------------
var side_bias: float = -1.0             # 0.25..1.0, -1.0 = insufficient data
var dominant_side: int = GameEvents.SIDE_LEFT
var rarest_side: int = GameEvents.SIDE_LEFT
var telegraph_dodge_rate: float = -1.0  # 0..1, -1.0 = insufficient data
var aggression_index: float = 0.0       # 0..~10 (rolling 10 s window)
var rhythm_cv: float = -1.0             # 0..~1, -1.0 = insufficient data
var retreat_share: float = -1.0         # 0..1, -1.0 = insufficient data

# --- MIRROR inputs (GDD §9) ------------------------------------------------
var top_combo: Array = ["DASH", "SLASH", "SLASH"]  # top-1 3-action sequence
var median_dodge_ms: float = -1.0       # -1.0 = fewer than 5 samples (use 150 ms)

# --- A4 parry inputs (GDD §8 A4) -------------------------------------------
# Additive fields (not in the MODULES.md §4 listing — needed so EchoAI can
# predict the next beat without a recorder reference; see report).
var mean_attack_interval: float = -1.0  # mean of last 12 inter-ATTACK intervals (s)
var last_attack_t: float = -1.0          # round time of the most recent ATTACK (s)

# --- Diagnostics -----------------------------------------------------------
var sample_counts: Dictionary = {
	"attacks": 0,              # raw ATTACK count in buffer
	"weighted_attacks": 0.0,   # decay-weighted ATTACK count
	"telegraphs": 0,           # raw telegraph-active DODGE count in buffer
	"weighted_telegraphs": 0.0,
	"dodges": 0,
	"move_samples": 0,
	"damage_taken": 0,
	"staggers": 0,
}
var frozen: bool = false  # true when this snapshot was taken by freeze_for_boss()


func clone() -> HabitProfile:
	var p := HabitProfile.new()
	p.side_bias = side_bias
	p.dominant_side = dominant_side
	p.rarest_side = rarest_side
	p.telegraph_dodge_rate = telegraph_dodge_rate
	p.aggression_index = aggression_index
	p.rhythm_cv = rhythm_cv
	p.retreat_share = retreat_share
	p.top_combo = top_combo.duplicate()
	p.median_dodge_ms = median_dodge_ms
	p.mean_attack_interval = mean_attack_interval
	p.last_attack_t = last_attack_t
	p.sample_counts = sample_counts.duplicate()
	p.frozen = frozen
	return p


func has_side_data() -> bool:
	return side_bias >= 0.0


func has_telegraph_data() -> bool:
	return telegraph_dodge_rate >= 0.0


func has_rhythm_data() -> bool:
	return rhythm_cv >= 0.0


func has_retreat_data() -> bool:
	return retreat_share >= 0.0


func describe() -> String:
	return "side_bias=%.2f (%s) tele_dodge=%.2f aggr=%.2f rhythm_cv=%.2f retreat=%.2f median_dodge=%.0fms combo=%s" % [
		side_bias, GameEvents.side_name(dominant_side), telegraph_dodge_rate,
		aggression_index, rhythm_cv, retreat_share, median_dodge_ms,
		str(top_combo),
	]
