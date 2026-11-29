extends "res://tests/support/test_case.gd"
## Headless test for recipes/grapple. Run with:
##   godot --headless --path . -s tests/test_grapple.gd

const HOOK := preload("res://recipes/grapple/grapple_hook.tscn")

## Stands in for a character's own movement: counts its physics ticks.
const MOVER_SOURCE := """
extends Node
var ticks := 0
func _physics_process(_delta: float) -> void:
	ticks += 1
"""

var _player: CharacterBody3D
var _aim: Node3D
var _hook: GrappleHook
var _mover: Node


func _before_each() -> void:
	# A player on layer 2 at the origin, aiming along -Z, with no gravity.
	_player = CharacterBody3D.new()
	_player.collision_layer = 2
	_player.collision_mask = 1
	var shape := CollisionShape3D.new()
	shape.shape = CapsuleShape3D.new()
	_player.add_child(shape)
	_spawn(_player)
	var script := GDScript.new()
	script.source_code = MOVER_SOURCE
	script.reload()
	_mover = Node.new()
	_mover.set_script(script)
	_player.add_child(_mover)
	_aim = _spawn(Node3D.new())
	_hook = HOOK.instantiate()
	_hook.aim = _aim
	_player.add_child(_hook)
	await _wait_frames(2)


func _make_target(at: Vector3, pull := GrappleTarget.Pull.PLAYER_TO_TARGET) -> GrappleTarget:
	var target := GrappleTarget.new()
	target.pull = pull
	target.position = at
	_spawn(target)
	return target


## A weightless crate with a target on it.
func _make_crate(at: Vector3) -> RigidBody3D:
	var crate := RigidBody3D.new()
	crate.gravity_scale = 0.0
	crate.position = at
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(0.8, 0.8, 0.8)
	shape.shape = box
	crate.add_child(shape)
	crate.add_child(GrappleTarget.new())
	_spawn(crate)
	return crate


func _make_wall(at: Vector3) -> StaticBody3D:
	var wall := StaticBody3D.new()
	wall.position = at
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(6, 6, 0.5)
	shape.shape = box
	wall.add_child(shape)
	_spawn(wall)
	return wall


func test_picks_the_target_nearest_the_view_centre() -> void:
	_check(_hook.find_target() == null, "nothing to grapple in an empty scene")
	var off_centre := _make_target(Vector3(1.5, 0, -10))
	var centre := _make_target(Vector3(0.3, 0, -10))
	_make_target(Vector3(0, 0, 10))
	var too_far := _make_target(Vector3(0, 0, -40))
	_check(_hook.find_target() == centre, "prefers the target nearest the view centre")
	centre.enabled = false
	_check(_hook.find_target() == off_centre, "skips a disabled target")
	off_centre.enabled = false
	_check(_hook.find_target() == null, "ignores targets behind and out of range")
	_hook.max_distance = 50.0
	_check(_hook.find_target() == too_far, "a target that comes into range can be picked")


func test_a_wall_hides_a_target() -> void:
	var target := _make_target(Vector3(0, 0, -10))
	_make_wall(Vector3(0, 0, -5))
	await _wait_frames(2)
	_check(_hook.find_target() == null, "the rope cannot reach through a wall")
	target.position = Vector3(0, 0, -4.9)
	_check(_hook.find_target() == target, "an anchor on the face of the wall can be picked")


func test_pulls_a_crate_to_the_player() -> void:
	var crate := _make_crate(Vector3(0, 0, -10))
	await _wait_frames(2)
	var events: Array = []
	_hook.grappled.connect(func(pull: GrappleTarget.Pull) -> void: events.append(pull))
	_hook.released.connect(func(arrived: bool) -> void: events.append(arrived))
	_check(_hook.fire(), "firing at a crate latches on")
	_check_eq(_hook.pull, GrappleTarget.Pull.TARGET_TO_PLAYER, "the crate comes to the player")
	await _wait(1.5)
	_check(not _hook.is_grappling(), "the pull ends on arrival")
	_check_eq(events, [GrappleTarget.Pull.TARGET_TO_PLAYER, true], "signals")
	var distance := crate.global_position.distance_to(_hook.global_position)
	_check(
		distance <= _hook.stop_distance + 0.2, "the crate stops close to the hook: %f" % distance
	)
	_check(_player.global_position.length() < 0.01, "the player does not move")
	_check(_mover.ticks > 0, "the character keeps its own physics while pulling a crate")


func test_pulls_the_player_to_an_anchor() -> void:
	var anchor := _make_target(Vector3(0, 3, -12))
	var arrivals: Array[bool] = []
	_hook.released.connect(func(arrived: bool) -> void: arrivals.append(arrived))
	_hook.grapple(anchor)
	await _wait(0.1)
	var ticks: int = _mover.ticks
	await _wait(0.2)
	_check_eq(_mover.ticks, ticks, "the character's own physics is suspended while pulled")
	await _wait(1.5)
	_check_eq(arrivals, [true], "arrives at the anchor")
	var distance := _hook.global_position.distance_to(anchor.global_position)
	_check(
		distance <= _hook.stop_distance + 0.2, "the player stops short of the anchor: %f" % distance
	)
	await _wait(0.1)
	_check(_mover.ticks > ticks, "and gets its physics back afterwards")
	var speed := _player.velocity.length()
	_check(speed <= _hook.player_pull_speed * _hook.momentum_kept + 0.01, "keeps a share of speed")


func test_the_action_fires_and_lets_go() -> void:
	_make_target(Vector3(0, 0, -20))
	await _press(&"grapple")
	_check(_hook.is_grappling(), "the action fires the hook")
	await _press(&"grapple")
	_check(not _hook.is_grappling(), "pressing again lets go")
	_check(_mover.is_physics_processing(), "letting go early restores the character")


func test_gives_up_when_blocked() -> void:
	var anchor := _make_target(Vector3(0, 0, -12))
	var arrivals: Array[bool] = []
	_hook.released.connect(func(arrived: bool) -> void: arrivals.append(arrived))
	_hook.grapple(anchor)
	_make_wall(Vector3(0, 0, -4))
	await _wait(1.5)
	_check_eq(arrivals, [false], "a wall in the way ends the pull without arriving")


func test_lets_go_of_a_freed_target() -> void:
	var crate := _make_crate(Vector3(0, 0, -15))
	await _wait_frames(2)
	_hook.fire()
	await _wait(0.1)
	crate.free()
	await _wait(0.1)
	_check(not _hook.is_grappling(), "a freed target ends the pull")


func test_grapples_the_world_when_asked() -> void:
	_make_wall(Vector3(0, 0, -10))
	await _wait_frames(2)
	_check(not _hook.fire(), "plain geometry is ignored by default")
	_hook.grapple_to_world = true
	_check(_hook.fire(), "and latched onto when grapple_to_world is on")
	_check(
		_hook.target == null and _hook.pull == GrappleTarget.Pull.PLAYER_TO_TARGET,
		"pulls the player"
	)
	_hook.release()
	_hook.grapple_to_world = false
