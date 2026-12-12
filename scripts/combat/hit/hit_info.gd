class_name HitInfo
extends RefCounted

## Everything the attacker hands to the target when a hit lands.
##
## A HitInfo is produced by the attack state machine and consumed by
## HitComponent.receive_hit(). It carries no target data: the target's own
## attribute list is frozen by the target and returned in the HitOutcome.

## Node that caused the hit, usually the attacking character.
var source: Node = null
## Stable id of the attacking weapon or move, used for logs and debugging.
var source_id: StringName = &""
## Faction of the attacker. Targets of the same faction ignore the hit.
var faction: StringName = &""
## Base damage before attacker and target modifiers.
var base_damage: float = 0.0
## Multiplier applied to base damage, typically the attacker's 攻击 attribute.
var damage_multiplier: float = 1.0
var is_crit: bool = false
var crit_multiplier: float = 1.0
## Base hit stun in seconds. The target scales it with its own attributes.
var hit_stun_sec: float = 0.0
## Knockback impulse in the attacker's local space.
var knockback: Vector2 = Vector2.ZERO
## Hit stop duration requested by the move.
var hit_stop_sec: float = 0.0
## How hard the screen shakes when this hit lands. It comes from the move
## data, so a heavy attack shakes the view harder than a light one.
var shake_strength: float = 0.0
## Behaviour state forced on the target, e.g. 受击 or 击飞.
var forced_behavior: BehaviorState.Kind = BehaviorState.Kind.HIT
## Skill states applied on hit, e.g. 污垢 or 流血.
var effects: Array[HitEffect] = []
## Fraction of the dealt damage returned to the attacker as health.
var lifesteal: float = 0.0
## True when the attack is allowed to roll a critical hit.
var can_crit: bool = true


func get_damage() -> float:
	var damage := base_damage * damage_multiplier
	if is_crit:
		damage *= crit_multiplier
	return damage
