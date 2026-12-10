class_name WeaponInstance
extends Node2D

## Node form of a weapon that is in a character's hands.
##
## A WeaponDefinition is static data, so it cannot carry the parts of a weapon
## that need to exist at runtime: the placeholder visuals and the components
## that only make sense while the weapon is equipped (the knockback profile,
## for example). The instance is that runtime half; the definition stays the
## single source of truth for the moves.
##
## The AttackComponent accepts either a plain definition or an instance. When
## an instance is present it wins, because it also owns the components.

## Static definition of the weapon. The moves always come from here.
@export var definition: WeaponDefinition
## Optional visual scene instantiated as a child of this node.
@export var visual_scene: PackedScene

var _visual: Node2D = null


func _ready() -> void:
	if visual_scene != null and _visual == null:
		_visual = visual_scene.instantiate() as Node2D
		if _visual != null:
			add_child(_visual)


## Assigns the definition this instance represents.
func setup(new_definition: WeaponDefinition) -> void:
	definition = new_definition


## The weapon side knockback profile, or null when the weapon has none.
func get_knockback_component() -> KnockbackComponent:
	return get_node_or_null("KnockbackComponent") as KnockbackComponent
