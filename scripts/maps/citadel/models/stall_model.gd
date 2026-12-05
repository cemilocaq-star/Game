extends RefCounted
## Market stall: counter, canopy, posts and goods. Part of the CITADEL DISTRICT builder (scripts/maps/map_citadel.gd).

const K := preload("res://scripts/maps/citadel/citadel_kit.gd")

## Market stall: solid counter plus a canopy, rotated about Y (used for the central, symmetric ring).
static func stall(nm: String, x: float, z: float, rot: float, color: Color) -> void:
	var counter := K._b(nm + "K", Vector3(2.6, 0.9, 1.0), Vector3(x, 0.45, z), K.C_WOOD)
	counter.rotation.y = rot
	if K._full:
		var canopy := K._b(nm + "R", Vector3(3.0, 0.16, 1.9), Vector3(x, 2.4, z), color, false)
		canopy.rotation.y = rot

## Posts, a front flap and goods for one market stall (rot is the stall's rotation about y).
static func stall_extras(nm: String, x: float, z: float, rot: float, color: Color) -> void:
	var fwd := Vector3(sin(rot), 0.0, cos(rot))
	var right := Vector3(cos(rot), 0.0, -sin(rot))
	for sx: float in [-1.0, 1.0]:
		for sz: float in [-1.0, 1.0]:
			var post_pos: Vector3 = Vector3(x, 1.2, z) + right * (1.4 * sx) + fwd * (0.85 * sz)
			K._b("%sPost%d%d" % [nm, int(sx), int(sz)], Vector3(0.12, 2.4, 0.12), post_pos, K.C_WOOD_D, false)
	var flap := K._b(nm + "Flap", Vector3(3.0, 0.35, 0.06), Vector3(x, 2.2, z) + fwd * 0.95, color.lightened(0.18), false)
	if flap != null:
		flap.rotation.y = rot
	var fruit: Array[Color] = [K.C_TERRA, K.C_OCHRE, K.C_LEAF]
	for k in range(3):
		var goods := K._b("%sGood%d" % [nm, k], Vector3(0.3, 0.22, 0.3), Vector3(x, 1.0, z) + right * ((float(k) - 1.0) * 0.7), fruit[k], false)
		if goods != null:
			goods.rotation.y = rot
