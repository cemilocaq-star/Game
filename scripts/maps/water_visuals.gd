extends RefCounted
## Water for the Citadel (IP-6), applied to the finished map on the client only.
##
## * canal, fountain basin and well surfaces get the flowing water shader (shaders/water_surface.gdshader);
## * a falling sheet with a landing splash runs from the fountain crown into the basin, and a small overflow sheet falls
##   over the canal weir; both use shaders/waterfall.gdshader + water_splash.gdshader.
## Everything is a MeshInstance3D with a ShaderMaterial: no collision, no particles, no light, no screen or depth textures, so the
## phone profile is the same set of nodes (only the water surface's derivative bump is switched off). Nothing here is read by gameplay;
## there is no damage or drowning zone in the map and none is added.
## Pieces that already have a script-free ShaderMaterial are skipped by static_world_batcher.gd, so the water stays out of the merge.

const SURFACE_SHADER := preload("res://shaders/water_surface.gdshader")
const FALL_SHADER := preload("res://shaders/waterfall.gdshader")
const SPLASH_SHADER := preload("res://shaders/water_splash.gdshader")
const UI_PLATFORM := preload("res://scripts/ui/ui_platform.gd")

const NOISE_SIZE := 64
const FAR_PREFIX := "LodFar_"
const RIPPLE_SHARE := 0.6
const ROOT_NAME := "WaterVisuals"
## Surfaces by node-name prefix: flow in m/s (world x, z), noise repeats per metre, foam width in metres.
const SURFACES := {
	"CanalWater": {"flow": Vector2(0.9, 0.0), "scale": 0.30, "foam": 0.35, "fade": 1.3},
	"FountWater": {"flow": Vector2(0.10, 0.06), "scale": 0.45, "foam": 0.45, "fade": 1.0},
	"WellWater": {"flow": Vector2(0.03, 0.02), "scale": 0.7, "foam": 0.18, "fade": 0.5},
}
## Fountain cascade: sheet from just under the crown to the basin surface, and the splash disc where it lands.
const CASCADE_TOP := Vector3(0.0, 3.12, 0.0)
const CASCADE_TOP_RADIUS := 0.60
const CASCADE_BOTTOM_Y := 0.97
const CASCADE_BOTTOM_RADIUS := 1.05
const CASCADE_SEGMENTS := 16
const SPLASH_RADIUS := 1.75
## Canal weir: crest and overflow.
const WEIR_CREST := Vector3(0.0, -1.385, -39.5)
const WEIR_WIDTH := 4.6
const WEIR_HALF_LENGTH := 0.7
const WEIR_DROP := 0.22

static var _noise: ImageTexture
static var _waves: ImageTexture
const WAVE_SIZE := 128


## Tileable two-channel value noise (R and G independent), 64 px, built once.
static func noise_texture() -> ImageTexture:
	if _noise == null:
		var cells := 8
		var grid: Array = []
		for channel in range(2):
			var values := PackedFloat32Array()
			values.resize(cells * cells)
			for i in range(cells * cells):
				values[i] = _hash(i % cells, i / cells, channel * 17 + 3)
			grid.append(values)
		var image := Image.create(NOISE_SIZE, NOISE_SIZE, false, Image.FORMAT_RGB8)
		var cell_px := float(NOISE_SIZE) / float(cells)
		for y in range(NOISE_SIZE):
			for x in range(NOISE_SIZE):
				var fx := float(x) / cell_px
				var fy := float(y) / cell_px
				var x0 := int(floor(fx))
				var y0 := int(floor(fy))
				var tx := smoothstep(0.0, 1.0, fx - x0)
				var ty := smoothstep(0.0, 1.0, fy - y0)
				var channels: Array[float] = []
				for channel in range(2):
					var v: PackedFloat32Array = grid[channel]
					var a := v[(y0 % cells) * cells + (x0 % cells)]
					var b := v[(y0 % cells) * cells + ((x0 + 1) % cells)]
					var c := v[((y0 + 1) % cells) * cells + (x0 % cells)]
					var d := v[((y0 + 1) % cells) * cells + ((x0 + 1) % cells)]
					channels.append(lerpf(lerpf(a, b, tx), lerpf(c, d, tx), ty))
				image.set_pixel(x, y, Color(channels[0], channels[1], 0.5))
		image.generate_mipmaps()
		_noise = ImageTexture.create_from_image(image)
	return _noise


## Tileable wave map for the surface shader: RG = normal tilt (0.5 flat), B = height. Three octaves of periodic value noise
## (4, 8 and 16 cells per tile), built once. Seamless: every octave wraps, and so do the finite differences.
static func wave_texture() -> ImageTexture:
	if _waves == null:
		var height := PackedFloat32Array()
		height.resize(WAVE_SIZE * WAVE_SIZE)
		var octaves := [[4, 1.0, 5], [8, 0.5, 11], [16, 0.25, 23]]
		var total := 0.0
		for octave: Array in octaves:
			total += float(octave[1])
			var cells: int = octave[0]
			var grid := PackedFloat32Array()
			grid.resize(cells * cells)
			for i in range(cells * cells):
				grid[i] = _hash(i % cells, i / cells, int(octave[2]))
			var cell_px := float(WAVE_SIZE) / float(cells)
			for y in range(WAVE_SIZE):
				for x in range(WAVE_SIZE):
					var fx := float(x) / cell_px
					var fy := float(y) / cell_px
					var x0 := int(floor(fx))
					var y0 := int(floor(fy))
					var tx := smoothstep(0.0, 1.0, fx - x0)
					var ty := smoothstep(0.0, 1.0, fy - y0)
					var a := grid[(y0 % cells) * cells + (x0 % cells)]
					var b := grid[(y0 % cells) * cells + ((x0 + 1) % cells)]
					var c := grid[((y0 + 1) % cells) * cells + (x0 % cells)]
					var d := grid[((y0 + 1) % cells) * cells + ((x0 + 1) % cells)]
					height[y * WAVE_SIZE + x] += lerpf(lerpf(a, b, tx), lerpf(c, d, tx), ty) * float(octave[1])
		for i in range(height.size()):
			height[i] /= total
		var image := Image.create(WAVE_SIZE, WAVE_SIZE, false, Image.FORMAT_RGB8)
		for y in range(WAVE_SIZE):
			for x in range(WAVE_SIZE):
				var dx := height[y * WAVE_SIZE + posmod(x + 1, WAVE_SIZE)] - height[y * WAVE_SIZE + posmod(x - 1, WAVE_SIZE)]
				var dy := height[posmod(y + 1, WAVE_SIZE) * WAVE_SIZE + x] - height[posmod(y - 1, WAVE_SIZE) * WAVE_SIZE + x]
				var tilt := Vector2(-dx, -dy) * 5.0
				image.set_pixel(x, y, Color(clampf(tilt.x * 0.5 + 0.5, 0.0, 1.0), clampf(tilt.y * 0.5 + 0.5, 0.0, 1.0), clampf(height[y * WAVE_SIZE + x], 0.0, 1.0)))
		image.generate_mipmaps()
		_waves = ImageTexture.create_from_image(image)
	return _waves


static func _hash(x: int, y: int, salt: int) -> float:
	var n: int = (x * 374761393 + y * 668265263 + salt * 144665) & 0x7fffffff
	n = ((n ^ (n >> 13)) * 1274126177) & 0x7fffffff
	return float(n % 1024) / 1023.0


## Applies the water look under `map_root`. Returns {"surfaces", "waterfalls", "nodes"}.
## `detail_range` (metres, 0 = off) is the water's LOD chain: the falls, spray discs and foam are not drawn beyond it, and where the
## surface ripple is on (not `phone`) every surface is swapped for a flat twin beyond 60 % of it (same mesh, no ripple, cheaper pixels).
static func apply(map_root: Node3D, phone: bool = UI_PLATFORM.is_touch(), detail_range: float = 0.0) -> Dictionary:
	var old := map_root.get_node_or_null(ROOT_NAME)
	if old != null:
		map_root.remove_child(old)
		old.free()
	var surfaces := 0
	var has_fountain := false
	var has_weir := false
	for node in map_root.find_children("*Water*", "Node3D", true, false):
		if not is_instance_valid(node):
			continue
		var host := node as Node3D
		var prefix := _prefix(host.name)
		if prefix.is_empty():
			continue
		# Twins made by an earlier apply go first, so they are replaced and never stacked.
		for stale in host.get_children():
			if String(stale.name).begins_with(FAR_PREFIX):
				host.remove_child(stale)
				stale.free()
		for child in host.get_children():
			var piece := child as MeshInstance3D
			if piece == null or piece.mesh == null or String(piece.name).begins_with(FAR_PREFIX):
				continue
			piece.material_override = surface_material(prefix, piece, phone)
			piece.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			surfaces += 1
			if piece.has_meta("water_twin"):
				piece.remove_meta("water_twin")
			piece.visibility_range_end = 0.0
			if detail_range > 0.0 and not phone:
				var far := piece.duplicate() as MeshInstance3D
				far.name = FAR_PREFIX + str(piece.get_instance_id())
				far.set_meta("twin_of", piece.get_instance_id())
				piece.set_meta("water_twin", far.get_instance_id())
				far.material_override = surface_material(prefix, piece, true)
				far.visibility_range_begin = detail_range * RIPPLE_SHARE
				piece.visibility_range_end = detail_range * RIPPLE_SHARE
				host.add_child(far)
		if prefix == "FountWater":
			has_fountain = true
		if prefix == "CanalWater":
			has_weir = map_root.find_children("Weir_*", "Node3D", true, false).size() > 0
	var group := Node3D.new()
	group.name = ROOT_NAME
	var waterfalls := 0
	if has_fountain:
		group.add_child(_fountain_cascade())
		waterfalls += 1
	if has_weir:
		group.add_child(_weir_overflow(phone))
		waterfalls += 1
	if detail_range > 0.0:
		for effect in group.find_children("*", "MeshInstance3D", true, false):
			# The weir crest is a water surface, not an effect: it keeps being drawn.
			if effect.name != "Crest":
				(effect as MeshInstance3D).visibility_range_end = detail_range
	map_root.add_child(group)
	return {"surfaces": surfaces, "waterfalls": waterfalls, "nodes": group.find_children("*", "MeshInstance3D", true, false).size()}


static func _prefix(node_name: String) -> String:
	for prefix in SURFACES:
		if str(node_name).begins_with(prefix):
			return prefix
	return ""


static func surface_material(prefix: String, piece: MeshInstance3D, phone: bool) -> ShaderMaterial:
	var spec: Dictionary = SURFACES[prefix]
	var material := ShaderMaterial.new()
	material.shader = SURFACE_SHADER
	material.set_shader_parameter("waves", wave_texture())
	material.set_shader_parameter("flow", spec.flow)
	material.set_shader_parameter("noise_scale", spec.scale)
	material.set_shader_parameter("foam_width", spec.foam)
	material.set_shader_parameter("depth_fade", spec.fade)
	material.set_shader_parameter("ripple", 0.0 if phone else 1.0)
	var box := piece.mesh is BoxMesh
	material.set_shader_parameter("shape", 0 if box else 1)
	var extent := piece.mesh.get_aabb().size * 0.5
	if box:
		material.set_shader_parameter("half_extent", Vector2(extent.x, extent.z))
	else:
		# unit-radius mesh scaled by the instance: the foam width is in metres of the scaled radius
		material.set_shader_parameter("radius", maxf(piece.scale.x, 0.001) * maxf(extent.x, 0.001))
	return material


static func _fall_material(opacity: float = 0.9, streaks: float = 14.0) -> ShaderMaterial:
	var material := ShaderMaterial.new()
	material.shader = FALL_SHADER
	material.set_shader_parameter("noise", noise_texture())
	material.set_shader_parameter("opacity", opacity)
	material.set_shader_parameter("streaks", streaks)
	return material


static func _splash_material() -> ShaderMaterial:
	var material := ShaderMaterial.new()
	material.shader = SPLASH_SHADER
	material.set_shader_parameter("noise", noise_texture())
	return material


static func _piece(piece_name: String, mesh: Mesh, material: Material, at: Vector3) -> MeshInstance3D:
	var piece := MeshInstance3D.new()
	piece.name = piece_name
	piece.mesh = mesh
	piece.material_override = material
	piece.position = at
	piece.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return piece


static func _fountain_cascade() -> Node3D:
	var group := Node3D.new()
	group.name = "FountainCascade"
	group.add_child(_piece("Sheet", cascade_mesh(), _fall_material(0.9, 15.0), Vector3.ZERO))
	var disc := QuadMesh.new()
	disc.size = Vector2(SPLASH_RADIUS * 2.0, SPLASH_RADIUS * 2.0)
	disc.orientation = PlaneMesh.FACE_Y
	group.add_child(_piece("Splash", disc, _splash_material(), Vector3(0.0, CASCADE_BOTTOM_Y + 0.012, 0.0)))
	return group


static func _weir_overflow(phone: bool) -> Node3D:
	var group := Node3D.new()
	group.name = "WeirOverflow"
	# water over the crest, the falling sheet on the downstream face, foam where it lands
	var crest := BoxMesh.new()
	crest.size = Vector3(WEIR_HALF_LENGTH * 2.0, 0.02, WEIR_WIDTH)
	var crest_piece := _piece("Crest", crest, null, WEIR_CREST)
	var stub := MeshInstance3D.new() # a throwaway holder so surface_material can read the mesh
	stub.mesh = crest
	crest_piece.material_override = surface_material("CanalWater", stub, phone)
	stub.free()
	group.add_child(crest_piece)
	var sheet := QuadMesh.new()
	sheet.size = Vector2(WEIR_WIDTH, WEIR_DROP + 0.02)
	var sheet_piece := _piece("Sheet", sheet, _fall_material(0.92, 9.0), Vector3(WEIR_CREST.x + WEIR_HALF_LENGTH + 0.005, WEIR_CREST.y - WEIR_DROP * 0.5, WEIR_CREST.z))
	sheet_piece.rotation = Vector3(0.0, PI * 0.5, 0.0)
	group.add_child(sheet_piece)
	var foam := QuadMesh.new()
	foam.size = Vector2(0.9, WEIR_WIDTH)
	foam.orientation = PlaneMesh.FACE_Y
	group.add_child(_piece("Splash", foam, _splash_material(), Vector3(WEIR_CREST.x + WEIR_HALF_LENGTH + 0.45, WEIR_CREST.y - WEIR_DROP + 0.01, WEIR_CREST.z)))
	return group


## Open truncated cone, UV.x around (0..1), UV.y from the top (0) to the bottom (1). Two-sided material, so winding is irrelevant.
static func cascade_mesh() -> ArrayMesh:
	var vertices := PackedVector3Array()
	var uvs := PackedVector2Array()
	var normals := PackedVector3Array()
	var indices := PackedInt32Array()
	for ring in range(2):
		var y := CASCADE_TOP.y if ring == 0 else CASCADE_BOTTOM_Y
		var radius := CASCADE_TOP_RADIUS if ring == 0 else CASCADE_BOTTOM_RADIUS
		for i in range(CASCADE_SEGMENTS + 1):
			var angle := TAU * float(i) / float(CASCADE_SEGMENTS)
			vertices.append(Vector3(cos(angle) * radius, y, sin(angle) * radius))
			uvs.append(Vector2(float(i) / float(CASCADE_SEGMENTS), float(ring)))
			normals.append(Vector3(cos(angle), 0.3, sin(angle)).normalized())
	var stride := CASCADE_SEGMENTS + 1
	for i in range(CASCADE_SEGMENTS):
		indices.append_array([i, i + 1, stride + i, i + 1, stride + i + 1, stride + i])
	var arrays: Array = []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = vertices
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_TEX_UV] = uvs
	arrays[Mesh.ARRAY_INDEX] = indices
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return mesh


## Freezes every water shader under `root` at `seconds` (deterministic captures and tests).
static func freeze_time(root: Node, seconds: float) -> void:
	for node in root.find_children("*", "MeshInstance3D", true, false):
		var material := (node as MeshInstance3D).material_override as ShaderMaterial
		if material != null and material.shader in [SURFACE_SHADER, FALL_SHADER, SPLASH_SHADER]:
			material.set_shader_parameter("time_override", seconds)
