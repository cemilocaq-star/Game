extends RefCounted
## Builds the six soldier characters on the KayKit Rogue skeleton (CC0, see assets/characters/kaykit/CREDITS.md).
## The skeleton and all 76 animation clips are the file's own; its fantasy meshes are removed and replaced by ONE
## skinned mesh per look (soldier_looks.gd builds it with soldier_mesh_kit.gd: UVs, normals, tangents, skin
## weights), textured from a per-look PBR atlas (soldier_textures.gd, baked to assets/characters/soldier/).
## The face (eyes, brows, lids, mouth) stays a set of small separate parts on the head bone, because face_rig.gd
## moves them every frame.
##
## Six looks, one per outfit (see STYLES): operator, runner scout, neon ranger, ghost ops, iron vanguard and
## web sentinel. The team colour appears on the arm bands, the chest stripe, the pack flag and the helmet crest
## (one team-coloured surface per soldier, see `set_team_color`).

const FACE := preload("res://scripts/face_expression.gd")
const KIT := preload("res://scripts/soldier_mesh_kit.gd")
const LOOKS_BUILDER := preload("res://scripts/soldier_looks.gd")
const TEXTURES := preload("res://scripts/soldier_textures.gd")
const LOOKS := ["operator", "scout", "neon", "ghost", "vanguard", "sentinel"]
const OUTFIT_LOOKS := {
	"outfit_default": "operator", "outfit_runner": "scout", "outfit_neon": "neon",
	"outfit_ghost_ops": "ghost", "outfit_iron_vanguard": "vanguard", "outfit_web_sentinel": "sentinel",
}
const TEXTURE_DIR := "res://assets/characters/soldier/"

## Per-look colours and gear. helmet: helmet | cap | hood | visor | heavy | mask. A null-ish colour (alpha 0) means "absent".
const STYLES := {
	"operator": {
		"shirt": Color("#58634A"), "pants": Color("#4A4F3C"), "vest": Color("#2F352B"), "boot": Color("#1D1B18"),
		"glove": Color("#1E2024"), "skin": Color("#D8A883"), "helmet": "helmet", "helmet_color": Color("#3F4636"),
		"goggle": Color("#1A1D22"), "glow": false, "pack": true, "pads": true, "shoulder": 0.0, "headset": true, "head": 1.32, "bulk": 1.0, "trim": Color("#8A7B58"), "hair": Color("#3A2A1E"),
	},
	"scout": {
		"shirt": Color("#B9BEC4"), "pants": Color("#2E3440"), "vest": Color(0, 0, 0, 0), "boot": Color("#E8E8E4"),
		"glove": Color("#2A2E36"), "skin": Color("#C98E68"), "helmet": "cap", "helmet_color": Color("#1F242C"),
		"goggle": Color("#E5B646"), "glow": false, "pack": false, "pads": false, "shoulder": 0.0, "headset": true, "head": 1.38, "bulk": 0.88, "trim": Color("#E5B646"), "hair": Color("#8A4A1E"),
	},
	"neon": {
		"shirt": Color("#16181F"), "pants": Color("#101218"), "vest": Color("#23262F"), "boot": Color("#0B0C10"),
		"glove": Color("#16181F"), "skin": Color("#D1A07C"), "helmet": "visor", "helmet_color": Color("#1A1D26"),
		"goggle": Color("#33E8FF"), "glow": true, "pack": true, "pads": true, "shoulder": 0.0, "headset": false, "head": 1.3, "bulk": 0.96, "trim": Color("#1C8FA6"), "hair": Color("#101218"),
	},
	"ghost": {
		"shirt": Color("#32363D"), "pants": Color("#2A2D33"), "vest": Color("#1B1D22"), "boot": Color("#15161A"),
		"glove": Color("#15161A"), "skin": Color("#B98E70"), "helmet": "mask", "helmet_color": Color("#202329"),
		"goggle": Color("#58FF7A"), "glow": true, "pack": true, "pads": true, "shoulder": 0.0, "headset": true, "head": 1.26, "bulk": 0.92, "trim": Color("#2A2D33"), "hair": Color("#15161A"),
	},
	"vanguard": {
		"shirt": Color("#4B5360"), "pants": Color("#3C424D"), "vest": Color("#6C7280"), "boot": Color("#22252B"),
		"glove": Color("#22252B"), "skin": Color("#C69471"), "helmet": "heavy", "helmet_color": Color("#767C8A"),
		"goggle": Color("#FF5B3C"), "glow": true, "pack": true, "pads": true, "shoulder": 1.0, "headset": false, "head": 1.2, "bulk": 1.14, "trim": Color("#B8BCC6"), "hair": Color("#22252B"),
	},
	"sentinel": {
		"shirt": Color("#27406B"), "pants": Color("#1D2C4A"), "vest": Color("#B33A3A"), "boot": Color("#161B28"),
		"glove": Color("#B33A3A"), "skin": Color("#D6A57F"), "helmet": "hood", "helmet_color": Color("#27406B"),
		"goggle": Color("#F4F6FA"), "glow": true, "pack": false, "pads": true, "shoulder": 0.6, "headset": false, "head": 1.34, "bulk": 1.04, "trim": Color("#E9ECF2"), "hair": Color("#101218"),
	},
}

const ATTACH_PREFIX := "Soldier_"
const BODY_NAME := "SoldierBody"
## Distances (metres) where the body mesh switches: full detail up to the first, silhouette beyond the last.
const LOD_RANGES := [22.0, 55.0]
const LOD_LEVELS := 3
const HEAD_SCALE_NODE := "HeadScale"

## look -> {mesh, kinds, parts, body_tubes, triangles, vertices}; one mesh per look is shared by every soldier.
static var _mesh_cache := {}
static var _material_cache := {}


static func look_for_outfit(outfit_id: String) -> String:
	if OUTFIT_LOOKS.has(outfit_id):
		return OUTFIT_LOOKS[outfit_id]
	return LOOKS[absi(outfit_id.hash()) % LOOKS.size()]


## The shared geometry of a look (built once, then cached). Also what the mesh tests inspect.
static func mesh_data(skeleton: Skeleton3D, look: String, lod: int = 0) -> Dictionary:
	var cache_key := look if lod == 0 else "%s#lod%d" % [look, lod]
	if _mesh_cache.has(cache_key):
		return _mesh_cache[cache_key]
	var kit := KIT.new()
	kit.lod = lod
	LOOKS_BUILDER.build(kit, skeleton, look, STYLES[look])
	var result: Dictionary = kit.finish()
	result["parts"] = kit.parts
	result["body_tubes"] = kit.body_tubes
	result["triangles"] = kit.triangle_count()
	result["vertices"] = kit.vertex_count()
	_mesh_cache[cache_key] = result
	return result


## Drops the cached meshes and materials (tests that change the rig or the textures).
static func clear_cache() -> void:
	_mesh_cache.clear()
	_material_cache.clear()


## Removes the fantasy meshes from `skeleton` and builds the soldier on it. Returns the number of mesh instances
## created (the body plus the face parts).
static func build(skeleton: Skeleton3D, outfit_id: String, team_color: Color) -> int:
	# The Rogue file's own meshes, its cape and every held prop (crossbows, knives, the grenade) are bone
	# attachments or skinned meshes under the skeleton; all of them go.
	for child in skeleton.get_children():
		if child is MeshInstance3D or child is BoneAttachment3D:
			child.queue_free()
	var look := look_for_outfit(outfit_id)
	var style: Dictionary = STYLES[look]
	var ctx := {"skeleton": skeleton, "style": style, "team": team_color, "look": look, "mats": {}, "team_mats": [], "count": 0, "attach": {}}
	var data := mesh_data(skeleton, look)
	# Real mesh LOD chain: three separate skinned meshes of the same look, exactly one of them drawn at any distance
	# (visibility ranges). Level 0 is the full body, 1 drops straps and buckles and uses fewer ring segments, 2 is the silhouette.
	var skin := skeleton.create_skin_from_rest_transforms()
	for level in range(LOD_LEVELS):
		var level_data := data if level == 0 else mesh_data(skeleton, look, level)
		var body := MeshInstance3D.new()
		body.name = BODY_NAME if level == 0 else "%s_LOD%d" % [BODY_NAME, level]
		body.mesh = level_data.mesh
		body.skeleton = NodePath("..")
		body.skin = skin
		body.extra_cull_margin = 0.3
		body.visibility_range_begin = 0.0 if level == 0 else float(LOD_RANGES[level - 1])
		body.visibility_range_end = float(LOD_RANGES[level]) if level < LOD_LEVELS - 1 else 0.0
		skeleton.add_child(body)
		var level_kinds: Array = level_data.kinds
		for surface in level_kinds.size():
			match int(level_kinds[surface]):
				0:
					body.set_surface_override_material(surface, _atlas_material(look, style))
				1:
					body.set_surface_override_material(surface, _glow_material(look, style))
				2:
					body.set_surface_override_material(surface, _team_mat(ctx, 0.1, 0.5))
	var kinds: Array = data.kinds
	ctx.count = kinds.size()
	_face(ctx)
	skeleton.set_meta("team_materials", ctx.team_mats)
	return int(ctx.count)


# -- materials -------------------------------------------------------------------------------------------

## The imported texture as it is (VRAM-compressed, with mipmaps: see the committed .import files). Reading it back
## into an ImageTexture would upload it uncompressed again.
static func _load_texture(look: String, kind: String, baked: Dictionary) -> Texture2D:
	var path := "%s%s_%s.png" % [TEXTURE_DIR, look, kind]
	if ResourceLoader.exists(path):
		var loaded := load(path) as Texture2D
		if loaded != null:
			return loaded
	# Not imported yet (a fresh checkout before the first editor import): bake the same texture in memory.
	if baked.is_empty():
		baked.merge(TEXTURES.bake(look, STYLES[look]))
	return ImageTexture.create_from_image(baked[kind])


## The PBR atlas material of a look, shared by all its soldiers: albedo, normal and roughness/metallic maps.
static func _atlas_material(look: String, style: Dictionary) -> StandardMaterial3D:
	var key := "atlas|" + look
	if _material_cache.has(key):
		return _material_cache[key]
	var baked := {}
	var material := StandardMaterial3D.new()
	material.albedo_texture = _load_texture(look, "albedo", baked)
	material.normal_enabled = true
	material.normal_texture = _load_texture(look, "normal", baked)
	material.normal_scale = 0.9
	var rm := _load_texture(look, "rm", baked)
	material.roughness = 1.0
	material.roughness_texture = rm
	material.roughness_texture_channel = BaseMaterial3D.TEXTURE_CHANNEL_GREEN
	material.metallic = 1.0
	material.metallic_texture = rm
	material.metallic_texture_channel = BaseMaterial3D.TEXTURE_CHANNEL_BLUE
	material.metallic_specular = 0.5
	material.ao_enabled = true
	material.ao_texture = rm
	material.ao_texture_channel = BaseMaterial3D.TEXTURE_CHANNEL_RED
	material.ao_light_affect = 0.35
	material.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	_material_cache[key] = material
	return material


static func _glow_material(look: String, style: Dictionary) -> StandardMaterial3D:
	var key := "glow|" + look
	if _material_cache.has(key):
		return _material_cache[key]
	var color: Color = style.goggle
	var material := StandardMaterial3D.new()
	material.albedo_color = color.darkened(0.25)
	material.emission_enabled = true
	material.emission = color
	material.emission_energy_multiplier = 1.3
	material.roughness = 0.3
	_material_cache[key] = material
	return material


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
	_face_part(_ball(ctx, "head", "FaceMouth", 0.026, Vector3(1.5, 0.45, 0.4), Vector3(0.0, 0.07, 0.113), _m(ctx, Color("#4A262E"), 0.0, 0.7)))
	_face_part(_ball(ctx, "head", "FaceTongue", 0.014, Vector3(1.3, 0.6, 0.5), Vector3(0.0, 0.062, 0.117), _m(ctx, Color("#F18A9D"), 0.0, 0.6))).visible = false
	var smile_material := _m(ctx, Color("#2B1318"), 0.0, 0.7)
	smile_material.cull_mode = BaseMaterial3D.CULL_DISABLED
	_face_part(_put(ctx, "head", "FaceSmile", ArrayMesh.new(), Vector3(0.0, 0.074, 0.115), smile_material))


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




# -- face parts and helpers ---------------------------------------------------------------------------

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


## Where parts of `bone` are parented. A BoneAttachment3D overwrites its own transform (scale included) from the
## bone pose on every animation update, so the head's size lives on a plain child node under it: the face parts
## are built in the head's own frame and the skinned head mesh was built at the same scale.
static func _mount(ctx: Dictionary, bone: String) -> Node3D:
	var attachment := _attachment(ctx, bone)
	if bone != "head":
		return attachment
	var scaler := attachment.get_node_or_null(HEAD_SCALE_NODE) as Node3D
	if scaler == null:
		scaler = Node3D.new()
		scaler.name = HEAD_SCALE_NODE
		scaler.scale = Vector3.ONE * float((ctx.style as Dictionary).head)
		attachment.add_child(scaler)
	return scaler


static func _put(ctx: Dictionary, bone: String, part_name: String, mesh: Mesh, position: Vector3, material: Material) -> MeshInstance3D:
	var instance := MeshInstance3D.new()
	instance.name = part_name
	instance.mesh = mesh
	instance.position = position
	instance.material_override = material
	instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	_mount(ctx, bone).add_child(instance)
	ctx.count = int(ctx.count) + 1
	return instance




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


## Re-times the body LOD chain: `scale` 1 = the normal ranges, below 1 = the levels switch closer (low quality). Cheap; only writes on change.
static func set_lod_scale(skeleton: Skeleton3D, scale: float) -> void:
	if skeleton == null:
		return
	for level in range(LOD_LEVELS):
		var body := skeleton.get_node_or_null(BODY_NAME if level == 0 else "%s_LOD%d" % [BODY_NAME, level]) as MeshInstance3D
		if body == null:
			continue
		var begin := 0.0 if level == 0 else float(LOD_RANGES[level - 1]) * scale
		var end := float(LOD_RANGES[level]) * scale if level < LOD_LEVELS - 1 else 0.0
		if not is_equal_approx(body.visibility_range_begin, begin):
			body.visibility_range_begin = begin
		if not is_equal_approx(body.visibility_range_end, end):
			body.visibility_range_end = end


## Recolours every team-coloured part (arm bands, chest stripe, pack flag, visor trim, crest) of a built soldier.
static func set_team_color(skeleton: Skeleton3D, color: Color) -> void:
	if skeleton == null or not skeleton.has_meta("team_materials"):
		return
	for material in skeleton.get_meta("team_materials"):
		if material is StandardMaterial3D:
			(material as StandardMaterial3D).albedo_color = color
			(material as StandardMaterial3D).emission = color.darkened(0.4)
