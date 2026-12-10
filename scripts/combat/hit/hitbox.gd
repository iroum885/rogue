class_name Hitbox
extends Area2D

## Attack detection volume. Enabled only while an attack is in its active phase.
##
## Detection is one-way: the hitbox watches hurtboxes, hurtboxes watch nothing.

## Hit component that owns the detection bookkeeping.
@export var hit_component: Node

var _hit_info: HitInfo = null
var _shape_node: CollisionShape2D = null


func _ready() -> void:
	collision_layer = CombatLayers.ATTACK_HITBOX
	collision_mask = CombatLayers.HURTBOX
	monitoring = true
	monitorable = false
	area_entered.connect(_on_area_entered)


## Replaces the hit information this box applies to whatever it touches.
func set_hit_info(info: HitInfo) -> void:
	_hit_info = info


## Replaces the collision shape used for detection.
func set_shape(shape: Shape2D) -> void:
	if _shape_node == null:
		_shape_node = CollisionShape2D.new()
		_shape_node.name = "Shape"
		add_child(_shape_node)
	_shape_node.shape = shape


func _on_area_entered(area: Area2D) -> void:
	if hit_component == null or _hit_info == null:
		return
	hit_component.handle_hurtbox_entered(area)
