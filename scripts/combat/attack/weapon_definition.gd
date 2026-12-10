class_name WeaponDefinition
extends ItemDefinition

## Static weapon definition.
##
## A weapon is a stat block plus an ordered list of attack state machines plus
## a visual scene. Every difference between weapons is expressed here as data;
## weapons must not need dedicated branching code in the attack component.
##
## The identity fields (id, display_name, tags) come from ItemDefinition, so a
## weapon can be carried by the inventory like any other item.

## Range contribution and flavour; not part of the hit pipeline by itself.
@export var base_damage: float = 2.0
@export var crit_chance: float = 0.0
## Attack state machines in combo order. Index 0 is the first hit.
@export var attack_moves: Array[AttackMoveDefinition] = []
## Special skills bound to this weapon, see docs/gameplay/SKILLS.md.
@export var special_skills: Array[StringName] = []
## Visual scene for this weapon. Used for silhouette and attack arc; the
## collision shape still comes from the move definition so visuals and
## detection stay in sync.
@export var visual_scene: PackedScene
@export var damage_type: StringName = &"physical"


func _init() -> void:
	kind = Kind.WEAPON


## The weapon visual doubles as the inventory icon.
func get_icon_scene() -> PackedScene:
	return visual_scene


func get_move(index: int) -> AttackMoveDefinition:
	if index < 0 or index >= attack_moves.size():
		return null
	return attack_moves[index]


func get_move_count() -> int:
	return attack_moves.size()


## Resolves the segment that follows `index`, honouring next_move_index.
## Returns -1 when the combo ends.
func get_next_index(index: int) -> int:
	var move := get_move(index)
	if move == null:
		return -1
	if move.next_move_index < 0:
		return -1
	if move.next_move_index >= attack_moves.size():
		return -1
	return move.next_move_index
