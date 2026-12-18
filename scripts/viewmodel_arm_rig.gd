extends Node3D
## Moves the first-person arms (built by viewmodel_arms.gd). The hands are fixed to the weapon; the forearms are not:
## each one runs from a wrist that rides on the weapon to an elbow that hangs under the camera, so when the weapon kicks,
## sways, is raised or pulled in to aim, the forearm turns and stretches and the wrist bends. In a reload the support
## hand leaves the weapon and works the magazine.
##
## Everything is a visual child of the weapon model (never a bone, never collision) and every offset is zero at rest.

## Elbow anchors in camera space (x right, y up, -z forward). They stay below and beside the screen edges.
const ELBOW_CAMERA := {"R": Vector3(0.30, -0.62, -0.16), "L": Vector3(-0.34, -0.60, -0.18)}
## How much of the weapon's own movement the elbow copies (the rest is the shoulder holding still).
const ELBOW_FOLLOW := 0.35
const ELBOW_SMOOTH := 9.0
## Forearm tube length past the elbow so its end is always off the screen.
const ELBOW_OVERSHOOT := 0.30
## Wrist flex: how much of the forearm's sideways swing the hand takes up (radians per radian).
const WRIST_FLEX := 0.30
## Support hand while reloading: moves toward the magazine (weapon space, at full reload weight).
const RELOAD_REACH := Vector3(0.035, -0.105, 0.150)
const MIN_FOREARM := 0.18

var weapon: Node3D
var sides := {} ## "R"/"L" -> {hand, wrist, cuff, forearm, rest_dir, wrist_at, hand_home, elbow_cam, flex_rest}
var reload_progress := -1.0
var switch_progress := -1.0
var _rest_weapon_cam: Variant = null


func setup(weapon_node: Node3D, data: Dictionary) -> void:
	weapon = weapon_node
	sides = data


## The player feeds the animator state; the rig only reads it.
func drive(reload_t: float, switch_t: float) -> void:
	reload_progress = reload_t
	switch_progress = switch_t


func _process(delta: float) -> void:
	if weapon == null or sides.is_empty():
		return
	var camera := get_viewport().get_camera_3d() if is_inside_tree() else null
	var to_weapon := Transform3D.IDENTITY
	var weapon_in_camera := Vector3.ZERO
	if camera != null:
		to_weapon = weapon.global_transform.affine_inverse() * camera.global_transform
		weapon_in_camera = camera.global_transform.affine_inverse() * weapon.global_position
		if _rest_weapon_cam == null:
			_rest_weapon_cam = weapon_in_camera
	var follow := 1.0 - exp(-ELBOW_SMOOTH * minf(delta, 0.1))
	var reload_weight := sin(PI * clampf(reload_progress, 0.0, 1.0)) if reload_progress >= 0.0 else 0.0
	for key in sides:
		var side: Dictionary = sides[key]
		var hand := side.hand as Node3D
		var home: Vector3 = side.hand_home
		# Support hand works the magazine during a reload.
		hand.position = home + (RELOAD_REACH * reload_weight if side.support else Vector3.ZERO)
		var wrist_at: Vector3 = hand.position + side.wrist_offset
		var elbow_local: Vector3
		if camera != null:
			var target_cam: Vector3 = ELBOW_CAMERA[key] + (weapon_in_camera - (_rest_weapon_cam as Vector3)) * ELBOW_FOLLOW
			side.elbow_cam = target_cam if side.elbow_cam == null else (side.elbow_cam as Vector3).lerp(target_cam, follow)
			elbow_local = to_weapon * (side.elbow_cam as Vector3)
		else:
			elbow_local = wrist_at + side.rest_dir * 0.75
		var reach := elbow_local - wrist_at
		if reach.length() < MIN_FOREARM:
			reach = side.rest_dir * MIN_FOREARM
		var down := reach.normalized()
		var forearm_end := wrist_at + reach + down * ELBOW_OVERSHOOT
		var length := wrist_at.distance_to(forearm_end)
		# Wrist and cuff sit at the wrist; the forearm tube goes from there to the elbow.
		(side.wrist as Node3D).position = wrist_at
		_aim_tube(side.cuff as Node3D, wrist_at + down * 0.03, down, 0.06)
		_aim_tube(side.forearm as Node3D, wrist_at + down * (length * 0.5), down, length)
		# Wrist flex: the hand takes up part of the forearm's sideways swing.
		var swing := atan2(down.x, -down.z) - float(side.flex_rest)
		hand.rotation.z = clampf(-swing * WRIST_FLEX, -0.35, 0.35)


## Cylinder meshes run along +Y with the narrow end (+Y) toward the hand.
static func _aim_tube(node: Node3D, centre: Vector3, direction_to_elbow: Vector3, length: float) -> void:
	var up := -direction_to_elbow
	var helper := Vector3.RIGHT if absf(up.dot(Vector3.RIGHT)) < 0.9 else Vector3.FORWARD
	var x := up.cross(helper).normalized()
	var z := x.cross(up).normalized()
	node.transform = Transform3D(Basis(x, up * length, z), centre)
