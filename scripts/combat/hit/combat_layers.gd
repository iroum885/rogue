class_name CombatLayers

## Physics layer bits used by the combat pipeline.
##
## The numbers mirror project.godot's layer_names/2d_physics entries. Keep both
## in sync: a mismatch silently produces "attacks never land" bugs.

const WORLD: int = 1 << 0
const PLAYER_BODY: int = 1 << 1
const ENEMY_BODY: int = 1 << 2
## Volume that can be hit. Hurtboxes only publish, they never listen.
const HURTBOX: int = 1 << 3
## Volume produced by an attack while it is in its active phase.
const ATTACK_HITBOX: int = 1 << 4
## Volume of a ground item that the player can pick up. The item publishes
## this layer and never listens; the player side detects it.
const PICKUP: int = 1 << 5
