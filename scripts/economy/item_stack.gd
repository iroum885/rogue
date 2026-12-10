class_name ItemStack
extends RefCounted

## Runtime half of an item: the shared definition plus the count and the
## order in which the stack entered the inventory.
##
## The definition stays read-only. Everything that changes while the item is
## carried lives here, which is what keeps the .tres files shareable.

var definition: ItemDefinition
var count: int = 1
## Monotonic sequence number assigned by the inventory. The smallest value is
## the oldest stack, which is the one an automatic replacement removes.
var acquired_seq: int = 0


func _init(item_definition: ItemDefinition = null, item_count: int = 1) -> void:
	definition = item_definition
	count = maxi(1, item_count)


func get_display_name() -> String:
	if definition == null:
		return ""
	return definition.display_name


func get_max_stack() -> int:
	if definition == null:
		return 1
	return maxi(1, definition.stack_max)


func is_full() -> bool:
	return count >= get_max_stack()


## True when this stack can absorb the count of another stack of the same
## item without exceeding the stack limit.
func can_stack(other: ItemStack) -> bool:
	if definition == null or other == null or other.definition == null:
		return false
	return definition == other.definition and count < get_max_stack()


## A copy of this stack with the same definition, count and sequence number.
func copy_stack() -> ItemStack:
	var copied := ItemStack.new(definition, count)
	copied.acquired_seq = acquired_seq
	return copied
