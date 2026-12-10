class_name CharacterDefinition
extends Resource

## Static stat block for a character (player or enemy).
##
## Runtime values live in AttributesComponent; this resource is the shared,
## read-only baseline and must never be written at runtime.
## 防御 is a percentage-style value fed through the prototype curve documented in
## AttributesComponent.get_damage_taken_multiplier().

@export var id: StringName = &"character.unknown"
@export var display_name: String = ""
@export var faction: StringName = &"player"
@export var max_health: int = 8
@export var attack_power: float = 1.0
## Baseline 防御 percentage. 0.25 means +25%.
@export var defense: float = 0.0
@export var crit_chance: float = 0.0
## Damage multiplier applied on a critical hit. 1.5 means 150% damage.
@export var crit_damage: float = 1.5
@export var move_speed: float = 300.0
@export var jump_velocity: float = -560.0
## 0..1 fraction removed from incoming knockback.
@export var knockback_resistance: float = 0.0
## 0..1 fraction removed from incoming hit stun.
@export var stun_resistance: float = 0.0
## Base seconds of the 击退 (knockback) behaviour state. The matching
## percentage attribute scales it, so the base stays a plain number here.
@export var base_knockback_sec: float = 0.45
## Base seconds of the 击飞 (launch) behaviour state.
@export var base_launch_sec: float = 0.45
## Base seconds of the 倒地 (knockdown) behaviour state.
@export var base_knockdown_sec: float = 0.55
@export var tags: Array[StringName] = []
