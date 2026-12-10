class_name Hurtbox
extends Area2D

## Publishes the volume other characters can hit.
##
## A hurtbox never listens for anything: the attack side owns detection so a
## single hit can never be counted twice.

## Hit component that receives hits for this volume. Resolved from the parent
## chain when left empty.
@export var hit_component: Node


func _ready() -> void:
	collision_layer = CombatLayers.HURTBOX
	collision_mask = 0
	monitorable = true
	monitoring = false
	if hit_component == null:
		hit_component = get_hit_component()


## Walks up the tree to the first node owning a HitComponent.
func get_hit_component() -> Node:
	if is_instance_valid(hit_component):
		return hit_component
	var node: Node = get_parent()
	while node != null:
		for child in node.get_children():
			if child is HitComponent:
				hit_component = child
				return child
		node = node.get_parent()
	return null
