extends RefCounted
## Look of the Citadel District: tiny procedural pixel textures (no image files) and flat-shaded
## low-poly meshes. Textures are mapped with world-space triplanar UVs, so every box gets the same
## texel density and still batches into a MultiMesh (see static_world_batcher.gd).

const TEX_SIZE := 32
const GROUND_TEX_SIZE := 128
const GROUND_DARKEN := 0.16

static var _textures: Dictionary = {}
static var _sphere: ArrayMesh
static var _cylinder: ArrayMesh


## Metres covered by one texture repeat (a 32 px tile), per surface kind.
static func tile_metres(kind: String) -> float:
	match kind:
		"stone":
			return 4.0
		"cobble":
			return 4.0
		"brick":
			return 2.0
		"wood":
			return 2.0
		"tile":
			return 2.0
		_:
			return 4.0


## Applies the texture of `kind` to a material (empty kind leaves it plain).
static func texture_material(material: StandardMaterial3D, kind: String) -> void:
	if kind.is_empty():
		return
	material.albedo_texture = texture(kind)
	material.uv1_triplanar = true
	material.uv1_world_triplanar = true
	material.uv1_triplanar_sharpness = 6.0
	var scale_value := 1.0 / tile_metres(kind)
	material.uv1_scale = Vector3(scale_value, scale_value, scale_value)
	if is_ground(kind):
		# Walls keep the crisp pixel look. The ground fills most of the screen, so hard 12 cm pixels
		# and one-pixel grout lines shimmer as you move and tire the eyes: smooth, anisotropic
		# filtering, a matt surface and a slightly darker, calmer tone instead.
		material.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
		material.roughness = 0.97
		material.metallic = 0.0
		material.metallic_specular = 0.2
		material.albedo_color = calm_ground(material.albedo_color)
	else:
		material.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST_WITH_MIPMAPS


static func is_ground(kind: String) -> bool:
	return kind == "cobble" or kind == "ground"


## Ground tone: a little darker and less saturated than the palette colour, so large pale areas
## do not glare in the sun.
static func calm_ground(color: Color) -> Color:
	var grey := color.get_luminance()
	var toned := color.lerp(Color(grey, grey, grey), 0.12).darkened(GROUND_DARKEN)
	toned.a = color.a
	return toned


static func texture(kind: String) -> ImageTexture:
	var cached := _textures.get(kind) as ImageTexture
	if cached != null:
		return cached
	# Ground is seen close up and everywhere, so it gets four times the detail (128 px per 4 m).
	var size := GROUND_TEX_SIZE if is_ground(kind) else TEX_SIZE
	var image := Image.create(size, size, false, Image.FORMAT_RGB8)
	for y in range(size):
		for x in range(size):
			var v := clampf(_shade_ground(kind, x, y) if is_ground(kind) else _shade(kind, x, y), 0.0, 1.0)
			image.set_pixel(x, y, Color(v, v, v))
	image.generate_mipmaps()
	var created := ImageTexture.create_from_image(image)
	_textures[kind] = created
	return created


static func _hash(x: int, y: int, salt: int) -> float:
	var n: int = (x * 374761393 + y * 668265263 + salt * 144665) & 0x7fffffff
	n = ((n ^ (n >> 13)) * 1274126177) & 0x7fffffff
	return float(n % 1024) / 1023.0


## Brightness of one ground texel on the 128 px tile: 32 px (1 m) slabs, softly shaded joints, fine
## grain and the odd chip. Contrast stays low on purpose; the detail is for the eye close to the
## ground, not for the far view.
static func _shade_ground(kind: String, x: int, y: int) -> float:
	var grain := (_hash(x, y, 11) - 0.5) * 0.07
	var chip := -0.07 if _hash(x, y, 12) > 0.988 else 0.0
	if kind == "cobble":
		var off := 16 if (y / 32) % 2 == 1 else 0
		var bx := (x + off) % 32
		var by := y % 32
		var edge := mini(mini(bx, 31 - bx), mini(by, 31 - by))
		var joint := 1.0 - smoothstep(0.0, 3.5, float(edge))
		var slab := 0.87 + 0.09 * _hash((x + off) / 32, y / 32, 13)
		# a faint gradient across each slab so no two look stamped from the same mould
		slab += (float(bx) / 31.0 - 0.5) * 0.03 * (_hash((x + off) / 32, y / 32, 14) - 0.5) * 4.0
		return slab - 0.13 * joint + grain + chip
	# "ground": packed earth and sand, soft patches plus grain
	var patch := _hash(x / 8, y / 8, 15)
	var patch2 := _hash(x / 16, y / 16, 16)
	return 0.9 + 0.04 * patch + 0.04 * patch2 + grain * 0.9 + chip


## Brightness of one texel. The pattern repeats seamlessly because every period divides 32.
static func _shade(kind: String, x: int, y: int) -> float:
	var noise := (_hash(x, y, 7) - 0.5) * 0.05
	match kind:
		"stone": # running-bond blocks 16 x 8 px
			var off := 8 if (y / 8) % 2 == 1 else 0
			var bx := (x + off) % 16
			var by := y % 8
			if bx == 0 or by == 0:
				return 0.66
			return 0.86 + 0.14 * _hash((x + off) / 16, y / 8, 1) + noise
		"brick": # 8 x 4 px bricks
			var off_b := 4 if (y / 4) % 2 == 1 else 0
			if (x + off_b) % 8 == 0 or y % 4 == 0:
				return 0.7
			return 0.84 + 0.16 * _hash((x + off_b) / 8, y / 4, 2) + noise
		"cobble": # 8 x 8 px stones, every other row shifted
			var off_c := 4 if (y / 8) % 2 == 1 else 0
			if (x + off_c) % 8 == 0 or y % 8 == 0:
				return 0.8
			return 0.86 + 0.1 * _hash((x + off_c) / 8, y / 8, 3) + noise
		"wood": # vertical planks, 8 px wide
			if x % 8 == 0:
				return 0.6
			return 0.86 + 0.1 * _hash(x / 8, y / 6, 4) + noise
		"tile": # roof tiles, 16 x 8 px with a shadow line under each row
			var off_t := 8 if (y / 8) % 2 == 1 else 0
			if y % 8 == 7:
				return 0.68
			if (x + off_t) % 16 == 0:
				return 0.8
			return 0.9 + 0.1 * _hash((x + off_t) / 16, y / 8, 5) + noise
		"plaster": # soft speckle
			var speck := _hash(x, y, 6)
			return 0.8 if speck > 0.97 else 0.94 + 0.06 * speck
		"leaf": # blotches
			return 0.8 + 0.2 * _hash(x / 3, y / 3, 8)
		_: # "ground"
			return 0.92 + 0.06 * _hash(x, y, 9)


## Unit sphere (radius 0.5), 7 segments x 3 rings, flat shaded. Scale the instance to size it.
static func low_sphere() -> ArrayMesh:
	if _sphere == null:
		var source := SphereMesh.new()
		source.radius = 0.5
		source.height = 1.0
		source.radial_segments = 7
		source.rings = 3
		_sphere = _flat(source)
	return _sphere


## Unit tapered cylinder (radius 1, height 1, top 0.9), 7 sides, flat shaded. Scale (r, h, r).
static func low_cylinder() -> ArrayMesh:
	if _cylinder == null:
		var source := CylinderMesh.new()
		source.top_radius = 0.9
		source.bottom_radius = 1.0
		source.height = 1.0
		source.radial_segments = 7
		source.rings = 1
		_cylinder = _flat(source)
	return _cylinder


static func _flat(source: PrimitiveMesh) -> ArrayMesh:
	var tool := SurfaceTool.new()
	tool.create_from(source, 0)
	tool.deindex()
	tool.generate_normals()
	return tool.commit()
