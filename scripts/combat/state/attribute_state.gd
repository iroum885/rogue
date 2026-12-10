class_name AttributeState
extends RefCounted

## Percentage based attribute state (属性状态).
##
## The holder keeps at most one instance per attribute kind, and each instance
## carries a single signed percentage. Repeated increase()/decrease() calls on
## the same kind accumulate into that one percentage, so same-kind modifiers
## stack additively and are never clamped: the total may go below -100% or
## above +100%.
##
## increase()/decrease() both take a magnitude; only the direction differs.
## Consumers read percent or get_multiplier() and decide how to apply it to the
## base value, so "攻击前摇时间减少" simply carries a negative percentage.

enum Kind {
	LIFESTEAL, ## 吸血
	ATTACK, ## 攻击
	DEFENSE, ## 防御
	MOVE_SPEED, ## 移速
	JUMP_HEIGHT, ## 跳跃高度
	HIT_STUN, ## 击中僵直
	SKILL_COOLDOWN, ## 技能冷却
	ATTACK_WINDUP_REDUCTION, ## 攻击前摇时间减少
	KNOCKBACK_DURATION, ## 击退时长
	LAUNCH_DURATION, ## 击飞时长
	KNOCKDOWN_DURATION, ## 倒地时长
}

var kind: Kind = Kind.ATTACK
## Signed percentage; 0.1 means +10%.
var percent: float = 0.0


func _init(state_kind: Kind = Kind.ATTACK) -> void:
	kind = state_kind


## Adds a positive percentage magnitude.
func increase(amount: float) -> void:
	percent += absf(amount)


## Adds a negative percentage magnitude.
func decrease(amount: float) -> void:
	percent -= absf(amount)


## True once the accumulated percentage cancelled out to zero.
func is_neutral() -> bool:
	return is_zero_approx(percent)


## Multiplier this state implies: 1 + percent.
func get_multiplier() -> float:
	return 1.0 + percent
