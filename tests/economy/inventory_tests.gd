extends SceneTree

## Headless assertions for the inventory: slot admission order, the automatic
## replacement of the oldest slot, passive equipment modifiers and the
## consumable quick slots.
##
## Run from the repository root:
##   godot --headless --path . --script res://tests/economy/inventory_tests.gd
##
## The script exits with code 0 when every check passes and 1 otherwise.

var _failures: int = 0
var _checks: int = 0


func _initialize() -> void:
	_test_weapon_slot_replaces_current_weapon()
	_test_empty_weapon_slot_falls_back_to_bare_fists()
	_test_passive_takes_empty_slot_and_applies_modifier()
	_test_passive_full_replaces_the_oldest()
	_test_replaced_passive_releases_its_modifier()
	_test_consumable_stacks_before_it_takes_a_slot()
	_test_consumable_overflow_spills_into_the_next_slot()
	_test_consumable_full_replaces_the_oldest()
	_test_consumable_heals_and_shrinks()
	_test_consumable_is_not_wasted_at_full_health()
	_test_clear_resets_the_inventory()
	_test_item_definitions_load()

	if _failures == 0:
		print("inventory tests: %d checks passed" % _checks)
		quit(0)
		return
	printerr("inventory tests: %d of %d checks failed" % [_failures, _checks])
	quit(1)


func _check(condition: bool, label: String) -> void:
	_checks += 1
	if condition:
		return
	_failures += 1
	printerr("FAIL: %s" % label)


# --- Fixtures --------------------------------------------------------------

## Builds a character with the full component set and returns its inventory.
##
## The nodes are wired by hand and never enter the scene tree: a headless
## --script run does not deliver _ready() to nodes added during
## _initialize(), and the inventory only needs the wiring.
func _make_inventory() -> InventoryComponent:
	var character := Node2D.new()
	character.name = "Character"

	var state := StateComponent.new()
	state.name = "StateComponent"
	state.auto_advance = false
	character.add_child(state)

	var definition := CharacterDefinition.new()
	definition.id = &"character.test"
	definition.max_health = 10

	var attributes := AttributesComponent.new()
	attributes.name = "AttributesComponent"
	attributes.definition = definition
	attributes.state_component = state
	character.add_child(attributes)

	var health := HealthComponent.new()
	health.name = "HealthComponent"
	health.attributes = attributes
	character.add_child(health)

	var inventory := InventoryComponent.new()
	inventory.name = "InventoryComponent"
	inventory.attributes = attributes
	inventory.health = health
	character.add_child(inventory)

	# The health component only refills itself in _ready(), which a headless
	# script run never delivers, so the run is started explicitly.
	health.reset()
	return inventory


func _make_weapon(id: StringName, weapon_name: String) -> WeaponDefinition:
	var weapon := WeaponDefinition.new()
	weapon.id = id
	weapon.display_name = weapon_name
	return weapon


func _make_equipment(
	id: StringName, equipment_name: String, kind: AttributeState.Kind, percent: float
) -> EquipmentDefinition:
	var equipment := EquipmentDefinition.new()
	equipment.id = id
	equipment.display_name = equipment_name
	var modifier := AttributeModifierDefinition.new()
	modifier.kind = kind
	modifier.percent = percent
	var modifiers: Array[AttributeModifierDefinition] = [modifier]
	equipment.attribute_modifiers = modifiers
	return equipment


func _make_consumable(
	id: StringName, consumable_name: String, stack_max: int, heal_amount: int
) -> ConsumableDefinition:
	var consumable := ConsumableDefinition.new()
	consumable.id = id
	consumable.display_name = consumable_name
	consumable.stack_max = stack_max
	consumable.heal_amount = heal_amount
	return consumable


# --- Tests -----------------------------------------------------------------

func _test_weapon_slot_replaces_current_weapon() -> void:
	var inventory := _make_inventory()
	var sword := _make_weapon(&"weapon.test.sword", "测试剑")
	var axe := _make_weapon(&"weapon.test.axe", "测试斧")
	_check(
		inventory.add(sword) == InventoryComponent.AddResult.ADDED,
		"the first weapon enters the weapon slot"
	)
	_check(inventory.get_equipped_weapon() == sword, "the first weapon is equipped")
	var result := inventory.add(axe)
	_check(
		result == InventoryComponent.AddResult.REPLACED,
		"a second weapon replaces the current one"
	)
	_check(
		inventory.last_replaced_stack != null
			and inventory.last_replaced_stack.definition == sword,
		"the replaced weapon is reported to the caller"
	)
	_check(inventory.get_equipped_weapon() == axe, "the new weapon is equipped")


func _test_empty_weapon_slot_falls_back_to_bare_fists() -> void:
	var inventory := _make_inventory()
	var bare := _make_weapon(&"weapon.fist.bare", "双拳")
	inventory.bare_fists = bare
	_check(
		inventory.get_equipped_weapon() == bare,
		"an empty weapon slot falls back to the bare fists"
	)
	var sword := _make_weapon(&"weapon.test.sword", "测试剑")
	inventory.add(sword)
	_check(
		inventory.get_equipped_weapon() == sword,
		"a picked up weapon replaces the bare fists"
	)
	inventory.remove_weapon()
	_check(
		inventory.get_equipped_weapon() == bare,
		"dropping the weapon returns to the bare fists"
	)


func _test_passive_takes_empty_slot_and_applies_modifier() -> void:
	var inventory := _make_inventory()
	var belt := _make_equipment(
		&"item.test.belt", "测试腰带", AttributeState.Kind.DEFENSE, 0.2
	)
	_check(
		inventory.add(belt) == InventoryComponent.AddResult.ADDED,
		"a passive takes an empty slot"
	)
	_check(inventory.get_passive_count() == 1, "the passive slot is filled")
	_check(
		is_equal_approx(
			inventory.attributes.get_percent(AttributeState.Kind.DEFENSE), 0.2
		),
		"the passive modifier is applied to the owner"
	)


func _test_passive_full_replaces_the_oldest() -> void:
	var inventory := _make_inventory()
	inventory.passive_capacity = 2
	var first := _make_equipment(
		&"item.test.first", "第一件", AttributeState.Kind.DEFENSE, 0.1
	)
	var second := _make_equipment(
		&"item.test.second", "第二件", AttributeState.Kind.ATTACK, 0.1
	)
	var third := _make_equipment(
		&"item.test.third", "第三件", AttributeState.Kind.MOVE_SPEED, 0.1
	)
	inventory.add(first)
	inventory.add(second)
	var result := inventory.add(third)
	_check(
		result == InventoryComponent.AddResult.REPLACED,
		"a full passive row replaces a slot"
	)
	_check(
		inventory.last_replaced_stack != null
			and inventory.last_replaced_stack.definition == first,
		"the oldest passive is the one that gets replaced"
	)
	_check(inventory.get_passive_count() == 2, "the passive row stays full")


func _test_replaced_passive_releases_its_modifier() -> void:
	var inventory := _make_inventory()
	inventory.passive_capacity = 1
	var first := _make_equipment(
		&"item.test.first", "第一件", AttributeState.Kind.DEFENSE, 0.2
	)
	var second := _make_equipment(
		&"item.test.second", "第二件", AttributeState.Kind.ATTACK, 0.3
	)
	inventory.add(first)
	_check(
		is_equal_approx(
			inventory.attributes.get_percent(AttributeState.Kind.DEFENSE), 0.2
		),
		"the first passive modifier is active"
	)
	inventory.add(second)
	_check(
		is_zero_approx(inventory.attributes.get_percent(AttributeState.Kind.DEFENSE)),
		"the replaced passive releases its modifier"
	)
	_check(
		is_equal_approx(
			inventory.attributes.get_percent(AttributeState.Kind.ATTACK), 0.3
		),
		"the new passive modifier is active"
	)


func _test_consumable_stacks_before_it_takes_a_slot() -> void:
	var inventory := _make_inventory()
	var drink := _make_consumable(&"item.test.drink", "测试饮剂", 5, 3)
	inventory.add(drink, 3)
	_check(
		inventory.get_consumable_count() == 1,
		"the consumable stacks into a single slot"
	)
	_check(
		inventory.get_consumable_slots()[0].count == 3,
		"the stack holds the combined count"
	)
	inventory.add(drink, 2)
	_check(
		inventory.get_consumable_count() == 1,
		"a fitting amount stays in the same stack"
	)
	_check(
		inventory.get_consumable_slots()[0].count == 5,
		"the stack stops at the stack limit"
	)


func _test_consumable_overflow_spills_into_the_next_slot() -> void:
	var inventory := _make_inventory()
	var drink := _make_consumable(&"item.test.drink", "测试饮剂", 5, 3)
	inventory.add(drink, 5)
	inventory.add(drink, 2)
	_check(
		inventory.get_consumable_count() == 2,
		"the overflow takes the next slot instead of being lost"
	)
	var slots := inventory.get_consumable_slots()
	_check(slots[0].count == 5, "the first stack stays at the stack limit")
	_check(slots[1].count == 2, "the overflow is kept in the second stack")


func _test_consumable_full_replaces_the_oldest() -> void:
	var inventory := _make_inventory()
	inventory.consumable_capacity = 2
	var drink := _make_consumable(&"item.test.drink", "测试饮剂", 1, 3)
	var other := _make_consumable(&"item.test.other", "其他饮剂", 1, 3)
	var third := _make_consumable(&"item.test.third", "第三种", 1, 3)
	inventory.add(drink)
	inventory.add(other)
	var result := inventory.add(third)
	_check(
		result == InventoryComponent.AddResult.REPLACED,
		"a full consumable row replaces a slot"
	)
	_check(
		inventory.last_replaced_stack != null
			and inventory.last_replaced_stack.definition == drink,
		"the oldest consumable is the one that gets replaced"
	)


func _test_consumable_heals_and_shrinks() -> void:
	var inventory := _make_inventory()
	var health := inventory.health
	var drink := _make_consumable(&"item.test.drink", "测试饮剂", 5, 3)
	inventory.add(drink, 2)
	health.apply_damage(4)
	_check(inventory.use_consumable(0), "the consumable is used")
	_check(health.current_health == 9, "the consumable heals the owner")
	_check(
		inventory.get_consumable_slots()[0].count == 1,
		"the stack shrinks by one"
	)


func _test_consumable_is_not_wasted_at_full_health() -> void:
	var inventory := _make_inventory()
	var drink := _make_consumable(&"item.test.drink", "测试饮剂", 5, 3)
	inventory.add(drink, 2)
	_check(
		not inventory.use_consumable(0),
		"a healing item is refused at full health"
	)
	_check(
		inventory.get_consumable_slots()[0].count == 2,
		"the refused item is not consumed"
	)


func _test_clear_resets_the_inventory() -> void:
	var inventory := _make_inventory()
	var bare := _make_weapon(&"weapon.fist.bare", "双拳")
	inventory.bare_fists = bare
	inventory.add(_make_weapon(&"weapon.test.sword", "测试剑"))
	inventory.add(
		_make_equipment(&"item.test.belt", "测试腰带", AttributeState.Kind.DEFENSE, 0.2)
	)
	inventory.add(_make_consumable(&"item.test.drink", "测试饮剂", 5, 3))
	inventory.clear()
	_check(inventory.get_equipped_weapon() == bare, "clearing returns the bare fists")
	_check(inventory.get_passive_count() == 0, "clearing empties the passive row")
	_check(inventory.get_consumable_count() == 0, "clearing empties the consumable row")
	_check(
		is_zero_approx(inventory.attributes.get_percent(AttributeState.Kind.DEFENSE)),
		"clearing releases the passive modifiers"
	)


func _test_item_definitions_load() -> void:
	var drink := load("res://data/items/consumable_herbal_drink.tres") as ConsumableDefinition
	_check(drink != null, "the consumable definition loads")
	_check(
		drink != null and drink.kind == ItemDefinition.Kind.CONSUMABLE,
		"the consumable carries the consumable kind"
	)
	_check(drink != null and drink.heal_amount > 0, "the consumable heals")

	var belt := load("res://data/items/equipment_heavy_belt.tres") as EquipmentDefinition
	_check(belt != null, "the equipment definition loads")
	_check(
		belt != null and belt.kind == ItemDefinition.Kind.PASSIVE,
		"the equipment carries the passive kind"
	)
	_check(
		belt != null and belt.attribute_modifiers.size() == 1,
		"the equipment carries one attribute modifier"
	)

	var sword := load("res://data/weapons/iron_sword.tres") as WeaponDefinition
	_check(sword != null, "the iron sword still loads")
	_check(
		sword != null and sword.kind == ItemDefinition.Kind.WEAPON,
		"the sword is a weapon item"
	)
	_check(
		sword != null and sword.get_move_count() == 3,
		"the sword keeps its three attack moves"
	)
