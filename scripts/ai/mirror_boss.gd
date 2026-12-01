# mirror_boss.gd — MIRROR boss construction (GDD §9).
#
# Round 5 replaces ECHO with MIRROR, built mechanically from the run's final
# (frozen) HabitProfile. MIRROR is not a new AI — it is the player's recorded
# behavior replayed against them.
#
#   * Defense weights: damage from the player's dominant side is reduced 80%
#     (×0.2); from the rarest side increased 50% (×1.5); all other sides ×1.0.
#     Applied in GameManager.apply_damage() (Swarm A) via
#     get_damage_modifier(side, profile): final = round(base × modifier), min 1.
#   * Attack repertoire: the top-1 3-action combo mined by PatternRecorder
#     (profile.top_combo); fallback DASH → SLASH → SLASH. Each step is
#     preceded by a red telegraph (§8.0) — Swarm A performs the execution.
#   * Dodge timing: MIRROR dodges after a delay equal to the player's median
#     dodge reaction; fewer than 5 samples → fixed 150 ms fallback.
#   * Speed: flat 260 px/s, 150 HP, 90 s timer (GDD §4). MIRROR speed never
#     scales with the player's aggression.
#   * Balanced mirror: if the player has no strong habits (side_bias below
#     the A1 threshold, i.e. no dominant-side habit to armor against), MIRROR
#     spawns with no defense bonus/penalty, the generic combo, and 150 ms
#     dodge delay. A varied player faces a fair boss.
class_name MirrorBoss
extends RefCounted

const DOMINANT_MODIFIER := 0.2   # -80% damage from the dominant side
const RAREST_MODIFIER := 1.5     # +50% damage from the rarest side
const NEUTRAL_MODIFIER := 1.0
const FALLBACK_DODGE_MS := 150.0
const GENERIC_COMBO: Array = ["DASH", "SLASH", "SLASH"]

# A strong side habit exists when the frozen profile's side_bias reached the
# A1 trigger threshold (GDD §9.2: "all metrics below thresholds" → balanced).
static func has_strong_side_habit(profile: HabitProfile) -> bool:
	return profile.side_bias >= GameEvents.A1_THRESHOLD


static func is_balanced(profile: HabitProfile) -> bool:
	return not has_strong_side_habit(profile)


static func get_damage_modifier(side: int, profile: HabitProfile) -> float:
	if is_balanced(profile):
		return NEUTRAL_MODIFIER
	if side == profile.dominant_side:
		return DOMINANT_MODIFIER
	if side == profile.rarest_side:
		return RAREST_MODIFIER
	return NEUTRAL_MODIFIER


static func get_dodge_delay_ms(profile: HabitProfile) -> float:
	if profile.median_dodge_ms >= 0.0:
		return profile.median_dodge_ms
	return FALLBACK_DODGE_MS


static func get_combo(profile: HabitProfile) -> Array:
	if is_balanced(profile):
		return GENERIC_COMBO.duplicate()
	if profile.top_combo.size() == 3:
		return profile.top_combo.duplicate()
	return GENERIC_COMBO.duplicate()


# Full boss config for Swarm A's round-5 setup. `balanced` is exposed so the
# HUD / victory screen can say whether the player faced a fair mirror.
static func build(profile: HabitProfile) -> Dictionary:
	var balanced := is_balanced(profile)
	return {
		"speed": Difficulty.get_echo_speed(5),   # flat 260 px/s
		"hp": Difficulty.get_echo_hp(5),         # 150
		"timer": Difficulty.get_round_timer(5),  # 90 s
		"combo": get_combo(profile),
		"dodge_delay_ms": get_dodge_delay_ms(profile),
		"dominant_side": profile.dominant_side,
		"rarest_side": profile.rarest_side,
		"dominant_modifier": NEUTRAL_MODIFIER if balanced else DOMINANT_MODIFIER,
		"rarest_modifier": NEUTRAL_MODIFIER if balanced else RAREST_MODIFIER,
		"balanced": balanced,
		"frozen_profile": profile,
	}
