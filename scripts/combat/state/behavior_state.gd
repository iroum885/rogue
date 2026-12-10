class_name BehaviorState
extends RefCounted

## Behaviour state of a character. A character holds exactly one behaviour
## state at a time; switching is driven by interrupt (follows priority) and
## change (ignores priority).
##
## KNOCKDOWN and LAUNCH share one priority tier but stay two separate states:
## same tier interrupts each other, and they are still independently queryable.
##
## READY (准备) shares the IDLE tier. The attack state machine writes it while
## an attack is in wind-up or recovery, so those phases can be displaced by any
## normal behaviour request while the attack owns the body.
##
## KNOCKBACK (击退) is the fourth tier-5 state: the character is pushed away
## without falling over. It shares the tier with 倒地 and 击飞 but stays a
## separate state, because "pushed back" and "lying on the floor" must remain
## independently queryable.

enum Kind {
	IDLE, ## 待机
	MOVE, ## 移动
	JUMP, ## 跳跃
	ATTACK, ## 攻击
	HIT, ## 受击
	KNOCKDOWN, ## 倒地
	LAUNCH, ## 击飞
	READY, ## 准备
	KNOCKBACK, ## 击退
}

## Higher value wins. 倒地, 击飞 and 击退 sit on the same tier on purpose.
## 准备 (READY) shares the 待机 tier so an attack in wind-up or recovery can
## still be displaced by any normal behaviour request.
const PRIORITY_BY_KIND: Dictionary = {
	Kind.IDLE: 0,
	Kind.READY: 0,
	Kind.MOVE: 1,
	Kind.JUMP: 2,
	Kind.ATTACK: 3,
	Kind.HIT: 4,
	Kind.KNOCKDOWN: 5,
	Kind.LAUNCH: 5,
	Kind.KNOCKBACK: 5,
}

var kind: Kind = Kind.IDLE
## Seconds the state stays active. Zero or less means it never times out.
var duration: float = 0.0
var elapsed: float = 0.0
## State this one falls into when its timer expires. IDLE means the owner falls
## back to its default behaviour.
var next_kind: Kind = Kind.IDLE


static func priority_of(state_kind: Kind) -> int:
	return PRIORITY_BY_KIND.get(state_kind, 0)


func _init(state_kind: Kind = Kind.IDLE, state_duration: float = 0.0) -> void:
	kind = state_kind
	duration = state_duration


func has_timeout() -> bool:
	return duration > 0.0


func remaining() -> float:
	if not has_timeout():
		return INF
	return maxf(duration - elapsed, 0.0)


## Advances the internal timer and reports whether the state timed out.
func advance(delta: float) -> bool:
	if not has_timeout():
		return false
	elapsed += delta
	return elapsed >= duration


func get_priority() -> int:
	return priority_of(kind)
