class_name PickupItem
extends Area2D

## A ground item the player can walk up to and pick up.
##
## The item only holds the shared definition and the count. The admission
## rules live in the InventoryComponent and the interaction lives in the
## player side PickupComponent, so this node stays a passive world object.
##
## The area publishes itself on the pickup layer and never listens, so only
## the player side decides what happens.

## Item definition. Shared, never written at runtime.
@export var definition: ItemDefinition
## How many items this pickup holds.
@export var count: int = 1
## Kept when the room is cleared. Scene placed items use this so a reward
## that was put there on purpose is not swept away with the dropped clutter.
@export var persistent: bool = false

@onready var icon: Polygon2D = $Icon
@onready var name_label: Label = $NameLabel


func _ready() -> void:
	_apply_visual()


func get_display_name() -> String:
	if definition == null:
		return ""
	return definition.display_name


func _apply_visual() -> void:
	if icon != null:
		icon.color = _kind_color()
	if name_label != null:
		var text := get_display_name()
		name_label.text = text
		name_label.visible = text != ""


func _kind_color() -> Color:
	if definition == null:
		return Color(0.70, 0.70, 0.75)
	match definition.kind:
		ItemDefinition.Kind.WEAPON:
			return Color(0.95, 0.72, 0.25)
		ItemDefinition.Kind.PASSIVE:
			return Color(0.45, 0.78, 0.95)
		ItemDefinition.Kind.CONSUMABLE:
			return Color(0.55, 0.90, 0.60)
		_:
			return Color(0.70, 0.70, 0.75)
