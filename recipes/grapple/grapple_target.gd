class_name GrappleTarget
extends Node3D
## Marks something a [GrappleHook] can latch onto, and says which way the pull
## goes: the target comes to the player (a crate, a lever, a small enemy), or
## the player goes to the target (an anchor on a ledge or a ceiling). Put it
## where the rope should attach.

## Emitted when a hook latches on and when it lets go.
signal pull_started
signal pull_ended

enum Pull {
	## The hook pulls [member body] to the player.
	TARGET_TO_PLAYER,
	## The hook pulls the player to this point.
	PLAYER_TO_TARGET,
}

const GROUP := &"grapple_targets"

@export var pull := Pull.TARGET_TO_PLAYER
## Turn off to make this impossible to grapple, for example while it is held.
@export var enabled := true
## What is pulled to the player with [constant TARGET_TO_PLAYER]. Defaults to
## the parent. A [RigidBody3D] is given a velocity, another [PhysicsBody3D]
## is moved with collisions, and any other node is moved directly.
@export var body: Node3D


func _ready() -> void:
	add_to_group(GROUP)
	if body == null:
		body = get_parent() as Node3D
