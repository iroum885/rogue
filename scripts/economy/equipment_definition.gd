class_name EquipmentDefinition
extends ItemDefinition

## Passive equipment: holding it applies its attribute modifiers.
##
## The modifiers are registered while the item sits in a passive slot and
## removed again when the slot is replaced or the run ends. One equipment
## carries at most one modifier per attribute kind, because registering the
## same source and kind again replaces the previous value.

@export var attribute_modifiers: Array[AttributeModifierDefinition] = []


func _init() -> void:
	kind = Kind.PASSIVE
