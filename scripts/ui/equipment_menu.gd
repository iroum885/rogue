class_name EquipmentMenu
extends Control

## The attribute panel: it shows what the character carries and lets the
## player put a piece of equipment back on the ground.
##
## The panel owns the pause while it is open. Dropping a weapon in the
## middle of a fight would be a free action for the enemy, so the game
## stops behind the panel and the drop happens in a safe context.
##
## The panel decides nothing by itself: it reads the inventory for the
## list and asks the inventory and the pickup component to do the work, so
## a drop from the menu follows the same rules as any other way of losing
## gear. The item lands on the ground and can be taken again.
##
## The panel reads its input from the Input singleton instead of taking it
## from the event stream. The game renders inside a SubViewport, and a
## viewport that does not handle input locally stops receiving events while
## the tree is paused. An event based panel would then be unable to close
## itself and would leave the game stuck. Polling the Input singleton is
## independent of the viewport layout, so the panel always gets out.

## Emitted after a stack left the inventory, for the HUD toast.
signal item_dropped(definition: ItemDefinition, count: int)

## Esc / 手柄 Menu opens and closes the panel.
const TOGGLE_ACTION: StringName = &"pause"
## 手柄 B / 鼠标右键 closes the panel.
const CANCEL_ACTION: StringName = &"ui_cancel"
## Enter / Space / 手柄 A confirms the selected row.
const CONFIRM_ACTION: StringName = &"ui_accept"
const UP_ACTION: StringName = &"ui_up"
const DOWN_ACTION: StringName = &"ui_down"
## Marker in front of the selected row.
const SELECTION_MARK: String = "▶ "

@onready var weapon_rows: VBoxContainer = $Panel/Layout/WeaponSection/WeaponRows
@onready var passive_rows: VBoxContainer = $Panel/Layout/PassiveSection/PassiveRows
@onready var consumable_rows: VBoxContainer = $Panel/Layout/ConsumableSection/ConsumableRows

var _inventory: InventoryComponent = null
var _pickup: PickupComponent = null
## The carried stacks in display order.
var _entries: Array[ItemStack] = []
var _entry_buttons: Array[Button] = []
var _entry_labels: Array[Label] = []
var _selected: int = 0
var _is_open: bool = false


## Wires the panel to the character it shows. The owner calls this once,
## after the player scene is inside the tree.
func setup(inventory: InventoryComponent, pickup: PickupComponent) -> void:
	_inventory = inventory
	_pickup = pickup
	if _inventory != null and not _inventory.inventory_changed.is_connected(_refresh):
		_inventory.inventory_changed.connect(_refresh)
	_refresh()


func is_open() -> bool:
	return _is_open


## Opens the panel and stops the game behind it.
func open() -> void:
	if _is_open:
		return
	_is_open = true
	visible = true
	get_tree().paused = true
	_refresh()


## Closes the panel and lets the game run again.
func close() -> void:
	if not _is_open:
		return
	_is_open = false
	visible = false
	get_tree().paused = false


func _process(_delta: float) -> void:
	if not _is_open:
		if Input.is_action_just_pressed(TOGGLE_ACTION):
			open()
		return
	if Input.is_action_just_pressed(TOGGLE_ACTION):
		close()
		return
	if Input.is_action_just_pressed(CANCEL_ACTION):
		close()
		return
	if Input.is_action_just_pressed(UP_ACTION):
		_move_selection(-1)
		return
	if Input.is_action_just_pressed(DOWN_ACTION):
		_move_selection(1)
		return
	if Input.is_action_just_pressed(CONFIRM_ACTION):
		_drop_selected()


## Rebuilds the rows from the inventory. The rows are the whole panel, so
## there is no second place where the carried gear is listed.
func _refresh() -> void:
	if _inventory == null:
		return
	_clear_rows()
	_entries.clear()
	_entry_buttons.clear()
	_entry_labels.clear()

	var weapon_stack := _inventory.get_weapon_stack()
	if weapon_stack != null:
		_add_row(weapon_rows, weapon_stack)
	else:
		_add_empty_row(weapon_rows)
	for stack in _inventory.get_passive_slots():
		if stack != null:
			_add_row(passive_rows, stack)
	if passive_rows.get_child_count() == 0:
		_add_empty_row(passive_rows)
	for stack in _inventory.get_consumable_slots():
		if stack != null:
			_add_row(consumable_rows, stack)
	if consumable_rows.get_child_count() == 0:
		_add_empty_row(consumable_rows)

	_selected = 0
	_update_selection_visual()


## Removes the rows from the tree right away. A queued free would keep the
## old rows as children for the rest of the frame, so the panel would show
## both the old and the new list.
func _clear_rows() -> void:
	for container in [weapon_rows, passive_rows, consumable_rows]:
		for child in container.get_children():
			container.remove_child(child)
			child.queue_free()


func _add_row(container: VBoxContainer, stack: ItemStack) -> void:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 10)
	var icon := UiIcon.new()
	icon.custom_minimum_size = Vector2(18, 18)
	icon.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	icon.icon_id = _icon_for(stack)
	row.add_child(icon)
	var name_label := Label.new()
	name_label.theme_type_variation = &"MenuRow"
	name_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	name_label.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	# The row carries its own background, so a selected row is a filled card
	# instead of a line of text that is merely brighter.
	name_label.add_theme_stylebox_override("normal", _row_style(false))
	row.add_child(name_label)
	var button := Button.new()
	button.text = "丢弃"
	# The panel drives the selection itself, so the button must not take the
	# keyboard focus: a focused button would activate on ui_accept on its
	# own and the drop would happen twice.
	button.focus_mode = Control.FOCUS_NONE
	button.pressed.connect(_on_drop_pressed.bind(stack))
	row.add_child(button)
	container.add_child(row)
	_entries.append(stack)
	_entry_buttons.append(button)
	_entry_labels.append(name_label)


## The icon that belongs to the item of a row.
func _icon_for(stack: ItemStack) -> StringName:
	if stack == null or stack.definition == null:
		return UiIcon.ICON_ITEM
	return UiIcon.icon_for_kind(stack.definition.kind)


## The background of a row. Both variants have the same margins, so
## swapping them for the selection does not move the text.
func _row_style(selected: bool) -> StyleBoxFlat:
	var box := StyleBoxFlat.new()
	box.bg_color = UiPalette.ROW_BG_SELECTED if selected else UiPalette.ROW_BG
	box.set_corner_radius_all(4)
	box.content_margin_left = 8
	box.content_margin_right = 8
	box.content_margin_top = 4
	box.content_margin_bottom = 4
	return box


func _add_empty_row(container: VBoxContainer) -> void:
	var label := Label.new()
	label.text = "（空）"
	label.modulate = Color(0.7, 0.74, 0.82, 1.0)
	container.add_child(label)


func _row_text(stack: ItemStack) -> String:
	var definition := stack.definition
	if definition == null:
		return "（未知）"
	if stack.count > 1:
		return "%s x%d" % [definition.display_name, stack.count]
	return definition.display_name


## Moves the selection, wrapping around at both ends.
func _move_selection(step: int) -> void:
	if _entries.is_empty():
		return
	_selected = wrapi(_selected + step, 0, _entries.size())
	_update_selection_visual()


## Marks the selected row. The marker is drawn by the panel itself, because
## the keyboard focus of an embedded viewport does not show up reliably.
func _update_selection_visual() -> void:
	for index in _entry_labels.size():
		var label := _entry_labels[index]
		var button := _entry_buttons[index]
		var selected := index == _selected
		label.text = (SELECTION_MARK if selected else "   ") + _row_text(_entries[index])
		label.add_theme_stylebox_override("normal", _row_style(selected))
		button.modulate = Color(1, 1, 1, 1) if selected else Color(0.78, 0.8, 0.84, 1)


## Drops the row the selection is on.
func _drop_selected() -> void:
	if _selected < 0 or _selected >= _entries.size():
		return
	_drop_stack(_entries[_selected])


## Puts one stack on the ground and lets the inventory drop it.
##
## The weapon slot is the one that falls back to the bare fists, so it goes
## through remove_weapon(); the passive and consumable slots are taken out
## by the stack itself.
func _on_drop_pressed(stack: ItemStack) -> void:
	_drop_stack(stack)


func _drop_stack(stack: ItemStack) -> void:
	if _inventory == null or stack == null:
		return
	var removed: ItemStack = null
	if _inventory.get_weapon_stack() == stack:
		removed = _inventory.remove_weapon()
	else:
		removed = _inventory.remove_stack(stack)
	if removed == null:
		return
	if _pickup != null:
		_pickup.drop_stack(removed, true)
	item_dropped.emit(removed.definition, removed.count)
