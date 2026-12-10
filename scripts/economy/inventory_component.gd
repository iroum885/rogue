class_name InventoryComponent
extends Node

## Slot based inventory for one character.
##
## Slots are partitioned by item kind, so a passive never competes with a
## consumable:
## - one weapon slot,
## - a passive row,
## - a consumable row.
##
## The component owns the slot state and the admission rules. It knows nothing
## about the world, the HUD or the input; those talk to it through the public
## methods and the signals below.
##
## The admission order inside one slot family is fixed:
## 1. stack onto an existing stack that is not full,
## 2. take an empty slot,
## 3. replace the oldest slot of that family.
##
## A replaced item is never destroyed. The inventory only reports what it
## replaced, so the caller can drop it in the world where the player can pick
## it up again.

signal inventory_changed
## Emitted when the weapon slot changes, including when it becomes empty.
signal weapon_changed(definition: WeaponDefinition)

enum AddResult {
	ADDED, ## The item took an empty slot.
	STACKED, ## The count was added to an existing stack.
	REPLACED, ## The oldest slot of that family was replaced.
	REJECTED, ## Nothing was taken.
}

@export var passive_capacity: int = 6
@export var consumable_capacity: int = 3
## Weapon used when the weapon slot is empty: the bare fists.
@export var bare_fists: WeaponDefinition
@export var attributes: AttributesComponent
@export var health: HealthComponent

var _weapon_stack: ItemStack = null
var _passive_slots: Array[ItemStack] = []
var _consumable_slots: Array[ItemStack] = []
var _next_seq: int = 1
## The stack that the last add() call replaced. Read it right after add()
## when the caller needs to drop the replaced item.
var last_replaced_stack: ItemStack = null


func _ready() -> void:
	if attributes == null:
		attributes = _find_attributes()
	if health == null:
		health = _find_health()
	_apply_all_passive_modifiers()


# --- Contents --------------------------------------------------------------

## Takes an item into the inventory and reports what happened.
##
## Returns the outcome. When the outcome is REPLACED the replaced stack is
## available in last_replaced_stack until the next call; the caller decides
## where it goes, so the inventory itself never destroys anything.
func add(definition: ItemDefinition, count: int = 1) -> AddResult:
	last_replaced_stack = null
	if definition == null or count <= 0:
		return AddResult.REJECTED
	match definition.kind:
		ItemDefinition.Kind.WEAPON:
			return _add_weapon(definition, count)
		ItemDefinition.Kind.PASSIVE:
			return _add_passive(definition, count)
		ItemDefinition.Kind.CONSUMABLE:
			return _add_consumable(definition, count)
		_:
			# Materials have no slot family yet, so there is nowhere to put
			# them. Refusing is the honest answer for now.
			return AddResult.REJECTED


## Takes the contents of a stack into the inventory.
func add_stack(stack: ItemStack) -> AddResult:
	if stack == null:
		return AddResult.REJECTED
	return add(stack.definition, stack.count)


## Removes count items of a definition from the inventory.
## Returns how many items were actually removed.
func remove(definition: ItemDefinition, count: int = 1) -> int:
	if definition == null or count <= 0:
		return 0
	var removed := 0
	if _weapon_stack != null and _weapon_stack.definition == definition:
		var weapon_count := mini(count, _weapon_stack.count)
		removed += weapon_count
		_weapon_stack.count -= weapon_count
		if _weapon_stack.count <= 0:
			_weapon_stack = null
			weapon_changed.emit(get_equipped_weapon())
	removed += _remove_from_slots(_passive_slots, definition, count - removed, true)
	removed += _remove_from_slots(_consumable_slots, definition, count - removed, false)
	if removed > 0:
		_notify_changed()
	return removed


## Drops the current weapon. The character falls back to the bare fists.
## Returns the removed stack, or null when no weapon was held.
func remove_weapon() -> ItemStack:
	return remove_stack(_weapon_stack)


## Takes one exact stack out of the inventory and returns it.
##
## The stack is identified by the instance the caller already holds, so a
## menu can pick a row and remove exactly that row. A passive loses its
## attribute modifiers together with the stack: the modifiers belong to the
## equipment that is on the character, not to the character itself.
##
## Returns null when the stack is not carried anymore.
func remove_stack(stack: ItemStack) -> ItemStack:
	if stack == null:
		return null
	if _weapon_stack == stack:
		_weapon_stack = null
		_notify_changed()
		weapon_changed.emit(get_equipped_weapon())
		return stack
	for index in range(_passive_slots.size()):
		if _passive_slots[index] == stack:
			_passive_slots.remove_at(index)
			_remove_passive_modifiers(stack)
			_notify_changed()
			return stack
	for index in range(_consumable_slots.size()):
		if _consumable_slots[index] == stack:
			_consumable_slots.remove_at(index)
			_notify_changed()
			return stack
	return null


## Uses the consumable in a quick slot.
##
## The item is only consumed when its effect actually applied, so a healing
## item is not wasted at full health.
func use_consumable(index: int) -> bool:
	if index < 0 or index >= _consumable_slots.size():
		return false
	var slot := _consumable_slots[index]
	if slot == null or slot.definition == null:
		return false
	if _apply_consumable_effect(slot.definition) <= 0:
		return false
	slot.count -= 1
	if slot.count <= 0:
		_consumable_slots.remove_at(index)
	_notify_changed()
	return true


## Empties the inventory and returns the character to the bare fists.
func clear() -> void:
	for slot in _passive_slots:
		_remove_passive_modifiers(slot)
	_passive_slots.clear()
	_consumable_slots.clear()
	_weapon_stack = null
	_next_seq = 1
	last_replaced_stack = null
	_notify_changed()
	weapon_changed.emit(get_equipped_weapon())


# --- Queries ---------------------------------------------------------------

## The weapon the character fights with. The weapon slot may be empty, in
## which case the character fights with the bare fists.
func get_equipped_weapon() -> WeaponDefinition:
	if _weapon_stack != null and _weapon_stack.definition is WeaponDefinition:
		return _weapon_stack.definition as WeaponDefinition
	return bare_fists


func get_weapon_stack() -> ItemStack:
	return _weapon_stack


func get_passive_slots() -> Array[ItemStack]:
	return _passive_slots.duplicate()


func get_consumable_slots() -> Array[ItemStack]:
	return _consumable_slots.duplicate()


func get_passive_count() -> int:
	return _passive_slots.size()


func get_consumable_count() -> int:
	return _consumable_slots.size()


## True when the definition can enter the inventory right now.
func has_space_for(definition: ItemDefinition) -> bool:
	if definition == null:
		return false
	match definition.kind:
		ItemDefinition.Kind.WEAPON:
			return true
		ItemDefinition.Kind.PASSIVE:
			return _passive_slots.size() < passive_capacity or _has_stackable(_passive_slots, definition)
		ItemDefinition.Kind.CONSUMABLE:
			return _consumable_slots.size() < consumable_capacity or _has_stackable(_consumable_slots, definition)
		_:
			return false


# --- Internals -------------------------------------------------------------

func _add_weapon(definition: ItemDefinition, count: int) -> AddResult:
	# The weapon slot holds one weapon, so every pickup replaces the current
	# one. That is the only outcome, not a "oldest wins" comparison.
	var stack := _make_stack(definition, count)
	var previous := _weapon_stack
	_weapon_stack = stack
	last_replaced_stack = previous
	_notify_changed()
	weapon_changed.emit(definition)
	if previous != null:
		return AddResult.REPLACED
	return AddResult.ADDED


func _add_passive(definition: ItemDefinition, count: int) -> AddResult:
	return _add_to_family(_passive_slots, definition, count, passive_capacity, true)


func _add_consumable(definition: ItemDefinition, count: int) -> AddResult:
	return _add_to_family(_consumable_slots, definition, count, consumable_capacity, false)


## Adds an item to a slot family.
##
## The order is the family wide one: top up the existing stacks of that item,
## then take empty slots, then replace the oldest slot of the family.
## Nothing is dropped on the way: whatever does not fit into one stack spills
## into the next slot, and only a completely full family causes a
## replacement.
func _add_to_family(
	slots: Array[ItemStack], definition: ItemDefinition, count: int, capacity: int, is_passive: bool
) -> AddResult:
	var remaining := count
	var max_stack := maxi(1, definition.stack_max)
	var used_new_slot := false

	for slot in slots:
		if remaining <= 0:
			break
		if slot.definition != definition:
			continue
		var room := slot.get_max_stack() - slot.count
		if room <= 0:
			continue
		var added := mini(room, remaining)
		slot.count += added
		remaining -= added

	while remaining > 0 and slots.size() < capacity:
		var chunk := mini(remaining, max_stack)
		var created := ItemStack.new(definition, chunk)
		created.acquired_seq = _next_seq
		_next_seq += 1
		slots.append(created)
		if is_passive:
			_apply_passive_modifiers(created)
		remaining -= chunk
		used_new_slot = true

	if remaining > 0:
		var oldest := _find_oldest(slots)
		if oldest == null:
			return AddResult.REJECTED
		slots.erase(oldest)
		if is_passive:
			_remove_passive_modifiers(oldest)
		last_replaced_stack = oldest
		var replacement := ItemStack.new(definition, remaining)
		replacement.acquired_seq = _next_seq
		_next_seq += 1
		slots.append(replacement)
		if is_passive:
			_apply_passive_modifiers(replacement)
		_notify_changed()
		return AddResult.REPLACED

	_notify_changed()
	return AddResult.ADDED if used_new_slot else AddResult.STACKED


func _make_stack(definition: ItemDefinition, count: int) -> ItemStack:
	var stack := ItemStack.new(definition, mini(count, maxi(1, definition.stack_max)))
	stack.acquired_seq = _next_seq
	_next_seq += 1
	return stack


func _find_oldest(slots: Array[ItemStack]) -> ItemStack:
	var oldest: ItemStack = null
	for slot in slots:
		if oldest == null or slot.acquired_seq < oldest.acquired_seq:
			oldest = slot
	return oldest


func _has_stackable(slots: Array[ItemStack], definition: ItemDefinition) -> bool:
	for slot in slots:
		if slot.definition == definition and not slot.is_full():
			return true
	return false


func _remove_from_slots(slots: Array[ItemStack], definition: ItemDefinition, count: int, is_passive: bool) -> int:
	if count <= 0:
		return 0
	var removed := 0
	for index in range(slots.size() - 1, -1, -1):
		if removed >= count:
			break
		var slot := slots[index]
		if slot == null or slot.definition != definition:
			continue
		var taken := mini(count - removed, slot.count)
		slot.count -= taken
		removed += taken
		if slot.count <= 0:
			if is_passive:
				_remove_passive_modifiers(slot)
			slots.remove_at(index)
	return removed


func _apply_all_passive_modifiers() -> void:
	for slot in _passive_slots:
		_apply_passive_modifiers(slot)


func _apply_passive_modifiers(stack: ItemStack) -> void:
	if attributes == null or stack == null or stack.definition == null:
		return
	var equipment := stack.definition as EquipmentDefinition
	if equipment == null:
		return
	for modifier in equipment.attribute_modifiers:
		if modifier == null:
			continue
		attributes.add_modifier(stack.definition.id, modifier.kind, modifier.percent)


func _remove_passive_modifiers(stack: ItemStack) -> void:
	if attributes == null or stack == null or stack.definition == null:
		return
	attributes.remove_modifiers(stack.definition.id)


func _apply_consumable_effect(definition: ConsumableDefinition) -> int:
	if definition == null:
		return 0
	var applied := 0
	if definition.heal_amount > 0 and health != null:
		applied = health.heal(definition.heal_amount)
	return applied


func _notify_changed() -> void:
	inventory_changed.emit()


func _find_attributes() -> AttributesComponent:
	var parent := get_parent()
	if parent == null:
		return null
	for child in parent.get_children():
		if child is AttributesComponent:
			return child as AttributesComponent
	return null


func _find_health() -> HealthComponent:
	var parent := get_parent()
	if parent == null:
		return null
	for child in parent.get_children():
		if child is HealthComponent:
			return child as HealthComponent
	return null
