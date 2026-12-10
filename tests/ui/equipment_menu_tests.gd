extends SceneTree

## Integration check for the attribute menu.
##
## Instantiates the real player and menu scenes and verifies that the menu
## pauses the game, lists the carried gear and that dropping from the menu
## puts the item on the ground instead of destroying it.
##
## Run from the repository root:
##   godot --headless --path . --script res://tests/ui/equipment_menu_tests.gd
##
## The script exits with code 0 when every check passes and 1 otherwise.

const PLAYER_SCENE: PackedScene = preload("res://scenes/characters/player/player_character.tscn")
const MENU_SCENE: PackedScene = preload("res://scenes/ui/menus/equipment_menu.tscn")
const IRON_SWORD: WeaponDefinition = preload("res://data/weapons/iron_sword.tres")
const BARE_FISTS: WeaponDefinition = preload("res://data/weapons/bare_fists.tres")
const HEAVY_BELT: EquipmentDefinition = preload("res://data/items/equipment_heavy_belt.tres")
## Hard frame budget so a broken panel fails instead of hanging.
const MAX_FRAMES: int = 600

var _failures: int = 0
var _checks: int = 0
var _frames: int = 0
## Captured by the signal lambdas. GDScript lambdas capture locals by value,
## so the outcome has to live on the script instance to be observable.
var _dropped_definition: ItemDefinition = null
var _dropped_count: int = 0


func _initialize() -> void:
	_run()


func _check(condition: bool, label: String) -> void:
	_checks += 1
	if condition:
		return
	_failures += 1
	printerr("FAIL: %s" % label)


func _tick() -> void:
	_frames += 1
	if _frames > MAX_FRAMES:
		printerr("FAIL: exceeded the %d frame budget" % MAX_FRAMES)
		_finish()


func _finish() -> void:
	if _failures == 0:
		print("equipment menu tests: %d checks passed after %d frames" % [_checks, _frames])
		quit(0)
		return
	printerr("equipment menu tests: %d of %d checks failed" % [_failures, _checks])
	quit(1)


## Presses a logical action the way a key press would and waits until the
## panel has processed it.
##
## The panel reads the Input singleton, so the action state is what has to
## be simulated here, not the event stream. The press has to happen right
## after a process frame boundary: the action is stamped with the current
## process frame and the panel reads it in that same frame.
func _press(action: StringName) -> void:
	await process_frame
	Input.action_press(action)
	await process_frame
	Input.action_release(action)
	await process_frame


## True when the action is bound to the given key or gamepad button.
func _is_bound_to(action: StringName, keycode: int) -> bool:
	for event in InputMap.action_get_events(action):
		if event is InputEventKey:
			var key := event as InputEventKey
			if key.keycode == keycode or key.physical_keycode == keycode:
				return true
		if event is InputEventJoypadButton:
			if (event as InputEventJoypadButton).button_index == keycode:
				return true
	return false


## The drop buttons of one row container of the panel.
func _drop_buttons(menu: EquipmentMenu, rows_path: String) -> Array[Button]:
	var buttons: Array[Button] = []
	var rows := menu.get_node(rows_path) as VBoxContainer
	if rows == null:
		return buttons
	for row in rows.get_children():
		for child in row.get_children():
			if child is Button:
				buttons.append(child as Button)
	return buttons


## The ground items inside the items container, without the ones that are
## already on their way out.
func _ground_items(items: Node2D) -> Array[PickupItem]:
	var found: Array[PickupItem] = []
	for child in items.get_children():
		if child is PickupItem and not (child as PickupItem).is_queued_for_deletion():
			found.append(child as PickupItem)
	return found


func _run() -> void:
	var player := PLAYER_SCENE.instantiate() as PlayerCharacter
	var items := Node2D.new()
	items.name = "Items"
	root.add_child(items)
	root.add_child(player)

	var menu := MENU_SCENE.instantiate() as EquipmentMenu
	root.add_child(menu)

	# Nodes must be inside the tree before their @onready references exist.
	await process_frame
	await process_frame
	_tick()

	# The player needs a floor, otherwise it falls away from the item it
	# dropped and the pickup area would never find it again.
	var floor := StaticBody2D.new()
	floor.name = "Floor"
	floor.collision_layer = CombatLayers.WORLD
	floor.collision_mask = 0
	var floor_shape := CollisionShape2D.new()
	var floor_rect := RectangleShape2D.new()
	floor_rect.size = Vector2(1280.0, 40.0)
	floor_shape.shape = floor_rect
	floor.add_child(floor_shape)
	floor.position = Vector2(640.0, 300.0)
	root.add_child(floor)

	player.pickup_component.items_root = items
	menu.setup(player.inventory, player.pickup_component)
	menu.item_dropped.connect(
		func(definition: ItemDefinition, count: int) -> void:
			_dropped_definition = definition
			_dropped_count = count
	)
	player.position = Vector2(200.0, 250.0)
	await physics_frame
	await physics_frame
	_tick()

	# --- The panel opens and pauses the game ------------------------------
	_check(not menu.is_open(), "the panel starts closed")
	_check(not paused, "the game runs before the panel opens")
	_check(
		_is_bound_to(&"pause", KEY_ESCAPE),
		"the pause action is bound to the escape key"
	)
	_check(
		_is_bound_to(&"pause", JOY_BUTTON_START),
		"the pause action is bound to the gamepad menu key"
	)

	await _press(&"pause")
	_tick()
	_check(menu.is_open(), "the pause action opens the panel")
	_check(paused, "the panel pauses the game behind it")
	_check(menu.visible, "the panel is visible while it is open")

	await _press(&"pause")
	_tick()
	_check(not menu.is_open(), "the pause action closes the panel again")
	_check(not paused, "closing the panel lets the game run again")

	# --- The panel lists the carried weapon -------------------------------
	player.inventory.add(IRON_SWORD)
	await process_frame
	_tick()
	menu.open()
	await process_frame
	_tick()
	var weapon_buttons := _drop_buttons(menu, "Panel/Layout/WeaponSection/WeaponRows")
	_check(
		weapon_buttons.size() == 1,
		"the panel offers one drop button for the carried weapon"
	)

	# --- Dropping the weapon -----------------------------------------------
	await _press(&"ui_accept")
	_tick()
	_check(
		player.inventory.get_equipped_weapon() == BARE_FISTS,
		"dropping the weapon returns the character to the bare fists"
	)
	_check(
		player.attack_component.weapon == BARE_FISTS,
		"the attack component follows the inventory after the drop"
	)
	_check(
		_dropped_definition == IRON_SWORD,
		"the dropped item is reported so the HUD can name it"
	)
	_check(_dropped_count == 1, "the dropped item keeps its count")

	var ground := _ground_items(items)
	_check(ground.size() == 1, "the dropped weapon is on the ground")
	_check(
		ground.size() == 1 and ground[0].definition == IRON_SWORD,
		"the ground item is the dropped weapon"
	)
	_check(
		ground.size() == 1 and ground[0].persistent,
		"a deliberately dropped weapon survives the room clear"
	)
	_check(
		_drop_buttons(menu, "Panel/Layout/WeaponSection/WeaponRows").is_empty(),
		"the panel no longer offers the weapon that was dropped"
	)

	# --- The dropped weapon can be taken again -----------------------------
	menu.close()
	await process_frame
	_tick()
	_check(not paused, "closing the panel after a drop resumes the game")
	var wait_frames := 0
	while player.pickup_component.get_current_pickup() == null and wait_frames < 120:
		await physics_frame
		_tick()
		wait_frames += 1
	_check(
		player.pickup_component.get_current_pickup() != null,
		"the dropped weapon is found again on the ground"
	)
	var picked := player.pickup_component.try_pickup()
	_check(picked, "the dropped weapon is picked up again")
	_check(
		player.inventory.get_equipped_weapon() == IRON_SWORD,
		"taking the weapon back equips it again"
	)

	# --- The selection decides what gets dropped --------------------------
	player.inventory.add(HEAVY_BELT)
	await process_frame
	_tick()
	menu.open()
	await process_frame
	_tick()
	_check(
		is_equal_approx(
			player.inventory.attributes.get_percent(AttributeState.Kind.DEFENSE), 0.2
		),
		"the passive modifier is active before the drop"
	)
	await _press(&"ui_down")
	_tick()
	await _press(&"ui_accept")
	_tick()
	_check(
		player.inventory.get_equipped_weapon() == IRON_SWORD,
		"the selection moved past the weapon, so the weapon stayed in hand"
	)
	_check(
		is_zero_approx(player.inventory.attributes.get_percent(AttributeState.Kind.DEFENSE)),
		"dropping the passive releases its attribute modifier"
	)
	_check(
		player.inventory.get_passive_count() == 0,
		"the passive slot is empty after the drop"
	)
	var passive_ground := _ground_items(items)
	_check(
		passive_ground.size() == 1 and passive_ground[0].definition == HEAVY_BELT,
		"the dropped passive is on the ground"
	)

	# --- The mouse path drops a row as well -------------------------------
	menu.open()
	await process_frame
	_tick()
	var mouse_buttons := _drop_buttons(menu, "Panel/Layout/WeaponSection/WeaponRows")
	_check(mouse_buttons.size() == 1, "the weapon row is listed again")
	mouse_buttons[0].pressed.emit()
	await process_frame
	_tick()
	_check(
		player.inventory.get_equipped_weapon() == BARE_FISTS,
		"clicking the drop button drops the weapon too"
	)

	menu.close()
	await process_frame
	_tick()
	_finish()
