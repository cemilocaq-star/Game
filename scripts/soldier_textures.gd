extends RefCounted
## Procedural PBR texture atlas of one soldier look: a 4x4 grid of material cells (see soldier_mesh_kit.gd `Cell`)
## with an albedo map (256 px), a tangent-space normal map (256 px, from the same height field) and a
## roughness / metallic map (128 px: G = roughness, B = metallic, R = baked cavity).
##
## tools/art/bake_soldier_textures.gd writes the three images of every look to assets/characters/soldier/ and the
## game loads those files; `bake()` here is also the runtime fallback when a file is missing, so there is one
## implementation. Every cell tiles seamlessly in both directions (noise and patterns are periodic), so the UV
## seam of a tube never shows.

const GRID := 4
const ALBEDO_SIZE := 256
const RM_SIZE := 128
const NORMAL_STRENGTH := 2.2

## The look's pattern per cell. camo | jersey | twill | weave | molle | hex | circuit | plate | web | knit | rib |
## leather | glass | brushed | tread | skin | hair | plain
const PATTERNS := {
	"operator": {"cloth": "camo", "pants": "camo", "armor": "molle", "shell": "camo_small", "trim": "rib", "canvas": "weave"},
	"scout": {"cloth": "jersey", "pants": "twill", "armor": "weave", "shell": "twill", "trim": "knit", "canvas": "weave"},
	"neon": {"cloth": "circuit", "pants": "circuit", "armor": "hex", "shell": "glossy", "trim": "circuit", "canvas": "hex"},
	"ghost": {"cloth": "hex", "pants": "hex", "armor": "weave", "shell": "twill", "trim": "rib", "canvas": "weave"},
	"vanguard": {"cloth": "weave", "pants": "weave", "armor": "plate", "shell": "plate", "trim": "plate", "canvas": "weave"},
	"sentinel": {"cloth": "web", "pants": "twill", "armor": "leather", "shell": "web", "trim": "rib", "canvas": "weave"},
}
## Cell index -> key in the look's pattern table (and in the style colours).
const CELL_KEYS := ["cloth", "pants", "armor", "rubber", "glove", "skin", "metal", "webbing", "shell", "lens", "trim", "canvas", "dark", "hair"]
## Base roughness / metallic per cell: the PBR part. Metals are shiny and conductive, cloth is rough and dielectric.
const BASE_ROUGHNESS := [0.88, 0.86, 0.62, 0.9, 0.7, 0.72, 0.34, 0.8, 0.5, 0.08, 0.78, 0.9, 0.85, 0.8]
const BASE_METAL := [0.0, 0.0, 0.25, 0.0, 0.0, 0.0, 0.92, 0.0, 0.1, 0.0, 0.0, 0.0, 0.0, 0.0]


static func cell_colors(style: Dictionary) -> Array[Color]:
	var vest: Color = style.vest
	if vest.a <= 0.0:
		vest = (style.shirt as Color).darkened(0.35)
	var hair: Color = style.get("hair", Color("#2A2018"))
	var colors: Array[Color] = [
		style.shirt, style.pants, vest, style.boot, style.glove, style.skin, Color("#8C929A"), Color("#1D1E22"),
		style.helmet_color, style.goggle, style.get("trim", style.goggle), (style.shirt as Color).darkened(0.28), Color("#17191E"), hair,
	]
	return colors


## Returns {"albedo": Image, "normal": Image, "rm": Image}.
static func bake(look: String, style: Dictionary) -> Dictionary:
	var colors := cell_colors(style)
	var patterns: Dictionary = PATTERNS.get(look, PATTERNS.operator)
	var size := ALBEDO_SIZE
	var cell := size / GRID
	var albedo := Image.create(size, size, true, Image.FORMAT_RGBA8)
	var height := PackedFloat32Array()
	height.resize(size * size)
	var rm := Image.create(RM_SIZE, RM_SIZE, true, Image.FORMAT_RGBA8)
	var rough_map := PackedFloat32Array()
	rough_map.resize(size * size)
	var metal_map := PackedFloat32Array()
	metal_map.resize(size * size)
	for index in CELL_KEYS.size():
		var key: String = CELL_KEYS[index]
		var pattern: String = patterns.get(key, _default_pattern(key))
		var base: Color = colors[index]
		var ox := (index % GRID) * cell
		var oy := (index / GRID) * cell
		for y in cell:
			for x in cell:
				var u := float(x) / float(cell)
				var v := float(y) / float(cell)
				var s := _sample(pattern, u, v, index)
				var tint: float = s[0]
				var color := Color(clampf(base.r * tint, 0.0, 1.0), clampf(base.g * tint, 0.0, 1.0), clampf(base.b * tint, 0.0, 1.0), 1.0)
				if s[4] != null:
					color = _mix(color, s[4] as Color, float(s[5]))
				var px := ox + x
				var py := oy + y
				albedo.set_pixel(px, py, color)
				height[py * size + px] = s[1]
				rough_map[py * size + px] = clampf(float(BASE_ROUGHNESS[index]) + float(s[2]), 0.04, 1.0)
				metal_map[py * size + px] = clampf(float(BASE_METAL[index]) + float(s[3]), 0.0, 1.0)
	# Cells 14 and 15 are unused (glow / team have their own plain materials); keep them neutral grey.
	for index: int in [14, 15]:
		var ox2 := (index % GRID) * cell
		var oy2 := (index / GRID) * cell
		for y in cell:
			for x in cell:
				albedo.set_pixel(ox2 + x, oy2 + y, Color(0.5, 0.5, 0.5))
				height[(oy2 + y) * size + ox2 + x] = 0.5
				rough_map[(oy2 + y) * size + ox2 + x] = 0.8
	var normal := Image.create(size, size, true, Image.FORMAT_RGBA8)
	for y in size:
		for x in size:
			# Central differences, wrapped inside the cell so cell borders stay flat-shaded and do not leak.
			var cx := x / cell
			var cy := y / cell
			var lx := cx * cell + posmod(x - 1 - cx * cell, cell)
			var rx := cx * cell + posmod(x + 1 - cx * cell, cell)
			var uy := cy * cell + posmod(y - 1 - cy * cell, cell)
			var dy := cy * cell + posmod(y + 1 - cy * cell, cell)
			var dx_h := height[y * size + rx] - height[y * size + lx]
			var dy_h := height[dy * size + x] - height[uy * size + x]
			var n := Vector3(-dx_h * NORMAL_STRENGTH, -dy_h * NORMAL_STRENGTH, 1.0).normalized()
			normal.set_pixel(x, y, Color(n.x * 0.5 + 0.5, n.y * 0.5 + 0.5, n.z * 0.5 + 0.5, 1.0))
	for y in RM_SIZE:
		for x in RM_SIZE:
			var sx := x * 2
			var sy := y * 2
			var cavity := clampf(0.5 + (height[sy * size + sx] - 0.5) * 1.2, 0.35, 1.0)
			rm.set_pixel(x, y, Color(cavity, rough_map[sy * size + sx], metal_map[sy * size + sx], 1.0))
	albedo.generate_mipmaps()
	normal.generate_mipmaps()
	rm.generate_mipmaps()
	return {"albedo": albedo, "normal": normal, "rm": rm}


static func _mix(a: Color, b: Color, amount: float) -> Color:
	return a.lerp(b, clampf(amount, 0.0, 1.0))


static func _default_pattern(key: String) -> String:
	match key:
		"rubber":
			return "tread"
		"glove":
			return "leather"
		"skin":
			return "skin"
		"metal":
			return "brushed"
		"webbing":
			return "rib"
		"lens":
			return "glass"
		"hair":
			return "hair"
		"dark":
			return "weave"
		"shell":
			return "plain"
		"armor":
			return "weave"
	return "twill"


# -- noise ---------------------------------------------------------------------------------------------

static func _hash(x: int, y: int, seed_value: int) -> float:
	var h := x * 374761393 + y * 668265263 + seed_value * 1442695041
	h = (h ^ (h >> 13)) * 1274126177
	h = h ^ (h >> 16)
	return float(h & 0xffff) / 65535.0


## Value noise that repeats every `period` lattice cells over u, v in [0, 1).
static func _noise(u: float, v: float, period: int, seed_value: int) -> float:
	var x := u * float(period)
	var y := v * float(period)
	var xi := int(floorf(x))
	var yi := int(floorf(y))
	var fx := x - float(xi)
	var fy := y - float(yi)
	fx = fx * fx * (3.0 - 2.0 * fx)
	fy = fy * fy * (3.0 - 2.0 * fy)
	var x0 := posmod(xi, period)
	var x1 := posmod(xi + 1, period)
	var y0 := posmod(yi, period)
	var y1 := posmod(yi + 1, period)
	var a := lerpf(_hash(x0, y0, seed_value), _hash(x1, y0, seed_value), fx)
	var b := lerpf(_hash(x0, y1, seed_value), _hash(x1, y1, seed_value), fx)
	return lerpf(a, b, fy)


static func _fbm(u: float, v: float, period: int, seed_value: int) -> float:
	return _noise(u, v, period, seed_value) * 0.6 + _noise(u, v, period * 2, seed_value + 7) * 0.28 + _noise(u, v, period * 4, seed_value + 13) * 0.12


## One texel of one pattern: [tint multiplier, height, roughness delta, metallic delta, override colour or null,
## override amount].
static func _sample(pattern: String, u: float, v: float, cell_index: int) -> Array:
	var seed_value := cell_index * 31 + 5
	var fine := _noise(u, v, 32, seed_value) - 0.5
	match pattern:
		"camo", "camo_small":
			var scale := 3 if pattern == "camo" else 4
			var n := _fbm(u, v, scale, seed_value)
			var tint := 0.78 if n < 0.42 else (1.0 if n < 0.58 else (1.22 if n < 0.72 else 1.4))
			var threads := 0.5 + 0.5 * sin(u * TAU * 32.0) * sin(v * TAU * 32.0)
			return [tint * (0.96 + fine * 0.08), threads * 0.35, 0.0, 0.0, null, 0.0]
		"jersey":
			var stripe := 0.5 + 0.5 * sin(v * TAU * 5.0)
			var knit := 0.5 + 0.5 * sin(u * TAU * 32.0) * sin(v * TAU * 32.0)
			return [(0.86 + stripe * 0.26) * (0.96 + fine * 0.06), knit * 0.3, 0.0, 0.0, Color("#E24B3C") if stripe > 0.88 else null, 0.8]
		"twill":
			var d := 0.5 + 0.5 * sin((u + v) * TAU * 28.0)
			return [0.92 + d * 0.1 + fine * 0.06, d * 0.4, 0.0, 0.0, null, 0.0]
		"weave":
			var wx := 0.5 + 0.5 * sin(u * TAU * 24.0)
			var wy := 0.5 + 0.5 * sin(v * TAU * 24.0)
			return [0.84 + 0.2 * maxf(wx, wy) + fine * 0.06, maxf(wx, wy) * 0.5, 0.0, 0.0, null, 0.0]
		"molle":
			var row := 0.5 + 0.5 * sin(v * TAU * 6.0)
			var loops := 0.5 + 0.5 * sin(u * TAU * 12.0)
			var slot := row > 0.82
			return [(0.76 if slot else 1.0) * (0.95 + fine * 0.1), 0.65 if slot and loops > 0.5 else 0.3, 0.0, 0.0, null, 0.0]
		"hex":
			var hx := u * 8.0
			var hy := v * 8.0 * 1.1547
			var row_index := floorf(hy)
			var shifted := hx + (0.5 if int(row_index) % 2 == 1 else 0.0)
			var fx2 := absf(fposmod(shifted, 1.0) - 0.5)
			var fy2 := absf(fposmod(hy, 1.0) - 0.5)
			var edge := maxf(fx2 * 1.732 + fy2, fy2 * 2.0) > 0.92 or fx2 > 0.47
			return [0.78 if edge else 1.0 + fine * 0.08, 0.2 if edge else 0.7, 0.0, 0.08 if not edge else 0.0, null, 0.0]
		"circuit":
			var gx := absf(fposmod(u * 8.0, 1.0) - 0.5)
			var gy := absf(fposmod(v * 8.0, 1.0) - 0.5)
			var trace := gx > 0.46 or gy > 0.46
			var via := gx > 0.36 and gy > 0.36
			var glow_color := Color("#2FD8F0")
			return [0.9 + fine * 0.06, 0.8 if trace else 0.4, -0.1 if trace else 0.0, 0.2 if trace else 0.0, glow_color if (trace and not via) else null, 0.28]
		"plate":
			var streak := _noise(u, v * 0.25, 24, seed_value)
			var scratch := _noise(u * 0.5, v, 48, seed_value + 3)
			var rivet_x := fposmod(u * 4.0, 1.0) - 0.5
			var rivet_y := fposmod(v * 4.0, 1.0) - 0.5
			var rivet := rivet_x * rivet_x + rivet_y * rivet_y < 0.012 and (absf(rivet_x) > 0.15 or absf(rivet_y) > 0.15 or true)
			var edge_dark := 0.0
			if v < 0.06 or v > 0.94 or u < 0.04 or u > 0.96:
				edge_dark = 0.22
			return [(0.84 + streak * 0.22 + (0.12 if scratch > 0.78 else 0.0) - edge_dark) * (1.12 if rivet else 1.0), 0.9 if rivet else 0.4 + streak * 0.2, -0.1 if rivet else 0.05, 0.12, null, 0.0]
		"web":
			var diag1 := absf(fposmod((u + v) * 6.0, 1.0) - 0.5)
			var diag2 := absf(fposmod((u - v) * 6.0, 1.0) - 0.5)
			var thread := diag1 > 0.45 or diag2 > 0.45
			return [1.28 if thread else 0.92 + fine * 0.06, 0.8 if thread else 0.4, 0.0, 0.0, null, 0.0]
		"knit":
			var k := 0.5 + 0.5 * sin(u * TAU * 16.0)
			var l := 0.5 + 0.5 * sin((v + 0.5 * k) * TAU * 16.0)
			return [0.82 + 0.3 * l, 0.3 + 0.6 * l, 0.0, 0.0, null, 0.0]
		"rib":
			var r := 0.5 + 0.5 * sin(u * TAU * 20.0)
			return [0.8 + 0.28 * r + fine * 0.05, r * 0.7, 0.0, 0.0, null, 0.0]
		"leather":
			var grain := _noise(u, v, 24, seed_value) - 0.5
			var seam_h := absf(fposmod(v * 2.0, 1.0) - 0.5) > 0.47
			return [0.88 + grain * 0.3 - (0.2 if seam_h else 0.0), 0.5 + grain * 0.8 - (0.4 if seam_h else 0.0), -0.1, 0.0, null, 0.0]
		"glass":
			var shine := 0.5 + 0.5 * sin((u + v) * TAU)
			return [0.85 + shine * 0.5, 0.5, -0.04, 0.0, null, 0.0]
		"brushed":
			var brush := _noise(u * 0.1, v, 64, seed_value) - 0.5
			return [0.9 + brush * 0.4, 0.5 + brush * 0.4, brush * 0.2, 0.0, null, 0.0]
		"tread":
			var bump := 0.5 + 0.5 * sin(v * TAU * 10.0) * sin(u * TAU * 10.0)
			return [0.7 + 0.3 * bump + fine * 0.1, bump, 0.0, 0.0, null, 0.0]
		"skin":
			var freckle := _noise(u, v, 20, seed_value) > 0.86
			return [0.97 + fine * 0.07 - (0.08 if freckle else 0.0), 0.5 + fine * 0.3, 0.0, 0.0, null, 0.0]
		"hair":
			var strand := 0.5 + 0.5 * sin(u * TAU * 40.0 + _noise(u, v, 8, seed_value) * 6.0)
			return [0.7 + strand * 0.5, strand, 0.0, 0.0, null, 0.0]
		"glossy":
			return [0.95 + fine * 0.05, 0.5, -0.38, 0.1, null, 0.0]
	return [0.96 + fine * 0.08, 0.5 + fine * 0.5, 0.0, 0.0, null, 0.0]
