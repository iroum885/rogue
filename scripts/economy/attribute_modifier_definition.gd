class_name AttributeModifierDefinition
extends Resource

## One percentage modifier carried by a passive equipment.
##
## The modifier is registered on the owner's AttributesComponent under the
## item id, so the same item never stacks with an older copy of itself.

@export var kind: AttributeState.Kind = AttributeState.Kind.ATTACK
## Signed percentage. 0.1 means +10%, -0.2 means -20%.
@export var percent: float = 0.0
