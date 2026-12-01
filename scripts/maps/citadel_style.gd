extends RefCounted
## Look of the Citadel District: tiny procedural pixel textures (no image files) and flat-shaded
## low-poly meshes. Textures are mapped with world-space triplanar UVs, so every box gets the same
## texel density and still batches into a MultiMesh (see static_world_batcher.gd).

const TEX_SIZE := 32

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
	material.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST_WITH_MIPMAPS


static func texture(kind: String) -> ImageTexture:
	var cached := _textures.get(kind) as ImageTexture
	if cached != null:
		return cached
	var image := Image.create(TEX_SIZE, TEX_SIZE, false, Image.FORMAT_RGB8)
	for y in range(TEX_SIZE):
		for x in range(TEX_SIZE):
			var v := clampf(_shade(kind, x, y), 0.0, 1.0)
			image.set_pixel(x, y, Color(v, v, v))
	image.generate_mipmaps()
	var created := ImageTexture.create_from_image(image)
	_textures[kind] = created
	return created


static func _hash(x: int, y: int, salt: int) -> float:
	var n: int = (x * 374761393 + y * 668265263 + salt * 144665) & 0x7fffffff
	n = ((n ^ (n >> 13)) * 1274126177) & 0x7fffffff
	return float(n % 1024) / 1023.0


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
				return 0.72
			return 0.84 + 0.16 * _hash((x + off_c) / 8, y / 8, 3) + noise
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
			return 0.9 + 0.1 * _hash(x, y, 9)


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
