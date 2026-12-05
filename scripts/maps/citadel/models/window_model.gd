extends RefCounted
## Framed window pane (lit or dark). Part of the CITADEL DISTRICT builder (scripts/maps/map_citadel.gd).

const K := preload("res://scripts/maps/citadel/citadel_kit.gd")

## A framed window pane. `faces_z` panes sit on walls that run along x. Lit panes glow warm.
static func build(nm: String, pos: Vector3, faces_z: bool, lit: bool) -> void:
	if not K._full:
		return
	var frame := Vector3(1.25, 1.55, 0.05) if faces_z else Vector3(0.05, 1.55, 1.25)
	var pane := Vector3(0.95, 1.25, 0.08) if faces_z else Vector3(0.08, 1.25, 0.95)
	K._b(nm + "Fr", frame, pos, K.C_WOOD_D, false)
	var host := K._b(nm, pane, pos, Color("#33465C"), false)
	if lit and host != null:
		if K._glow == null:
			K._glow = K._new_material(K.C_GLOW)
			K._glow.emission_enabled = true
			K._glow.emission = K.C_GLOW
			K._glow.emission_energy_multiplier = 1.4
		(host.get_child(0) as MeshInstance3D).material_override = K._glow
