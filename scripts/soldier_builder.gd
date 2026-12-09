extends RefCounted
## Modern soldier bodies for the skeletal avatar. The skeleton and every animation clip stay the KayKit Rogue
## rig (CC0, see assets/characters/kaykit/CREDITS.md); the fantasy meshes that came with it are removed and
## replaced by parts built here from primitive meshes and pinned to the bones with BoneAttachment3D, so every
## clip (run, strafe, aim, reload, emotes, death) drives the new bodies without any retargeting.
##
## Six looks, one per outfit (see STYLES): operator, runner scout, neon ranger, ghost ops, iron vanguard and
## web sentinel. The team colour appears on the arm bands, the chest stripe and the backpack flag.
##
## Bone frames: Y runs along the bone (towards its child), so a limb part is a capsule from the bone origin
## to `length` along +Y. The torso, hips and head bones keep the file's frame: +Y up, +Z to the front of the
## figure (the avatar later turns the model half a circle so it faces -Z like everything else).

const FACE := preload("res://scripts/face_expression.gd")
const LOOKS := ["operator", "scout", "neon", "ghost", "vanguard", "sentinel"]
const OUTFIT_LOOKS := {
	"outfit_default": "operator", "outfit_runner": "scout", "outfit_neon": "neon",
	"outfit_ghost_ops": "ghost", "outfit_iron_vanguard": "vanguard", "outfit_web_sentinel": "sentinel",
}

## Per-look colours and gear. helmet: helmet | cap | hood | visor | heavy | mask. A null-ish colour (alpha 0) means "absent".
const STYLES := {
	"operator": {
		"shirt": Color("#58634A"), "pants": Color("#4A4F3C"), "vest": Color("#2F352B"), "boot": Color("#1D1B18"),
		"glove": Color("#1E2024"), "skin": Color("#D8A883"), "helmet": "helmet", "helmet_color": Color("#3F4636"),
		"goggle": Color("#1A1D22"), "glow": false, "pack": true, "pads": true, "shoulder": 0.0, "headset": true, "head": 1.32, "bulk": 1.0,
	},
	"scout": {
		"shirt": Color("#B9BEC4"), "pants": Color("#2E3440"), "vest": Color(0, 0, 0, 0), "boot": Color("#E8E8E4"),
		"glove": Color("#2A2E36"), "skin": Color("#C98E68"), "helmet": "cap", "helmet_color": Color("#1F242C"),
		"goggle": Color("#E5B646"), "glow": false, "pack": false, "pads": false, "shoulder": 0.0, "headset": true, "head": 1.38, "bulk": 0.88,
	},
	"neon": {
		"shirt": Color("#16181F"), "pants": Color("#101218"), "vest": Color("#23262F"), "boot": Color("#0B0C10"),
		"glove": Color("#16181F"), "skin": Color("#D1A07C"), "helmet": "visor", "helmet_color": Color("#1A1D26"),
		"goggle": Color("#33E8FF"), "glow": true, "pack": true, "pads": true, "shoulder": 0.0, "headset": false, "head": 1.3, "bulk": 0.96,
	},
	"ghost": {
		"shirt": Color("#32363D"), "pants": Color("#2A2D33"), "vest": Color("#1B1D22"), "boot": Color("#15161A"),
		"glove": Color("#15161A"), "skin": Color("#B98E70"), "helmet": "mask", "helmet_color": Color("#202329"),
		"goggle": Color("#58FF7A"), "glow": true, "pack": true, "pads": true, "shoulder": 0.0, "headset": true, "head": 1.26, "bulk": 0.92,
	},
	"vanguard": {
		"shirt": Color("#4B5360"), "pants": Color("#3C424D"), "vest": Color("#6C7280"), "boot": Color("#22252B"),
		"glove": Color("#22252B"), "skin": Color("#C69471"), "helmet": "heavy", "helmet_color": Color("#767C8A"),
		"goggle": Color("#FF5B3C"), "glow": true, "pack": true, "pads": true, "shoulder": 1.0, "headset": false, "head": 1.2, "bulk": 1.14,
	},
	"sentinel": {
		"shirt": Color("#27406B"), "pants": Color("#1D2C4A"), "vest": Color("#B33A3A"), "boot": Color("#161B28"),
		"glove": Color("#B33A3A"), "skin": Color("#D6A57F"), "helmet": "hood", "helmet_color": Color("#27406B"),
		"goggle": Color("#F4F6FA"), "glow": true, "pack": false, "pads": true, "shoulder": 0.6, "headset": false, "head": 1.34, "bulk": 1.04,
	},
}

const ATTACH_PREFIX := "Soldier_"
## Beyond this distance (metres) a soldier's small signature parts are not drawn.
const SIGNATURE_DRAW_DISTANCE := 26.0


static func _mesh_set(node: Node) -> Dictionary:
	var found := {}
	for child in node.get_children():
		if child is MeshInstance3D:
			found[child] = true
		found.merge(_mesh_set(child))
	return found


static func look_for_outfit(outfit_id: String) -> String:
	if OUTFIT_LOOKS.has(outfit_id):
		return OUTFIT_LOOKS[outfit_id]
	return LOOKS[absi(outfit_id.hash()) % LOOKS.size()]


## Removes the fantasy meshes from `skeleton` and builds the soldier on its bones. Returns the part count.
static func build(skeleton: Skeleton3D, outfit_id: String, team_color: Color) -> int:
	# The Rogue file's own meshes, its cape and every held prop (crossbows, knives, the grenade) are bone
	# attachments or skinned meshes under the skeleton; all of them go.
	for child in skeleton.get_children():
		if child is MeshInstance3D or child is BoneAttachment3D:
			child.queue_free()
	var look := look_for_outfit(outfit_id)
	var style: Dictionary = STYLES[look]
	var ctx := {"skeleton": skeleton, "style": style, "team": team_color, "look": look, "mats": {}, "team_mats": [], "count": 0, "attach": {}}
	_hips(ctx)
	_torso(ctx)
	_head(ctx)
	_face(ctx)
	# A bigger head reads better at a distance and suits the comic look. The whole attachment scales (headgear,
	# face parts, headset), so the face rig keeps working in the head's own frame.
	var head_attachment: BoneAttachment3D = (ctx.attach as Dictionary).get("head")
	if head_attachment != null:
		head_attachment.scale = Vector3.ONE * float(style.head)
	for side in ["l", "r"]:
		_arm(ctx, side)
		_leg(ctx, side)
	var before := _mesh_set(skeleton)
	_signature(ctx)
	# The small signature parts are not worth a draw call at a distance (phones draw up to 12 soldiers).
	for part in _mesh_set(skeleton):
		if not before.has(part):
			(part as GeometryInstance3D).visibility_range_end = SIGNATURE_DRAW_DISTANCE
			(part as GeometryInstance3D).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	skeleton.set_meta("team_materials", ctx.team_mats)
	return int(ctx.count)


# -- parts -------------------------------------------------------------------------------------------

static func _hips(ctx: Dictionary) -> void:
	var s: Dictionary = ctx.style
	_box(ctx, "hips", "Pelvis", Vector3(0.31, 0.15, 0.20), Vector3(0, 0.0, 0), _m(ctx, s.pants))
	_box(ctx, "hips", "Belt", Vector3(0.325, 0.045, 0.215), Vector3(0, 0.085, 0), _m(ctx, Color("#1B1C1F"), 0.3, 0.6))
	if (s.vest as Color).a > 0.0:
		_box(ctx, "hips", "HolsterR", Vector3(0.05, 0.13, 0.09), Vector3(-0.18, -0.03, 0.0), _m(ctx, s.vest))


static func _torso(ctx: Dictionary) -> void:
	var s: Dictionary = ctx.style
	var bulk := float(s.bulk)
	var shirt := _m(ctx, s.shirt)
	# A tapered, rounded body (wide shoulders, narrow waist) instead of two flat slabs: a ten-sided frustum
	# per part, flattened front to back. `bulk` widens or slims the whole look so the silhouettes differ.
	_tube(ctx, "spine", "Waist", 0.150 * bulk, 0.124 * bulk, 0.38, Vector3(0, 0.17, 0), 0.68, shirt)
	_tube(ctx, "chest", "Chest", 0.200 * bulk, 0.158 * bulk, 0.27, Vector3(0, 0.115, 0), 0.70, shirt)
	_cyl(ctx, "chest", "Neck", 0.052, 0.09, Vector3(0, 0.262, 0), _m(ctx, s.skin))
	var has_vest := (s.vest as Color).a > 0.0
	if has_vest:
		var vest := _m(ctx, s.vest, 0.12, 0.7)
		_tube(ctx, "chest", "Vest", 0.215 * bulk, 0.172 * bulk, 0.285, Vector3(0, 0.105, 0), 0.74, vest)
		_box(ctx, "chest", "PlateFront", Vector3(0.25 * bulk, 0.19, 0.05), Vector3(0, 0.125, 0.14), _m(ctx, (s.vest as Color).lightened(0.12), 0.2, 0.55))
		_box(ctx, "chest", "Pouches", Vector3(0.26 * bulk, 0.095, 0.06), Vector3(0, -0.005, 0.15), _m(ctx, (s.vest as Color).darkened(0.18)))
		var stripe := _team_mat(ctx, 0.1, 0.5)
		_box(ctx, "chest", "TeamStripe", Vector3(0.30 * bulk, 0.03, 0.06), Vector3(0, 0.245, 0.14), stripe)
	else:
		_box(ctx, "chest", "TeamChest", Vector3(0.30 * bulk, 0.04, 0.22), Vector3(0, 0.07, 0.0), _team_mat(ctx, 0.1, 0.55))
	if bool(s.pack):
		_box(ctx, "chest", "Backpack", Vector3(0.27 * bulk, 0.30, 0.15), Vector3(0, 0.07, -0.19), _m(ctx, (s.shirt as Color).darkened(0.25)))
		_box(ctx, "chest", "PackFlag", Vector3(0.10, 0.07, 0.03), Vector3(0, 0.18, -0.275), _team_mat(ctx, 0.0, 0.5))


static func _head(ctx: Dictionary) -> void:
	var s: Dictionary = ctx.style
	var skin := _m(ctx, s.skin, 0.0, 0.8)
	var helmet_color: Color = s.helmet_color
	var mode: String = s.helmet
	var goggles := _glow_mat(ctx, s.goggle, 1.8) if bool(s.glow) else _m(ctx, s.goggle, 0.35, 0.25)
	# The head: skin everywhere except what the headgear hides.
	var covered := mode == "mask" or mode == "heavy"
	_ball(ctx, "head", "Head", 0.094, Vector3(0.96, 1.1, 1.0), Vector3(0, 0.115, 0.012), _m(ctx, helmet_color.darkened(0.15)) if covered else skin)
	match mode:
		"helmet":
			_ball(ctx, "head", "Helmet", 0.112, Vector3(1.06, 0.84, 1.12), Vector3(0, 0.16, 0.0), _m(ctx, helmet_color, 0.1, 0.7))
			_box(ctx, "head", "HelmetBrim", Vector3(0.20, 0.02, 0.07), Vector3(0, 0.135, 0.105), _m(ctx, helmet_color.darkened(0.2)))
			_box(ctx, "head", "Goggles", Vector3(0.20, 0.045, 0.05), Vector3(0, 0.125, 0.10), goggles)
		"cap":
			_ball(ctx, "head", "Cap", 0.103, Vector3(1.04, 0.62, 1.06), Vector3(0, 0.17, 0.0), _m(ctx, helmet_color))
			_box(ctx, "head", "CapBill", Vector3(0.16, 0.015, 0.09), Vector3(0, 0.15, 0.115), _m(ctx, helmet_color.lightened(0.08)))
			_box(ctx, "head", "Shades", Vector3(0.19, 0.035, 0.04), Vector3(0, 0.115, 0.10), goggles)
		"visor":
			_ball(ctx, "head", "Helmet", 0.115, Vector3(1.06, 0.95, 1.12), Vector3(0, 0.145, 0.0), _m(ctx, helmet_color, 0.45, 0.35))
			_box(ctx, "head", "Visor", Vector3(0.205, 0.075, 0.06), Vector3(0, 0.125, 0.095), goggles)
			_box(ctx, "head", "VisorTrim", Vector3(0.215, 0.018, 0.07), Vector3(0, 0.17, 0.095), _team_mat(ctx, 0.2, 0.4))
		"mask":
			_ball(ctx, "head", "Hood", 0.114, Vector3(1.04, 1.0, 1.12), Vector3(0, 0.135, -0.005), _m(ctx, helmet_color))
			_box(ctx, "head", "NightVision", Vector3(0.20, 0.05, 0.05), Vector3(0, 0.125, 0.105), goggles)
			_cyl(ctx, "head", "NvTube", 0.024, 0.07, Vector3(0, 0.125, 0.15), _m(ctx, Color("#101114"))).rotation.x = PI * 0.5
		"heavy":
			_ball(ctx, "head", "Helmet", 0.125, Vector3(1.08, 1.0, 1.14), Vector3(0, 0.145, 0.0), _m(ctx, helmet_color, 0.5, 0.35))
			_box(ctx, "head", "TVisor", Vector3(0.20, 0.06, 0.06), Vector3(0, 0.135, 0.115), goggles)
			_box(ctx, "head", "VisorStem", Vector3(0.05, 0.12, 0.05), Vector3(0, 0.085, 0.115), goggles)
			_box(ctx, "head", "Crest", Vector3(0.03, 0.05, 0.2), Vector3(0, 0.255, -0.01), _team_mat(ctx, 0.3, 0.4))
		"hood":
			_ball(ctx, "head", "Hood", 0.118, Vector3(1.05, 1.0, 1.12), Vector3(0, 0.14, -0.015), _m(ctx, helmet_color))
			_box(ctx, "head", "Mask", Vector3(0.17, 0.09, 0.05), Vector3(0, 0.085, 0.085), _m(ctx, Color("#E9ECF2"), 0.0, 0.5))
			_box(ctx, "head", "Eyes", Vector3(0.18, 0.035, 0.045), Vector3(0, 0.14, 0.095), goggles)
	if bool(s.headset):
		for side in [-1.0, 1.0]:
			_cyl(ctx, "head", "Ear%s" % ("L" if side > 0.0 else "R"), 0.032, 0.035, Vector3(side * 0.108, 0.115, 0.0), _m(ctx, Color("#1C1D20"))).rotation.z = PI * 0.5


## Z (forward) of the eyes and of the brows per look: the eyes sit on the goggles / visor / mask strip, the brows
## on the surface of the headgear just above them.
const FACE_EYE_Z := {"operator": 0.142, "scout": 0.142, "neon": 0.143, "ghost": 0.148, "vanguard": 0.158, "sentinel": 0.134}
const FACE_BROW_Z := {"operator": 0.127, "scout": 0.112, "neon": 0.127, "ghost": 0.117, "vanguard": 0.142, "sentinel": 0.114}
const FACE_EYE_Y := 0.128
const FACE_BROW_Y := 0.178


## Googly eyes with an outline, eyelids, brows and (where the lower face shows) a mouth, a smile line and a tongue,
## on the front of the head. face_rig.gd animates the named parts (FaceEye/Rim/Pupil/LidUp/LidLo/Brow/X + L or R,
## FaceMouth, FaceSmile, FaceTongue); the look's personality (face_expression.gd) sets sizes and brow colour.
## Face parts cast no shadow (cheaper shadow passes, no dirty speckles on the face).
static func _face(ctx: Dictionary) -> void:
	var s: Dictionary = ctx.style
	var look: String = ctx.look
	var person: Dictionary = FACE.personality(look)
	var eye_mul := float(person.eye)
	var masked := bool(person.mask)
	var eye_z: float = float(FACE_EYE_Z.get(look, 0.142))
	var brow_z: float = float(FACE_BROW_Z.get(look, 0.127))
	var white := _m(ctx, Color("#FFFDF4"), 0.0, 0.3)
	var rim := _m(ctx, Color("#12151B"), 0.0, 0.5)
	var pupil := _m(ctx, Color("#141820"), 0.0, 0.2)
	var brow := _m(ctx, person.brow_color, 0.0, 0.7)
	var lid_color: Color = (s.helmet_color as Color).lightened(0.08) if masked else (s.skin as Color)
	var lid := _m(ctx, lid_color, 0.0, 0.8)
	var cross := _m(ctx, Color("#0C0E12"), 0.0, 0.5)
	var brow_size: Vector2 = person.brow_size
	var pupil_size := float(person.pupil_size)
	for side: float in [-1.0, 1.0]:
		var suffix: String = "L" if side > 0.0 else "R"
		var x: float = side * 0.046
		_face_part(_ball(ctx, "head", "FaceRim" + suffix, 0.0345, Vector3(1.08 * eye_mul, 1.2 * 1.0 * eye_mul, 0.5), Vector3(x, FACE_EYE_Y, eye_z - 0.004), rim))
		_face_part(_ball(ctx, "head", "FaceEye" + suffix, 0.032, Vector3(eye_mul, 1.15 * eye_mul, 0.55), Vector3(x, FACE_EYE_Y, eye_z), white))
		_face_part(_ball(ctx, "head", "FacePupil" + suffix, 0.014, Vector3(pupil_size, pupil_size, 0.5), Vector3(x * 0.91, FACE_EYE_Y - 0.002, eye_z + 0.016), pupil))
		for lid_name in ["FaceLidUp", "FaceLidLo"]:
			var lid_part := _ball(ctx, "head", lid_name + suffix, 0.0345, Vector3(1.04 * eye_mul, 1.0, 0.64), Vector3(x, FACE_EYE_Y, eye_z + 0.006), lid)
			lid_part.visible = false
			_face_part(lid_part)
		var cross_part := _put(ctx, "head", "FaceX" + suffix, _cross_mesh(), Vector3(x, FACE_EYE_Y, eye_z + 0.024), cross)
		cross_part.scale = Vector3(eye_mul, eye_mul, 1.0)
		cross_part.visible = false
		_face_part(cross_part)
		var brow_part := _capsule(ctx, "head", "FaceBrow" + suffix, 0.0085 * brow_size.y, 0.06 * brow_size.x * 1.0, Vector3(x, FACE_BROW_Y, brow_z), brow)
		brow_part.rotation.z = PI * 0.5
		_face_part(brow_part)
	if masked:
		return
	_face_part(_ball(ctx, "head", "FaceMouth", 0.026, Vector3(1.5, 0.45, 0.4), Vector3(0.0, 0.07, 0.096), _m(ctx, Color("#4A262E"), 0.0, 0.7)))
	_face_part(_ball(ctx, "head", "FaceTongue", 0.014, Vector3(1.3, 0.6, 0.5), Vector3(0.0, 0.062, 0.1), _m(ctx, Color("#F18A9D"), 0.0, 0.6))).visible = false
	var smile_material := _m(ctx, Color("#2B1318"), 0.0, 0.7)
	smile_material.cull_mode = BaseMaterial3D.CULL_DISABLED
	_face_part(_put(ctx, "head", "FaceSmile", ArrayMesh.new(), Vector3(0.0, 0.074, 0.098), smile_material))


static func _face_part(instance: MeshInstance3D) -> MeshInstance3D:
	instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return instance


## Two crossing thin bars: the X of a knocked-out eye, as one mesh (one draw call per eye).
static func _cross_mesh() -> Mesh:
	var surface := SurfaceTool.new()
	var bar := BoxMesh.new()
	bar.size = Vector3(0.052, 0.009, 0.008)
	for angle in [PI * 0.25, -PI * 0.25]:
		surface.append_from(bar, 0, Transform3D(Basis(Vector3(0, 0, 1), angle), Vector3.ZERO))
	return surface.commit()


static func _arm(ctx: Dictionary, side: String) -> void:
	var s: Dictionary = ctx.style
	var sleeve := _m(ctx, s.shirt)
	var up := "upperarm." + side
	var low := "lowerarm." + side
	var wrist := "wrist." + side
	_capsule(ctx, up, "Upper_" + side, 0.056, 0.26, Vector3(0, 0.121, 0), sleeve)
	_cyl(ctx, up, "Band_" + side, 0.063, 0.045, Vector3(0, 0.14, 0), _team_mat(ctx, 0.1, 0.5))
	if float(s.shoulder) > 0.0 or bool(s.pads):
		var size := 0.07 + float(s.shoulder) * 0.04
		_ball(ctx, up, "Shoulder_" + side, size, Vector3(1.0, 0.9, 1.0), Vector3(0, 0.012, 0), _m(ctx, (s.vest as Color) if (s.vest as Color).a > 0.0 else (s.shirt as Color).lightened(0.1), 0.25, 0.55))
	_capsule(ctx, low, "Fore_" + side, 0.048, 0.27, Vector3(0, 0.13, 0), sleeve)
	if bool(s.pads):
		_ball(ctx, low, "Elbow_" + side, 0.056, Vector3(1.0, 0.8, 1.0), Vector3(0, 0.0, 0), _m(ctx, (s.glove as Color), 0.2, 0.6))
	_ball(ctx, wrist, "Glove_" + side, 0.056, Vector3(0.95, 1.35, 0.85), Vector3(0, 0.05, 0), _m(ctx, s.glove, 0.1, 0.75))


static func _leg(ctx: Dictionary, side: String) -> void:
	var s: Dictionary = ctx.style
	var pants := _m(ctx, s.pants)
	var up := "upperleg." + side
	var low := "lowerleg." + side
	var foot := "foot." + side
	_capsule(ctx, up, "Thigh_" + side, 0.083, 0.25, Vector3(0, 0.113, 0), pants)
	_capsule(ctx, low, "Shin_" + side, 0.064, 0.165, Vector3(0, 0.078, 0), pants)
	if bool(s.pads):
		_ball(ctx, low, "Knee_" + side, 0.07, Vector3(1.0, 0.8, 1.0), Vector3(0, 0.0, 0), _m(ctx, (s.glove as Color), 0.2, 0.6))
	_capsule(ctx, foot, "Boot_" + side, 0.062, 0.33, Vector3(0, 0.15, 0), _m(ctx, s.boot, 0.1, 0.7))
	_ball(ctx, foot, "Heel_" + side, 0.066, Vector3.ONE, Vector3(0, 0.0, 0), _m(ctx, s.boot, 0.1, 0.7))


## What makes each look its own character and not a recolour: a few extra parts of its own (a scarf, a cape, a
## glowing core, pauldrons ...). Limbs only get rings and wraps that sit centred on the bone, so they look right
## on both sides whatever the bone's local axes are; the torso, hips and head use their own known directions.
static func _signature(ctx: Dictionary) -> void:
	var s: Dictionary = ctx.style
	var accent: Color = s.goggle
	match String(ctx.look):
		"operator":
			# Radio on the chest, a bedroll across the top of the pack and tan wraps on the thighs: a field soldier.
			_box(ctx, "chest", "Radio", Vector3(0.07, 0.11, 0.045), Vector3(0.115, 0.17, 0.17), _m(ctx, Color("#23262B"), 0.3, 0.5))
			_cyl(ctx, "chest", "RadioAntenna", 0.008, 0.12, Vector3(0.125, 0.285, 0.17), _m(ctx, Color("#15161A")))
			_cyl(ctx, "chest", "Bedroll", 0.05, 0.31, Vector3(0, 0.235, -0.19), _m(ctx, Color("#8A7B58"))).rotation.z = PI * 0.5
			for side in ["l", "r"]:
				_cyl(ctx, "upperleg." + side, "ThighWrap_" + side, 0.09, 0.05, Vector3(0, 0.15, 0), _m(ctx, Color("#8A7B58")))
		"scout":
			# Scarf with a tail, sports-sock stripes and wristbands: a quick, light runner.
			var scarf := _m(ctx, accent, 0.0, 0.7)
			_cyl(ctx, "chest", "ScarfRing", 0.078, 0.05, Vector3(0, 0.245, 0.0), scarf)
			_box(ctx, "chest", "ScarfTail", Vector3(0.07, 0.30, 0.018), Vector3(0.05, 0.085, -0.115), scarf).rotation.z = -0.12
			for side in ["l", "r"]:
				_cyl(ctx, "lowerleg." + side, "SockStripe_" + side, 0.07, 0.03, Vector3(0, 0.1, 0), scarf)
				_cyl(ctx, "wrist." + side, "Wristband_" + side, 0.053, 0.035, Vector3(0, 0.0, 0), scarf)
		"neon":
			# A glowing core, spine light and glow rings on the limbs.
			var glow := _glow_mat(ctx, accent, 2.2)
			_cyl(ctx, "chest", "Core", 0.05, 0.022, Vector3(0, 0.125, 0.178), glow).rotation.x = PI * 0.5
			_box(ctx, "chest", "SpineLight", Vector3(0.028, 0.28, 0.02), Vector3(0, 0.07, -0.278), glow)
			for side in ["l", "r"]:
				_cyl(ctx, "lowerarm." + side, "ForearmGlow_" + side, 0.052, 0.022, Vector3(0, 0.14, 0), glow)
				_cyl(ctx, "upperleg." + side, "ThighGlow_" + side, 0.088, 0.022, Vector3(0, 0.14, 0), glow)
		"ghost":
			# Cross-chest strap with a buckle, a neck gaiter and a throat mic: a quiet operator.
			var strap := _m(ctx, Color("#101114"), 0.2, 0.6)
			_box(ctx, "chest", "Strap", Vector3(0.065, 0.40, 0.02), Vector3(0.02, 0.12, 0.2), strap).rotation.z = 0.5
			_box(ctx, "chest", "Buckle", Vector3(0.05, 0.04, 0.03), Vector3(-0.015, 0.12, 0.21), _m(ctx, Color("#9AA0A8"), 0.7, 0.3))
			_cyl(ctx, "chest", "Gaiter", 0.075, 0.06, Vector3(0, 0.25, 0.0), _m(ctx, (s.helmet_color as Color).lightened(0.05)))
			_box(ctx, "chest", "ThroatMic", Vector3(0.04, 0.025, 0.03), Vector3(0.0, 0.235, 0.085), _glow_mat(ctx, accent, 1.6))
			for side in ["l", "r"]:
				_cyl(ctx, "upperleg." + side, "LegStrap_" + side, 0.088, 0.035, Vector3(0, 0.16, 0), strap)
		"vanguard":
			# Heavy plate: big pauldrons, a chest plate, a gorget and shin guards: a tank.
			var plate := _m(ctx, s.vest, 0.5, 0.4)
			_box(ctx, "chest", "ChestPlate", Vector3(0.30, 0.20, 0.05), Vector3(0, 0.13, 0.178), _m(ctx, (s.vest as Color).lightened(0.1), 0.55, 0.38))
			_cyl(ctx, "chest", "Gorget", 0.095, 0.06, Vector3(0, 0.245, 0.0), plate)
			for side in ["l", "r"]:
				_ball(ctx, "upperarm." + side, "Pauldron_" + side, 0.115, Vector3(1.0, 0.6, 1.1), Vector3(0, 0.045, 0), plate)
				_capsule(ctx, "lowerleg." + side, "ShinGuard_" + side, 0.076, 0.14, Vector3(0, 0.08, 0), plate)
		"sentinel":
			# A cape, a red sash and a web mark on the chest: a hooded guardian.
			var cape := _m(ctx, (s.shirt as Color).darkened(0.15), 0.0, 0.85)
			_box(ctx, "chest", "Cape", Vector3(0.34, 0.46, 0.025), Vector3(0, -0.01, -0.165), cape).rotation.x = 0.1
			_box(ctx, "hips", "Sash", Vector3(0.36, 0.06, 0.235), Vector3(0, 0.04, 0.0), _m(ctx, s.vest, 0.0, 0.7)).rotation.z = 0.14
			var web := _glow_mat(ctx, accent, 1.4)
			_box(ctx, "chest", "WebA", Vector3(0.20, 0.016, 0.012), Vector3(0, 0.13, 0.172), web).rotation.z = 0.8
			_box(ctx, "chest", "WebB", Vector3(0.20, 0.016, 0.012), Vector3(0, 0.13, 0.172), web).rotation.z = -0.8


# -- primitives --------------------------------------------------------------------------------------

static func _attachment(ctx: Dictionary, bone: String) -> BoneAttachment3D:
	var cache: Dictionary = ctx.attach
	if cache.has(bone):
		return cache[bone]
	var attachment := BoneAttachment3D.new()
	attachment.name = ATTACH_PREFIX + bone.replace(".", "_")
	attachment.bone_name = bone
	(ctx.skeleton as Skeleton3D).add_child(attachment)
	cache[bone] = attachment
	return attachment


static func _put(ctx: Dictionary, bone: String, part_name: String, mesh: Mesh, position: Vector3, material: Material) -> MeshInstance3D:
	var instance := MeshInstance3D.new()
	instance.name = part_name
	instance.mesh = mesh
	instance.position = position
	instance.material_override = material
	instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	_attachment(ctx, bone).add_child(instance)
	ctx.count = int(ctx.count) + 1
	return instance


static func _box(ctx: Dictionary, bone: String, part_name: String, size: Vector3, position: Vector3, material: Material) -> MeshInstance3D:
	var mesh := BoxMesh.new()
	mesh.size = size
	return _put(ctx, bone, part_name, mesh, position, material)


static func _ball(ctx: Dictionary, bone: String, part_name: String, radius: float, scale_value: Vector3, position: Vector3, material: Material) -> MeshInstance3D:
	var mesh := SphereMesh.new()
	mesh.radius = radius
	mesh.height = radius * 2.0
	mesh.radial_segments = 14
	mesh.rings = 7
	var instance := _put(ctx, bone, part_name, mesh, position, material)
	instance.scale = scale_value
	return instance


static func _capsule(ctx: Dictionary, bone: String, part_name: String, radius: float, height: float, position: Vector3, material: Material) -> MeshInstance3D:
	var mesh := CapsuleMesh.new()
	mesh.radius = radius
	mesh.height = height
	mesh.radial_segments = 12
	mesh.rings = 4
	return _put(ctx, bone, part_name, mesh, position, material)


## A frustum (wider at the top by default) flattened front to back by `depth_scale`.
static func _tube(ctx: Dictionary, bone: String, part_name: String, top_radius: float, bottom_radius: float, height: float, position: Vector3, depth_scale: float, material: Material) -> MeshInstance3D:
	var mesh := CylinderMesh.new()
	mesh.top_radius = top_radius
	mesh.bottom_radius = bottom_radius
	mesh.height = height
	mesh.radial_segments = 10
	mesh.rings = 1
	var instance := _put(ctx, bone, part_name, mesh, position, material)
	instance.scale = Vector3(1.0, 1.0, depth_scale)
	return instance


static func _cyl(ctx: Dictionary, bone: String, part_name: String, radius: float, height: float, position: Vector3, material: Material) -> MeshInstance3D:
	var mesh := CylinderMesh.new()
	mesh.top_radius = radius
	mesh.bottom_radius = radius
	mesh.height = height
	mesh.radial_segments = 12
	mesh.rings = 1
	return _put(ctx, bone, part_name, mesh, position, material)


static func _m(ctx: Dictionary, color: Color, metallic: float = 0.04, roughness: float = 0.82) -> StandardMaterial3D:
	var key := "%s|%.2f|%.2f" % [color.to_html(), metallic, roughness]
	var cache: Dictionary = ctx.mats
	if cache.has(key):
		return cache[key]
	var material := StandardMaterial3D.new()
	material.albedo_color = Color(color.r, color.g, color.b, 1.0)
	material.metallic = metallic
	material.roughness = roughness
	cache[key] = material
	return material


static func _glow_mat(ctx: Dictionary, color: Color, energy: float) -> StandardMaterial3D:
	var key := "glow|%s|%.1f" % [color.to_html(), energy]
	var cache: Dictionary = ctx.mats
	if cache.has(key):
		return cache[key]
	var material := StandardMaterial3D.new()
	material.albedo_color = color.darkened(0.25)
	material.emission_enabled = true
	material.emission = color
	material.emission_energy_multiplier = energy
	material.roughness = 0.3
	cache[key] = material
	return material


static func _team_mat(ctx: Dictionary, metallic: float, roughness: float) -> StandardMaterial3D:
	var material := StandardMaterial3D.new()
	material.albedo_color = ctx.team
	material.metallic = metallic
	material.roughness = roughness
	material.emission_enabled = true
	material.emission = (ctx.team as Color).darkened(0.4)
	material.emission_energy_multiplier = 0.5
	(ctx.team_mats as Array).append(material)
	return material


## Recolours every team-coloured part (arm bands, chest stripe, pack flag, visor trim, crest) of a built soldier.
static func set_team_color(skeleton: Skeleton3D, color: Color) -> void:
	if skeleton == null or not skeleton.has_meta("team_materials"):
		return
	for material in skeleton.get_meta("team_materials"):
		if material is StandardMaterial3D:
			(material as StandardMaterial3D).albedo_color = color
			(material as StandardMaterial3D).emission = color.darkened(0.4)
