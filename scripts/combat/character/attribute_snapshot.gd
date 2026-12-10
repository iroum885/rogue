class_name AttributeSnapshot
extends RefCounted

## Frozen attribute list ("属性列表") produced for one received hit.
##
## A snapshot is built once per receive_hit() call and never mutated afterwards.
## Multi-segment attacks freeze one snapshot per segment, so callers must not
## assume a snapshot stays valid across segments.

var instance_id: int = 0
var definition_id: StringName = &""
var faction: StringName = &""
var global_position: Vector2 = Vector2.ZERO
var facing: float = 1.0

# --- 状态模块快照 ---------------------------------------------------------

var behavior_kind: BehaviorState.Kind = BehaviorState.Kind.IDLE
var behavior_priority: int = 0
var behavior_remaining: float = 0.0
## Array of {kind: SkillState.Kind, remaining: float}.
var skill_states: Array[Dictionary] = []
## AttributeState.Kind -> accumulated percentage.
var attribute_percents: Dictionary = {}
var is_interrupt_immune: bool = false
var has_filth: bool = false

# --- 战斗属性（最终值） ---------------------------------------------------

var max_health: int = 0
var current_health: int = 0
var health_ratio: float = 0.0
var attack_power: float = 1.0
## Final damage reduction ratio in 0..1 range (never negative).
var damage_reduction: float = 0.0
## Multiplier applied to incoming damage: 1.0 = no change.
var damage_taken_multiplier: float = 1.0
var crit_chance: float = 0.0
var crit_damage: float = 1.5
var windup_multiplier: float = 1.0
## Reported for diagnostics. The hit-stun scaling itself is applied by
## StateComponent when it builds the 受击 behaviour state.
var hit_stun_multiplier: float = 1.0
var move_speed: float = 0.0
var jump_multiplier: float = 1.0
var lifesteal: float = 0.0
var knockback_resistance: float = 0.0
var stun_resistance: float = 0.0
## Seconds the 击退 (knockback) behaviour state lasts for this character.
var knockback_duration: float = 0.0
## Seconds the 击飞 (launch) behaviour state lasts for this character.
var launch_duration: float = 0.0
## Seconds the 倒地 (knockdown) behaviour state lasts for this character.
var knockdown_duration: float = 0.0

# --- 装备与词条 -----------------------------------------------------------

## Array of {source_id: StringName, kind: AttributeState.Kind, percent: float}.
var modifiers: Array[Dictionary] = []
var tags: Array[StringName] = []
## SkillState.Kind values the target refuses regardless of 圣洁.
var immunities: Array[int] = []

# --- 受击反应 -------------------------------------------------------------

var invulnerable: bool = false
var invulnerable_remaining: float = 0.0
var dead: bool = false
## Reserved for a future poise system; unused while 霸体 is expressed as a
## skill state.
var poise: float = 0.0

func to_dictionary() -> Dictionary:
	return {
		"instance_id": instance_id,
		"definition_id": definition_id,
		"faction": faction,
		"global_position": global_position,
		"facing": facing,
		"behavior_kind": behavior_kind,
		"behavior_priority": behavior_priority,
		"behavior_remaining": behavior_remaining,
		"skill_states": skill_states.duplicate(true),
		"attribute_percents": attribute_percents.duplicate(true),
		"is_interrupt_immune": is_interrupt_immune,
		"has_filth": has_filth,
		"max_health": max_health,
		"current_health": current_health,
		"health_ratio": health_ratio,
		"attack_power": attack_power,
		"damage_reduction": damage_reduction,
		"damage_taken_multiplier": damage_taken_multiplier,
		"crit_chance": crit_chance,
		"crit_damage": crit_damage,
		"windup_multiplier": windup_multiplier,
		"hit_stun_multiplier": hit_stun_multiplier,
		"move_speed": move_speed,
		"jump_multiplier": jump_multiplier,
		"lifesteal": lifesteal,
		"knockback_resistance": knockback_resistance,
		"stun_resistance": stun_resistance,
		"knockback_duration": knockback_duration,
		"launch_duration": launch_duration,
		"knockdown_duration": knockdown_duration,
		"modifiers": modifiers.duplicate(true),
		"tags": tags.duplicate(),
		"immunities": immunities.duplicate(),
		"invulnerable": invulnerable,
		"invulnerable_remaining": invulnerable_remaining,
		"dead": dead,
		"poise": poise,
	}
