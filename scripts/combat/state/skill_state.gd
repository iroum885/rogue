class_name SkillState
extends RefCounted

## Skill state (技能状态). Skill states carry no priority and never drive the
## behaviour state machine; they change how the holder reacts to other systems.
##
## - SUPER_ARMOR (霸体): every interrupt is refused, so 受击 never lands and the
##   holder never enters a hit stun window.
## - HOLY (圣洁): negative skill states cannot be applied to the holder, and
##   applying it purges 污垢 plus every other negative state already present.
## - FILTH (污垢): the negative marker that lets negative effects always land.
##   It can never be applied while HOLY is present.
## - BLEED (流血): drains a percentage of maximum health per second.

enum Kind {
	SUPER_ARMOR, ## 霸体
	HOLY, ## 圣洁
	FILTH, ## 污垢
	BLEED, ## 流血
}

var kind: Kind = Kind.SUPER_ARMOR
## Seconds the state stays active. Zero or less means it lasts until removed.
var duration: float = 0.0
var elapsed: float = 0.0
## Only meaningful for BLEED: fraction of maximum health drained per second.
var bleed_ratio_per_sec: float = 0.0


## Negative kinds are the ones HOLY protects against and FILTH marks as allowed.
## SUPER_ARMOR and HOLY themselves are buffs, not negatives.
static func is_negative(state_kind: Kind) -> bool:
	match state_kind:
		Kind.FILTH, Kind.BLEED:
			return true
	return false


func _init(state_kind: Kind = Kind.SUPER_ARMOR, state_duration: float = 0.0) -> void:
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
