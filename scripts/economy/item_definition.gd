class_name ItemDefinition
extends Resource

## Base definition for everything the player can carry.
##
## A definition is static content: it is authored as a .tres and shared by
## every runtime instance that references it. The runtime half of an item is
## the ItemStack, which holds the count and the acquisition order; the stack
## never writes back into the definition.

enum Kind {
	WEAPON, ## 武器
	PASSIVE, ## 被动装备
	CONSUMABLE, ## 消耗品
	MATERIAL, ## 材料
}

@export var id: StringName = &"item.unnamed"
@export var display_name: String = ""
@export var description: String = ""
## Which slot family this item belongs to.
@export var kind: Kind = Kind.MATERIAL
## Maximum count in one stack. One means the item never stacks.
@export var stack_max: int = 1
@export var tags: Array[StringName] = []


## Scene used as the icon of this item. Items without an icon fall back to a
## placeholder shape on the HUD.
func get_icon_scene() -> PackedScene:
	return null
