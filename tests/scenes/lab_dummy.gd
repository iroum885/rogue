class_name LabDummy
extends CharacterBody2D

## Training target for the combat lab.
##
## The dummy only takes hits. It never attacks and never moves, so every hit
## the player lands can be measured without an enemy interfering with the
## numbers.
##
## Defence, health and 霸体 are runtime values: the lab changes them through
## the `lab` command while the scene is running, which is what makes the bench
## useful for tuning the damage curve.
##
## The dummy deliberately owns no behaviour state machine of its own. The state
## module still applies 受击 and the skill states to it, so the damage station
## can observe whether a hit actually interrupted it.

## Modifier source id of the runtime defence value.
const DEFENSE_SOURCE: StringName = &"lab_dummy_defense"
## Body colour while the dummy is untouched.
const BODY_COLOR: Color = Color(0.58, 0.5, 0.4, 1.0)
## Body colour while the dummy is flashing from a hit.
const HIT_COLOR: Color = Color(0.98, 0.86, 0.58, 1.0)
## Seconds the hit flash stays visible.
const FLASH_DURATION: float = 0.18

@onready var body_shape: Polygon2D = $BodyShape
@onready var state_component: StateComponent = $StateComponent
@onready var attributes: AttributesComponent = $AttributesComponent
@onready var health_component: HealthComponent = $HealthComponent
@onready var hit_component: HitComponent = $HitComponent

var _super_armor: bool = false
## Defence of the static definition, so the reported value is the runtime one only.
var _base_defense: float = 0.0
var _flash_remaining: float = 0.0


func _ready() -> void:
	if attributes.definition != null:
		_base_defense = attributes.definition.defense
	hit_component.hit_received.connect(_on_hit_received)
	health_component.health_changed.connect(_on_health_changed)
	health_component.died.connect(_on_died)


func _process(delta: float) -> void:
	if _flash_remaining <= 0.0:
		return
	_flash_remaining -= delta
	if _flash_remaining <= 0.0 and not health_component.is_dead():
		body_shape.color = BODY_COLOR


## Sets the health ceiling of the dummy and refills it.
func set_max_health(value: int) -> void:
	health_component.max_health_override = maxi(1, value)
	health_component.reset()


## The health ceiling the dummy currently has.
func get_max_health() -> int:
	return health_component.get_max_health()


## Sets the defence percentage on top of the definition. 0.25 means the dummy
## takes 20% less damage, following the curve of the attributes component.
func set_defense_percent(percent: float) -> void:
	attributes.add_modifier(DEFENSE_SOURCE, AttributeState.Kind.DEFENSE, percent)


## The defence percentage currently applied on top of the definition.
func get_defense_percent() -> float:
	return attributes.get_defense() - _base_defense


## Turns 霸体 on or off. With it on the dummy refuses every behaviour interrupt,
## so a hit no longer pushes it into 受击.
func set_super_armor(enabled: bool) -> void:
	if enabled:
		state_component.apply_skill(SkillState.Kind.SUPER_ARMOR, 0.0)
	else:
		state_component.remove_skill(SkillState.Kind.SUPER_ARMOR)
	_super_armor = enabled


func is_super_armor() -> bool:
	return _super_armor


## Puts the dummy back into the condition it had when the bench was entered.
func reset() -> void:
	attributes.remove_modifiers(DEFENSE_SOURCE)
	_super_armor = false
	state_component.remove_skill(SkillState.Kind.SUPER_ARMOR)
	state_component.change(BehaviorState.Kind.IDLE)
	health_component.max_health_override = 0
	health_component.reset()
	_flash_remaining = 0.0
	body_shape.color = BODY_COLOR


## The lines this dummy contributes to the lab diagnostics.
func get_debug_lines() -> Array[String]:
	return [
		"木桩 | HP %d/%d | 防御 %+0.0f%% | 霸体 %s" % [
			health_component.current_health,
			health_component.get_max_health(),
			get_defense_percent() * 100.0,
			"开" if is_super_armor() else "关",
		],
	]


func _on_hit_received(_outcome: HitOutcome) -> void:
	_flash_remaining = FLASH_DURATION
	body_shape.color = HIT_COLOR


func _on_health_changed(_current: int, _maximum: int) -> void:
	if health_component.is_dead():
		body_shape.color = Color(0.2, 0.18, 0.16, 1.0)


func _on_died() -> void:
	_flash_remaining = 0.0
	body_shape.color = Color(0.2, 0.18, 0.16, 1.0)
