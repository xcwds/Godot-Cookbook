class_name GrappleHook
extends Node3D
## A grappling hook. On the grapple action it latches onto the [GrappleTarget]
## nearest the centre of the view, then either pulls that target to the player
## or pulls the player to it, depending on the target's [member GrappleTarget.pull].
##
## Put it under the character, where the rope should leave the body (a hand or
## the chest). Distances are measured from here.

signal grappled(pull: GrappleTarget.Pull)
## [param arrived] is false when the pull was cut short: by the action, by
## something in the way, or by the target going away.
signal released(arrived: bool)

## Seconds without progress after which a blocked pull gives up.
const STUCK_TIME := 0.2
## A ray that hits this close to a target still counts as seeing it, so an
## anchor on the edge of a ledge is not hidden by the ledge.
const SIGHT_TOLERANCE := 0.5
## Slack on [member stop_distance], so a pull that lands on it counts as
## arrived despite rounding.
const ARRIVE_TOLERANCE := 0.05

## The character pulled to anchors. Defaults to the parent.
@export var character: CharacterBody3D
## Node whose forward (-Z) direction is where the player aims. Defaults to the
## viewport's camera.
@export var aim: Node3D
## Drawn from the hook to the target while grappling. Optional.
@export var rope: Node3D

@export_group("Input")
## Fires the hook, or lets go if already grappling.
@export var grapple_action := &"grapple"

@export_group("Aiming")
## Targets further than this from the hook cannot be grappled.
@export var max_distance := 25.0
## Targets further than this from the centre of the view are ignored.
@export_range(0.0, 90.0) var aim_assist_degrees := 12.0
## Physics layers that block the rope.
@export_flags_3d_physics var line_of_sight_mask := 1
## Also latch onto plain geometry on [member line_of_sight_mask] in the centre
## of the view, and pull the player there, when no target is in view.
@export var grapple_to_world := false

@export_group("Pull")
## Metres per second at which the player is pulled to an anchor.
@export var player_pull_speed := 18.0
## Metres per second at which a target is pulled to the player.
@export var target_pull_speed := 12.0
## The pull ends this far from the anchor or the hook.
@export var stop_distance := 1.5
## Share of the pull's speed the player keeps on arrival, as a small fling.
@export_range(0.0, 1.0) var momentum_kept := 0.3
## Stop the character's own physics code while it is pulled, so it does not
## steer, fall or move itself at the same time. Turned back on afterwards.
@export var suspend_character := true

## The target latched onto, or null. Also null while pulled to a world point.
var target: GrappleTarget
## Which way the current pull goes.
var pull := GrappleTarget.Pull.TARGET_TO_PLAYER

var _is_grappling := false
## Tracked separately because a freed target already compares equal to null.
var _has_target := false
## The world point being pulled to, when grappling plain geometry.
var _point := Vector3.ZERO
var _last_distance := INF
var _stuck_left := STUCK_TIME
var _suspended: Array[Node] = []


func _ready() -> void:
	if character == null:
		character = get_parent() as CharacterBody3D
	if rope != null:
		# Placed every frame from both ends' drawn positions.
		rope.top_level = true
		rope.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
		rope.visible = false


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed(grapple_action):
		if is_grappling():
			release()
		else:
			fire()
		get_viewport().set_input_as_handled()


func _physics_process(delta: float) -> void:
	if not is_grappling():
		return
	# is_instance_valid() first: a freed target cannot be passed to _is_valid().
	if _has_target and (not is_instance_valid(target) or not _is_valid(target)):
		release()
		return
	var distance := global_position.distance_to(_end_point())
	if distance <= stop_distance + ARRIVE_TOLERANCE:
		release(true)
		return
	# Something in the way: the distance stops shrinking.
	var speed := (
		player_pull_speed if pull == GrappleTarget.Pull.PLAYER_TO_TARGET else target_pull_speed
	)
	if distance > _last_distance - speed * delta * 0.1:
		_stuck_left -= delta
		if _stuck_left <= 0.0:
			release()
			return
	else:
		_stuck_left = STUCK_TIME
	_last_distance = distance
	# Do not overshoot the stopping point in the last tick.
	speed = minf(speed, (distance - stop_distance) / delta)
	if pull == GrappleTarget.Pull.PLAYER_TO_TARGET:
		_pull_character(global_position.direction_to(_point) * speed)
	else:
		_pull_target(target.global_position.direction_to(global_position) * speed, delta)


func _process(_delta: float) -> void:
	if rope == null or not rope.visible:
		return
	var start := get_global_transform_interpolated().origin
	var end := _point
	if _has_target and is_instance_valid(target):
		end = target.get_global_transform_interpolated().origin
	var span := end - start
	if span.length_squared() < 0.0001:
		return
	# The rope is a mesh one metre long along Y, stretched between the ends.
	var turn := Basis(Quaternion(Vector3.UP, span.normalized()))
	rope.global_transform = Transform3D(
		turn * Basis.from_scale(Vector3(1.0, span.length(), 1.0)), start + span * 0.5
	)


func is_grappling() -> bool:
	return _is_grappling


## Latches onto the best target in view, or onto the world when
## [member grapple_to_world] is on. Returns false when there was nothing.
func fire() -> bool:
	var best := find_target()
	if best != null:
		grapple(best)
		return true
	if grapple_to_world:
		var hit := _aim_ray()
		if not hit.is_empty():
			grapple_point(hit.position)
			return true
	return false


## Latches onto [param new_target]. Does nothing if it is null or disabled.
func grapple(new_target: GrappleTarget) -> void:
	if new_target == null or not _is_valid(new_target):
		return
	release()
	target = new_target
	_has_target = true
	_point = target.global_position
	_begin(target.pull)
	target.pull_started.emit()


## Pulls the player to [param point], as when grappling plain geometry.
func grapple_point(point: Vector3) -> void:
	release()
	_point = point
	_begin(GrappleTarget.Pull.PLAYER_TO_TARGET)


## Lets go. [param arrived] is passed on to [signal released].
func release(arrived := false) -> void:
	if not _is_grappling:
		return
	_is_grappling = false
	if pull == GrappleTarget.Pull.PLAYER_TO_TARGET and character != null:
		character.velocity *= momentum_kept if arrived else 1.0
	elif target != null and is_instance_valid(target):
		var rigid := target.body as RigidBody3D
		if rigid != null:
			rigid.linear_velocity = Vector3.ZERO
	_resume_character()
	if rope != null:
		rope.visible = false
	var old_target := target
	target = null
	_has_target = false
	if old_target != null and is_instance_valid(old_target):
		old_target.pull_ended.emit()
	released.emit(arrived)


## The grappleable target nearest the centre of the view, or null.
func find_target() -> GrappleTarget:
	var best: GrappleTarget = null
	var best_angle := deg_to_rad(aim_assist_degrees)
	for node in get_tree().get_nodes_in_group(GrappleTarget.GROUP):
		var candidate := node as GrappleTarget
		if (
			not _is_valid(candidate)
			or global_position.distance_to(candidate.global_position) > max_distance
		):
			continue
		var angle := _view_angle(candidate.global_position)
		if angle <= best_angle and _has_line_of_sight(candidate):
			best = candidate
			best_angle = angle
	return best


func _begin(new_pull: GrappleTarget.Pull) -> void:
	pull = new_pull
	_is_grappling = true
	_last_distance = INF
	_stuck_left = STUCK_TIME
	if pull == GrappleTarget.Pull.PLAYER_TO_TARGET:
		_suspend_character()
	if rope != null:
		rope.visible = true
	grappled.emit(pull)


## Where the pull ends: the anchor, or the hook when the target comes to us.
func _end_point() -> Vector3:
	if pull == GrappleTarget.Pull.PLAYER_TO_TARGET:
		return _point
	return target.global_position


func _pull_character(velocity: Vector3) -> void:
	if character == null:
		return
	character.velocity = velocity
	character.move_and_slide()


func _pull_target(velocity: Vector3, delta: float) -> void:
	var node := target.body
	if node is RigidBody3D:
		var rigid := node as RigidBody3D
		rigid.sleeping = false
		rigid.linear_velocity = velocity
	elif node is PhysicsBody3D:
		(node as PhysicsBody3D).move_and_collide(velocity * delta)
	elif node != null:
		node.global_position += velocity * delta


func _suspend_character() -> void:
	if not suspend_character or character == null:
		return
	var nodes: Array[Node] = [character]
	nodes.append_array(character.find_children("*", "", true, false))
	for node in nodes:
		if node != self and node.is_physics_processing():
			node.set_physics_process(false)
			_suspended.append(node)


func _resume_character() -> void:
	for node in _suspended:
		if is_instance_valid(node):
			node.set_physics_process(true)
	_suspended.clear()


func _is_valid(candidate: GrappleTarget) -> bool:
	return is_instance_valid(candidate) and candidate.is_inside_tree() and candidate.enabled


func _aim_node() -> Node3D:
	return aim if aim != null else get_viewport().get_camera_3d()


## Angle between where the player aims and [param point], in radians.
func _view_angle(point: Vector3) -> float:
	var view := _aim_node()
	if view == null:
		return INF
	return (-view.global_basis.z).angle_to(point - view.global_position)


func _has_line_of_sight(candidate: GrappleTarget) -> bool:
	var query := PhysicsRayQueryParameters3D.create(
		global_position, candidate.global_position, line_of_sight_mask
	)
	if character != null:
		query.exclude = [character.get_rid()]
	var hit := get_world_3d().direct_space_state.intersect_ray(query)
	return (
		hit.is_empty()
		or hit.collider == candidate.body
		or hit.collider == candidate.get_parent()
		or hit.position.distance_to(candidate.global_position) <= SIGHT_TOLERANCE
	)


## What the centre of the view hits within reach of the hook, or an empty
## dictionary.
func _aim_ray() -> Dictionary:
	var view := _aim_node()
	if view == null:
		return {}
	var from := view.global_position
	var reach := max_distance + from.distance_to(global_position)
	var query := PhysicsRayQueryParameters3D.create(
		from, from - view.global_basis.z * reach, line_of_sight_mask
	)
	if character != null:
		query.exclude = [character.get_rid()]
	var hit := get_world_3d().direct_space_state.intersect_ray(query)
	if hit.is_empty() or global_position.distance_to(hit.position) > max_distance:
		return {}
	return hit
