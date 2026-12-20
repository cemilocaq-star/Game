extends RefCounted
## Procedural brick, stone and cobble textures for the Citadel (IP-5). Pure functions, no state, no files.
##
## Every texture is a 128 px tile that repeats seamlessly (all periods divide 128) and is mapped with the
## world-space triplanar UVs set up in citadel_style.gd, so a wall course is always the same size in metres:
##   brick   2 m tile -> 64 px/m: 0.50 x 0.25 m bricks, 6 cm mortar, running bond (every other course shifted half a brick)
##   stone   4 m tile -> 32 px/m: coursed ashlar, four courses (1.25, 1.00, 0.875, 0.875 m) of unequal blocks, 6 cm joints
##   cobble  4 m tile -> 32 px/m: 1 m slabs in staggered rows, 9 cm joints (floors)
## Albedo is a neutral grey with a small per-unit hue shift (the palette colour on the material multiplies it), with
## ambient occlusion baked into the joints and a soft top-left highlight on every bevel. A height map is kept and, on
## desktop only, turned into a tangent-space normal map; phones get the baked AO and highlight but no normal map.

const SIZE := 128


## {"albedo": Image (RGB8, mipmapped), "height": PackedFloat32Array (0..1)} for "brick", "stone" or "cobble".
static func generate(kind: String) -> Dictionary:
	var height := PackedFloat32Array()
	height.resize(SIZE * SIZE)
	var tone := PackedColorArray()
	tone.resize(SIZE * SIZE)
	var occlusion := PackedFloat32Array()
	occlusion.resize(SIZE * SIZE)
	for y in range(SIZE):
		for x in range(SIZE):
			var cell := _cell(kind, x, y)
			var index := y * SIZE + x
			height[index] = cell.height
			tone[index] = cell.tone
			occlusion[index] = cell.occlusion
	var image := Image.create(SIZE, SIZE, false, Image.FORMAT_RGB8)
	for y in range(SIZE):
		for x in range(SIZE):
			var index := y * SIZE + x
			# soft light from the top-left: height slope toward the light brightens, away darkens
			var slope := height[_wrap(x - 1, y - 1)] - height[_wrap(x + 1, y + 1)]
			var light := 1.0 + clampf(slope * 0.55, -0.2, 0.2)
			var base: Color = tone[index]
			var shade: float = occlusion[index] * light
			image.set_pixel(x, y, Color(clampf(base.r * shade, 0.0, 1.0), clampf(base.g * shade, 0.0, 1.0), clampf(base.b * shade, 0.0, 1.0)))
	image.generate_mipmaps()
	return {"albedo": image, "height": height}


## Tangent-space normal map (RGB8) from a height map. `strength` is the slope gain; the tile wraps, so it stays seamless.
static func normal_from_height(height: PackedFloat32Array, strength: float) -> Image:
	var image := Image.create(SIZE, SIZE, false, Image.FORMAT_RGB8)
	for y in range(SIZE):
		for x in range(SIZE):
			var dx := (height[_wrap(x + 1, y)] - height[_wrap(x - 1, y)]) * strength
			var dy := (height[_wrap(x, y + 1)] - height[_wrap(x, y - 1)]) * strength
			var normal := Vector3(-dx, dy, 1.0).normalized() # +Y up (OpenGL convention, what Godot expects); image y runs downward
			image.set_pixel(x, y, Color(normal.x * 0.5 + 0.5, normal.y * 0.5 + 0.5, normal.z * 0.5 + 0.5))
	image.generate_mipmaps()
	return image


static func _wrap(x: int, y: int) -> int:
	return posmod(y, SIZE) * SIZE + posmod(x, SIZE)


static func _hash(x: int, y: int, salt: int) -> float:
	var n: int = (x * 374761393 + y * 668265263 + salt * 144665) & 0x7fffffff
	n = ((n ^ (n >> 13)) * 1274126177) & 0x7fffffff
	return float(n % 1024) / 1023.0


## One texel: {height, tone (Color), occlusion}.
static func _cell(kind: String, x: int, y: int) -> Dictionary:
	match kind:
		"brick":
			return _brick(x, y)
		"stone":
			return _stone(x, y)
		_:
			return _cobble(x, y)


## Shared shaping: `inside` is the distance in px from the nearest joint (negative inside the joint).
static func _unit(inside: float, bevel: float, unit_id: int, salt: int, base: float, spread: float, tint: float, joint_tone: float, joint_ao: float, x: int, y: int) -> Dictionary:
	var grain := (_hash(x, y, salt + 3) - 0.5) * 0.05
	if inside < 0.0:
		var mortar_grain := (_hash(x, y, salt + 4) - 0.5) * 0.08
		return {"height": 0.0, "tone": Color(joint_tone + mortar_grain, joint_tone + mortar_grain * 0.9, joint_tone * 0.96 + mortar_grain * 0.8), "occlusion": 1.0}
	var rise := smoothstep(0.0, bevel, inside)
	var unit_level := 0.82 + 0.18 * _hash(unit_id, salt, salt + 1)
	var luma := base + spread * (_hash(unit_id, salt, salt + 2) - 0.5) * 2.0
	var shift := (_hash(unit_id, salt, salt + 5) - 0.5) * 2.0 * tint
	var colour := Color(luma + shift, luma, luma - shift * 0.8)
	var level := rise * unit_level
	var pit := 0.0
	if _hash(x, y, salt + 6) > 0.992:
		pit = 0.22 # small chips and pits on the face
		level -= 0.12
	return {"height": clampf(level, 0.0, 1.0), "tone": Color(colour.r + grain, colour.g + grain, colour.b + grain) * (1.0 - pit), "occlusion": 1.0 - joint_ao * (1.0 - rise)}


static func _brick(x: int, y: int) -> Dictionary:
	const COURSE := 16
	const BRICK := 32
	const JOINT := 2
	var row := y / COURSE
	var shift := 16 if row % 2 == 1 else 0
	var bx := (x + shift) % SIZE % BRICK
	var column := ((x + shift) % SIZE) / BRICK
	var by := y % COURSE
	var dx := minf(float(bx - JOINT) + 0.5, float(BRICK - bx) - 0.5)
	var dy := minf(float(by - JOINT) + 0.5, float(COURSE - by) - 0.5)
	return _unit(minf(dx, dy), 2.5, row * 8 + column, 21, 0.9, 0.07, 0.022, 0.66, 0.34, x, y)


## Four courses of unequal blocks. Block widths in each course sum to 128.
static func _stone(x: int, y: int) -> Dictionary:
	const COURSES := [[0, 40, [48, 40, 40]], [40, 32, [32, 56, 40]], [72, 28, [60, 68]], [100, 28, [36, 44, 48]]]
	for course_index in range(COURSES.size()):
		var course: Array = COURSES[course_index]
		var top: int = course[0]
		var height_px: int = course[1]
		if y < top or y >= top + height_px:
			continue
		var widths: Array = course[2]
		# course c is shifted a little so vertical joints do not line up between courses
		var cursor := (course_index * 19) % SIZE
		var local_x := posmod(x - cursor, SIZE)
		var start := 0
		for block_index in range(widths.size()):
			var width: int = widths[block_index]
			if local_x < start + width:
				var bx := local_x - start
				var by := y - top
				var dx := minf(float(bx - 2) + 0.5, float(width - bx) - 0.5)
				var dy := minf(float(by - 2) + 0.5, float(height_px - by) - 0.5)
				return _unit(minf(dx, dy), 3.5, course_index * 5 + block_index, 31, 0.86, 0.10, 0.014, 0.62, 0.30, x, y)
			start += width
	return _unit(-1.0, 1.0, 0, 31, 0.0, 0.0, 0.0, 0.62, 0.0, x, y)


static func _cobble(x: int, y: int) -> Dictionary:
	const SLAB := 32
	const JOINT := 3
	var row := y / SLAB
	var shift := 16 if row % 2 == 1 else 0
	var column := ((x + shift) % SIZE) / SLAB
	var bx := (x + shift) % SLAB
	var by := y % SLAB
	var dx := minf(float(bx - JOINT) + 0.5, float(SLAB - bx) - 0.5)
	var dy := minf(float(by - JOINT) + 0.5, float(SLAB - by) - 0.5)
	# calm floor: low contrast so the large ground area does not shimmer (see citadel_style.gd)
	return _unit(minf(dx, dy), 4.0, row * 4 + column, 41, 0.87, 0.045, 0.012, 0.74, 0.20, x, y)


## The raised bodies of one tile, as pixel rectangles (Rect2, tile space 0..SIZE, joints excluded), exactly where
## `_brick`, `_stone` and `_cobble` draw a unit. A body may run past the tile edge (it wraps), so a consumer repeats the list
## for neighbouring tiles. relief_visuals.gd builds real geometry from these, so geometry and texture can never disagree.
static func units(kind: String) -> Array[Rect2]:
	var found: Array[Rect2] = []
	match kind:
		"brick":
			for row in range(SIZE / 16):
				var shift := 16 if row % 2 == 1 else 0
				for column in range(4):
					var start := column * 32 - shift + (SIZE if column * 32 - shift < 0 else 0)
					found.append(Rect2(start + 2, row * 16 + 2, 30, 14))
		"stone":
			const COURSES := [[0, 40, [48, 40, 40]], [40, 32, [32, 56, 40]], [72, 28, [60, 68]], [100, 28, [36, 44, 48]]]
			for course_index in range(COURSES.size()):
				var course: Array = COURSES[course_index]
				var cursor := (course_index * 19) % SIZE
				var start := 0
				for width: int in course[2]:
					found.append(Rect2(cursor + start + 2, int(course[0]) + 2, width - 2, int(course[1]) - 2))
					start += width
		_:
			for row in range(SIZE / 32):
				var shift := 16 if row % 2 == 1 else 0
				for column in range(4):
					var start := column * 32 - shift + (SIZE if column * 32 - shift < 0 else 0)
					found.append(Rect2(start + 3, row * 32 + 3, 29, 29))
	return found
