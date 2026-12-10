class_name DamageBreakdown
extends RefCounted

## The terms that produced one hit's damage.
##
## The breakdown mirrors the hit pipeline exactly, so a diagnostics view can
## show why a hit dealt the number it dealt instead of only the final value.
## It is produced on the receiving side inside receive_hit(), which keeps the
## combat code the single authority for the damage formula.

## Damage of the move before any multiplier.
var base_damage: float = 0.0
## Multiplier of the move times the attacker's 攻击 attribute.
var attacker_multiplier: float = 1.0
## Critical hit multiplier. 1.0 when the hit was not a critical one.
var crit_multiplier: float = 1.0
## Multiplier the target's 防御 attribute applied to the incoming damage.
var target_multiplier: float = 1.0
## Damage before it was rounded to whole points.
var raw_damage: float = 0.0
## Damage after rounding, with the minimum of one point.
var final_damage: int = 0
## True when the hit was a critical one.
var is_crit: bool = false


func to_dictionary() -> Dictionary:
	return {
		"base_damage": base_damage,
		"attacker_multiplier": attacker_multiplier,
		"crit_multiplier": crit_multiplier,
		"target_multiplier": target_multiplier,
		"raw_damage": raw_damage,
		"final_damage": final_damage,
		"is_crit": is_crit,
	}
