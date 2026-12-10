class_name DamageStation
extends LabStation

## Workbench for the damage formula.
##
## Every hit the player lands is read from the outcome the combat code produced,
## so the numbers shown here are the numbers the game used. The station never
## recalculates a damage value on its own; the breakdown travels with the
## outcome as the single source of truth.

@onready var target: LabDummy = $Target

var _last_breakdown: DamageBreakdown = null
var _total_damage: int = 0
var _hit_count: int = 0
var _crit_count: int = 0
var _last_interrupted: bool = false


func get_tunable_target() -> LabDummy:
	return target


func on_reset() -> void:
	_last_breakdown = null
	_total_damage = 0
	_hit_count = 0
	_crit_count = 0
	_last_interrupted = false
	if target != null:
		target.reset()


func on_player_hit_landed(outcome: HitOutcome) -> void:
	if outcome == null or target == null:
		return
	if outcome.target != target:
		return
	_hit_count += 1
	_total_damage += outcome.final_damage
	_last_interrupted = outcome.behavior_interrupted
	if outcome.is_crit:
		_crit_count += 1
	if outcome.damage_breakdown != null:
		_last_breakdown = outcome.damage_breakdown


## The breakdown of the last hit, or null when no hit landed yet.
func get_last_breakdown() -> DamageBreakdown:
	return _last_breakdown


func get_total_damage() -> int:
	return _total_damage


## How many hits landed on the bench target.
func get_hit_count() -> int:
	return _hit_count


func get_debug_lines() -> Array[String]:
	var lines: Array[String] = super.get_debug_lines()
	lines.append("命中 %d 次 | 暴击 %d 次 | 累计伤害 %d | 上次是否被打断 %s" % [
		_hit_count, _crit_count, _total_damage, "是" if _last_interrupted else "否",
	])
	if _last_breakdown != null:
		lines.append("伤害分项：基础 %.2f × 攻击 %.2f × 暴击 %.2f × 目标 %.2f = %.2f → %d" % [
			_last_breakdown.base_damage,
			_last_breakdown.attacker_multiplier,
			_last_breakdown.crit_multiplier,
			_last_breakdown.target_multiplier,
			_last_breakdown.raw_damage,
			_last_breakdown.final_damage,
		])
	else:
		lines.append("伤害分项：尚无命中")
	if target != null:
		lines.append_array(target.get_debug_lines())
	return lines
