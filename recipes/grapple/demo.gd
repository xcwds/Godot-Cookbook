extends Node3D
## Crates come to the player; the yellow anchors above the far pillars take
## the player up to the pillar tops. The label says what the hook would latch
## onto right now.

@onready var _hook: GrappleHook = $Player/GrappleHook
@onready var _status: Label = %Status


func _ready() -> void:
	# Mouse look only runs while the mouse is captured.
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED


func _process(_delta: float) -> void:
	if _hook.is_grappling():
		_status.text = "Grappling. Press again to let go."
		return
	var aimed := _hook.find_target()
	if aimed == null:
		_status.text = "Nothing in reach."
	elif aimed.pull == GrappleTarget.Pull.TARGET_TO_PLAYER:
		_status.text = "Aiming at a crate: it will come to you."
	else:
		_status.text = "Aiming at an anchor: you will go to it."
