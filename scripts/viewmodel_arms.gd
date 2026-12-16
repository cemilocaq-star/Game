extends RefCounted
## Original low-poly first-person arms: a gloved fist on the grip and a support hand on the fore-grip, each
## with a cuff and a sleeve that runs back toward the shoulder, off the bottom of the screen.
##
## The arms are children of the weapon model (weapon_model.gd root, weapon pointing -Z, firing hand at the
## origin), so every sway, recoil, reload and equip tween of the weapon carries them. They are separate
## meshes with their own materials, never part of the weapon or the third-person body, and they are drawn
## with the viewmodel shader like the weapon (see viewmodel_fx.gd).
## Node names must not contain "grip": weapon_hold.measure() looks for that word.

const FX := preload("res://scripts/viewmodel_fx.gd")

const ROOT_NAME := "ViewArms"
## Model-space offset of the arms at full aim (they drop below the sight picture).
const AIM_SINK := Vector3(0.0, -0.34, 0.12)


static func attach(weapon: Node3D, sleeve: Color, glove: Color) -> Node3D:
	var old := weapon.get_node_or_null(ROOT_NAME)
	if old != null:
		weapon.remove_child(old)
		old.free()
	var arms := Node3D.new()
	arms.name = ROOT_NAME
	var fore := weapon.get_node_or_null("ForeGrip") as Node3D
	var sleeve_material := FX.flat_material(sleeve.darkened(0.25), 0.85)
	var cuff_material := FX.flat_material(sleeve.lightened(0.10), 0.75)
	var glove_material := FX.flat_material(glove, 0.55)
	var pad_material := FX.flat_material(glove.lightened(0.18), 0.5)
	# Firing hand: wraps the grip, forearm leaves toward the lower right of the screen.
	arms.add_child(_arm("R", Vector3(0.0, -0.012, 0.0), Vector3(0.30, -0.40, 0.86), 0.62, false, sleeve_material, cuff_material, glove_material, pad_material))
	# Support hand: under the fore-end, forearm crosses toward the lower left.
	var fore_position := fore.position + Vector3(0.0, -0.035, 0.0) if fore != null else Vector3(0.0, -0.03, -0.30)
	arms.add_child(_arm("L", fore_position, Vector3(-0.55, -0.36, 0.76), 0.72, true, sleeve_material, cuff_material, glove_material, pad_material))
	weapon.add_child(arms)
	var meshes := 0
	for node in arms.find_children("*", "MeshInstance3D", true, false):
		meshes += 1
		(node as MeshInstance3D).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		(node as MeshInstance3D).extra_cull_margin = 2.0
	arms.set_meta("mesh_count", meshes)
	return arms


static func _arm(side: String, hand_at: Vector3, direction: Vector3, length: float, support: bool, sleeve: Material, cuff: Material, glove: Material, pad: Material) -> Node3D:
	var arm := Node3D.new()
	arm.name = "Arm" + side
	var dir := direction.normalized()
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
	fist.position = hand_at
	fist.scale = Vector3(1.0, 1.0, 1.25)
	arm.add_child(fist)
	var knuckles := MeshInstance3D.new()
	knuckles.name = "Knuckles" + side
	var knuckle_mesh := BoxMesh.new()
	knuckle_mesh.size = Vector3(0.085, 0.030, 0.060)
	knuckles.mesh = knuckle_mesh
	knuckles.material_override = pad
	knuckles.position = hand_at + Vector3(0.0, 0.040 if not support else 0.030, -0.010)
	arm.add_child(knuckles)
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
	thumb.position = hand_at + Vector3(-0.042 if side == "R" else 0.042, 0.018, -0.040)
	arm.add_child(thumb)
	# Cuff ring right behind the fist, then the sleeve.
	var cuff_at := hand_at + dir * 0.07
	arm.add_child(_tube("Cuff" + side, cuff_at, dir, 0.060, 0.056, 0.056, cuff))
	arm.add_child(_tube("Sleeve" + side, hand_at + dir * (0.10 + length * 0.5), dir, length, 0.050, 0.070, sleeve))
	return arm


static func _tube(node_name: String, centre: Vector3, direction: Vector3, length: float, top_radius: float, bottom_radius: float, material: Material) -> MeshInstance3D:
	var node := MeshInstance3D.new()
	node.name = node_name
	var mesh := CylinderMesh.new()
	mesh.top_radius = top_radius
	mesh.bottom_radius = bottom_radius
	mesh.height = length
	mesh.radial_segments = 8
	mesh.rings = 1
	node.mesh = mesh
	node.material_override = material
	# CylinderMesh runs along +Y with the top at +Y: point the narrow end (top) toward the hand.
	var up := -direction
	var side := up.cross(Vector3.RIGHT if absf(up.dot(Vector3.RIGHT)) < 0.9 else Vector3.FORWARD).normalized()
	var forward := side.cross(up).normalized()
	node.transform = Transform3D(Basis(side, up, forward), centre)
	return node
