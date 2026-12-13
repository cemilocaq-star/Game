extends SceneTree
## OX STAMPEDE: the shared route/timing module, the real Citadel corridors, the server's trample rule and the
## event policy (which modes may roll it, how often).
const OX := preload("res://scripts/ox/ox_stampede.gd")
const EVENTS := preload("res://scripts/meme_events.gd")
const NETWORK := preload("res://scripts/oxenwar_network.gd")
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
	_timeline_and_symmetry()
	_hit_rule()
	_dodge_is_possible()
	await _lanes_are_clear_on_the_real_map()
	await _server_tramples()
	_policy()
	if failures == 0:
		print("PASS: ox stampede (route, timing, hit rule, real Citadel lanes, server trample, event policy)")
	quit(1 if failures > 0 else 0)


func _timeline_and_symmetry() -> void:
	_check(OX.variant_count() == 4, "two lanes, two directions")
	_check(OX.total_time() <= float(EVENTS.config(EVENTS.OX_STAMPEDE).duration), "the whole stampede fits in the event duration (%.2f s)" % OX.total_time())
	_check(OX.phase(-1.0) == "none" and OX.phase(1.0) == "warning" and OX.phase(OX.WARNING + 0.5) == "running" and OX.phase(OX.total_time()) == "done", "phases follow the clock")
	var blue: Dictionary = OX.LANES[0]
	var red: Dictionary = OX.LANES[1]
	_check(is_equal_approx(float(blue.x), -float(red.x)) and is_equal_approx(float(blue.z0), float(red.z0)) and is_equal_approx(float(blue.z1), float(red.z1)), "the two lanes are mirror images, so neither team has the better lane")
	for variant in range(OX.variant_count()):
		for i in range(OX.ox_count()):
			_check(OX.ox_state(variant, i, 0.5).is_empty() and OX.ox_state(variant, i, OX.WARNING - 0.01).is_empty(), "no ox is on the lane during the warning (variant %d, ox %d)" % [variant, i])
		# The leader moves at exactly SPEED, along the lane, in the chosen direction.
		var a: Array = OX.ox_state(variant, 0, OX.WARNING + 1.0)
		var b: Array = OX.ox_state(variant, 0, OX.WARNING + 2.0)
		_check(not a.is_empty() and not b.is_empty() and is_equal_approx(a[0].distance_to(b[0]), OX.SPEED), "leader speed is %.1f m/s (variant %d)" % [OX.SPEED, variant])
		_check(signf(b[0].z - a[0].z) == OX.direction(variant) and is_equal_approx(a[0].x, float(OX.LANES[OX.lane_index(variant)].x)), "leader runs along its lane in direction %.0f (variant %d)" % [OX.direction(variant), variant])
		_check(OX.ox_state(variant, OX.ox_count() - 1, OX.WARNING + OX.run_time() + 0.1).is_empty(), "the last ox has left the lane when the run time is over (variant %d)" % variant)
		for i in range(OX.ox_count()):
			var seen := false
			var t := 0.0
			while t < OX.total_time():
				seen = seen or not OX.ox_state(variant, i, t).is_empty()
				t += 0.05
			_check(seen, "every ox of the herd runs the lane (variant %d, ox %d)" % [variant, i])


func _hit_rule() -> void:
	var variant := 0
	var lane_x := float(OX.LANES[0].x)
	var spot := Vector3(lane_x, 0.0, -5.0)
	var arrival := OX.WARNING + (spot.z - float(OX.LANES[0].z0)) / OX.SPEED
	_check(not OX.hits(variant, 0.0, OX.WARNING, spot), "nobody is hurt during the warning")
	_check(not OX.hits(variant, arrival - 0.5, arrival - 0.2, spot), "the herd has not arrived yet 0.2 s early")
	_check(OX.hits(variant, arrival - 0.05, arrival + 0.05, spot), "a player in the lane is trampled when the leader arrives")
	_check(not OX.hits(variant, OX.total_time() - 0.5, OX.total_time(), spot), "after the run the lane is safe again")
	_check(not OX.hits(variant, 0.0, OX.total_time(), spot + Vector3(3.2, 0, 0)), "3.2 m beside the lane is safe all the time")
	_check(not OX.hits(variant, 0.0, OX.total_time(), spot + Vector3(0, 2.0, 0)), "a player standing 2 m up (crate, ledge) is not touched")
	_check(OX.hits(variant, 0.0, OX.total_time(), spot + Vector3(1.4, 0.2, 0)), "the herd is 3 m wide: 1.4 m off the centre line is still trampled at some point")
	# Server steps can be coarse: one step of a whole second must not let the herd skip a player.
	var skipped := true
	var t := 0.0
	while t < OX.total_time():
		if OX.hits(variant, t, t + 1.0, spot):
			skipped = false
		t += 1.0
	_check(not skipped, "a 1 s server step still catches a player in the lane (no tunnelling)")
	# Counting by small steps: a player in the lane is hit in a short window (the whole herd passes in ~1.3 s) and then no more.
	var hit_steps := 0
	t = 0.0
	var first_hit := -1.0
	var last_hit := -1.0
	while t < OX.total_time():
		if OX.hits(variant, t, t + 1.0 / 60.0, spot):
			hit_steps += 1
			if first_hit < 0.0:
				first_hit = t
			last_hit = t
		t += 1.0 / 60.0
	_check(hit_steps > 0 and absf(first_hit - arrival) < 0.1, "first contact at the leader's arrival time (%.2f vs %.2f)" % [first_hit, arrival])
	_check(last_hit - first_hit < 2.0, "the whole herd passes a point within 2 s (%.2f)" % (last_hit - first_hit))
	# Mirrored lane and the reverse direction behave the same way.
	var mirror := Vector3(-lane_x, 0.0, -5.0)
	_check(OX.hits(2, arrival - 0.05, arrival + 0.05, mirror), "the other lane tramples at the same time")
	var reverse_arrival := OX.WARNING + (float(OX.LANES[0].z1) - spot.z) / OX.SPEED
	_check(OX.hits(1, reverse_arrival - 0.05, reverse_arrival + 0.05, spot), "reverse direction arrives from the other end")


## Seeing the herd is not enough, a player must be able to get out of its way: walk off the lane from its worst spot
## (the start, where the herd arrives first) in less than the warning.
func _dodge_is_possible() -> void:
	var needed := (OX.LANE_HALF_WIDTH + OX.HIT_RADIUS + 0.35) / 6.0
	_check(needed < OX.WARNING - 1.0, "walking (6 m/s) out of the lane takes %.2f s, the warning gives %.1f s" % [needed, OX.WARNING])
	# Even a player who notices only when the herd appears has time to dash aside (15 m/s for 0.16 s = 2.4 m) plus
	# a step: the leader needs this long to cover 12 m (the view distance down the lane).
	_check(12.0 / OX.SPEED > 0.9, "the herd needs about a second to cross a 12 m view")


func _lanes_are_clear_on_the_real_map() -> void:
	var holder := Node3D.new()
	root.add_child(holder)
	CITADEL.build(holder, true)
	await physics_frame
	await physics_frame
	var space := holder.get_world_3d().direct_space_state
	for lane_i in range(OX.LANES.size()):
		var lane: Dictionary = OX.LANES[lane_i]
		var blocked := 0
		for offset in [-1.5, -0.75, 0.0, 0.75, 1.5]:
			for y in [0.35, 0.9, 1.5]:
				var from := Vector3(float(lane.x) + offset, y, float(lane.z0))
				var to := Vector3(float(lane.x) + offset, y, float(lane.z1))
				var hit := space.intersect_ray(PhysicsRayQueryParameters3D.create(from, to, 1))
				if not hit.is_empty():
					blocked += 1
					print("  blocked: %s offset %.2f y %.2f at %s" % [lane.name, offset, y, str(hit.position)])
		_check(blocked == 0, "%s: the 3 m wide corridor is free of solid geometry along its whole length" % lane.name)
	holder.queue_free()
	await process_frame


func _server_tramples() -> void:
	var network := NETWORK.new()
	root.add_child(network)
	var rooms: Dictionary = network.get("_rooms")
	var room: Dictionary = network.call("_new_room", "OX", "a", true, "ffa", 4)
	rooms["OX"] = room
	var in_lane = network.call("_create_server_player", 21, {}, {})
	var beside = network.call("_create_server_player", 22, {}, {})
	var on_crate = network.call("_create_server_player", 23, {}, {})
	for pair in [["a", 21], ["b", 22], ["c", 23]]:
		network.call("_assign_user_to_room", pair[0], pair[1], "OX")
	for p in [in_lane, beside, on_crate]:
		p.set_physics_process(false)
	var variant := 0
	var lane_x := float(OX.LANES[0].x)
	in_lane.global_position = Vector3(lane_x, 0.1, -5.0)
	beside.global_position = Vector3(lane_x + 4.0, 0.1, -5.0)
	on_crate.global_position = Vector3(lane_x, 2.4, -5.0)
	in_lane.spawn_protect_left = 2.0
	await physics_frame
	var duration := float(EVENTS.config(EVENTS.OX_STAMPEDE).duration)
	room.event_id = EVENTS.OX_STAMPEDE
	room.event_left = duration
	room.event_serial = 1
	room.event_variant = variant
	room.event_target = 0
	room.event_warning = EVENTS.WARNING
	room.event_actor_ready = false
	room.event_impact = false
	var snapshot: Dictionary = network.call("_meme_snapshot", room)
	_check(snapshot.get("kind") == "stampede" and snapshot.variant == variant and is_equal_approx(snapshot.elapsed, 0.0), "the snapshot tells clients the lane and the clock")
	var died_at := -1.0
	var steps := int(duration * 60.0) + 6
	for step in range(steps):
		network.call("_server_step_meme_event", "OX", room, 1.0 / 60.0)
		var elapsed := float(step + 1) / 60.0
		if in_lane.is_dead and died_at < 0.0:
			died_at = elapsed
			_check(not beside.is_dead, "the player beside the lane is untouched when the herd passes")
	var arrival := OX.WARNING + (-5.0 - float(OX.LANES[0].z0)) / OX.SPEED
	_check(in_lane.is_dead and in_lane.deaths == 1, "the player in the lane was trampled exactly once (deaths %d)" % in_lane.deaths)
	_check(absf(died_at - arrival) < 0.15, "trampled when the herd arrived (%.2f s vs %.2f s)" % [died_at, arrival])
	_check(in_lane.kill_streak == 0 and in_lane.killer_peer == 0 and in_lane.killer_weapon == "ox_stampede", "no kill credit: nobody killed them, the kill cam names the herd")
	_check(not beside.is_dead and beside.deaths == 0, "the bystander lived")
	_check(not on_crate.is_dead and on_crate.deaths == 0, "the player on high ground lived")
	_check(room.event_id.is_empty() and network.call("_meme_snapshot", room).is_empty(), "the event ended by itself and the snapshot is empty again")
	network.free()


func _policy() -> void:
	_check(EVENTS.ineligible_reason(EVENTS.OX_STAMPEDE, {"mode": "competitive", "map_index": 0}, 4) == "mode", "no stampede in competitive rounds")
	_check(EVENTS.ineligible_reason(EVENTS.OX_STAMPEDE, {"mode": "demolition", "map_index": 0}, 4) == "mode", "no stampede in demolition")
	_check(EVENTS.ineligible_reason(EVENTS.OX_STAMPEDE, {"mode": "ffa", "map_index": 0, "round_left": 200.0}, 1) == "", "FFA with one player can roll it")
	_check(EVENTS.ineligible_reason(EVENTS.OX_STAMPEDE, {"mode": "team_deathmatch", "map_index": 0, "round_left": 200.0}, 4) == "", "team deathmatch can roll it")
	_check(EVENTS.ineligible_reason(EVENTS.OX_STAMPEDE, {"mode": "ffa", "map_index": 0, "round_left": 10.0}, 4) == "round_end", "not in the last seconds of a round")
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	var picked := 0
	var rolls := 5000
	for i in range(rolls):
		if EVENTS.choose_for_room(rng, {"mode": "ffa", "map_index": 0, "round_left": 200.0}, 4) == EVENTS.OX_STAMPEDE:
			picked += 1
	var share := float(picked) / float(rolls)
	_check(share > 0.04 and share < 0.14, "about 1 event in 12 is the stampede (%.1f %%)" % (share * 100.0))
	# A started stampede carries a valid variant.
	var started := false
	for seed_value in range(1, 400):
		rng.seed = seed_value
		var room := {"mode": "ffa", "map_index": 0, "event_id": "", "event_left": 0.0, "event_clock": 0.0, "round_left": 200.0, "event_fail_streak": 99}
		EVENTS.step(room, 0.1, rng, [2, 3] as Array[int])
		if room.event_id == EVENTS.OX_STAMPEDE:
			started = true
			_check(int(room.event_variant) >= 0 and int(room.event_variant) < OX.variant_count() and is_equal_approx(room.event_left, 8.0), "a started stampede has a lane/direction and 8 s")
			break
	_check(started, "the scheduler can start a stampede")
