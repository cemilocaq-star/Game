extends RefCounted
## Original low-poly first-person arms: a gloved fist on the grip and a support hand on the fore-grip (or wrapped around
## the firing hand on a pistol), each with a wrist joint, a cuff and a forearm that runs to an elbow below the screen.
## The forearms are moved by viewmodel_arm_rig.gd; this file builds the parts.
##
## The arms are children of the weapon model (weapon_model.gd root, weapon pointing -Z, firing hand at the
## origin), so every sway, recoil, reload and equip tween of the weapon carries them. They are separate
## meshes with their own materials, never part of the weapon or the third-person body, and they are drawn
## with the viewmodel shader like the weapon (see viewmodel_fx.gd).
## Node names must not contain "grip": weapon_hold.measure() looks for that word.

const FX := preload("res://scripts/viewmodel_fx.gd")
const RIG := preload("res://scripts/viewmodel_arm_rig.gd")

const ROOT_NAME := "ViewArms"
## Model-space offset of the arms at full aim (they drop below the sight picture).
const AIM_SINK := Vector3(0.0, -0.34, 0.12)


static func attach(weapon: Node3D, sleeve: Color, glove: Color, weapon_class := "rifle") -> Node3D:
	var old := weapon.get_node_or_null(ROOT_NAME)
	if old != null:
		weapon.remove_child(old)
		old.free()
	var arms := Node3D.new()
	arms.name = ROOT_NAME
	arms.set_script(RIG)
	var fore := weapon.get_node_or_null("ForeGrip") as Node3D
	var sleeve_material := FX.flat_material(sleeve.darkened(0.25), 0.85)
	var cuff_material := FX.flat_material(sleeve.lightened(0.10), 0.75)
	var glove_material := FX.flat_material(glove, 0.55)
	var pad_material := FX.flat_material(glove.lightened(0.18), 0.5)
	var one_handed_class := weapon_class == "pistol" or weapon_class == "revolver"
	# Firing hand: wraps the grip, forearm leaves toward the lower right of the screen.
	var data := {}
	data["R"] = _arm(arms, "R", Vector3(0.0, -0.012, 0.0), Vector3(0.30, -0.40, 0.86), false, sleeve_material, cuff_material, glove_material, pad_material)
	# Support hand: on the fore-grip, or, on a pistol, wrapped around the firing hand from below and the left.
	var support_at := Vector3(-0.056, -0.052, 0.020) if (one_handed_class or fore == null) else fore.position + Vector3(0.0, -0.035, 0.0)
	if fore == null and not one_handed_class:
		support_at = Vector3(0.0, -0.03, -0.30)
	data["L"] = _arm(arms, "L", support_at, Vector3(-0.55, -0.36, 0.76), true, sleeve_material, cuff_material, glove_material, pad_material, one_handed_class)
	weapon.add_child(arms)
	var meshes := 0
	for node in arms.find_children("*", "MeshInstance3D", true, false):
		meshes += 1
		(node as MeshInstance3D).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		(node as MeshInstance3D).extra_cull_margin = 2.0
	arms.set_meta("mesh_count", meshes)
	arms.call("setup", weapon, data)
	return arms


## Builds one arm under `arms` and returns what the rig needs to move it.
static func _arm(arms: Node3D, side: String, hand_at: Vector3, direction: Vector3, support: bool, sleeve: Material, cuff: Material, glove: Material, pad: Material, wrapped := false) -> Dictionary:
	var dir := direction.normalized()
	var hand := Node3D.new()
	hand.name = "Hand" + side
	hand.position = hand_at
	arms.add_child(hand)
	# Fist: a flattened ball with a knuckle pad on top and a thumb along the weapon.
	var fist := MeshInstance3D.new()
	fist.name = "Fist" + side
	var ball := SphereMesh.new()
	ball.radius = 0.058
	ball.height = 0.100
	ball.radial_segments = 10
	ball.rings = 5
	fist.mesh = ball
	fist.material_override = glove
	fist.scale = Vector3(1.0, 1.0, 1.25)
	hand.add_child(fist)
	var knuckles := MeshInstance3D.new()
	knuckles.name = "Knuckles" + side
	var knuckle_mesh := BoxMesh.new()
	knuckle_mesh.size = Vector3(0.085, 0.030, 0.060)
	knuckles.mesh = knuckle_mesh
	knuckles.material_override = pad
	# A hand wrapped around a pistol grip keeps its knuckle pad inside the glove, so no loose block shows above the fist.
	knuckles.position = Vector3(0.0, 0.040 if not support else (0.012 if wrapped else 0.030), -0.010)
	if wrapped:
		knuckle_mesh.size = Vector3(0.060, 0.024, 0.050)
	hand.add_child(knuckles)
	var thumb := MeshInstance3D.new()
	thumb.name = "Thumb" + side
	var thumb_mesh := CapsuleMesh.new()
	thumb_mesh.radius = 0.016
	thumb_mesh.height = 0.075
	thumb_mesh.radial_segments = 6
	thumb_mesh.rings = 2
	thumb.mesh = thumb_mesh
	thumb.material_override = glove
	thumb.rotation = Vector3(PI * 0.5, 0.0, 0.0)
	thumb.position = Vector3(-0.042 if side == "R" else 0.042, 0.018, -0.040)
	hand.add_child(thumb)
	# Wrist joint, cuff and forearm: placed every frame by the rig (unit-height tubes, scaled to the reach).
	var wrist := MeshInstance3D.new()
	wrist.name = "Wrist" + side
	var joint := SphereMesh.new()
	joint.radius = 0.040
	joint.height = 0.080
	joint.radial_segments = 8
	joint.rings = 4
	wrist.mesh = joint
	wrist.material_override = glove
	arms.add_child(wrist)
	var cuff_node := _tube("Cuff" + side, 0.060, 0.056, cuff)
	arms.add_child(cuff_node)
	var forearm := _tube("Sleeve" + side, 0.052, 0.072, sleeve)
	arms.add_child(forearm)
	return {
		"hand": hand, "wrist": wrist, "cuff": cuff_node, "forearm": forearm, "support": support,
		"rest_dir": dir, "wrist_offset": dir * 0.07, "hand_home": hand_at, "elbow_cam": null,
		"flex_rest": atan2(dir.x, -dir.z),
	}


static func _tube(node_name: String, top_radius: float, bottom_radius: float, material: Material) -> MeshInstance3D:
	var node := MeshInstance3D.new()
	node.name = node_name
	var mesh := CylinderMesh.new()
	mesh.top_radius = top_radius
	mesh.bottom_radius = bottom_radius
	mesh.height = 1.0
	mesh.radial_segments = 8
	mesh.rings = 1
	node.mesh = mesh
	node.material_override = material
	return node
