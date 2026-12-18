extends RefCounted
## The six soldier characters as real skinned geometry (see soldier_mesh_kit.gd). One shared body builder (torso,
## neck, head, arms, hands, legs, boots from per-look proportion tables) plus one gear function per look: helmets,
## hoods, goggles, masks, packs, plates, capes, straps, pads and gloves, each its own lofted shape.
##
## All coordinates are in the KayKit rig's rest pose (a T-pose, +Y up, the figure faces +Z, left side is +X, metres
## before the avatar scales the figure to height). The head is built in its own frame: origin at the head bone,
## scaled by the look's head size, so the face rig (which positions eyes and brows in that same frame) keeps
## working unchanged.
##
## Gear sits OUTSIDE the body surface by at least a few millimetres everywhere (tests/test_soldier_meshes.gd
## checks it), and rigid gear is skinned to a single bone so it can never slide against it.

const KIT := preload("res://scripts/soldier_mesh_kit.gd")
const C := KIT.Cell
const GLOW := KIT.GLOW
const TEAM := KIT.TEAM

## Torso rows [y, half width, half depth, z centre]; arm / leg radius multipliers; head width multiplier.
const SPEC := {
	"operator": {
		"torso": [[0.43, 0.185, 0.115, 0.0], [0.52, 0.205, 0.128, 0.0], [0.60, 0.176, 0.114, 0.0], [0.74, 0.182, 0.12, 0.0],
			[0.90, 0.205, 0.132, 0.0], [1.03, 0.222, 0.138, 0.0], [1.12, 0.206, 0.118, 0.0], [1.19, 0.105, 0.08, 0.0]],
		"arm": 1.0, "leg": 1.08, "head_w": 1.0, "n": 2.6,
	},
	"scout": {
		"torso": [[0.43, 0.165, 0.1, 0.0], [0.52, 0.18, 0.11, 0.0], [0.60, 0.15, 0.1, 0.0], [0.74, 0.152, 0.104, 0.0],
			[0.90, 0.17, 0.114, 0.0], [1.03, 0.185, 0.12, 0.0], [1.12, 0.175, 0.105, 0.0], [1.19, 0.1, 0.075, 0.0]],
		"arm": 0.86, "leg": 0.88, "head_w": 1.06, "n": 2.4,
	},
	"neon": {
		"torso": [[0.43, 0.17, 0.105, 0.0], [0.52, 0.19, 0.115, 0.0], [0.60, 0.15, 0.104, 0.0], [0.74, 0.16, 0.11, 0.0],
			[0.90, 0.19, 0.122, 0.0], [1.03, 0.212, 0.128, 0.0], [1.12, 0.2, 0.11, 0.0], [1.19, 0.1, 0.075, 0.0]],
		"arm": 0.92, "leg": 0.94, "head_w": 0.98, "n": 3.0,
	},
	"ghost": {
		"torso": [[0.43, 0.172, 0.108, 0.0], [0.52, 0.19, 0.118, 0.0], [0.60, 0.158, 0.106, 0.0], [0.74, 0.166, 0.112, 0.0],
			[0.90, 0.19, 0.122, 0.0], [1.03, 0.205, 0.128, 0.0], [1.12, 0.195, 0.11, 0.0], [1.19, 0.1, 0.075, 0.0]],
		"arm": 0.9, "leg": 0.96, "head_w": 0.96, "n": 2.5,
	},
	"vanguard": {
		"torso": [[0.43, 0.215, 0.135, 0.0], [0.52, 0.238, 0.15, 0.0], [0.60, 0.215, 0.14, 0.0], [0.74, 0.228, 0.15, 0.0],
			[0.90, 0.255, 0.16, 0.0], [1.03, 0.275, 0.165, 0.0], [1.12, 0.255, 0.14, 0.0], [1.19, 0.13, 0.09, 0.0]],
		"arm": 1.22, "leg": 1.2, "head_w": 0.94, "n": 3.2,
	},
	"sentinel": {
		"torso": [[0.43, 0.178, 0.11, 0.0], [0.52, 0.2, 0.122, 0.0], [0.60, 0.17, 0.11, 0.0], [0.74, 0.176, 0.116, 0.0],
			[0.90, 0.2, 0.126, 0.0], [1.03, 0.222, 0.132, 0.0], [1.12, 0.2, 0.114, 0.0], [1.19, 0.104, 0.078, 0.0]],
		"arm": 1.0, "leg": 1.0, "head_w": 1.0, "n": 2.6,
	},
}
## Head cross sections [y, half width, half depth, z centre] in the head frame (origin at the head bone).
const HEAD_ROWS := [[0.012, 0.03, 0.034, 0.03], [0.04, 0.07, 0.078, 0.018], [0.075, 0.09, 0.098, 0.012], [0.12, 0.097, 0.104, 0.01],
	[0.165, 0.092, 0.1, 0.008], [0.205, 0.068, 0.074, 0.004], [0.228, 0.028, 0.03, 0.0]]

const ZERO := Vector3.ZERO


static func v3(rows: Array) -> PackedVector3Array:
	var out := PackedVector3Array()
	for row: Vector3 in rows:
		out.append(row)
	return out


static func pf(values: Array) -> PackedFloat32Array:
	var out := PackedFloat32Array()
	for value: float in values:
		out.append(value)
	return out


## Builds every part of `look` into `kit`. `skeleton` supplies the bone indices and the rest positions the skin
## weights are computed from.
static func build(kit: RefCounted, skeleton: Skeleton3D, look: String, style: Dictionary) -> void:
	var x := {"kit": kit, "sk": skeleton, "look": look, "style": style, "spec": SPEC[look], "side": "l"}
	_torso(x)
	_head(x)
	for side in ["l", "r"]:
		x.side = side
		kit.frame = Transform3D(Basis.from_scale(Vector3(-1, 1, 1)), ZERO) if side == "r" else Transform3D.IDENTITY
		_arm(x)
		_leg(x)
		_gear_side(x)
	kit.frame = Transform3D.IDENTITY
	_gear_body(x)


static func _gear_head(x: Dictionary) -> void:
	match String(x.look):
		"operator": _gear_head_operator(x)
		"scout": _gear_head_scout(x)
		"neon": _gear_head_neon(x)
		"ghost": _gear_head_ghost(x)
		"vanguard": _gear_head_vanguard(x)
		"sentinel": _gear_head_sentinel(x)


## Team colour you can read from any side at a distance (docs/overhaul/ART_DIRECTION.md, "Team colour"): a shoulder cap
## band on each arm and a hip panel on each side. The per-look arm bands and chest stripes stay; these add area where a
## player is seen from behind or from the side. Same on every look so a team reads the same whatever the class.
static func _team_markers_side(x: Dictionary) -> void:
	var kit = x.kit
	var k := float(x.spec.arm)
	var up := sided(x, "upperarm")
	kit.tube(v3([Vector3(0.205, 1.107, -0.003), Vector3(0.292, 1.107, -0.004)]), pf([0.094 * k, 0.093 * k]), pf([0.096 * k, 0.095 * k]),
		{"mat": TEAM, "bind": up, "seg": 12, "cap0": "none", "cap1": "none", "name": "ShoulderBand"})
	var side := _torso_extent(x, 0.66)
	kit.box(Vector3(side.x + 0.008, 0.66, 0.0), Vector3(0.016, 0.13, 0.15), Basis.IDENTITY,
		{"mat": TEAM, "bind": _torso_weights(x), "n": 4.0, "name": "HipPanel"})


## The back panel: a team plate low on the back, under packs and capes, so a player running away is still read.
static func _team_markers_body(x: Dictionary) -> void:
	var back := _torso_extent(x, 0.74)
	x.kit.box(Vector3(0.0, 0.74, -(back.y + 0.008)), Vector3(0.24, 0.15, 0.016), Basis.IDENTITY,
		{"mat": TEAM, "bind": _torso_weights(x), "n": 4.0, "name": "BackPanel"})


static func _gear_side(x: Dictionary) -> void:
	_team_markers_side(x)
	match String(x.look):
		"operator": _gear_side_operator(x)
		"scout": _gear_side_scout(x)
		"neon": _gear_side_neon(x)
		"ghost": _gear_side_ghost(x)
		"vanguard": _gear_side_vanguard(x)
		"sentinel": _gear_side_sentinel(x)


static func _gear_body(x: Dictionary) -> void:
	_team_markers_body(x)
	match String(x.look):
		"operator": _gear_operator(x)
		"scout": _gear_scout(x)
		"neon": _gear_neon(x)
		"ghost": _gear_ghost(x)
		"vanguard": _gear_vanguard(x)
		"sentinel": _gear_sentinel(x)


static func bone(x: Dictionary, name: String) -> int:
	return (x.sk as Skeleton3D).find_bone(name)


static func sided(x: Dictionary, name: String) -> int:
	return bone(x, "%s.%s" % [name, x.side])


static func rest(x: Dictionary, name: String) -> Vector3:
	return (x.sk as Skeleton3D).get_bone_global_rest(bone(x, name)).origin


static func _torso_weights(x: Dictionary) -> Callable:
	return KIT.w_chain([bone(x, "hips"), bone(x, "spine"), bone(x, "chest"), bone(x, "head")],
		[Vector3(0, 0.55, 0), Vector3(0, 0.95, 0), Vector3(0, 1.215, 0)], rest(x, "hips"), 0.06)


static func _arm_weights(x: Dictionary) -> Callable:
	var s: String = x.side
	return KIT.w_chain([bone(x, "upperarm." + s), bone(x, "lowerarm." + s), bone(x, "wrist." + s), bone(x, "hand." + s)],
		[rest(x, "lowerarm." + s), rest(x, "wrist." + s), rest(x, "hand." + s)], rest(x, "upperarm." + s), 0.035)


static func _leg_weights(x: Dictionary) -> Callable:
	var s: String = x.side
	return KIT.w_chain([bone(x, "upperleg." + s), bone(x, "lowerleg." + s), bone(x, "foot." + s)],
		[rest(x, "lowerleg." + s), rest(x, "foot." + s)], rest(x, "upperleg." + s), 0.045)


static func _rows(rows: Array, width_scale: float = 1.0, depth_scale: float = 1.0) -> Array:
	var centers: Array = []
	var ra: Array = []
	var rb: Array = []
	for row: Array in rows:
		centers.append(Vector3(0, row[0], row[3]))
		ra.append(float(row[2]) * depth_scale)
		rb.append(float(row[1]) * width_scale)
	return [v3(centers), pf(ra), pf(rb)]


# -- shared body ---------------------------------------------------------------------------------------

static func _torso(x: Dictionary) -> void:
	var kit = x.kit
	var spec: Dictionary = x.spec
	var weights := _torso_weights(x)
	# Trousers up to the hem, shirt or jacket from the hem upwards (the hem overlaps the trousers by a lip).
	var hem := 0.60 if String(x.look) == "scout" else 0.53
	var lower: Array = []
	var upper: Array = []
	for row: Array in spec.torso:
		if float(row[0]) <= hem + 0.001:
			lower.append(row)
		if float(row[0]) >= hem - 0.08:
			upper.append(row)
	# Lower rows end exactly at the hem (interpolated), upper rows start with a slightly wider lip at the hem.
	var below: Array = lower.duplicate()
	var next_row: Array = []
	var prev_row: Array = below[below.size() - 1]
	for row: Array in spec.torso:
		if float(row[0]) > float(prev_row[0]) + 0.001:
			next_row = row
			break
	if float(prev_row[0]) < hem - 0.001 and not next_row.is_empty():
		var t := (hem - float(prev_row[0])) / (float(next_row[0]) - float(prev_row[0]))
		below.append([hem, lerpf(prev_row[1], next_row[1], t), lerpf(prev_row[2], next_row[2], t), 0.0])
	var data := _rows(below)
	kit.tube(data[0], data[1], data[2], {"mat": C.PANTS, "bind": weights, "n": spec.n, "seg": 14, "cap0": "flat", "cap1": "flat", "name": "Pelvis", "body": true})
	var shirt_rows: Array = []
	var lip_source: Array = below[below.size() - 1]
	shirt_rows.append([hem - 0.035, float(lip_source[1]) * 1.045, float(lip_source[2]) * 1.06, 0.0])
	for row: Array in spec.torso:
		if float(row[0]) > hem + 0.001:
			shirt_rows.append(row)
	var shirt_data := _rows(shirt_rows)
	kit.tube(shirt_data[0], shirt_data[1], shirt_data[2], {"mat": C.CLOTH, "bind": weights, "n": spec.n, "seg": 14, "cap0": "flat", "cap1": "flat", "name": "Torso", "body": true})
	# Neck: skin, from inside the collar up into the head.
	kit.tube(v3([Vector3(0, 1.13, 0), Vector3(0, 1.21, 0.004), Vector3(0, 1.275, 0.01)]), pf([0.056, 0.05, 0.048]), pf([0.056, 0.05, 0.048]),
		{"mat": C.SKIN, "bind": KIT.w_chain([bone(x, "chest"), bone(x, "head")], [Vector3(0, 1.215, 0)], Vector3(0, 1.13, 0), 0.03), "seg": 10, "name": "Neck", "body": true})
	# Collar: hides the lower neck so the big head does not sit on a bare stalk.
	var collar_mat: int = C.ARMOR if String(x.look) == "neon" else C.CLOTH
	kit.tube(v3([Vector3(0, 1.135, -0.004), Vector3(0, 1.2, -0.002), Vector3(0, 1.236, 0.0)]), pf([0.092, 0.082, 0.066]), pf([0.11, 0.092, 0.07]),
		{"mat": collar_mat, "bind": KIT.w_chain([bone(x, "chest"), bone(x, "head")], [Vector3(0, 1.225, 0)], Vector3(0, 1.13, 0), 0.03), "n": 2.4, "seg": 14, "cap0": "none", "cap1": "none", "name": "Collar"})


static func _head(x: Dictionary) -> void:
	var kit = x.kit
	var style: Dictionary = x.style
	var spec: Dictionary = x.spec
	var scale_value := float(style.head)
	kit.frame = Transform3D(Basis.from_scale(Vector3.ONE * scale_value), rest(x, "head"))
	var data := _rows(HEAD_ROWS, float(spec.head_w), 1.0)
	kit.tube(data[0], data[1], data[2], {"mat": C.SKIN, "bind": bone(x, "head"), "n": 2.4, "seg": 14, "cap0": "flat", "cap1": "dome", "name": "Head", "body": true})
	_gear_head(x)
	kit.frame = Transform3D.IDENTITY


static func _arm(x: Dictionary) -> void:
	var kit = x.kit
	var style: Dictionary = x.style
	var k := float(x.spec.arm)
	var weights := _arm_weights(x)
	var sleeve_mat: int = int(x.get("sleeve_mat", C.CLOTH))
	var long_sleeve := String(x.look) != "scout"
	var path := v3([Vector3(0.15, 1.107, 0), Vector3(0.212, 1.107, 0), Vector3(0.30, 1.107, -0.004), Vector3(0.38, 1.107, -0.01),
		Vector3(0.454, 1.107, -0.014), Vector3(0.55, 1.107, -0.006), Vector3(0.64, 1.107, 0.0), Vector3(0.713, 1.107, 0.0)])
	var depth := pf([0.058, 0.068, 0.066, 0.056, 0.05, 0.054, 0.048, 0.042])
	var height := depth.duplicate()
	for i in depth.size():
		depth[i] *= k
		height[i] = depth[i] * 1.02
	if long_sleeve:
		kit.tube(path, depth, height, {"mat": sleeve_mat, "bind": weights, "n": 2.3, "seg": 10, "cap0": "dome", "cap1": "flat", "name": "Arm", "body": true})
	else:
		# Short sleeve: cloth down to just above the elbow, bare skin below.
		kit.tube(path.slice(0, 4), depth.slice(0, 4), height.slice(0, 4), {"mat": sleeve_mat, "bind": weights, "n": 2.3, "seg": 10, "cap0": "dome", "cap1": "flat", "name": "Sleeve", "body": true})
		kit.tube(path.slice(3, 8), pf([float(depth[3]) * 0.94, depth[4] * 0.97, depth[5] * 0.97, depth[6] * 0.97, depth[7] * 0.97]),
			pf([float(height[3]) * 0.94, height[4] * 0.97, height[5] * 0.97, height[6] * 0.97, height[7] * 0.97]), {"mat": C.SKIN, "bind": weights, "n": 2.3, "seg": 10, "cap0": "flat", "cap1": "flat", "name": "Forearm", "body": true})
	# Glove: a cuff, then a fist block with knuckles.
	var glove_mat: int = C.GLOVE
	var cuff := v3([Vector3(0.69, 1.107, 0), Vector3(0.745, 1.107, 0), Vector3(0.79, 1.104, 0)])
	kit.tube(cuff, pf([0.052 * k, 0.056 * k, 0.054 * k]), pf([0.05 * k, 0.054 * k, 0.052 * k]), {"mat": glove_mat, "bind": KIT.w_bone(sided(x, "wrist")), "n": 2.4, "seg": 10, "cap0": "flat", "cap1": "flat", "name": "Cuff"})
	var hand := KIT.w_bone(sided(x, "hand"))
	kit.ellipsoid(Vector3(0.835, 1.093, 0.0), Vector3(0.05 * k, 0.066, 0.056 * k), {"mat": glove_mat, "bind": hand, "axis": Vector3.RIGHT, "n": 2.6, "seg": 10, "rings": 5, "name": "Fist"})
	kit.ellipsoid(Vector3(0.83, 1.13, 0.045 * k), Vector3(0.026, 0.04, 0.026), {"mat": glove_mat, "bind": hand, "axis": Vector3.RIGHT, "seg": 8, "rings": 4, "name": "Thumb"})


static func _leg(x: Dictionary) -> void:
	var kit = x.kit
	var k := float(x.spec.leg)
	var weights := _leg_weights(x)
	var look := String(x.look)
	var pants_mat := C.PANTS
	# The thigh starts under the pelvis and reaches the bone line by the knee, so the hips are not wider than the waist.
	var path := v3([Vector3(0.118, 0.585, 0.0), Vector3(0.14, 0.5, 0.0), Vector3(0.158, 0.41, 0.004), Vector3(0.171, 0.33, 0.008),
		Vector3(0.171, 0.292, 0.008), Vector3(0.171, 0.22, -0.006), Vector3(0.171, 0.16, -0.017)])
	var depth := pf([0.086, 0.092, 0.082, 0.07, 0.066, 0.066, 0.052])
	var wide := depth.duplicate()
	for i in depth.size():
		depth[i] *= k
		wide[i] = depth[i] * 1.05
	if look == "scout":
		# Shorts to just above the knee, then bare legs and tall striped socks.
		kit.tube(path.slice(0, 4), depth.slice(0, 4), wide.slice(0, 4), {"mat": pants_mat, "bind": weights, "n": 2.3, "seg": 10, "cap0": "dome", "cap1": "flat", "name": "Short", "body": true})
		var wf := 1.12
		kit.tube(path.slice(3, 7), pf([depth[3] * 0.97, depth[4], depth[5], depth[6]]), pf([wide[3] * 0.97, wide[4], wide[5], wide[6]]), {"mat": C.SKIN, "bind": weights, "n": 2.3, "seg": 10, "cap0": "flat", "cap1": "flat", "name": "Calf", "body": true})
		kit.tube(v3([Vector3(0.171, 0.26, -0.002), Vector3(0.171, 0.2, -0.012), Vector3(0.171, 0.15, -0.019)]), pf([0.066 * k * wf * 0.9, 0.064 * k, 0.056 * k]), pf([0.068 * k * wf * 0.9, 0.066 * k, 0.058 * k]),
			{"mat": C.CLOTH, "bind": weights, "n": 2.3, "seg": 10, "name": "Sock"})
	else:
		kit.tube(path, depth, wide, {"mat": pants_mat, "bind": weights, "n": 2.3, "seg": 10, "cap0": "dome", "cap1": "flat", "name": "Leg", "body": true})
	_boot(x, k, weights)


## Ankle collar plus the foot, along the rest foot direction, with a separate flat sole.
static func _boot(x: Dictionary, k: float, weights: Callable) -> void:
	var kit = x.kit
	var look := String(x.look)
	var tall := 0.0
	var bulk := 1.0
	match look:
		"operator", "ghost":
			tall = 0.06
		"vanguard":
			tall = 0.04
			bulk = 1.22
		"neon":
			tall = 0.075
			bulk = 0.95
		"sentinel":
			tall = 0.05
		"scout":
			tall = -0.04
			bulk = 1.06
	var collar_top := 0.215 + tall
	# The collar is always wider than the trouser leg that goes into it.
	var leg_wide := 0.066 * k * 1.05 * 1.1
	var foot := bone(x, "foot." + String(x.side))
	# A longer blend at the ankle than the shin has, and a rigid foot: the shoe folds instead of crumpling.
	var ankle := KIT.w_chain([bone(x, "lowerleg." + String(x.side)), foot], [rest(x, "foot." + String(x.side))], rest(x, "lowerleg." + String(x.side)), 0.07)
	var boot_mat: int = C.RUBBER if look != "operator" and look != "ghost" else C.PANTS
	# Ankle shaft straight down into the shoe.
	var shaft := v3([Vector3(0.171, collar_top, -0.004), Vector3(0.171, 0.15, -0.016), Vector3(0.171, 0.07, -0.004)])
	var shaft_wide := pf([maxf(0.064 * bulk, leg_wide), maxf(0.064 * bulk, leg_wide * 0.97), 0.062 * bulk])
	var shaft_deep := pf([maxf(0.07 * bulk * (1.0 if look != "scout" else 0.92), leg_wide), maxf(0.068 * bulk, leg_wide * 0.97), 0.064 * bulk])
	kit.tube(shaft, shaft_wide, shaft_deep, {"mat": boot_mat, "bind": ankle, "n": 2.6, "seg": 10, "fwd": Vector3.RIGHT, "cap0": "flat", "cap1": "dome", "name": "Boot"})
	# The shoe itself lies along the ground, heel to toe, and sits down into the sole.
	var length := 0.9 + 0.1 * bulk
	var shoe := v3([Vector3(0.171, 0.062, -0.056 * length), Vector3(0.171, 0.064, -0.02), Vector3(0.171, 0.058, 0.055), Vector3(0.171, 0.047, 0.115 * length), Vector3(0.171, 0.041, 0.148 * length)])
	var shoe_wide := pf([0.048 * bulk, 0.064 * bulk, 0.062 * bulk, 0.06 * bulk, 0.045 * bulk])
	var shoe_high := pf([0.044 * bulk, 0.05 * bulk, 0.046 * bulk, 0.033 * bulk, 0.026 * bulk])
	kit.tube(shoe, shoe_wide, shoe_high, {"mat": boot_mat, "bind": KIT.w_bone(foot), "n": 2.8, "seg": 10, "fwd": Vector3.RIGHT, "cap0": "dome", "cap1": "dome", "name": "Shoe"})
	# Sole: the same outline as the shoe, a little wider, flat underneath.
	var sole := v3([Vector3(0.171, 0.015, -0.064 * length), Vector3(0.171, 0.015, -0.025), Vector3(0.171, 0.015, 0.055), Vector3(0.171, 0.015, 0.125 * length), Vector3(0.171, 0.015, 0.162 * length)])
	var sole_wide := pf([0.044 * bulk, 0.066 * bulk, 0.064 * bulk, 0.062 * bulk, 0.042 * bulk])
	var sole_high := pf([0.015, 0.015, 0.015, 0.015, 0.015])
	kit.tube(sole, sole_wide, sole_high, {"mat": C.DARK, "bind": KIT.w_bone(foot), "n": 3.5, "seg": 10, "fwd": Vector3.RIGHT, "name": "Sole"})
	if look == "operator" or look == "ghost" or look == "sentinel" or look == "vanguard":
		# Laced tongue / strap on the instep.
		kit.box(Vector3(0.171, 0.118, 0.052), Vector3(0.07 * bulk, 0.03, 0.09), Basis.from_euler(Vector3(-0.5, 0, 0)), {"mat": C.WEBBING, "bind": KIT.w_bone(foot), "n": 4.0, "name": "Instep"})


# -- helpers for gear -----------------------------------------------------------------------------------

static func _single(x: Dictionary, name: String) -> int:
	return bone(x, name)


static func _pad(kit: RefCounted, centre: Vector3, radii: Vector3, bind: Variant, mat: int, pad_name: String, axis: Vector3 = Vector3.UP) -> void:
	kit.ellipsoid(centre, radii, {"mat": mat, "bind": bind, "axis": axis, "seg": 10, "rings": 5, "name": pad_name})


# -- head gear, per look (head frame) ---------------------------------------------------------------------

static func _gear_head_operator(x: Dictionary) -> void:
	var kit = x.kit
	var head := bone(x, "head")
	# Helmet shell: a dome over the skull, wider than the head at every height, with a flared back.
	var shell := _rows([[0.082, 0.112, 0.121, 0.004], [0.125, 0.116, 0.124, 0.004], [0.17, 0.11, 0.118, 0.004], [0.205, 0.086, 0.092, 0.004], [0.232, 0.036, 0.04, 0.004]])
	kit.tube(shell[0], shell[1], shell[2], {"mat": C.SHELL, "bind": head, "n": 2.3, "seg": 14, "cap0": "flat", "cap1": "dome", "name": "Helmet"})
	kit.box(Vector3(0, 0.082, -0.095), Vector3(0.2, 0.03, 0.075), Basis.from_euler(Vector3(0.35, 0, 0)), {"mat": C.SHELL, "bind": head, "name": "HelmetFlare"})
	kit.box(Vector3(0, 0.243, 0.0), Vector3(0.028, 0.014, 0.15), Basis.IDENTITY, {"mat": C.WEBBING, "bind": head, "name": "HelmetRail"})
	kit.box(Vector3(0, 0.2, 0.118), Vector3(0.06, 0.045, 0.03), Basis.IDENTITY, {"mat": C.METAL, "bind": head, "name": "NvMount"})
	# Goggles: dark frame, lens, and an elastic strap round the head.
	kit.box(Vector3(0, 0.128, 0.104), Vector3(0.188, 0.066, 0.034), Basis.IDENTITY, {"mat": C.DARK, "bind": head, "n": 4.0, "name": "GoggleFrame"})
	kit.box(Vector3(0, 0.128, 0.12), Vector3(0.165, 0.048, 0.016), Basis.IDENTITY, {"mat": C.LENS, "bind": head, "n": 4.0, "bevel": 0.5, "name": "GoggleLens"})
	kit.tube(v3([Vector3(0, 0.118, 0.01), Vector3(0, 0.14, 0.01)]), pf([0.107, 0.107]), pf([0.1, 0.1]), {"mat": C.WEBBING, "bind": head, "n": 2.2, "seg": 14, "cap0": "none", "cap1": "none", "name": "GoggleStrap"})
	# Headset: ear cups, band, boom microphone.
	for s in [-1.0, 1.0]:
		kit.tube(v3([Vector3(s * 0.101, 0.115, 0.0), Vector3(s * 0.138, 0.115, 0.0)]), pf([0.038, 0.034]), pf([0.038, 0.034]), {"mat": C.DARK, "bind": head, "seg": 10, "fwd": Vector3(0, 0, 1), "name": "EarCup"})
	kit.tube(v3([Vector3(0.136, 0.108, 0.01), Vector3(0.135, 0.085, 0.07), Vector3(0.1, 0.066, 0.112), Vector3(0.062, 0.062, 0.122)]), pf([0.005, 0.005, 0.005, 0.005]), pf([0.005, 0.005, 0.005, 0.005]), {"mat": C.DARK, "bind": head, "seg": 6, "cap0": "flat", "cap1": "flat", "name": "Boom"})
	kit.ellipsoid(Vector3(0.058, 0.062, 0.123), Vector3(0.012, 0.011, 0.011), {"mat": C.DARK, "bind": head, "seg": 8, "rings": 4, "name": "MicTip"})
	# Chin strap.
	for s in [-1.0, 1.0]:
		kit.ribbon(v3([Vector3(s * 0.1, 0.095, 0.02), Vector3(s * 0.088, 0.05, 0.06), Vector3(s * 0.05, 0.022, 0.085)]), 0.014, 0.008, Vector3(s, 0, 0), {"mat": C.WEBBING, "bind": head, "name": "ChinStrap"})


static func _gear_head_scout(x: Dictionary) -> void:
	var kit = x.kit
	var head := bone(x, "head")
	# Hair under the cap: a mop at the back and sides plus a ponytail.
	kit.ellipsoid(Vector3(0, 0.125, -0.035), Vector3(0.104, 0.1, 0.094), {"mat": C.HAIR, "bind": head, "seg": 12, "rings": 6, "name": "Hair"})
	kit.tube(v3([Vector3(0, 0.15, -0.09), Vector3(0, 0.125, -0.15), Vector3(0.0, 0.07, -0.19), Vector3(0.0, 0.01, -0.2)]), pf([0.03, 0.034, 0.026, 0.012]), pf([0.03, 0.034, 0.026, 0.012]), {"mat": C.HAIR, "bind": head, "seg": 8, "cap0": "dome", "cap1": "dome", "name": "Ponytail"})
	kit.ellipsoid(Vector3(0, 0.12, -0.11), Vector3(0.02, 0.024, 0.02), {"mat": C.TRIM, "bind": head, "seg": 8, "rings": 4, "name": "HairTie"})
	# Cap: crown, band, bill.
	var crown := _rows([[0.138, 0.108, 0.115, 0.004], [0.175, 0.104, 0.111, 0.004], [0.208, 0.082, 0.089, 0.004], [0.234, 0.034, 0.038, 0.004]])
	kit.tube(crown[0], crown[1], crown[2], {"mat": C.SHELL, "bind": head, "n": 2.3, "seg": 14, "cap0": "flat", "cap1": "dome", "name": "Cap"})
	kit.tube(v3([Vector3(0, 0.14, 0.004), Vector3(0, 0.158, 0.004)]), pf([0.115, 0.115]), pf([0.109, 0.109]), {"mat": C.TRIM, "bind": head, "n": 2.3, "seg": 14, "cap0": "none", "cap1": "none", "name": "CapBand"})
	# High enough to clear the eyes and the brows under it.
	kit.box(Vector3(0, 0.204, 0.118), Vector3(0.15, 0.012, 0.085), Basis.from_euler(Vector3(-0.2, 0, 0)), {"mat": C.SHELL, "bind": head, "n": 4.0, "bevel": 0.5, "name": "CapBill"})
	# Wrap-around shades with temple arms.
	kit.ribbon(v3([Vector3(-0.098, 0.128, 0.052), Vector3(-0.07, 0.128, 0.104), Vector3(0, 0.128, 0.118), Vector3(0.07, 0.128, 0.104), Vector3(0.098, 0.128, 0.052)]), 0.05, 0.02, Vector3(0, 0, 1), {"mat": C.LENS, "bind": head, "n": 3.0, "name": "Shades"})
	for s in [-1.0, 1.0]:
		kit.ribbon(v3([Vector3(s * 0.099, 0.132, 0.045), Vector3(s * 0.108, 0.125, -0.02), Vector3(s * 0.104, 0.108, -0.06)]), 0.012, 0.008, Vector3(s, 0, 0), {"mat": C.DARK, "bind": head, "name": "Temple"})
	# Over-ear headphones.
	for s in [-1.0, 1.0]:
		kit.ellipsoid(Vector3(s * 0.115, 0.1, -0.005), Vector3(0.022, 0.044, 0.04), {"mat": C.TRIM, "bind": head, "axis": Vector3.UP, "seg": 10, "rings": 5, "name": "Earmuff"})


static func _gear_head_neon(x: Dictionary) -> void:
	var kit = x.kit
	var head := bone(x, "head")
	# Sleek full-height helmet over the upper face: smooth, glossy, with a wrap-around glowing visor.
	var shell := _rows([[0.098, 0.108, 0.116, 0.006], [0.125, 0.115, 0.124, 0.006], [0.17, 0.109, 0.118, 0.006], [0.208, 0.085, 0.092, 0.005], [0.236, 0.036, 0.04, 0.004]])
	kit.tube(shell[0], shell[1], shell[2], {"mat": C.SHELL, "bind": head, "n": 2.2, "seg": 14, "cap0": "flat", "cap1": "dome", "name": "Helmet"})
	# Back of the head and neck guard.
	kit.ellipsoid(Vector3(0, 0.1, -0.075), Vector3(0.09, 0.07, 0.05), {"mat": C.SHELL, "bind": head, "seg": 10, "rings": 5, "name": "HelmetBack"})
	kit.ribbon(v3([Vector3(-0.1, 0.13, 0.05), Vector3(-0.07, 0.13, 0.104), Vector3(0, 0.13, 0.12), Vector3(0.07, 0.13, 0.104), Vector3(0.1, 0.13, 0.05)]), 0.056, 0.018, Vector3(0, 0, 1), {"mat": GLOW, "bind": head, "n": 3.0, "name": "Visor"})
	kit.ribbon(v3([Vector3(-0.104, 0.172, 0.05), Vector3(-0.07, 0.172, 0.108), Vector3(0, 0.172, 0.123), Vector3(0.07, 0.172, 0.108), Vector3(0.104, 0.172, 0.05)]), 0.012, 0.01, Vector3(0, 0, 1), {"mat": C.TRIM, "bind": head, "n": 3.0, "name": "VisorBrow"})
	# Crest fin, side modules and an antenna.
	kit.ribbon(v3([Vector3(0, 0.215, -0.085), Vector3(0, 0.272, -0.03), Vector3(0, 0.255, 0.05), Vector3(0, 0.222, 0.092)]), 0.014, 0.034, Vector3(1, 0, 0), {"mat": C.ARMOR, "bind": head, "n": 3.0, "name": "Fin", "cap0": "dome", "cap1": "dome"})
	for s in [-1.0, 1.0]:
		kit.tube(v3([Vector3(s * 0.106, 0.128, -0.004), Vector3(s * 0.138, 0.128, -0.004)]), pf([0.04, 0.036]), pf([0.04, 0.036]), {"mat": C.ARMOR, "bind": head, "seg": 12, "name": "EarModule"})
		kit.tube(v3([Vector3(s * 0.137, 0.128, -0.004), Vector3(s * 0.142, 0.128, -0.004)]), pf([0.026, 0.026]), pf([0.026, 0.026]), {"mat": GLOW, "bind": head, "seg": 12, "name": "EarGlow"})
	kit.cone(Vector3(-0.118, 0.19, -0.03), Vector3(-0.15, 0.3, -0.075), 0.006, 0.002, {"mat": C.METAL, "bind": head, "seg": 6, "name": "Antenna"})


static func _gear_head_ghost(x: Dictionary) -> void:
	var kit = x.kit
	var head := bone(x, "head")
	# Deep cowl that peaks backwards, a balaclava over the lower face, night-vision goggles.
	var hood := _rows([[0.03, 0.108, 0.114, -0.004], [0.075, 0.116, 0.124, -0.004], [0.13, 0.118, 0.128, -0.006], [0.18, 0.108, 0.122, -0.012], [0.225, 0.08, 0.1, -0.03], [0.262, 0.04, 0.058, -0.06], [0.285, 0.014, 0.022, -0.09]])
	kit.tube(hood[0], hood[1], hood[2], {"mat": C.SHELL, "bind": head, "n": 2.3, "seg": 14, "cap0": "flat", "cap1": "dome", "name": "Hood"})
	kit.ellipsoid(Vector3(0, 0.062, 0.062), Vector3(0.088, 0.058, 0.058), {"mat": C.DARK, "bind": head, "seg": 12, "rings": 6, "name": "Balaclava"})
	kit.ribbon(v3([Vector3(-0.1, 0.133, 0.05), Vector3(-0.07, 0.133, 0.104), Vector3(0, 0.133, 0.116), Vector3(0.07, 0.133, 0.104), Vector3(0.1, 0.133, 0.05)]), 0.03, 0.016, Vector3(0, 0, 1), {"mat": C.DARK, "bind": head, "n": 3.0, "name": "GoggleStrap"})
	# Night-vision binoculars flipped up onto the forehead, lenses glowing.
	kit.box(Vector3(0, 0.205, 0.108), Vector3(0.15, 0.05, 0.05), Basis.IDENTITY, {"mat": C.METAL, "bind": head, "n": 4.0, "name": "NvHousing"})
	for s in [-1.0, 1.0]:
		kit.tube(v3([Vector3(s * 0.042, 0.208, 0.128), Vector3(s * 0.042, 0.226, 0.17)]), pf([0.036, 0.032]), pf([0.036, 0.032]), {"mat": C.DARK, "bind": head, "seg": 12, "fwd": Vector3.RIGHT, "name": "NvTube"})
		kit.tube(v3([Vector3(s * 0.042, 0.2255, 0.169), Vector3(s * 0.042, 0.2285, 0.178)]), pf([0.026, 0.026]), pf([0.026, 0.026]), {"mat": GLOW, "bind": head, "seg": 12, "fwd": Vector3.RIGHT, "name": "NvLens"})
	kit.ribbon(v3([Vector3(-0.11, 0.1, 0.0), Vector3(0, 0.1, -0.12), Vector3(0.11, 0.1, 0.0)]), 0.02, 0.01, Vector3(0, 1, 0), {"mat": C.WEBBING, "bind": head, "name": "NvStrap"})


static func _gear_head_vanguard(x: Dictionary) -> void:
	var kit = x.kit
	var head := bone(x, "head")
	# Big domed iron helmet with cheek guards, a T-slot visor and a team-coloured crest.
	var shell := _rows([[0.022, 0.118, 0.126, 0.0], [0.07, 0.132, 0.14, 0.0], [0.13, 0.142, 0.15, 0.0], [0.19, 0.124, 0.132, 0.0], [0.236, 0.082, 0.088, 0.0], [0.262, 0.036, 0.04, 0.0]])
	kit.tube(shell[0], shell[1], shell[2], {"mat": C.SHELL, "bind": head, "n": 2.6, "seg": 14, "cap0": "flat", "cap1": "dome", "name": "Helmet", "flat": false})
	kit.box(Vector3(0, 0.138, 0.142), Vector3(0.2, 0.042, 0.03), Basis.IDENTITY, {"mat": GLOW, "bind": head, "n": 4.0, "name": "VisorBar"})
	kit.box(Vector3(0, 0.138, 0.136), Vector3(0.228, 0.07, 0.03), Basis.IDENTITY, {"mat": C.DARK, "bind": head, "n": 4.0, "name": "VisorFrame"})
	for s in [-1.0, 1.0]:
		kit.box(Vector3(s * 0.138, 0.1, 0.03), Vector3(0.036, 0.1, 0.12), Basis.from_euler(Vector3(0, 0, s * 0.12)), {"mat": C.ARMOR, "bind": head, "n": 4.0, "name": "CheekGuard"})
	kit.ribbon(v3([Vector3(0, 0.23, -0.12), Vector3(0, 0.3, -0.04), Vector3(0, 0.305, 0.05), Vector3(0, 0.25, 0.115)]), 0.016, 0.05, Vector3(1, 0, 0), {"mat": TEAM, "bind": head, "n": 3.0, "name": "Crest", "cap0": "dome", "cap1": "dome"})
	for k in 3:
		kit.box(Vector3(0, 0.044 + k * 0.012, 0.14), Vector3(0.1, 0.006, 0.02), Basis.IDENTITY, {"mat": C.DARK, "bind": head, "name": "ChinVent"})


static func _gear_head_sentinel(x: Dictionary) -> void:
	var kit = x.kit
	var head := bone(x, "head")
	# Hood with a soft peak, a white spider mask with two big slanted eye lenses.
	# The hood wraps the sides, back and top; its front sinks into the head, so the face stays open.
	var hood := _rows([[0.03, 0.108, 0.1, -0.05], [0.08, 0.12, 0.106, -0.05], [0.135, 0.124, 0.11, -0.045], [0.185, 0.114, 0.112, -0.04], [0.228, 0.082, 0.1, -0.04], [0.26, 0.038, 0.052, -0.055], [0.278, 0.012, 0.02, -0.07]])
	kit.tube(hood[0], hood[1], hood[2], {"mat": C.SHELL, "bind": head, "n": 2.3, "seg": 14, "cap0": "flat", "cap1": "dome", "name": "Hood"})
	kit.ellipsoid(Vector3(0, 0.1, 0.045), Vector3(0.094, 0.1, 0.07), {"mat": C.TRIM, "bind": head, "seg": 14, "rings": 7, "name": "Mask"})
	for s in [-1.0, 1.0]:
		var eye_axis := Basis.from_euler(Vector3(0, 0, s * -0.45))
		kit.ellipsoid(Vector3(s * 0.05, 0.132, 0.1), Vector3(0.05, 0.046, 0.022), {"mat": C.DARK, "bind": head, "axis": Vector3.UP, "seg": 10, "rings": 5, "name": "EyeRim"})
		kit.ellipsoid(Vector3(s * 0.05, 0.132, 0.108), Vector3(0.042, 0.038, 0.02), {"mat": C.LENS, "bind": head, "axis": Vector3.UP, "seg": 10, "rings": 5, "name": "EyeLens"})
	kit.ribbon(v3([Vector3(0, 0.062, 0.1), Vector3(0, 0.1, 0.108)]), 0.01, 0.01, Vector3(1, 0, 0), {"mat": C.DARK, "bind": head, "name": "MaskSeam"})


# -- body gear, per look (model space; the *_side functions run once per side, mirrored for the right) ------------

static func _vest(x: Dictionary, mat: int, grow: float, y0: float, y1: float, part_name: String) -> void:
	var kit = x.kit
	var rows: Array = []
	for row: Array in x.spec.torso:
		if float(row[0]) >= y0 and float(row[0]) <= y1:
			rows.append(row)
	var data := _rows(rows)
	var ra: PackedFloat32Array = data[1]
	var rb: PackedFloat32Array = data[2]
	for i in ra.size():
		ra[i] += grow * 1.5
		rb[i] += grow
	kit.tube(data[0], ra, rb, {"mat": mat, "bind": _torso_weights(x), "n": x.spec.n, "seg": 14, "cap0": "flat", "cap1": "flat", "name": part_name})


## Half width and half depth of the torso at height `y`, interpolated from the look's rows.
static func _torso_extent(x: Dictionary, y: float) -> Vector2:
	var rows: Array = x.spec.torso
	for i in range(1, rows.size()):
		var a: Array = rows[i - 1]
		var b: Array = rows[i]
		if y <= float(b[0]):
			var t := clampf((y - float(a[0])) / maxf(float(b[0]) - float(a[0]), 0.0001), 0.0, 1.0)
			return Vector2(lerpf(float(a[1]), float(b[1]), t), lerpf(float(a[2]), float(b[2]), t))
	var last: Array = rows[rows.size() - 1]
	return Vector2(float(last[1]), float(last[2]))


## The team stripe: a band lying on the chest, following its curve `lift` metres proud of the torso surface.
static func _chest_band(x: Dictionary, y: float, lift: float, height: float) -> void:
	var half := _torso_extent(x, y)
	var exponent := float(x.spec.n)
	var path: Array = []
	for step: float in [-0.74, -0.45, 0.0, 0.45, 0.74]:
		var depth := half.y * pow(1.0 - pow(absf(step), exponent), 1.0 / exponent)
		path.append(Vector3(step * half.x, y, depth + lift))
	x.kit.ribbon(v3(path), height, 0.012, Vector3(0, 0, 1), {"mat": TEAM, "bind": bone(x, "chest"), "n": 3.0, "name": "TeamStripe"})


static func _belt(x: Dictionary, mat: int = C.WEBBING) -> void:
	var kit = x.kit
	# The belt follows the waist of the look it is on, so a broad build gets a broad belt.
	var waist := _torso_extent(x, 0.565)
	var depth := waist.y + 0.018
	var wide := waist.x + 0.016
	kit.tube(v3([Vector3(0, 0.545, 0), Vector3(0, 0.585, 0)]), pf([depth, depth]), pf([wide, wide]), {"mat": mat, "bind": bone(x, "hips"), "n": x.spec.n, "seg": 14, "cap0": "none", "cap1": "none", "name": "Belt"})
	kit.box(Vector3(0, 0.565, depth - 0.004), Vector3(0.05, 0.036, 0.016), Basis.IDENTITY, {"mat": C.METAL, "bind": bone(x, "hips"), "name": "Buckle"})


static func _gear_operator(x: Dictionary) -> void:
	var kit = x.kit
	var chest := bone(x, "chest")
	var hips := bone(x, "hips")
	# Plate carrier with MOLLE webbing, shoulder straps, front plate, mag pouches, team stripe.
	_vest(x, C.ARMOR, 0.012, 0.74, 1.12, "Carrier")
	kit.box(Vector3(0, 0.93, 0.158), Vector3(0.27, 0.2, 0.04), Basis.IDENTITY, {"mat": C.ARMOR, "bind": chest, "n": 4.5, "name": "PlateFront"})
	for px in [-0.085, 0.0, 0.085]:
		kit.box(Vector3(px, 0.76, 0.17), Vector3(0.07, 0.085, 0.045), Basis.IDENTITY, {"mat": C.CANVAS, "bind": chest, "n": 4.0, "name": "MagPouch"})
	_chest_band(x, 1.06, 0.018, 0.032)
	for s in [-1.0, 1.0]:
		kit.ribbon(v3([Vector3(s * 0.09, 1.0, 0.145), Vector3(s * 0.1, 1.15, 0.05), Vector3(s * 0.1, 1.15, -0.06), Vector3(s * 0.09, 1.0, -0.14)]), 0.05, 0.016, Vector3(0, 1, 0), {"mat": C.WEBBING, "bind": chest, "name": "ShoulderStrap"})
	# Backpack with a bedroll, and a small team flag.
	kit.box(Vector3(0, 1.0, -0.2), Vector3(0.27, 0.32, 0.16), Basis.IDENTITY, {"mat": C.CANVAS, "bind": chest, "n": 4.0, "bevel": 0.4, "name": "Backpack"})
	kit.box(Vector3(0, 0.96, -0.285), Vector3(0.2, 0.17, 0.03), Basis.IDENTITY, {"mat": C.CANVAS, "bind": chest, "n": 4.0, "name": "PackPocket"})
	kit.tube(v3([Vector3(-0.15, 1.2, -0.2), Vector3(0.15, 1.2, -0.2)]), pf([0.05, 0.05]), pf([0.05, 0.05]), {"mat": C.TRIM, "bind": chest, "seg": 10, "name": "Bedroll"})
	kit.box(Vector3(0, 1.1, -0.296), Vector3(0.1, 0.07, 0.016), Basis.IDENTITY, {"mat": TEAM, "bind": chest, "name": "PackFlag"})
	# Radio on the chest.
	kit.box(Vector3(0.115, 1.0, 0.182), Vector3(0.07, 0.11, 0.04), Basis.IDENTITY, {"mat": C.DARK, "bind": chest, "n": 4.0, "name": "Radio"})
	kit.cone(Vector3(0.125, 1.05, 0.182), Vector3(0.13, 1.18, 0.17), 0.008, 0.004, {"mat": C.DARK, "bind": chest, "seg": 6, "name": "Antenna"})
	_belt(x)
	# Strapped to the outside of the right thigh, so it follows the upper leg.
	kit.box(Vector3(-0.282, 0.43, 0.0), Vector3(0.05, 0.14, 0.095), Basis.IDENTITY, {"mat": C.DARK, "bind": KIT.w_bone(bone(x, "upperleg.r")), "n": 4.0, "name": "Holster"})


static func _gear_side_operator(x: Dictionary) -> void:
	var kit = x.kit
	var up := sided(x, "upperarm")
	var low := sided(x, "lowerarm")
	var leg_up := sided(x, "upperleg")
	var leg_low := sided(x, "lowerleg")
	# Team arm band, elbow and knee pads, thigh cargo pocket, glove knuckle guard.
	kit.tube(v3([Vector3(0.325, 1.107, -0.005), Vector3(0.375, 1.107, -0.008)]), pf([0.076, 0.076]), pf([0.078, 0.078]), {"mat": TEAM, "bind": up, "seg": 12, "cap0": "none", "cap1": "none", "name": "ArmBand"})
	_pad(kit, Vector3(0.456, 1.107, -0.06), Vector3(0.05, 0.036, 0.046), low, C.ARMOR, "ElbowPad", Vector3(0, 0, -1))
	_pad(kit, Vector3(0.171, 0.292, 0.085), Vector3(0.062, 0.05, 0.036), leg_low, C.ARMOR, "KneePad", Vector3(0, 0, 1))
	kit.box(Vector3(0.262, 0.42, 0.012), Vector3(0.05, 0.12, 0.1), Basis.IDENTITY, {"mat": C.PANTS, "bind": leg_up, "n": 4.0, "name": "CargoPocket"})
	kit.box(Vector3(0.83, 1.135, 0.0), Vector3(0.09, 0.022, 0.07), Basis.IDENTITY, {"mat": C.ARMOR, "bind": sided(x, "hand"), "n": 4.0, "name": "KnuckleGuard"})
	kit.tube(v3([Vector3(0.171, 0.255, -0.0), Vector3(0.171, 0.22, -0.01)]), pf([0.077, 0.077]), pf([0.08, 0.08]), {"mat": C.WEBBING, "bind": leg_low, "seg": 12, "cap0": "none", "cap1": "none", "name": "BootCuff"})


static func _gear_scout(x: Dictionary) -> void:
	var kit = x.kit
	var chest := bone(x, "chest")
	var hips := bone(x, "hips")
	# Scarf with a flowing tail, a messenger bag on a diagonal strap, a number patch on the back.
	kit.tube(v3([Vector3(0, 1.145, 0.0), Vector3(0, 1.195, 0.0)]), pf([0.092, 0.092]), pf([0.098, 0.098]), {"mat": C.TRIM, "bind": KIT.w_bone(chest), "n": 2.2, "seg": 14, "cap0": "none", "cap1": "none", "name": "Scarf"})
	kit.ribbon(v3([Vector3(0.05, 1.16, 0.085), Vector3(0.09, 1.05, 0.138), Vector3(0.1, 0.93, 0.15), Vector3(0.09, 0.84, 0.145)]), 0.07, 0.016, Vector3(0, 0, 1), {"mat": C.TRIM, "bind": chest, "n": 3.0, "name": "ScarfTail", "cap0": "flat", "cap1": "flat"})
	kit.ribbon(v3([Vector3(-0.17, 1.1, 0.0), Vector3(-0.1, 0.98, 0.138), Vector3(0.05, 0.82, 0.15), Vector3(0.19, 0.58, 0.0), Vector3(0.1, 0.62, -0.14), Vector3(-0.04, 0.8, -0.14), Vector3(-0.17, 1.1, -0.0)]), 0.04, 0.014, Vector3(0, 0, 1), {"mat": C.WEBBING, "bind": chest, "n": 3.0, "name": "BagStrap", "cap0": "none", "cap1": "none"})
	kit.box(Vector3(0.235, 0.56, -0.02), Vector3(0.07, 0.17, 0.22), Basis.IDENTITY, {"mat": C.CANVAS, "bind": hips, "n": 4.0, "bevel": 0.5, "name": "Messenger"})
	kit.box(Vector3(0.235, 0.62, -0.02), Vector3(0.076, 0.07, 0.23), Basis.IDENTITY, {"mat": C.TRIM, "bind": hips, "n": 4.0, "name": "MessengerFlap"})
	kit.box(Vector3(0, 0.95, -0.142), Vector3(0.12, 0.09, 0.012), Basis.IDENTITY, {"mat": TEAM, "bind": chest, "n": 4.0, "name": "NumberPatch"})
	kit.tube(v3([Vector3(0, 0.55, 0), Vector3(0, 0.59, 0)]), pf([0.122, 0.122]), pf([0.186, 0.186]), {"mat": C.TRIM, "bind": hips, "n": 2.6, "seg": 14, "cap0": "none", "cap1": "none", "name": "Waistband"})


static func _gear_side_scout(x: Dictionary) -> void:
	var kit = x.kit
	var low := sided(x, "lowerarm")
	var leg_low := sided(x, "lowerleg")
	var up := sided(x, "upperarm")
	# Sweat bands, stripe sock cuff, sneaker details.
	kit.tube(v3([Vector3(0.66, 1.107, 0.0), Vector3(0.695, 1.107, 0.0)]), pf([0.05, 0.05]), pf([0.05, 0.05]), {"mat": C.TRIM, "bind": low, "seg": 12, "cap0": "none", "cap1": "none", "name": "Wristband"})
	kit.tube(v3([Vector3(0.171, 0.236, -0.006), Vector3(0.171, 0.262, -0.002)]), pf([0.064, 0.064]), pf([0.066, 0.066]), {"mat": C.TRIM, "bind": leg_low, "seg": 12, "cap0": "none", "cap1": "none", "name": "SockStripe"})
	kit.tube(v3([Vector3(0.325, 1.107, -0.004), Vector3(0.36, 1.107, -0.008)]), pf([0.06, 0.06]), pf([0.062, 0.062]), {"mat": TEAM, "bind": up, "seg": 12, "cap0": "none", "cap1": "none", "name": "ArmBand"})
	kit.box(Vector3(0.171, 0.105, 0.07), Vector3(0.1, 0.016, 0.1), Basis.from_euler(Vector3(-0.5, 0, 0)), {"mat": C.TRIM, "bind": sided(x, "foot"), "n": 4.0, "name": "SneakerStripe"})


static func _gear_neon(x: Dictionary) -> void:
	var kit = x.kit
	var chest := bone(x, "chest")
	var hips := bone(x, "hips")
	# Sculpted chest plate with a glowing core, a spine battery with light bars, glowing belt line.
	_vest(x, C.ARMOR, 0.008, 0.82, 1.1, "Cuirass")
	kit.box(Vector3(0, 0.96, 0.15), Vector3(0.28, 0.2, 0.034), Basis.IDENTITY, {"mat": C.ARMOR, "bind": chest, "n": 3.5, "name": "ChestPlate"})
	kit.tube(v3([Vector3(0, 0.97, 0.166), Vector3(0, 0.97, 0.18)]), pf([0.048, 0.048]), pf([0.048, 0.048]), {"mat": GLOW, "bind": chest, "seg": 14, "fwd": Vector3.UP, "name": "Core"})
	kit.box(Vector3(0, 1.0, -0.19), Vector3(0.22, 0.3, 0.1), Basis.IDENTITY, {"mat": C.ARMOR, "bind": chest, "n": 3.5, "bevel": 0.45, "name": "Battery"})
	for px in [-0.06, 0.06]:
		kit.box(Vector3(px, 1.0, -0.245), Vector3(0.016, 0.24, 0.014), Basis.IDENTITY, {"mat": GLOW, "bind": chest, "name": "SpineLight"})
	_chest_band(x, 1.095, 0.014, 0.018)
	_belt(x, C.ARMOR)
	kit.box(Vector3(0, 0.565, 0.146), Vector3(0.1, 0.016, 0.012), Basis.IDENTITY, {"mat": GLOW, "bind": hips, "name": "BeltGlow"})


static func _gear_side_neon(x: Dictionary) -> void:
	var kit = x.kit
	var up := sided(x, "upperarm")
	var low := sided(x, "lowerarm")
	var leg_up := sided(x, "upperleg")
	var leg_low := sided(x, "lowerleg")
	# One big layered shoulder pad on each side, forearm gauntlets, glowing limb rings, knee and shin plates.
	_pad(kit, Vector3(0.262, 1.14, 0.0), Vector3(0.085, 0.055, 0.08), up, C.ARMOR, "ShoulderPad")
	kit.box(Vector3(0.262, 1.185, 0.0), Vector3(0.14, 0.03, 0.15), Basis.from_euler(Vector3(0, 0, -0.2)), {"mat": C.ARMOR, "bind": up, "n": 3.5, "name": "ShoulderCap"})
	kit.tube(v3([Vector3(0.52, 1.107, -0.006), Vector3(0.68, 1.107, 0.0)]), pf([0.066, 0.054]), pf([0.068, 0.056]), {"mat": C.ARMOR, "bind": low, "n": 3.2, "seg": 10, "name": "Gauntlet"})
	kit.tube(v3([Vector3(0.45, 1.107, -0.014), Vector3(0.475, 1.107, -0.012)]), pf([0.06, 0.06]), pf([0.062, 0.062]), {"mat": GLOW, "bind": low, "seg": 12, "cap0": "none", "cap1": "none", "name": "ForearmGlow"})
	kit.tube(v3([Vector3(0.171, 0.4, 0.004), Vector3(0.171, 0.424, 0.004)]), pf([0.094, 0.094]), pf([0.098, 0.098]), {"mat": GLOW, "bind": leg_up, "seg": 12, "cap0": "none", "cap1": "none", "name": "ThighGlow"})
	_pad(kit, Vector3(0.171, 0.292, 0.078), Vector3(0.058, 0.05, 0.034), leg_low, C.ARMOR, "KneePlate", Vector3(0, 0, 1))
	kit.box(Vector3(0.171, 0.225, 0.062), Vector3(0.088, 0.14, 0.03), Basis.from_euler(Vector3(-0.08, 0, 0)), {"mat": C.ARMOR, "bind": leg_low, "n": 3.5, "name": "ShinPlate"})
	kit.box(Vector3(0.171, 0.012, 0.052), Vector3(0.12, 0.012, 0.25), Basis.IDENTITY, {"mat": GLOW, "bind": sided(x, "foot"), "n": 3.0, "name": "SoleGlow"})


static func _gear_ghost(x: Dictionary) -> void:
	var kit = x.kit
	var chest := bone(x, "chest")
	var hips := bone(x, "hips")
	# Crossed chest straps with buckles, a rolled-mat pack, a utility belt with many pouches, throat mic, gaiter.
	_vest(x, C.ARMOR, 0.01, 0.74, 1.1, "Rig")
	for s in [-1.0, 1.0]:
		kit.ribbon(v3([Vector3(s * 0.13, 1.1, 0.07), Vector3(s * 0.07, 1.0, 0.148), Vector3(-s * 0.07, 0.82, 0.16), Vector3(-s * 0.13, 0.7, 0.14)]), 0.05, 0.014, Vector3(0, 0, 1), {"mat": C.WEBBING, "bind": chest, "n": 3.5, "name": "ChestStrap"})
		kit.box(Vector3(-s * 0.07, 0.83, 0.164), Vector3(0.04, 0.032, 0.022), Basis.IDENTITY, {"mat": C.METAL, "bind": chest, "name": "Buckle"})
	kit.box(Vector3(0, 1.0, -0.185), Vector3(0.22, 0.3, 0.1), Basis.IDENTITY, {"mat": C.CANVAS, "bind": chest, "n": 4.0, "name": "Pack"})
	kit.tube(v3([Vector3(-0.13, 0.82, -0.2), Vector3(0.13, 0.82, -0.2)]), pf([0.04, 0.04]), pf([0.04, 0.04]), {"mat": C.DARK, "bind": chest, "seg": 10, "name": "RolledMat"})
	kit.tube(v3([Vector3(0, 1.13, 0.0), Vector3(0, 1.2, 0.0)]), pf([0.096, 0.096]), pf([0.102, 0.102]), {"mat": C.SHELL, "bind": KIT.w_bone(chest), "seg": 14, "cap0": "none", "cap1": "none", "name": "Gaiter"})
	kit.box(Vector3(0, 1.16, 0.095), Vector3(0.036, 0.022, 0.028), Basis.IDENTITY, {"mat": GLOW, "bind": chest, "name": "ThroatMic"})
	_belt(x)
	for px in [-0.12, 0.0, 0.12]:
		kit.box(Vector3(px, 0.545, 0.14), Vector3(0.06, 0.07, 0.04), Basis.IDENTITY, {"mat": C.DARK, "bind": hips, "n": 4.0, "name": "BeltPouch"})
	_chest_band(x, 1.095, 0.014, 0.018)


static func _gear_side_ghost(x: Dictionary) -> void:
	var kit = x.kit
	var up := sided(x, "upperarm")
	var low := sided(x, "lowerarm")
	var leg_up := sided(x, "upperleg")
	var leg_low := sided(x, "lowerleg")
	# Drop-leg holster, thigh straps with a glow stripe, big knee pads, one shoulder pad, forearm wraps.
	kit.box(Vector3(0.262, 0.4, 0.02), Vector3(0.05, 0.16, 0.1), Basis.IDENTITY, {"mat": C.DARK, "bind": leg_up, "n": 4.0, "name": "DropHolster"})
	kit.tube(v3([Vector3(0.171, 0.45, 0.004), Vector3(0.171, 0.48, 0.004)]), pf([0.098, 0.098]), pf([0.104, 0.104]), {"mat": C.WEBBING, "bind": leg_up, "seg": 12, "cap0": "none", "cap1": "none", "name": "ThighStrap"})
	kit.tube(v3([Vector3(0.171, 0.38, 0.004), Vector3(0.171, 0.392, 0.004)]), pf([0.09, 0.09]), pf([0.094, 0.094]), {"mat": GLOW, "bind": leg_up, "seg": 12, "cap0": "none", "cap1": "none", "name": "ThighGlow"})
	_pad(kit, Vector3(0.171, 0.292, 0.088), Vector3(0.066, 0.056, 0.04), leg_low, C.ARMOR, "KneePad", Vector3(0, 0, 1))
	_pad(kit, Vector3(0.456, 1.107, -0.06), Vector3(0.048, 0.034, 0.044), low, C.ARMOR, "ElbowPad", Vector3(0, 0, -1))
	kit.tube(v3([Vector3(0.52, 1.107, -0.004), Vector3(0.6, 1.107, 0.0)]), pf([0.056, 0.05]), pf([0.058, 0.052]), {"mat": C.WEBBING, "bind": low, "seg": 10, "name": "ForearmWrap"})
	if x.side == "l":
		_pad(kit, Vector3(0.262, 1.14, 0.0), Vector3(0.08, 0.05, 0.075), up, C.ARMOR, "ShoulderPad")
	kit.tube(v3([Vector3(0.325, 1.107, -0.005), Vector3(0.375, 1.107, -0.008)]), pf([0.068, 0.068]), pf([0.07, 0.07]), {"mat": TEAM, "bind": up, "seg": 12, "cap0": "none", "cap1": "none", "name": "ArmBand"})


static func _gear_vanguard(x: Dictionary) -> void:
	var kit = x.kit
	var chest := bone(x, "chest")
	var hips := bone(x, "hips")
	# Heavy plate: breastplate with rivets and a team stripe, gorget, power cell on the back, belt tassets.
	_vest(x, C.ARMOR, 0.016, 0.76, 1.13, "Cuirass")
	kit.box(Vector3(0, 0.95, 0.176), Vector3(0.36, 0.26, 0.06), Basis.IDENTITY, {"mat": C.ARMOR, "bind": chest, "n": 3.2, "bevel": 0.3, "name": "Breastplate"})
	_chest_band(x, 1.1, 0.022, 0.03)
	kit.tube(v3([Vector3(0, 1.145, 0.0), Vector3(0, 1.215, 0.0)]), pf([0.118, 0.118]), pf([0.14, 0.14]), {"mat": C.ARMOR, "bind": KIT.w_bone(chest), "n": 2.6, "seg": 14, "cap0": "none", "cap1": "none", "name": "Gorget"})
	kit.box(Vector3(0, 0.98, -0.22), Vector3(0.3, 0.38, 0.14), Basis.IDENTITY, {"mat": C.ARMOR, "bind": chest, "n": 3.5, "bevel": 0.3, "name": "PowerCell"})
	kit.box(Vector3(0, 1.02, -0.3), Vector3(0.14, 0.2, 0.03), Basis.IDENTITY, {"mat": GLOW, "bind": chest, "name": "CellGlow"})
	_belt(x, C.ARMOR)
	for s in [-1.0, 1.0]:
		kit.box(Vector3(s * 0.15, 0.5, 0.15), Vector3(0.12, 0.1, 0.04), Basis.from_euler(Vector3(-0.1, 0, s * 0.15)), {"mat": C.ARMOR, "bind": hips, "n": 4.0, "name": "Tasset"})
	kit.box(Vector3(0, 0.5, 0.155), Vector3(0.1, 0.12, 0.04), Basis.IDENTITY, {"mat": C.ARMOR, "bind": hips, "n": 4.0, "name": "Codpiece"})


static func _gear_side_vanguard(x: Dictionary) -> void:
	var kit = x.kit
	var up := sided(x, "upperarm")
	var low := sided(x, "lowerarm")
	var leg_low := sided(x, "lowerleg")
	var leg_up := sided(x, "upperleg")
	# Two-layer pauldrons with a spike, vambraces, armoured knees and greaves.
	_pad(kit, Vector3(0.26, 1.16, 0.0), Vector3(0.12, 0.075, 0.115), up, C.ARMOR, "Pauldron")
	_pad(kit, Vector3(0.3, 1.09, 0.0), Vector3(0.13, 0.05, 0.125), up, C.ARMOR, "PauldronLow")
	kit.cone(Vector3(0.26, 1.215, 0.0), Vector3(0.275, 1.31, 0.0), 0.028, 0.004, {"mat": C.METAL, "bind": up, "seg": 8, "name": "Spike"})
	kit.tube(v3([Vector3(0.325, 1.107, -0.005), Vector3(0.38, 1.107, -0.008)]), pf([0.094, 0.094]), pf([0.098, 0.098]), {"mat": TEAM, "bind": up, "seg": 12, "cap0": "none", "cap1": "none", "name": "ArmBand"})
	kit.tube(v3([Vector3(0.5, 1.107, -0.008), Vector3(0.7, 1.107, 0.0)]), pf([0.076, 0.062]), pf([0.08, 0.064]), {"mat": C.ARMOR, "bind": low, "n": 3.0, "seg": 10, "name": "Vambrace"})
	_pad(kit, Vector3(0.171, 0.292, 0.1), Vector3(0.08, 0.07, 0.05), leg_low, C.ARMOR, "KneeGuard", Vector3(0, 0, 1))
	kit.box(Vector3(0.171, 0.22, 0.075), Vector3(0.11, 0.17, 0.04), Basis.from_euler(Vector3(-0.08, 0, 0)), {"mat": C.ARMOR, "bind": leg_low, "n": 3.5, "name": "Greave"})
	kit.box(Vector3(0.275, 0.42, 0.0), Vector3(0.04, 0.16, 0.14), Basis.IDENTITY, {"mat": C.ARMOR, "bind": leg_up, "n": 4.0, "name": "ThighPlate"})


static func _gear_sentinel(x: Dictionary) -> void:
	var kit = x.kit
	var chest := bone(x, "chest")
	var hips := bone(x, "hips")
	# A flowing cape from the shoulders, criss-cross red harness, a red sash, and a glowing web on the chest.
	var cape_path := v3([Vector3(0, 1.15, -0.12), Vector3(0, 1.02, -0.18), Vector3(0, 0.86, -0.235), Vector3(0, 0.7, -0.27), Vector3(0, 0.62, -0.285)])
	kit.tube(cape_path, pf([0.012, 0.012, 0.012, 0.012, 0.012]), pf([0.13, 0.18, 0.215, 0.235, 0.24]), {"mat": C.SHELL, "bind": chest, "n": 3.0, "seg": 12, "fwd": Vector3(0, 0, 1), "name": "Cape"})
	kit.tube(v3([Vector3(0, 1.13, -0.115), Vector3(0, 1.17, -0.08)]), pf([0.016, 0.016]), pf([0.14, 0.12]), {"mat": C.ARMOR, "bind": chest, "n": 3.0, "seg": 10, "name": "CapeCollar"})
	_vest(x, C.CLOTH, 0.006, 0.8, 1.1, "Tunic")
	for s in [-1.0, 1.0]:
		kit.ribbon(v3([Vector3(s * 0.12, 1.1, 0.07), Vector3(s * 0.07, 1.0, 0.145), Vector3(-s * 0.08, 0.84, 0.16), Vector3(-s * 0.14, 0.7, 0.136)]), 0.05, 0.014, Vector3(0, 0, 1), {"mat": C.ARMOR, "bind": chest, "n": 3.5, "name": "Harness"})
	kit.tube(v3([Vector3(0, 0.55, 0), Vector3(0, 0.605, 0)]), pf([0.14, 0.14]), pf([0.208, 0.208]), {"mat": C.ARMOR, "bind": hips, "n": 2.8, "seg": 14, "cap0": "none", "cap1": "none", "name": "Sash"})
	kit.box(Vector3(0.18, 0.53, 0.1), Vector3(0.04, 0.16, 0.03), Basis.from_euler(Vector3(0, 0, 0.12)), {"mat": C.ARMOR, "bind": hips, "n": 3.5, "name": "SashTail"})
	# Web emblem: a ring and two diagonals, glowing.
	kit.tube(v3([Vector3(0, 0.95, 0.166), Vector3(0, 0.95, 0.176)]), pf([0.07, 0.07]), pf([0.07, 0.07]), {"mat": GLOW, "bind": chest, "seg": 16, "fwd": Vector3.UP, "cap0": "none", "cap1": "none", "name": "WebRing"})
	for angle in [0.8, -0.8]:
		kit.box(Vector3(0, 0.95, 0.172), Vector3(0.2, 0.012, 0.012), Basis.from_euler(Vector3(0, 0, angle)), {"mat": GLOW, "bind": chest, "name": "WebLine"})
	_chest_band(x, 1.095, 0.012, 0.026)


static func _gear_side_sentinel(x: Dictionary) -> void:
	var kit = x.kit
	var up := sided(x, "upperarm")
	var low := sided(x, "lowerarm")
	var leg_low := sided(x, "lowerleg")
	# Shoulder spikes, web-shooter bracers, red cuffs on the boots, knee guards.
	kit.cone(Vector3(0.27, 1.17, 0.0), Vector3(0.3, 1.25, -0.02), 0.03, 0.004, {"mat": C.TRIM, "bind": up, "seg": 8, "name": "ShoulderSpike"})
	_pad(kit, Vector3(0.262, 1.14, 0.0), Vector3(0.082, 0.05, 0.078), up, C.ARMOR, "ShoulderPad")
	kit.tube(v3([Vector3(0.58, 1.107, 0.0), Vector3(0.69, 1.107, 0.0)]), pf([0.052, 0.046]), pf([0.054, 0.048]), {"mat": C.METAL, "bind": low, "n": 2.8, "seg": 10, "name": "Bracer"})
	kit.box(Vector3(0.64, 1.107, 0.062), Vector3(0.07, 0.04, 0.03), Basis.IDENTITY, {"mat": GLOW, "bind": low, "n": 4.0, "name": "WebShooter"})
	kit.tube(v3([Vector3(0.325, 1.107, -0.005), Vector3(0.375, 1.107, -0.008)]), pf([0.074, 0.074]), pf([0.076, 0.076]), {"mat": TEAM, "bind": up, "seg": 12, "cap0": "none", "cap1": "none", "name": "ArmBand"})
	kit.tube(v3([Vector3(0.171, 0.255, -0.0), Vector3(0.171, 0.222, -0.01)]), pf([0.078, 0.078]), pf([0.082, 0.082]), {"mat": C.ARMOR, "bind": leg_low, "seg": 12, "cap0": "none", "cap1": "none", "name": "BootCuff"})
	_pad(kit, Vector3(0.171, 0.292, 0.082), Vector3(0.06, 0.05, 0.034), leg_low, C.ARMOR, "KneeGuard", Vector3(0, 0, 1))
