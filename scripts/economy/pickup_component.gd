class_name PickupComponent
extends Area2D

## Player side of the pickup interaction.
##
## It watches the ground items in reach, publishes which one is focused so
## the HUD can show a prompt, and performs the pickup when the player asks
## for it. The world item stays passive; this node owns the interaction.
##
## The pickup is a deliberate action: the player walks up to an item and
## presses the pickup key. Nothing is taken automatically.

signal focus_changed(item_name: String)
## The picked up item and, when it replaced something, the item it replaced.
signal pickup_completed(definition: ItemDefinition, replaced: ItemDefinition)
signal pickup_failed(message: String)

## Preloaded here and not in the item script, so the scene and its script do
## not depend on each other.
const PICKUP_SCENE: PackedScene = preload("res://scenes/world/pickups/pickup_item.tscn")

## Inventory the items are taken into. Wired by the owner.
var inventory: InventoryComponent
## Where dropped items are spawned. The room owns this container so it can
## clear the clutter when the wave is done.
@export var items_root: Node

var _candidates: Array[PickupItem] = []
var _current: PickupItem = null


func _ready() -> void:
	area_entered.connect(_on_area_entered)
	area_exited.connect(_on_area_exited)


func _process(_delta: float) -> void:
	_update_current()


## The item the player would pick up right now: the closest one in reach.
func get_current_pickup() -> PickupItem:
	return _current


## Picks up the item in reach.
##
## Returns false when there is nothing to pick up or when the inventory
## refused the item. A refused item stays in the world.
func try_pickup() -> bool:
	if inventory == null or _current == null:
		return false
	var item := _current
	var definition := item.definition
	var result := inventory.add(definition, item.count)
	if result == InventoryComponent.AddResult.REJECTED:
		pickup_failed.emit("背包已满")
		return false
	var replaced: ItemDefinition = null
	if result == InventoryComponent.AddResult.REPLACED:
		var replaced_stack := inventory.last_replaced_stack
		if replaced_stack != null:
			replaced = replaced_stack.definition
		_drop_replaced(replaced_stack)
		inventory.last_replaced_stack = null
	_candidates.erase(item)
	item.queue_free()
	# Recomputing the focus also clears the prompt when nothing else is in
	# reach, and moves it on when there is.
	_update_current()
	pickup_completed.emit(definition, replaced)
	return true


## Puts a stack on the ground next to the player and returns the spawned
## item, or null when nothing could be dropped.
##
## The item is never destroyed: it becomes a pickup the player can take
## again. `persistent` keeps it when the room is cleared, which is what an
## explicit drop wants. The player put it down on purpose, so a later wave
## must not delete it.
func drop_stack(stack: ItemStack, persistent: bool = false) -> PickupItem:
	if stack == null or stack.definition == null:
		return null
	var parent := _items_parent()
	if parent == null:
		return null
	var dropped := PICKUP_SCENE.instantiate() as PickupItem
	dropped.definition = stack.definition
	dropped.count = stack.count
	dropped.persistent = persistent
	parent.add_child(dropped)
	dropped.global_position = global_position + Vector2(0.0, 24.0)
	return dropped


## Removes every ground item that was not placed on purpose.
func clear_dropped_items() -> void:
	var root := items_root
	if root == null:
		return
	for child in root.get_children():
		if child is PickupItem and not (child as PickupItem).persistent:
			child.queue_free()


func _on_area_entered(area: Area2D) -> void:
	var item := area as PickupItem
	if item == null:
		return
	if not _candidates.has(item):
		_candidates.append(item)
	_update_current()


func _on_area_exited(area: Area2D) -> void:
	var item := area as PickupItem
	if item == null:
		return
	_candidates.erase(item)
	_update_current()


func _update_current() -> void:
	var nearest: PickupItem = null
	var nearest_distance := INF
	for candidate in _candidates:
		if not is_instance_valid(candidate):
			continue
		var distance := global_position.distance_to(candidate.global_position)
		if distance < nearest_distance:
			nearest_distance = distance
			nearest = candidate
	if nearest == _current:
		return
	_current = nearest
	focus_changed.emit("" if _current == null else _current.get_display_name())


## Drops a replaced item next to the player. The replaced item is never
## destroyed, so the player can pick it up again.
func _drop_replaced(stack: ItemStack) -> void:
	drop_stack(stack)


func _items_parent() -> Node:
	if items_root != null and is_instance_valid(items_root):
		return items_root
	# Without a room owned container the item lands next to the player, in
	# the room the player belongs to.
	return get_parent()
