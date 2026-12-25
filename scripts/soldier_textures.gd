extends RefCounted
## Procedural PBR texture atlas of one soldier look: a 4x4 grid of material cells (see soldier_mesh_kit.gd `Cell`)
## with an albedo map (512 px), a tangent-space normal map (512 px, from the same height field) and a
## roughness / metallic map (256 px: G = roughness, B = metallic, R = cavity, used as ambient occlusion).
## The committed .import files next to the PNGs make Godot ship them VRAM-compressed (S3TC on desktop, ETC2 on
## Android) with mipmaps.
##
## tools/art/bake_soldier_textures.gd writes the three images of every look to assets/characters/soldier/ and the
## game loads those files; `bake()` here is also the runtime fallback when a file is missing, so there is one
## implementation. Every cell is one period of its pattern (whole cycle counts, periodic noise) plus a gutter with
## the wrapped copy, so tiles and UV seams of a tube never show.

const GRID := 4
const ALBEDO_SIZE := 512
const RM_SIZE := 256
const GUTTER := 8 ## px of a 512 px atlas; must match soldier_mesh_kit.gd UV_INSET
const NORMAL_STRENGTH := 2.6

## The look's pattern per cell. camo | jersey | twill | weave | molle | hex | circuit | plate | web | strap |
## leather | glass | brushed | tread | skin | hair | plain
## No high-contrast one-direction ribbing: on a tube lying sideways it read as horizontal stripes.
const PATTERNS := {
	"operator": {"cloth": "camo", "pants": "camo", "armor": "molle", "shell": "camo_small", "trim": "strap", "canvas": "weave"},
	"scout": {"cloth": "jersey", "pants": "twill", "armor": "weave", "shell": "twill", "trim": "strap", "canvas": "weave"},
	"neon": {"cloth": "circuit", "pants": "circuit", "armor": "hex", "shell": "glossy", "trim": "circuit", "canvas": "hex"},
	"ghost": {"cloth": "hex", "pants": "hex", "armor": "weave", "shell": "twill", "trim": "strap", "canvas": "weave"},
	"vanguard": {"cloth": "weave", "pants": "weave", "armor": "plate", "shell": "plate", "trim": "plate", "canvas": "weave"},
	"sentinel": {"cloth": "web", "pants": "twill", "armor": "leather", "shell": "web", "trim": "strap", "canvas": "weave"},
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
	var cell := ALBEDO_SIZE / GRID
	var period := cell - 2 * GUTTER
	var albedo := Image.create(ALBEDO_SIZE, ALBEDO_SIZE, false, Image.FORMAT_RGB8)
	var normal := Image.create(ALBEDO_SIZE, ALBEDO_SIZE, false, Image.FORMAT_RGB8)
	var rm := Image.create(RM_SIZE, RM_SIZE, false, Image.FORMAT_RGB8)
	var tint_map: Array[Color] = []
	tint_map.resize(period * period)
	var height := PackedFloat32Array()
	height.resize(period * period)
	var rough_map := PackedFloat32Array()
	rough_map.resize(period * period)
	var metal_map := PackedFloat32Array()
	metal_map.resize(period * period)
	for index in GRID * GRID:
		# Cells 14 and 15 are unused (glow / team have their own plain materials); keep them neutral grey.
		var used := index < CELL_KEYS.size()
		var key: String = CELL_KEYS[index] if used else ""
		var pattern: String = patterns.get(key, _default_pattern(key))
		var base: Color = colors[index] if used else Color(0.5, 0.5, 0.5)
		for y in period:
			for x in period:
				var at := y * period + x
				if not used:
					tint_map[at] = base
					height[at] = 0.5
					rough_map[at] = 0.8
					metal_map[at] = 0.0
					continue
				var u := (float(x) + 0.5) / float(period)
				var v := (float(y) + 0.5) / float(period)
				var s := _sample(pattern, u, v, index)
				# A soft large-scale wear mottle, so a flat area is not one single colour.
				var wear := 1.0 + (_fbm(u, v, 3, index * 17 + 101) - 0.5) * (0.04 if key == "skin" else 0.14)
				var tint: float = float(s[0]) * wear
				var color := Color(clampf(base.r * tint, 0.0, 1.0), clampf(base.g * tint, 0.0, 1.0), clampf(base.b * tint, 0.0, 1.0), 1.0)
				if s[4] != null:
					color = _mix(color, s[4] as Color, float(s[5]))
				tint_map[at] = color
				height[at] = s[1]
				rough_map[at] = clampf(float(BASE_ROUGHNESS[index]) + float(s[2]), 0.04, 1.0)
				metal_map[at] = clampf(float(BASE_METAL[index]) + float(s[3]), 0.0, 1.0)
		var ox := (index % GRID) * cell
		var oy := (index / GRID) * cell
		for py in cell:
			var y := posmod(py - GUTTER, period)
			for px in cell:
				var x := posmod(px - GUTTER, period)
				var at := y * period + x
				albedo.set_pixel(ox + px, oy + py, tint_map[at])
				var dx_h := height[y * period + posmod(x + 1, period)] - height[y * period + posmod(x - 1, period)]
				var dy_h := height[posmod(y + 1, period) * period + x] - height[posmod(y - 1, period) * period + x]
				var n := Vector3(-dx_h * NORMAL_STRENGTH, -dy_h * NORMAL_STRENGTH, 1.0).normalized()
				normal.set_pixel(ox + px, oy + py, Color(n.x * 0.5 + 0.5, n.y * 0.5 + 0.5, n.z * 0.5 + 0.5))
				if px % 2 == 0 and py % 2 == 0:
					var cavity := clampf(0.85 + (height[at] - 0.5) * 0.5, 0.6, 1.0)
					rm.set_pixel((ox + px) / 2, (oy + py) / 2, Color(cavity, rough_map[at], metal_map[at]))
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
			return "strap"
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


## Value noise that repeats every `period` lattice cells over u, v in [0, 1). `period_v` (default: the same)
## stretches it into streaks while still tiling.
static func _noise(u: float, v: float, period: int, seed_value: int, period_v: int = 0) -> float:
	var rows := period if period_v <= 0 else period_v
	var x := u * float(period)
	var y := v * float(rows)
	var xi := int(floorf(x))
	var yi := int(floorf(y))
	var fx := x - float(xi)
	var fy := y - float(yi)
	fx = fx * fx * (3.0 - 2.0 * fx)
	fy = fy * fy * (3.0 - 2.0 * fy)
	var x0 := posmod(xi, period)
	var x1 := posmod(xi + 1, period)
	var y0 := posmod(yi, rows)
	var y1 := posmod(yi + 1, rows)
	var a := lerpf(_hash(x0, y0, seed_value), _hash(x1, y0, seed_value), fx)
	var b := lerpf(_hash(x0, y1, seed_value), _hash(x1, y1, seed_value), fx)
	return lerpf(a, b, fy)


static func _fbm(u: float, v: float, period: int, seed_value: int) -> float:
	return _noise(u, v, period, seed_value) * 0.6 + _noise(u, v, period * 2, seed_value + 7) * 0.28 + _noise(u, v, period * 4, seed_value + 13) * 0.12


## One texel of one pattern: [tint multiplier, height, roughness delta, metallic delta, override colour or null,
## override amount]. One cell covers soldier_mesh_kit.gd TILE metres; no pattern period is under 7 texels.
static func _sample(pattern: String, u: float, v: float, cell_index: int) -> Array:
	var seed_value := cell_index * 31 + 5
	var fine := _noise(u, v, 28, seed_value) - 0.5
	match pattern:
		"camo", "camo_small":
			var scale := 3 if pattern == "camo" else 4
			var n := _fbm(u, v, scale, seed_value)
			var tint := lerpf(0.76, 1.0, smoothstep(0.40, 0.43, n))
			tint = lerpf(tint, 1.24, smoothstep(0.56, 0.59, n))
			tint = lerpf(tint, 1.42, smoothstep(0.70, 0.73, n))
			var threads := 0.5 + 0.5 * sin(u * TAU * 26.0) * sin(v * TAU * 26.0)
			return [tint * (0.97 + fine * 0.06), 0.45 + threads * 0.1, 0.0, 0.0, null, 0.0]
		"jersey":
			var stripe := 0.5 + 0.5 * sin(v * TAU * 5.0)
			var knit := 0.5 + 0.5 * sin(u * TAU * 28.0) * sin(v * TAU * 26.0)
			return [(0.9 + stripe * 0.18) * (0.98 + fine * 0.04), 0.45 + knit * 0.1, 0.0, 0.0, Color("#E24B3C") if stripe > 0.86 else null, 0.8]
		"twill":
			var d := 0.5 + 0.5 * sin((u + v) * TAU * 22.0)
			return [0.97 + d * 0.04 + fine * 0.05, 0.43 + d * 0.14, 0.0, 0.0, null, 0.0]
		"weave", "strap":
			var cycles := 26.0 if pattern == "weave" else 30.0
			var weave := sin(u * TAU * cycles) * sin(v * TAU * cycles)
			return [0.98 + weave * 0.035 + fine * 0.07, 0.5 + weave * 0.1, 0.0, 0.0, null, 0.0]
		"molle":
			var row := 0.5 + 0.5 * sin(v * TAU * 5.0)
			var loops := 0.5 + 0.5 * sin(u * TAU * 8.0)
			var slot := smoothstep(0.72, 0.88, row)
			return [lerpf(1.04, 0.8, slot) * (0.96 + fine * 0.08), 0.4 + slot * (0.28 if loops > 0.5 else -0.1), 0.0, 0.0, null, 0.0]
		"hex":
			var hx := u * 12.0
			var hy := v * 14.0
			var row_index := floorf(hy)
			var shifted := hx + (0.5 if int(row_index) % 2 == 1 else 0.0)
			var fx2 := absf(fposmod(shifted, 1.0) - 0.5)
			var fy2 := absf(fposmod(hy, 1.0) - 0.5)
			var edge := maxf(fx2 * 1.732 + fy2, fy2 * 2.0) > 0.9 or fx2 > 0.45
			return [0.84 if edge else 1.0 + fine * 0.08, 0.35 if edge else 0.6, 0.0, 0.0 if edge else 0.08, null, 0.0]
		"circuit":
			# Sparse offset traces with solder dots, not a full window grid.
			var column := int(floorf(u * 4.0))
			var lane := int(floorf(v * 4.0))
			var gx := absf(fposmod(u * 4.0, 1.0) - 0.5)
			var gy := absf(fposmod(v * 4.0, 1.0) - 0.5)
			var across := gy < 0.05 and _hash(column, lane, seed_value) > 0.45
			var down := gx < 0.05 and _hash(column, lane, seed_value + 1) > 0.55
			var via := gx * gx + gy * gy < 0.012
			var trace := across or down or via
			return [0.96 + fine * 0.08, 0.72 if trace else 0.45, -0.1 if trace else 0.0, 0.2 if trace else 0.0, Color("#2FD8F0") if trace else null, 0.35]
		"plate":
			var streak := _noise(u, v, 18, seed_value, 4)
			var scratch := _noise(u, v, 6, seed_value + 3, 28)
			var rivet_x := fposmod(u * 2.0 + 0.5, 1.0) - 0.5
			var rivet_y := fposmod(v * 2.0 + 0.5, 1.0) - 0.5
			var rivet := rivet_x * rivet_x + rivet_y * rivet_y < 0.006
			return [(0.9 + streak * 0.16 + (0.1 if scratch > 0.8 else 0.0)) * (1.12 if rivet else 1.0), 0.8 if rivet else 0.45 + streak * 0.1, -0.1 if rivet or scratch > 0.8 else 0.04, 0.12, null, 0.0]
		"web":
			var diag1 := absf(fposmod((u + v) * 4.0, 1.0) - 0.5)
			var diag2 := absf(fposmod((u - v) * 4.0, 1.0) - 0.5)
			var thread := maxf(smoothstep(0.42, 0.47, diag1), smoothstep(0.42, 0.47, diag2))
			return [lerpf(0.94 + fine * 0.06, 1.26, thread), 0.4 + thread * 0.35, 0.0, 0.0, null, 0.0]
		"leather":
			var grain := _noise(u, v, 20, seed_value) - 0.5
			return [0.92 + grain * 0.2, 0.5 + grain * 0.5, -0.1, 0.0, null, 0.0]
		"glass":
			var shine := 0.5 + 0.5 * sin((u + v) * TAU)
			return [0.85 + shine * 0.5, 0.5, -0.04, 0.0, null, 0.0]
		"brushed":
			var brush := _noise(u, v, 3, seed_value, 40) - 0.5
			return [0.94 + brush * 0.25, 0.5 + brush * 0.25, brush * 0.2, 0.0, null, 0.0]
		"tread":
			var grip := _noise(u, v, 20, seed_value) - 0.5
			return [0.94 + grip * 0.14 + fine * 0.06, 0.5 + grip * 0.5, 0.0, 0.0, null, 0.0]
		"skin":
			var freckle := _noise(u, v, 18, seed_value) > 0.86
			return [0.98 + fine * 0.05 - (0.05 if freckle else 0.0), 0.5 + fine * 0.15, 0.0, 0.0, null, 0.0]
		"hair":
			var strand := 0.5 + 0.5 * sin(u * TAU * 14.0 + _noise(u, v, 6, seed_value) * 5.0)
			return [0.82 + strand * 0.32, 0.3 + strand * 0.45, 0.0, 0.0, null, 0.0]
		"glossy":
			return [0.97 + fine * 0.04, 0.5, -0.38, 0.1, null, 0.0]
	return [0.97 + fine * 0.07, 0.5 + fine * 0.25, 0.0, 0.0, null, 0.0]
