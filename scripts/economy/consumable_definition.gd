class_name ConsumableDefinition
extends ItemDefinition

## Consumable: used from a quick slot, then the stack shrinks by one.
##
## The effect is described by the data, so adding a new consumable does not
## need a new branch in the inventory.

## Health restored when used. Zero means the consumable has no healing effect
## yet, in which case using it is refused instead of wasting the item.
@export var heal_amount: int = 0


func _init() -> void:
	kind = Kind.CONSUMABLE
