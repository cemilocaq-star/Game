extends SceneTree
## CITADEL DISTRICT as a competitive map, by numbers: callouts (every walkable spot has a name, both
## halves agree), the two bomb sites (entrances, routes from both spawns, a high perch with a view of
## the site, equal distance for both teams) and the lanes (a long lane exists, nothing is a squeeze).
## Measured on the real collision with scripts/map_flow_analysis.gd.

const ANALYSIS := preload("res://scripts/map_flow_analysis.gd")
const LAYOUT := preload("res://scripts/arena_layout.gd")
const CALLOUTS := preload("res://scripts/maps/citadel_callouts.gd")

var failures: Array[String] = []
var report: Array[String] = []


func _initialize() -> void:
	call_deferred("_run")


func _check(condition: bool, message: String) -> void:
	if not condition:
		failures.append(message)


func _run() -> void:
	_test_callout_names()
	await _test_measured()
	for line in report:
		print(line)
	if failures.is_empty():
		print("PASS: Citadel competitive checks (callouts, sites, routes, perches, lanes)")
		quit(0)
	else:
		for failure in failures:
			push_error(failure)
		quit(1)


func _name(point: Vector3) -> String:
	return str(LAYOUT.callout_at(0, point).name)


func _swap_side(label: String) -> String:
	if label.begins_with("BLUE "):
		return "RED " + label.trim_prefix("BLUE ")
	if label.begins_with("RED "):
		return "BLUE " + label.trim_prefix("RED ")
	return label


func _test_callout_names() -> void:
	var known := {
		Vector3(0, 0.1, -29): "A SITE", Vector3(0, 0.1, 28): "B SITE", Vector3(0, 0.1, 0): "FOUNTAIN PLAZA",
		Vector3(-66, 0.1, 0): "BLUE SPAWN", Vector3(66, 0.1, 0): "RED SPAWN", Vector3(-73, 0.1, 0): "BLUE KEEP",
		Vector3(0, -2.0, -39.5): "SEWER MID", Vector3(-20, -2.0, -39.5): "BLUE SEWER", Vector3(0, 1.2, -39.5): "CENTER BRIDGE",
		Vector3(0, 3.2, 40): "INN ROOF", Vector3(0, 3.2, -19.5): "HALL ROOF", Vector3(0, 0.1, -19.5): "TOWN HALL",
		Vector3(-14.5, 0.1, 21.5): "BLUE UNDERPASS", Vector3(-14.5, 4.5, 21.5): "BLUE UNDERPASS ROOF",
		Vector3(-23.7, 4.9, 12.5): "BLUE BELL TOWER", Vector3(24.0, 0.1, 0.0): "RED AVENUE",
		Vector3(-56.0, 0.1, 0.0): "BLUE GATE", Vector3(40.0, 0.1, 36.0): "RED SOUTH ALLEY",
	}
	for point: Vector3 in known:
		_check(_name(point) == known[point], "callout at %s should be %s, is %s" % [str(point), known[point], _name(point)])
	var all_names := CALLOUTS.names()
	_check(all_names.size() == CALLOUTS.REGIONS.size() + CALLOUTS.REGIONS.filter(func(row): return bool(row[1])).size(), "mirrored regions are listed once per team")
	# The two halves are mirror images: the name on the red side is the blue name with the team swapped,
	# and every name given is a listed one.
	var checked := 0
	for x in range(-80, 0, 3):
		for z in range(-48, 49, 3):
			for y in [-2.0, 0.1, 3.2, 5.2]:
				var blue := _name(Vector3(x + 0.5, y, z + 0.5))
				var red := _name(Vector3(-(x + 0.5), y, z + 0.5))
				_check(all_names.has(blue) and all_names.has(red), "unlisted callout at (%d, %.1f, %d): %s / %s" % [x, y, z, blue, red])
				_check(red == _swap_side(blue), "the halves disagree at (%d, %.1f, %d): %s vs %s" % [x, y, z, blue, red])
				checked += 1
	report.append("  callouts: %d names, %d mirrored sample points agree" % [all_names.size(), checked])
	_check(str(LAYOUT.callout_at(0, Vector3(500, 500, 500)).name) != "", "a point far outside the map still gets a name")
	var tinted: Dictionary = LAYOUT.callout_at(0, Vector3(0, 0.1, -29))
	_check(tinted.zone == "a" and LAYOUT.callout_at(0, Vector3(0, 0.1, 28)).zone == "b", "site A is the warm zone and site B the cool one")
	_check(tinted.color != LAYOUT.callout_at(0, Vector3(0, 0.1, 28)).color, "the two sites have different colours")


func _test_measured() -> void:
	var holder := Node3D.new()
	root.add_child(holder)
	var arena := LAYOUT.build_collision(holder, 0)
	await physics_frame
	await physics_frame
	var analysis = ANALYSIS.new()
	analysis.half_x = LAYOUT.CITADEL.SIZE.x * 0.5
	analysis.half_z = LAYOUT.CITADEL.SIZE.y * 0.5
	analysis.build(root.get_world_3d().direct_space_state)
	var spawn := {"blue": analysis.nearest_node(LAYOUT.spawn_position(0, "blue", 0)), "red": analysis.nearest_node(LAYOUT.spawn_position(0, "red", 0))}
	_check(spawn.blue >= 0 and spawn.red >= 0, "both spawns have ground")
	var members: Dictionary = analysis.strongly_connected_to(spawn.blue).members

	# Every walkable node has a listed callout, and every region of the table is used by some node.
	var all_names := CALLOUTS.names()
	var used := {}
	var unnamed := 0
	for node: int in members.keys():
		var label := _name(analysis.positions[node])
		if not all_names.has(label):
			unnamed += 1
		used[label] = used.get(label, 0) + 1
	_check(unnamed == 0, "%d walkable spots have no callout" % unnamed)
	var empty_regions: Array[String] = []
	for label in all_names:
		if not used.has(label):
			empty_regions.append(label)
	report.append("  callout coverage: %d of %d names have walkable ground; unused: %s" % [all_names.size() - empty_regions.size(), all_names.size(), str(empty_regions)])
	for label in ["A SITE", "B SITE", "TOWN HALL", "HALL ROOF", "INN", "INN ROOF", "FOUNTAIN PLAZA", "CENTER BRIDGE", "SEWER MID", "BLUE SPAWN", "RED SPAWN", "BLUE KEEP", "RED KEEP", "BLUE BELL TOWER", "RED BELL TOWER", "BLUE UNDERPASS ROOF", "RED UNDERPASS ROOF", "BLUE AVENUE", "RED AVENUE", "BLUE SOUTH ALLEY", "RED SOUTH ALLEY", "BLUE CANAL ROW", "RED CANAL ROW"]:
		_check(used.has(label), "no walkable ground carries the callout %s" % label)

	# The sites.
	var site_points := {"A": LAYOUT.objective_site(0, "A"), "B": LAYOUT.objective_site(0, "B")}
	var costs_by_site := {}
	var cover_share := {}
	for site in ["A", "B"]:
		var point: Vector3 = site_points[site]
		var site_node: int = analysis.nearest_node(point + Vector3(0, 0.22, 0))
		_check(site_node >= 0 and members.has(site_node), "site %s is on safe ground" % site)
		var costs: PackedFloat32Array = analysis.costs_to(site_node)
		costs_by_site[site] = costs
		# Entrances: 45 degree sectors around the site, 10 to 15 m out on ground level, that reach the site
		# without a detour (path no longer than 1.5x the straight distance).
		var sectors := {}
		for node: int in members.keys():
			var offset: Vector3 = analysis.positions[node] - point
			var flat := Vector2(offset.x, offset.z).length()
			if flat < 10.0 or flat > 15.0 or analysis.positions[node].y > 2.4 or analysis.positions[node].y < -0.5:
				continue
			if float(costs[node]) <= flat * 1.5:
				sectors[int(floor((atan2(offset.z, offset.x) + PI) / (PI / 4.0))) % 8] = true
		report.append("  site %s: %d open approach sectors" % [site, sectors.size()])
		_check(sectors.size() >= 3, "site %s has only %d approaches (need 3)" % [site, sectors.size()])
		# Routes from each spawn: three different ways in, about the same length for both teams.
		var lengths := {}
		for team in ["blue", "red"]:
			var routes: Array = analysis.distinct_routes(spawn[team], site_node, 3.5, 7.0, 4)
			var cost_text: Array[String] = []
			for route in routes:
				cost_text.append("%.0f m" % float(route.cost))
			report.append("  %s spawn -> site %s: %d routes: %s" % [team, site, routes.size(), ", ".join(cost_text)])
			_check(routes.size() >= 3, "%s spawn has %d routes to site %s (need 3)" % [team, routes.size(), site])
			if not routes.is_empty():
				lengths[team] = float(routes[0].cost)
				_check(float(routes[0].cost) >= 50.0 and float(routes[0].cost) <= 100.0, "%s spawn is %.0f m from site %s (50-100 m wanted)" % [team, float(routes[0].cost), site])
				for route in routes:
					_check(float(route.squeezed_share) <= 0.05, "a route to site %s is squeezed (%.0f%%)" % [site, float(route.squeezed_share) * 100.0])
		if lengths.has("blue") and lengths.has("red"):
			_check(absf(float(lengths.blue) - float(lengths.red)) <= 2.0, "site %s is %.0f m from blue and %.0f m from red" % [site, lengths.blue, lengths.red])
		# A perch: high ground (2.4 m up or more) within 25 m that sees the site and can be reached.
		var perches := 0
		var eye_target := point + Vector3(0, 1.0, 0)
		for node: int in members.keys():
			var spot: Vector3 = analysis.positions[node]
			if spot.y < 2.4:
				continue
			var flat := Vector2(spot.x - point.x, spot.z - point.z).length()
			if flat < 5.0 or flat > 25.0:
				continue
			if analysis.has_line_of_sight(spot + Vector3(0, 1.6, 0), eye_target):
				perches += 1
		report.append("  site %s: %d perch spots with a view of it" % [site, perches])
		_check(perches >= 6, "site %s has too few perch spots (%d)" % [site, perches])
		# Post-plant cover: solid cover within 8 m of the site that blocks sight to it from some ground spot.
		var covered := 0
		var tested := 0
		for node: int in members.keys():
			var spot: Vector3 = analysis.positions[node]
			var flat := Vector2(spot.x - point.x, spot.z - point.z).length()
			if flat < 6.0 or flat > 14.0 or spot.y > 2.4 or spot.y < -0.5:
				continue
			tested += 1
			if not analysis.has_line_of_sight(spot + Vector3(0, 1.6, 0), eye_target):
				covered += 1
		var share := float(covered) / maxf(float(tested), 1.0)
		report.append("  site %s: %.0f%% of the ground 6-14 m away has no view of the site (cover)" % [site, share * 100.0])
		_check(share >= 0.3 and share <= 0.85, "site %s: %.0f%% of the surroundings are hidden from it (30-85%% wanted)" % [site, share * 100.0])
		cover_share[site] = share
	# Neither site is clearly more exposed than the other (B was 25% against 40% for A).
	_check(absf(float(cover_share.A) - float(cover_share.B)) <= 0.15, "cover differs too much between the sites: A %.0f%%, B %.0f%%" % [float(cover_share.A) * 100.0, float(cover_share.B) * 100.0])
	# The two sites are not next to each other: rotating between them takes a while.
	var a_to_b: float = float(costs_by_site.A[analysis.nearest_node(site_points.B + Vector3(0, 0.22, 0))])
	report.append("  rotation A <-> B: %.0f m" % a_to_b)
	_check(a_to_b >= 45.0, "the sites are only %.0f m apart by path" % a_to_b)

	# Lanes: a long straight lane exists (a sniper can use it) but is broken by cover, and the middle is a shared space.
	var sight: Dictionary = analysis.sightline_report(members.keys(), 1500, 4242)
	report.append("  longest clear line: %.1f m" % float(sight.longest))
	_check(float(sight.longest) >= 50.0, "no long lane: the longest line is %.1f m" % float(sight.longest))
	var lane_free := 0.0
	for x in range(-40, 41, 4):
		# Straight lane along the avenue (z 0 .. 1) at eye height from x to the opposite side.
		if analysis.has_line_of_sight(Vector3(float(x), 1.6, 1.0), Vector3(float(x) + 38.0, 1.6, 1.0)):
			lane_free += 1.0
	report.append("  avenue: %.0f of 21 clear 38 m windows" % lane_free)
	arena.free()
	holder.free()
	await physics_frame
