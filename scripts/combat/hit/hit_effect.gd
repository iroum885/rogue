class_name HitEffect
extends Resource

## One skill state applied by a hit, for example 污垢 or 流血.
##
## Extends Resource so weapon data can author it in the inspector.

var kind: SkillState.Kind = SkillState.Kind.FILTH
var duration_sec: float = 0.0
## Only meaningful for 流血: fraction of maximum health drained per second.
var bleed_ratio_per_sec: float = 0.0


func _init(
	effect_kind: SkillState.Kind = SkillState.Kind.FILTH,
	effect_duration_sec: float = 0.0,
	bleed_ratio_per_sec: float = 0.0
) -> void:
	kind = effect_kind
	duration_sec = effect_duration_sec
	self.bleed_ratio_per_sec = bleed_ratio_per_sec
