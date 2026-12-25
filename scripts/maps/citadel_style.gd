extends RefCounted
## Look of the Citadel District: tiny procedural pixel textures (no image files) and flat-shaded
## low-poly meshes. Textures are mapped with world-space triplanar UVs, so every box gets the same
## texel density and still merges into one mesh (see static_world_batcher.gd).

const WALL_TEXTURES := preload("res://scripts/maps/wall_textures.gd")
const UI_PLATFORM := preload("res://scripts/ui/ui_platform.gd")

const TEX_SIZE := 32
const GROUND_TEX_SIZE := 128
const GROUND_DARKEN := 0.16

static var _textures: Dictionary = {}
static var _normals: Dictionary = {}
static var _heights: Dictionary = {}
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
	var normal := normal_texture(kind)
	if normal != null:
		material.normal_enabled = true
		material.normal_texture = normal
		material.normal_scale = 0.8 if not is_ground(kind) else 0.6
	if is_ground(kind):
		# Walls keep the crisp pixel look. The ground fills most of the screen, so hard 12 cm pixels
		# and one-pixel grout lines shimmer as you move and tire the eyes: smooth, anisotropic
		# filtering, a matt surface and a slightly darker, calmer tone instead.
		material.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
		material.roughness = 0.97
		material.metallic = 0.0
		material.metallic_specular = 0.2
		material.albedo_color = calm_ground(material.albedo_color)
	elif WALL_TEXTURES.SURFACE_KINDS.has(kind):
		# plaster, planks and roof tiles are 128 px generated textures too: soft filtering, no big squares
		material.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	elif has_detail_texture(kind):
		# 64 px/m bricks and 32 px/m ashlar are fine enough to filter softly (mortar and bevels stay readable)
		material.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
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


## Brick, stone and cobble use the 128 px generator in wall_textures.gd (mortar, bond, per-unit variation, baked AO).
static func has_detail_texture(kind: String) -> bool:
	return kind == "brick" or kind == "stone" or kind == "cobble"


## Tangent-space normal map of the detail textures, or null where it is not wanted: phones keep the baked AO and
## highlight but skip the normal map (one texture fewer per surface, cheaper shading).
static func normal_texture(kind: String) -> ImageTexture:
	if not has_detail_texture(kind) or UI_PLATFORM.is_touch():
		return null
	var cached := _normals.get(kind) as ImageTexture
	if cached != null:
		return cached
	texture(kind)
	var created := ImageTexture.create_from_image(WALL_TEXTURES.normal_from_height(_heights[kind], 3.0 if kind != "cobble" else 1.2))
	_normals[kind] = created
	return created


static func texture(kind: String) -> ImageTexture:
	var cached := _textures.get(kind) as ImageTexture
	if cached != null:
		return cached
	if has_detail_texture(kind):
		var generated: Dictionary = WALL_TEXTURES.generate(kind)
		_heights[kind] = generated.height
		var detail := ImageTexture.create_from_image(generated.albedo)
		_textures[kind] = detail
		return detail
	if WALL_TEXTURES.SURFACE_KINDS.has(kind):
		var surface := ImageTexture.create_from_image(WALL_TEXTURES.generate_surface(kind))
		_textures[kind] = surface
		return surface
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


static var _rings: Dictionary = {}


## Flat-shaded 7-sided ring (outer radius 1, height 1, centred like low_cylinder) with a hole of radius `inner`: top, outer and inner walls.
static func low_ring(inner: float) -> ArrayMesh:
	var key := snappedf(inner, 0.001)
	if _rings.has(key):
		return _rings[key]
	var segments := 7
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in range(segments):
		var a0 := TAU * float(i) / float(segments)
		var a1 := TAU * float(i + 1) / float(segments)
		var o0 := Vector3(cos(a0), 0.0, sin(a0))
		var o1 := Vector3(cos(a1), 0.0, sin(a1))
		var top := Vector3(0.0, 0.5, 0.0)
		var bottom := Vector3(0.0, -0.5, 0.0)
		var mid := (o0 + o1).normalized()
		_quad(tool, o0 + top, o1 + top, o1 * inner + top, o0 * inner + top, Vector3.UP)
		_quad(tool, o0 + bottom, o1 + bottom, o1 + top, o0 + top, mid)
		_quad(tool, o0 * inner + bottom, o1 * inner + bottom, o1 * inner + top, o0 * inner + top, -mid)
	var mesh := tool.commit()
	_rings[key] = mesh
	return mesh


## One quad with the given outward normal, wound clockwise seen from outside (Godot's front face).
static func _quad(tool: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, d: Vector3, outward: Vector3) -> void:
	var order := [a, b, c, a, c, d]
	if (b - a).cross(c - a).dot(outward) > 0.0:
		order = [a, c, b, a, d, c]
	tool.set_normal(outward)
	for corner: Vector3 in order:
		tool.add_vertex(corner)


static func _flat(source: PrimitiveMesh) -> ArrayMesh:
	var tool := SurfaceTool.new()
	tool.create_from(source, 0)
	tool.deindex()
	tool.generate_normals()
	return tool.commit()
