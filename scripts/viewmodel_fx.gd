extends RefCounted
## First-person viewmodel rendering helpers.
##
## The weapon and the arms are drawn by shaders that (a) use their own fixed field of view and (b) squash
## their depth into a thin slab in front of the eye (shaders/viewmodel_surface.gdshader and the
## `viewmodel_enabled` branch of shaders/weapon_skin.gdshader). That keeps them the same size whatever the
## camera FOV does (sprint, slide, aim) and keeps level geometry from ever cutting them, on every aspect
## ratio. This file converts the materials, mirrors the shader maths in plain GDScript so it can be unit
## tested, and holds the wall pull-back curve.
##
## Honest limit: Godot's Compatibility renderer lights the viewmodel with the world lights, so a very dark
## corridor also darkens the weapon (that is the desired look); no separate light rig exists.

const SURFACE_SHADER := preload("res://shaders/viewmodel_surface.gdshader")

## Mirrors the constants at the top of viewmodel_surface.gdshader / weapon_skin.gdshader.
const VM_FOV_DEG := 86.0
const VM_DEPTH_BASE := 0.06
const VM_DEPTH_SLOPE := 0.04
const VM_DEPTH_RANGE := 1.5
## The weapon starts to be pulled back when a wall is nearer than this (metres, along the view axis).
const WALL_REACH := 0.95
const WALL_FULL := 0.40


## Converts every surface under `root` to the viewmodel projection and switches shadow casting off
## (the shadow pass would use the light's projection, which the viewmodel maths must not touch).
## Returns how many surfaces were switched.
static func apply(root: Node) -> int:
	var converted := 0
	var cache := {}
	for node in root.find_children("*", "MeshInstance3D", true, false):
		var piece := node as MeshInstance3D
		if piece.mesh == null:
			continue
		piece.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		# The shader moves vertices after culling, so give the culler room.
		piece.extra_cull_margin = 2.0
		for surface in range(piece.mesh.get_surface_count()):
			var material := piece.get_active_material(surface)
			if material is ShaderMaterial:
				var shader_material := material as ShaderMaterial
				if shader_material.shader == SURFACE_SHADER:
					converted += 1
					continue
				shader_material.set_shader_parameter("viewmodel_enabled", true)
				shader_material.set_meta("viewmodel", true)
				converted += 1
			elif material is StandardMaterial3D:
				if not cache.has(material):
					cache[material] = _convert(material as StandardMaterial3D)
				piece.set_surface_override_material(surface, cache[material])
				converted += 1
	return converted


static func _convert(source: StandardMaterial3D) -> ShaderMaterial:
	var converted := ShaderMaterial.new()
	converted.resource_name = source.resource_name
	converted.shader = SURFACE_SHADER
	converted.set_shader_parameter("albedo", source.albedo_color)
	converted.set_shader_parameter("roughness_amount", source.roughness)
	converted.set_shader_parameter("metallic_amount", source.metallic)
	return converted


static func flat_material(color: Color, roughness: float = 0.6, metallic: float = 0.0) -> ShaderMaterial:
	var material := ShaderMaterial.new()
	material.shader = SURFACE_SHADER
	material.set_shader_parameter("albedo", color)
	material.set_shader_parameter("roughness_amount", roughness)
	material.set_shader_parameter("metallic_amount", metallic)
	return material


## The squashed view-space depth (positive, metres) the shader gives a point `distance` metres in front of the eye.
static func squashed_depth(distance: float) -> float:
	return VM_DEPTH_BASE + minf(maxf(distance, 0.001), VM_DEPTH_RANGE) * VM_DEPTH_SLOPE


## Normalised device xy the shader produces for a view-space point (x right, y up, z negative forward),
## for a camera with vertical FOV `camera_fov_deg` and width/height `aspect`.
static func screen_ndc(view_point: Vector3, camera_fov_deg: float, aspect: float) -> Vector2:
	var distance := maxf(-view_point.z, 0.001)
	var squashed := squashed_depth(distance)
	var ratio := squashed / distance
	var cam_cot := 1.0 / tan(deg_to_rad(camera_fov_deg) * 0.5)
	var vm_cot := 1.0 / tan(deg_to_rad(VM_FOV_DEG) * 0.5)
	var xy := Vector2(view_point.x, view_point.y) * (vm_cot / cam_cot) * ratio
	return Vector2(xy.x * cam_cot / aspect, xy.y * cam_cot) / squashed


## What the screen position would be if the weapon were an ordinary mesh (no viewmodel shader).
static func plain_ndc(view_point: Vector3, camera_fov_deg: float, aspect: float) -> Vector2:
	var distance := maxf(-view_point.z, 0.001)
	var cam_cot := 1.0 / tan(deg_to_rad(camera_fov_deg) * 0.5)
	return Vector2(view_point.x * cam_cot / aspect, view_point.y * cam_cot) / distance


## 0 = free, 1 = wall at or inside WALL_FULL; smooth in between. `free_distance` is the ray length to the first wall.
static func wall_blend(free_distance: float) -> float:
	var t := clampf((WALL_REACH - free_distance) / (WALL_REACH - WALL_FULL), 0.0, 1.0)
	return t * t * (3.0 - 2.0 * t)


## Camera-space offset applied to the weapon pivot at wall blend `t`: lowered, tipped up and nudged aside (not moved toward the eye, which would make it look bigger).
static func wall_pose(t: float) -> Transform3D:
	return Transform3D(Basis(Vector3.RIGHT, 0.30 * t), Vector3(0.04 * t, -0.11 * t, 0.03 * t))
