class_name HitOutcome
extends RefCounted

## Result of one received hit.
##
## The target's frozen attribute list is carried in `attributes`, so the
## attacker can react to the state of the target it just hit (for example a
## lifesteal check or a proc on a frozen target).

var target: Node = null
## Frozen attribute list of the target at the moment of the hit.
var attributes: AttributeSnapshot = null
## The hit information that produced this outcome.
var info: HitInfo = null
## Damage actually removed from the target's health.
var final_damage: int = 0
var is_crit: bool = false
## The terms that produced the damage. Null when the hit was ignored before
## any damage was calculated.
var damage_breakdown: DamageBreakdown = null
## True when the hit changed the target's behaviour state.
var behavior_interrupted: bool = false
## True when the target died from this hit.
var killed: bool = false
## Skill states that were applied: {kind, applied}.
var applied_effects: Array[Dictionary] = []
## Hit stop duration the attacker should honour.
var hit_stop_sec: float = 0.0
## How hard the screen should shake for this hit. It comes from the move
## data, so the feedback follows the weapon instead of the other way round.
var shake_strength: float = 0.0
## False when the hit was ignored (dead, invulnerable, same faction).
var landed: bool = false


func was_effect_applied(kind: SkillState.Kind) -> bool:
	for entry in applied_effects:
		if entry.get("kind") == kind:
			return bool(entry.get("applied", false))
	return false
