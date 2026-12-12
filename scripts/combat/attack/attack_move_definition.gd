class_name AttackMoveDefinition
extends Resource

## One attack state machine: 前摇 (wind-up), 生效 (active), 后摇 (recovery).
##
## A weapon owns an ordered list of these. Each entry describes one segment of
## a combo; next_move_index decides which segment follows when the player
## presses attack again during the recovery phase.

## Movement policy during this move.
## LOCK: the character controller does not request MOVE/JUMP, the attack owns
## the body. CANCEL: normal requests are issued and 移动 outranks 准备, so the
## attack ends as soon as the player moves.
enum MovementPolicy {
	LOCK,
	CANCEL,
}

@export var id: StringName = &"move.unnamed"

@export_group("Timing")
## Wind-up duration in seconds, scaled by the attacker's 前摇减少 attribute.
@export var windup_sec: float = 0.16
## Active duration in seconds. The hitbox is open during this phase.
@export var active_sec: float = 0.10
## Recovery duration in seconds.
@export var recovery_sec: float = 0.28
## Seconds between two hits inside one active phase. 0 means a single hit.
@export var hit_interval_sec: float = 0.0
## Combat pause requested on hit.
@export var hit_stop_sec: float = 0.045

@export_group("Movement")
@export var movement_policy: MovementPolicy = MovementPolicy.LOCK
## Impulse applied to the attacker when the active phase starts.
@export var self_impulse: Vector2 = Vector2.ZERO

@export_group("Hitbox")
## Health box offset relative to the attacker, positive x is forward.
@export var hitbox_offset: Vector2 = Vector2(36.0, -9.0)
## Health box size. The visual arc uses the same numbers so what is drawn and
## what is tested cannot drift apart.
@export var hitbox_size: Vector2 = Vector2(58.0, 54.0)
## Zero means unlimited targets per hit.
@export var max_targets: int = 0

@export_group("Damage")
@export var damage_multiplier: float = 1.0
@export var base_damage: float = 2.0
@export var hit_stun_sec: float = 0.24
@export var knockback: Vector2 = Vector2(300.0, -95.0)
## Behaviour state forced on the target. IDLE means no forced behaviour.
@export var forced_behavior: BehaviorState.Kind = BehaviorState.Kind.HIT
@export var can_crit: bool = true
## Skill states applied on hit, see HitEffect.
@export var effects: Array[HitEffect] = []

@export_group("Combo")
## Segment to enter when attack is buffered during recovery. -1 ends the combo.
@export var next_move_index: int = -1

@export_group("Feedback")
## Asset ids registered in docs/production/ART_ASSET_CATALOG.md.
@export var vfx_id: StringName = &"vfx.hit.basic"
@export var shake_strength: float = 0.0


func get_hitbox_shape() -> RectangleShape2D:
	var shape := RectangleShape2D.new()
	shape.size = hitbox_size
	return shape


## Builds the hit info this move hands to targets.
func build_hit_info(
	source: Node,
	source_id: StringName,
	faction: StringName,
	attack_power: float,
	lifesteal: float,
	is_crit: bool = false
) -> HitInfo:
	var info := HitInfo.new()
	info.source = source
	info.source_id = source_id
	info.faction = faction
	info.base_damage = base_damage
	info.damage_multiplier = damage_multiplier * attack_power
	info.is_crit = is_crit
	info.hit_stun_sec = hit_stun_sec
	info.knockback = knockback
	info.hit_stop_sec = hit_stop_sec
	info.shake_strength = shake_strength
	info.forced_behavior = forced_behavior
	info.effects = effects.duplicate()
	info.lifesteal = lifesteal
	info.can_crit = can_crit
	return info
