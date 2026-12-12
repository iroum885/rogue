class_name HitFeedback
extends Node2D

## The numbers, sparks and flashes that make a hit readable.
##
## The component listens to the hit component of its own character, so a
## scene gets the feedback by adding the node: there is nothing to wire in
## the scene script and the feedback cannot drift away from the character
## that was hit.
##
## Everything the component spawns is a top level node, so the effect stays
## at the place of the hit while the character walks on.

## The hit component of the character. Resolved from the siblings when left
## empty.
@export var hit_component: HitComponent
## Turns the feedback off without removing the node.
@export var enabled: bool = true
## Where the effect appears, relative to the character.
@export var number_offset: Vector2 = Vector2(0, -46)
## True when the character is the player: the damage number of a hit on the
## player uses its own colour, so the player can tell at a glance that the
## number belongs to them.
@export var is_player: bool = false
## Whether the sparks are spawned at all.
@export var spawn_sparks: bool = true


func _ready() -> void:
	if hit_component == null:
		hit_component = _find_sibling(HitComponent)
	if hit_component == null:
		return
	if not hit_component.hit_received.is_connected(_on_hit_received):
		hit_component.hit_received.connect(_on_hit_received)


func _on_hit_received(outcome: HitOutcome) -> void:
	if not enabled or outcome == null:
		return
	# A hit that was ignored still reports an outcome, and a corpse that is
	# hit again reports one without damage. Neither is worth a number.
	if not outcome.landed or outcome.final_damage <= 0:
		return
	var world_position := global_position + number_offset
	_spawn_number(world_position, outcome)
	if spawn_sparks:
		_spawn_sparks(world_position, outcome)


func _spawn_number(world_position: Vector2, outcome: HitOutcome) -> void:
	var number := DamageNumber.new()
	number.z_index = 100
	add_child(number)
	var color := UiPalette.DAMAGE_TEXT_PLAYER if is_player else UiPalette.DAMAGE_TEXT
	if outcome.is_crit:
		color = UiPalette.CRIT_TEXT
	number.setup(outcome.final_damage, outcome.is_crit, color, world_position)


func _spawn_sparks(world_position: Vector2, outcome: HitOutcome) -> void:
	var particles := CPUParticles2D.new()
	particles.texture = FeedbackTextures.get_dot()
	particles.emitting = false
	particles.one_shot = true
	particles.explosiveness = 1.0
	particles.amount = 14 if outcome.is_crit else 8
	particles.lifetime = 0.35
	particles.direction = Vector2.UP
	particles.spread = 180.0
	particles.initial_velocity_min = 70.0
	particles.initial_velocity_max = 190.0
	particles.gravity = Vector2(0, 320)
	particles.damping_min = 40.0
	particles.damping_max = 90.0
	particles.scale_amount_min = 2.0
	particles.scale_amount_max = 4.5
	particles.color = UiPalette.SPARK_CRIT if outcome.is_crit else UiPalette.SPARK
	# The sparks stay at the place of the hit.
	particles.top_level = true
	add_child(particles)
	particles.position = world_position
	particles.emitting = true
	# The particles free themselves when they are done, so a long fight does
	# not leave a trail of empty nodes behind.
	var timer := get_tree().create_timer(particles.lifetime + 0.25, true, false, true)
	timer.timeout.connect(_free_node.bind(particles))


func _free_node(node: Node) -> void:
	if is_instance_valid(node):
		node.queue_free()


func _find_sibling(type: Variant) -> Variant:
	var parent := get_parent()
	if parent == null:
		return null
	for child in parent.get_children():
		if child is Node and is_instance_of(child, type):
			return child
	return null
