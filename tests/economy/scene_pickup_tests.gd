extends SceneTree

## Integration check for the pickup pipeline.
##
## Instantiates the real player and pickup scenes and verifies the Area2D
## detection path: the player finds the ground item, the item enters the
## inventory, the weapon slot drives the attack component, and a replaced
## weapon is dropped into the world instead of being destroyed.
##
## Run from the repository root:
##   godot --headless --path . --script res://tests/economy/scene_pickup_tests.gd
##
## The script exits with code 0 when every check passes and 1 otherwise.

const PLAYER_SCENE: PackedScene = preload("res://scenes/characters/player/player_character.tscn")
const PICKUP_SCENE: PackedScene = preload("res://scenes/world/pickups/pickup_item.tscn")
const IRON_SWORD: WeaponDefinition = preload("res://data/weapons/iron_sword.tres")
const BARE_FISTS: WeaponDefinition = preload("res://data/weapons/bare_fists.tres")
## Hard frame budget so a broken pipeline fails instead of hanging.
const MAX_FRAMES: int = 600

var _failures: int = 0
var _checks: int = 0
var _frames: int = 0
## Captured by the signal lambdas. GDScript lambdas capture locals by value,
## so the outcome has to live on the script instance to be observable.
var _picked_definition: ItemDefinition = null
var _replaced_definition: ItemDefinition = null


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
		print("scene pickup tests: %d checks passed after %d frames" % [_checks, _frames])
		quit(0)
		return
	printerr("scene pickup tests: %d of %d checks failed" % [_failures, _checks])
	quit(1)


func _make_pickup(definition: ItemDefinition, at_position: Vector2) -> PickupItem:
	var pickup := PICKUP_SCENE.instantiate() as PickupItem
	pickup.definition = definition
	pickup.count = 1
	root.add_child(pickup)
	pickup.position = at_position
	return pickup


func _run() -> void:
	var player := PLAYER_SCENE.instantiate() as PlayerCharacter
	var items := Node2D.new()
	items.name = "Items"
	root.add_child(items)
	root.add_child(player)

	# Nodes must be inside the tree before their @onready references exist.
	await process_frame
	await process_frame
	_tick()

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
	player.pickup_component.pickup_completed.connect(
		func(definition: ItemDefinition, replaced: ItemDefinition) -> void:
			_picked_definition = definition
			_replaced_definition = replaced
	)
	player.position = Vector2(200.0, 250.0)
	await physics_frame
	await physics_frame
	_tick()

	_check(
		player.attack_component.weapon == BARE_FISTS,
		"the player starts unarmed with the bare fists"
	)
	_check(
		player.inventory.get_equipped_weapon() == BARE_FISTS,
		"the inventory falls back to the bare fists"
	)

	# --- The player finds the ground item ---------------------------------
	var sword_pickup := _make_pickup(IRON_SWORD, Vector2(200.0, 256.0))
	var wait_frames := 0
	while player.pickup_component.get_current_pickup() == null and wait_frames < 120:
		await physics_frame
		_tick()
		wait_frames += 1
	_check(
		player.pickup_component.get_current_pickup() == sword_pickup,
		"the player detects the ground item through the Area2D path"
	)

	# --- The item enters the inventory ------------------------------------
	var picked := player.pickup_component.try_pickup()
	_check(picked, "the pickup is taken")
	_check(
		player.inventory.get_equipped_weapon() == IRON_SWORD,
		"the picked up weapon is equipped"
	)
	_check(
		player.attack_component.weapon == IRON_SWORD,
		"the attack component follows the inventory"
	)
	_check(_picked_definition == IRON_SWORD, "the taken item is reported")
	_check(
		_replaced_definition == null,
		"nothing is reported as replaced when the slot was empty"
	)
	await process_frame
	_tick()
	_check(
		not is_instance_valid(sword_pickup) or sword_pickup.is_queued_for_deletion(),
		"the taken item leaves the world"
	)
	_check(
		player.pickup_component.get_current_pickup() == null,
		"the pickup prompt clears once the item is taken"
	)

	# --- A second weapon replaces the first one and drops it ---------------
	var axe := WeaponDefinition.new()
	axe.id = &"weapon.test.axe"
	axe.display_name = "测试斧"
	var axe_pickup := _make_pickup(axe, Vector2(200.0, 256.0))
	wait_frames = 0
	while player.pickup_component.get_current_pickup() == null and wait_frames < 120:
		await physics_frame
		_tick()
		wait_frames += 1
	_check(
		player.pickup_component.get_current_pickup() == axe_pickup,
		"the second ground item is detected"
	)

	player.pickup_component.try_pickup()
	await process_frame
	_tick()
	_check(
		player.inventory.get_equipped_weapon() == axe,
		"the second weapon is equipped"
	)
	_check(
		_picked_definition == axe,
		"the second taken item is reported"
	)
	_check(
		_replaced_definition == IRON_SWORD,
		"the replaced weapon is reported so the HUD can name it"
	)
	var dropped := _find_dropped(items, IRON_SWORD)
	_check(dropped != null, "the replaced weapon is dropped into the world")
	_check(
		dropped == null or dropped.count == 1,
		"the dropped weapon keeps its count"
	)

	# --- Dropping the weapon returns to the bare fists ---------------------
	player.inventory.remove_weapon()
	await process_frame
	_tick()
	_check(
		player.attack_component.weapon == BARE_FISTS,
		"dropping the weapon returns the character to the bare fists"
	)
	_check(
		player.inventory.get_equipped_weapon() == BARE_FISTS,
		"the inventory falls back to the bare fists again"
	)

	_finish()


## Finds a ground item of the given definition inside the items container.
func _find_dropped(items: Node2D, definition: ItemDefinition) -> PickupItem:
	for child in items.get_children():
		if child is PickupItem and (child as PickupItem).definition == definition:
			return child as PickupItem
	return null
