# Grappling hook

Fire a hook at what you are looking at. Depending on what it latches onto, it either pulls that thing to the player (a crate, a lever, a small enemy) or pulls the player to it (an anchor on a ledge). Two pieces:

- `GrappleTarget`: a marker on anything the hook can latch onto. Its `pull` says which way the pull goes.
- `GrappleHook`: a node under the player. On the `grapple` action it latches onto the target nearest the centre of the view, does the pull, draws a rope, and lets go on arrival.

## Add it to your project

1. Copy this folder (without `demo.tscn` and `demo.gd`) into your project.
2. Add a `grapple` input action (G and the top face button in the cookbook project).
3. Instance `grapple_hook.tscn` as a child of your `CharacterBody3D` player, where the rope should leave the body (the chest or a hand). Its `character` defaults to the parent and its `aim` to the active camera.
4. Add a `Node3D` with `grapple_target.gd` where the rope should attach:
   - On something to bring to the player, as a child of it, with `pull` left at `Target To Player`. A `RigidBody3D` works best.
   - As an anchor the player is pulled to, anywhere, with `pull` set to `Player To Target`.
5. Show a crosshair in the centre of the screen, so the player knows what they aim at.

The character needs no changes. While it is pulled, the hook turns off `_physics_process()` on it and on everything under it (the third-person character's state machine, for example), and turns it back on afterwards. Set `suspend_character` to false to do that yourself from `grappled` and `released`.

## Requirements

| Kind | Needed |
|---|---|
| Recipes | None |
| Input actions | `grapple` |
| Physics layers | The rope's line-of-sight check looks at layer 1 (`line_of_sight_mask`). |

## Settings

| Member | On | Purpose |
|---|---|---|
| `character`, `aim`, `rope` | `GrappleHook` | The body pulled to anchors, the node whose forward direction is aimed with, and the mesh drawn as the rope (optional). |
| `grapple_action` | `GrappleHook` | Fires, or lets go while grappling. |
| `max_distance`, `aim_assist_degrees`, `line_of_sight_mask` | `GrappleHook` | Which targets can be picked. |
| `grapple_to_world` | `GrappleHook` | Also latch onto plain level geometry in the centre of the view and pull the player there. Off by default. |
| `player_pull_speed`, `target_pull_speed`, `stop_distance` | `GrappleHook` | How fast each pull goes and how far short of the end it stops. |
| `momentum_kept` | `GrappleHook` | Share of the speed the player keeps on arrival. Letting go early keeps all of it. |
| `suspend_character` | `GrappleHook` | Stop the character's own physics code during a pull (see above). |
| `target`, `pull`, `is_grappling()`, `fire()`, `grapple(target)`, `grapple_point(point)`, `release()`, `find_target()` | `GrappleHook` | State and control from code. |
| `grappled(pull)`, `released(arrived)` | `GrappleHook` | Signals. `arrived` is false when the pull was cut short. |
| `pull`, `enabled`, `body` | `GrappleTarget` | Which way the pull goes, whether it can be grappled, and what is pulled (defaults to the parent). |
| `pull_started`, `pull_ended` | `GrappleTarget` | Signals, for example to stop an enemy's AI while it is reeled in. |

## How it works

`find_target()` keeps the targets within `max_distance` of the hook and within `aim_assist_degrees` of the view centre that the rope can reach without hitting layer 1, and picks the one nearest the centre.

Each physics tick the pull sets a velocity toward the end point: the character is moved with `move_and_slide()`, a `RigidBody3D` gets its `linear_velocity` set, another physics body is moved with `move_and_collide()`, and any other node is moved directly. The pull ends at `stop_distance`, or gives up when the distance stops shrinking for a moment (something is in the way), or when the target is disabled or freed.

## Where to take it next

- The pull is a straight line at a constant speed with no gravity. For a swinging rope, keep the distance to the anchor fixed and let gravity act instead.
- A pulled object is dropped at the player's feet. To catch it, hand it to a carry or inventory system from `released`.
- `CharacterBody3D` targets (enemies) keep running their own movement while pulled, which fights the pull. Stop their AI from `pull_started` and restart it from `pull_ended`.
- Suspending the character also stops its animations from reacting to the pull if they run on the physics tick. Play a grapple animation from `grappled`.
- There is no travel time for the hook itself, and no crosshair that changes over a target. Show the result of `find_target()` in your HUD, as the demo does with a label.
