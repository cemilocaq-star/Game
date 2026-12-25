extends SceneTree
## The tournament town on the real Citadel: the clock hands that turn, the bell, the crests, the tribune crowd and
## its reactions. Also checks that adding the town leaves the built map (and so the server's collision) untouched.
const TOWN := preload("res://scripts/ox/ox_town.gd")
const CROWD := preload("res://scripts/ox/ox_crowd.gd")
const CITADEL := preload("res://scripts/maps/map_citadel.gd")

var failures := 0


func _initialize() -> void:
	call_deferred("_run")


func _check(condition: bool, message: String) -> void:
	if not condition:
		failures += 1
		push_error("FAIL: " + message)
		print("FAIL: " + message)


func _run() -> void:
	_angles()
	await _on_the_citadel()
	await _crowd()
	if failures == 0:
		print("PASS: ox town (clock hands, bell, tower crests, tribune crowd and reactions)")
	quit(1 if failures > 0 else 0)


func _angles() -> void:
	var a: Array = TOWN.countdown_angles(300.0)
	_check(is_equal_approx(a[0], 5.0 / 12.0 * TAU) and is_equal_approx(a[1], 0.0), "5:00 left: short hand on 5, long hand on 12")
	a = TOWN.countdown_angles(90.0)
	_check(is_equal_approx(a[0], 1.5 / 12.0 * TAU) and is_equal_approx(a[1], PI), "1:30 left: short hand between 1 and 2, long hand on 6")
	a = TOWN.countdown_angles(-5.0)
	_check(is_equal_approx(a[0], 0.0) and is_equal_approx(a[1], 0.0), "no negative time")
	a = TOWN.wall_angles(15, 30)
	_check(is_equal_approx(a[0], 3.5 / 12.0 * TAU) and is_equal_approx(a[1], PI), "15:30 reads half past three")


func _on_the_citadel() -> void:
	var holder := Node3D.new()
	root.add_child(holder)
	CITADEL.build(holder, true)
	var before := _fingerprint(holder, "ClockHand")
	_check(before > 0, "the builder paints clock hands (%d)" % before)
	var town := TOWN.new()
	root.add_child(town)
	town.setup(holder, 1.0)
	await process_frame
	_check(town.faces.size() == 4, "four clock faces get hands (%d)" % town.faces.size())
	_check(town.removed_hands == before, "every painted hand was replaced (%d)" % town.removed_hands)
	_check(_fingerprint(holder, "ClockHand") == 0, "no painted hand is left under the new ones")
	_check(town.crests.size() == 4, "an ox crest on each tower face")
	_check(town.bell_pivot != null, "the bell was found")
	# The hands show the countdown, clockwise as seen from outside each face.
	town.set_countdown(15.0)
	for face: Dictionary in town.faces:
		var pivot: Node3D = face.pivot
		var tip: Vector3 = ((face.long as Node3D).get_child(0) as Node3D).global_position - pivot.global_position
		var right: Vector3 = pivot.global_transform.basis.x
		_check(tip.normalized().dot(right) > 0.95, "15 s left: the long hand points to 3 o'clock on face %s" % str(face.normal))
	town.set_countdown(30.0)
	for face: Dictionary in town.faces:
		var tip: Vector3 = ((face.long as Node3D).get_child(0) as Node3D).global_position - (face.pivot as Node3D).global_position
		_check(tip.normalized().dot(Vector3.DOWN) > 0.95, "30 s left: the long hand points down")
	var hands_before := ((town.faces[0].long as Node3D) as Node3D).rotation.z
	town.set_countdown(20.0)
	_check(not is_equal_approx(hands_before, ((town.faces[0].long as Node3D) as Node3D).rotation.z), "the hands move with the clock")
	# The bell.
	town.step(0.1)
	_check(is_zero_approx(town.bell_pivot.rotation.z), "the bell hangs still at first")
	town.toll(3)
	town.step(0.05)
	_check(town.strikes_rung == 1, "the first strike is immediate")
	town.step(0.4)
	_check(absf(town.bell_pivot.rotation.z) > 0.05, "the bell swings after a strike (%.3f)" % town.bell_pivot.rotation.z)
	for i in range(int(2.2 / 0.1)):
		town.step(0.1)
	_check(town.strikes_rung == 2, "strikes follow every %.0f s (%d)" % [TOWN.STRIKE_GAP, town.strikes_rung])
	for i in range(int(8.0 / 0.1)):
		town.step(0.1)
	_check(town.strikes_rung == 3, "three strikes in all (%d)" % town.strikes_rung)
	for i in range(300):
		town.step(0.1)
	_check(town.strikes_rung == 3 and absf(town.bell_pivot.rotation.z) < 0.001, "the bell comes to rest and stays quiet")
	# Reactions reach the crowd.
	town.kill("blue")
	_check(float(town.crowd.excitement.blue) > 0.4 and float(town.crowd.excitement.red) == 0.0, "a blue kill excites only the blue stand")
	town.round_end("red")
	_check(float(town.crowd.excitement.red) >= 0.99, "the winner's stand goes wild")
	# The town adds nothing solid: the collision-only build the server uses is unchanged by it.
	var server_holder := Node3D.new()
	root.add_child(server_holder)
	CITADEL.build(server_holder, false)
	_check(server_holder.find_children("*", "CollisionShape3D", true, false).size() > 100, "the server build still has its collision")
	_check(town.find_children("*", "CollisionObject3D", true, false).is_empty(), "the town has no physics bodies")
	for node in [town, holder, server_holder]:
		node.queue_free()
	await process_frame


func _fingerprint(node: Node, prefix: String) -> int:
	return node.find_children(prefix + "*", "Node3D", true, false).size()


func _crowd() -> void:
	_check(TOWN.density_for(true) < TOWN.density_for(false) and TOWN.density_for(true) >= 0.25, "phones get a thinner crowd")
	var counts := []
	for density in [1.0, TOWN.density_for(false), TOWN.density_for(true)]:
		var crowd := CROWD.new()
		root.add_child(crowd)
		crowd.setup(density)
		await process_frame
		var count: int = crowd.figure_count()
		counts.append(count)
		_check(count > 150 and count < 700, "crowd size at density %.1f is sane (%d)" % [density, count])
		var tris := CROWD.triangles_per_figure()
		_check(tris <= 110, "a spectator stays cheap (%d triangles)" % tris)
		var draws := crowd.find_children("*", "MultiMeshInstance3D", true, false).size() + crowd.find_children("Stand_*", "MeshInstance3D", true, false).size()
		_check(draws == 4, "two stands + two crowds = four draw calls (%d)" % draws)
		# Where they stand: every spectator is outside the wall and rises above its crown on the upper tiers.
		var highest := 0.0
		var closest := 1000.0
		var west_side_ok := true
		for team: String in ["blue", "red"]:
			var spectators: Array = CROWD.layout(team, density)
			_check(spectators.size() == (crowd.get_node("Crowd_" + team) as MultiMeshInstance3D).multimesh.instance_count, "the layout is what the crowd was built from")
			for entry: Array in spectators:
				var at: Vector3 = (entry[0] as Transform3D).origin
				highest = maxf(highest, at.y)
				closest = minf(closest, absf(at.x))
				if (team == "blue") != (at.x < 0.0):
					west_side_ok = false
		_check(closest > 82.0, "nobody stands inside the walls (closest %.1f m)" % closest)
		_check(highest > 20.0, "the top tier rises well above the 10.45 m wall crown (%.1f m)" % highest)
		_check(west_side_ok, "blue supporters are on the west, red on the east")
		# Reaction dynamics.
		crowd.react("red", 0.8)
		crowd.step(1.0)
		_check(is_equal_approx(crowd.excitement.red, 0.45) and crowd.excitement.blue == 0.0, "excitement decays by itself (%.2f)" % crowd.excitement.red)
		crowd.step(5.0)
		_check(crowd.excitement.red == 0.0, "and dies away")
		crowd.wave("blue")
		crowd.step(2.0)
		var material: ShaderMaterial = crowd._materials.blue
		_check(float(material.get_shader_parameter("wave_amp")) > 0.5 and float(material.get_shader_parameter("wave_pos")) > -44.0, "a wave runs along the stand")
		crowd.step(10.0)
		_check(float(material.get_shader_parameter("wave_amp")) == 0.0, "the wave ends")
		crowd.queue_free()
		await process_frame
	_check(counts[0] > counts[1] and counts[1] > counts[2], "fewer spectators at lower density (%s)" % str(counts))
