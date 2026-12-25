extends SceneTree
## The planted Energy Core inside the real Citadel, seen from 5, 20 and 40 m at both bomb sites. Uses only
## `_update_objective_core` and `_objective_core_visual` of main.gd, so the SAME script runs on an older checkout for the
## "before" pictures.
##   OXENWAR_CAPTURE_DIR=<dir> xvfb-run -a godot --path . --rendering-driver opengl3 --script tools/qa/capture_core_in_map.gd
##   OXENWAR_FORCE_TOUCH=1 for the phone profile. Prints one `CAPTURE` line per picture.

class Game extends "res://scripts/main.gd":
	func _request_player_identity() -> void:
		local_player_name = "Capture"
		player_profile = {"avatar_color_id": "color_cyan", "outfit_id": "outfit_default"}
		pending_launch_action = "practice"

	func _start_multiplayer_client() -> void:
		network = NETWORK_SCRIPT.new()
		network.name = "OxenWarNet"
		add_child(network)

	func _send_presence_heartbeat() -> void:
		pass


## Site centre and the direction from the plaza towards it (the preferred viewing side).
const SITES := {"A": [Vector3(0.0, 0.0, -29.0), Vector3(0.0, 0.0, -1.0)], "B": [Vector3(0.0, 0.0, 28.0), Vector3(0.0, 0.0, 1.0)]}
const DISTANCES := [5.0, 20.0, 40.0]
const GRID_STEP := 2.5
const GRID_HALF := 110.0
const MAX_DISTANCE := 90.0
## Hits this close to the core (its own site disc, beacon column, ring) do not count as something in the way.
const NEAR_CORE := 1.6
const SIGHT_LAYER := 1 << 19
const EYE := 1.7


func _initialize() -> void:
	call_deferred("_run")


## Line of sight must be tested against what is DRAWN: much of the dressing (walls, trees, crates) has no collision, so a physics ray
## looks straight through it. Every visible mesh gets a temporary two-sided trimesh proxy on a private physics layer (nothing
## collides with it, `collision_mask` 0) and the rays only look at that layer. The proxies are freed after the scan.
func _build_sight_proxies(node: Node, skip: Array, cache: Dictionary, holder: Node3D) -> void:
	if node in skip:
		return
	if node is MeshInstance3D and (node as MeshInstance3D).is_visible_in_tree() and (node as MeshInstance3D).mesh != null:
		var instance := node as MeshInstance3D
		if not cache.has(instance.mesh):
			var shape := instance.mesh.create_trimesh_shape()
			if shape != null:
				shape.backface_collision = true
			cache[instance.mesh] = shape
		var shared: ConcavePolygonShape3D = cache[instance.mesh]
		if shared != null:
			var body := StaticBody3D.new()
			body.collision_layer = SIGHT_LAYER
			body.collision_mask = 0
			var collider := CollisionShape3D.new()
			collider.shape = shared
			body.add_child(collider)
			holder.add_child(body)
			body.global_transform = instance.global_transform
	for child in node.get_children():
		_build_sight_proxies(child, skip, cache, holder)


## Standing points (floor level, eye 1.7 m) with a free VISUAL line of sight to the core, found by scanning the map on a
## grid. Returns {"points": [{eye, distance, angle}], "max_distance": farthest clear distance}.
func _clear_points(game: Node3D, centre: Vector3, skip: Array) -> Dictionary:
	var holder := Node3D.new()
	game.add_child(holder)
	_build_sight_proxies(game, skip + [holder], {}, holder)
	await physics_frame
	await physics_frame
	var space := game.get_world_3d().direct_space_state
	var target := centre + Vector3(0.0, 0.6, 0.0)
	var points: Array = []
	var farthest := 0.0
	var x := -GRID_HALF
	while x <= GRID_HALF:
		var z := -GRID_HALF
		while z <= GRID_HALF:
			var flat := Vector3(x, 0.0, z)
			var distance := flat.distance_to(Vector3(centre.x, 0.0, centre.z))
			if distance >= 3.0 and distance <= MAX_DISTANCE:
				var down := PhysicsRayQueryParameters3D.create(flat + Vector3(0.0, 80.0, 0.0), flat + Vector3(0.0, -2.0, 0.0), SIGHT_LAYER)
				var floor_hit := space.intersect_ray(down)
				if not floor_hit.is_empty() and float(floor_hit.position.y) <= 0.6:
					var eye := Vector3(x, float(floor_hit.position.y) + EYE, z)
					var sight := space.intersect_ray(PhysicsRayQueryParameters3D.create(eye, target, SIGHT_LAYER))
					# Hits this close to the core (its site disc, beacon column, ring) are not "in the way".
					if sight.is_empty() or eye.distance_to(sight.position) >= eye.distance_to(target) - NEAR_CORE:
						points.append({"eye": eye, "distance": distance, "angle": rad_to_deg(atan2(x - centre.x, z - centre.z))})
						farthest = maxf(farthest, distance)
			z += GRID_STEP
		x += GRID_STEP
	holder.queue_free()
	return {"points": points, "max_distance": farthest}


## The clear point nearest to `distance` metres (within 2 m); when the map has none that far, the farthest clear point
## not beyond it. Ties go to the plaza side. `exact` tells which of the two happened.
func _view_point(clear: Dictionary, toward: Vector3, distance: float) -> Dictionary:
	var preferred := rad_to_deg(atan2(-toward.x, -toward.z))
	var best := {}
	var best_score := INF
	for entry: Dictionary in clear.points:
		var d: float = entry.distance
		if d > distance + 2.0:
			continue
		var delta := absf(wrapf(float(entry.angle) - preferred, -180.0, 180.0))
		var score := absf(d - distance) * 10.0 + delta * 0.05
		if score < best_score:
			best_score = score
			best = entry.duplicate()
	if not best.is_empty():
		best["exact"] = absf(float(best.distance) - distance) <= 2.0
	return best


func _run() -> void:
	var out := OS.get_environment("OXENWAR_CAPTURE_DIR")
	DirAccess.make_dir_recursive_absolute(out)
	var profile := "phone" if OS.get_environment("OXENWAR_FORCE_TOUCH") == "1" else "desktop"
	root.size = Vector2i(1280, 720)
	var game := Game.new()
	root.add_child(game)
	await process_frame
	await create_timer(1.0).timeout
	var player: Node3D = game.get("player")
	player.set("_intro_left", 0.0)
	player.global_position = Vector3(300.0, 0.0, 300.0) # out of every picture
	await create_timer(0.3).timeout
	var camera := Camera3D.new()
	game.add_child(camera)
	camera.far = 400.0
	camera.fov = 75.0
	camera.current = true
	for site: String in SITES:
		var centre: Vector3 = SITES[site][0]
		var toward: Vector3 = SITES[site][1]
		game.call("_update_objective_core", {"mode": "competitive", "bomb_planted": true, "bomb_site": site, "bomb_fuse": 24.0,
			"objective_action": "", "objective_progress": 0.0, "objective_result": ""})
		var visual: Node3D = game.get("_objective_core_visual")
		var clear: Dictionary = await _clear_points(game, centre, [visual, player, camera])
		print("CAPTURE site %s: %d clear standing points on the map, farthest clear line of sight %.1f m" % [site, (clear.points as Array).size(), float(clear.max_distance)])
		for distance: float in DISTANCES:
			var point := _view_point(clear, toward, distance)
			if point.is_empty():
				print("CAPTURE %s_site%s_%dm.png NO CLEAR LINE OF SIGHT" % [profile, site, int(distance)])
				continue
			camera.position = point.eye
			camera.look_at(centre + Vector3(0.0, 0.5, 0.0))
			# Wait for the LED to be in its lit half of the beat, when the core has a beat at all (older checkouts do not).
			for _i in range(90):
				await process_frame
				if visual == null or not "_beat" in visual or fposmod(float(visual.get("_beat")), 1.0) < 0.2:
					break
			await RenderingServer.frame_post_draw
			var file := "%s_site%s_%dm.png" % [profile, site, int(distance)]
			root.get_texture().get_image().save_png(out.path_join(file))
			var draws := RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME)
			var prims := RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME)
			print("CAPTURE %s actual_distance=%.1f exact=%s draws=%d primitives=%d" % [file, float(point.distance), str(point.exact), draws, prims])
	game.free()
	quit()
