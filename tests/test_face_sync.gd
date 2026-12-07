extends SceneTree
## Faces over the network. A client never receives a face: it receives what the server already syncs (position,
## health, dead, grounded, emote/result pose, shots) and derives the face from it. This feeds the SAME snapshot
## stream, through the same calls main.gd makes, to several remote players (different looks = different clients'
## copies of the same match) and checks that every one of them shows the same expression at every step, that the
## whole story of a round is told (run, jump, land, fall, hurt, focus, dead, respawn surprise, cheer, sad), that blinks
## and glances keep going while the story plays, and that a late joiner sees the same faces from then on.
## Real clock, real _process of the real OxenWarRemotePlayer; only the transport (UDP) is not part of this test.

const REMOTE := preload("res://scripts/oxenwar_remote_player.gd")
const FACE := preload("res://scripts/face_expression.gd")
const LOOKS := ["outfit_default", "outfit_runner", "outfit_ghost_ops", "outfit_neon", "outfit_iron_vanguard", "outfit_web_sentinel"]
const SNAPSHOT_SECONDS := 0.05
const WEAPON := "assault_rifle"

var failures: Array[String] = []
var actors: Array = []
var traces: Array = []
var _x := 0.0
var _y := 0.0
var _health := 100.0
var _dead := false
var _grounded := true
var _result := ""
var _velocity := 0.0
var _time := 0.0
var _until_snapshot := 0.0
var _blink_starts: Array = []
var _was_blinking: Array = []
var _blink_log: Array = []
var _phase_log: Array = []
var _phase := ""


func _initialize() -> void:
	call_deferred("_run")


func _check(condition: bool, message: String) -> void:
	if not condition:
		failures.append(message)


func _make_actor(outfit: String) -> Node3D:
	var actor = REMOTE.new()
	root.add_child(actor)
	actor.set_player_identity("sync " + outfit, Color("#27D7E7"), outfit, "accessory_none")
	actor.sync_weapon(WEAPON, true)
	actor.global_position = Vector3(_x, _y, 0.0)
	return actor


## One server snapshot, delivered to every client exactly the way main._on_remote_player_state does it.
func _send_snapshot(actor) -> void:
	actor.sync_weapon(WEAPON, _grounded)
	actor.apply_network_state(Vector3(_x, _y, 0.0), 0.0, false, _health, _dead, "red", "", false)
	actor.set_result_pose(_result)


func _step(frame_dt: float) -> void:
	_time += frame_dt
	_x += _velocity * frame_dt
	_until_snapshot -= frame_dt
	if _until_snapshot <= 0.0:
		_until_snapshot += SNAPSHOT_SECONDS
		for actor in actors:
			_send_snapshot(actor)


## Runs `seconds` of the match with the engine's own frame loop (the actors process themselves).
func _play(phase: String, seconds: float) -> void:
	_phase = phase
	var end := Time.get_ticks_msec() + int(seconds * 1000.0)
	var last := Time.get_ticks_msec()
	while Time.get_ticks_msec() < end:
		await process_frame
		var now := Time.get_ticks_msec()
		_step(float(now - last) / 1000.0)
		last = now
		_record()


func _expression_of(actor) -> String:
	return actor._avatar.face.expression


func _record() -> void:
	for index in actors.size():
		var rig = actors[index]._avatar.face
		traces[index].append(rig.expression)
		var blinking: bool = rig.is_blinking()
		if blinking and not _was_blinking[index]:
			_blink_log.append([index, _phase])
		_was_blinking[index] = blinking
	_phase_log.append(_phase)


func _compressed(trace: Array) -> Array:
	var out: Array = []
	for value in trace:
		if out.is_empty() or out[-1] != value:
			out.append(value)
	return out


## True when `needles` appear in order (not necessarily next to each other) in `haystack`.
func _in_order(haystack: Array, needles: Array) -> bool:
	var at := 0
	for value in haystack:
		if at < needles.size() and value == needles[at]:
			at += 1
	return at == needles.size()


func _run() -> void:
	Engine.max_fps = 60
	for outfit in LOOKS:
		actors.append(_make_actor(outfit))
		traces.append([])
		_was_blinking.append(false)
	# Every look has its own freshly seeded rng; give them time to settle into the world first.
	await _play("idle", 1.0)
	_velocity = 7.5
	await _play("run", 1.6)
	_velocity = 0.0
	await _play("stop", 0.9)
	# A jump: half a second in the air, then a landing.
	_grounded = false
	_y = 0.8
	await _play("jump", 0.5)
	_grounded = true
	_y = 0.0
	await _play("landed", 0.9)
	# A long fall.
	_grounded = false
	_y = 3.0
	await _play("fall", 1.2)
	_grounded = true
	_y = 0.0
	await _play("hard_landing", 0.9)
	# A hit (100 -> 55).
	_health = 55.0
	await _play("hit", 0.5)
	await _play("recover", 0.8)
	# A shot (the muzzle effect message arrives separately from the snapshots).
	for actor in actors:
		actor.play_weapon_fire(WEAPON)
	await _play("shoot", 0.5)
	await _play("shoot_over", 0.6)
	# Knocked out, then back in the next round.
	_health = 0.0
	_dead = true
	await _play("dead", 1.0)
	_health = 100.0
	_dead = false
	await _play("respawn", 0.6)
	await _play("respawn_over", 0.8)
	# A late joiner appears now and must show the same faces as the others from here on.
	var late = _make_actor("outfit_default")
	actors.append(late)
	traces.append([])
	_was_blinking.append(false)
	_send_snapshot(late)
	# The round result: win for everybody, then a loss.
	_result = "win"
	await _play("win", 1.0)
	_result = "loss"
	await _play("loss", 1.0)
	_result = ""
	await _play("after", 0.8)
	_verify()


func _verify() -> void:
	var frames: int = traces[0].size()
	_check(frames > 300, "enough frames were played (%d)" % frames)
	# 1. Same stream in -> same faces out, for all six looks (late joiner compared from its first frame).
	var original_count := LOOKS.size()
	var mismatches := 0
	var worst := ""
	for frame in frames:
		var first: String = traces[0][frame]
		for index in range(1, original_count):
			if traces[index][frame] != first:
				mismatches += 1
				worst = "frame %d (%s): look 0 shows %s, look %d shows %s" % [frame, _phase_log[frame], first, index, traces[index][frame]]
	# One-frame disagreements can only come from the 1 ms rounding of the snapshot clock at a threshold; more is a bug.
	_check(float(mismatches) / float(frames * (original_count - 1)) < 0.004, "all six looks show the same expression for the same stream (%d disagreements, e.g. %s)" % [mismatches, worst])
	var late_trace: Array = traces[original_count]
	var offset := frames - late_trace.size()
	var late_mismatch := 0
	for frame in late_trace.size():
		if late_trace[frame] != traces[0][offset + frame]:
			late_mismatch += 1
	_check(late_trace.size() > 150 and float(late_mismatch) / float(late_trace.size()) < 0.02, "a late joiner shows the same faces as the others (%d of %d frames differ)" % [late_mismatch, late_trace.size()])
	# 2. The story of the round is told, in order, on every client.
	var story := ["run", "jump", "land", "fall", "land", "hurt", "focus", "dead", "surprise", "cheer", "sad", "neutral"]
	for index in range(traces.size()):
		var tail: Array = traces[index]
		var expected: Array = story if index < original_count else ["cheer", "sad", "neutral"]
		_check(_in_order(_compressed(tail), expected), "client %d shows %s in that order (got %s)" % [index, str(expected), str(_compressed(tail))])
	# 3. Each state shows its face in the right phase (not merely somewhere in the stream).
	var by_phase := func(phase: String) -> Array:
		var out: Array = []
		for frame in frames:
			if _phase_log[frame] == phase:
				out.append(traces[0][frame])
		return out
	_check("neutral" == by_phase.call("idle")[-1], "standing still: neutral face")
	_check(by_phase.call("run").has("run"), "running: effort face")
	_check(by_phase.call("jump").has("jump"), "in the air: jump face")
	_check(by_phase.call("landed").has("land"), "after a jump of half a second: landing wince")
	_check(by_phase.call("fall").has("fall"), "in the air for over a second: falling face")
	_check(by_phase.call("hit").has("hurt"), "a health drop: hurt face")
	_check(by_phase.call("recover")[-1] == "neutral", "the hurt face wears off")
	_check(by_phase.call("shoot").has("focus"), "a shot: focus face")
	_check(by_phase.call("dead").has("dead") and by_phase.call("dead")[-1] == "dead", "knocked out: dead face")
	_check(by_phase.call("respawn").has("surprise"), "respawn: surprised face")
	_check(by_phase.call("respawn_over")[-1] == "neutral", "the surprise wears off")
	_check(by_phase.call("win")[-1] == "cheer", "round won: cheering face")
	_check(by_phase.call("loss")[-1] == "sad", "round lost: sad face")
	_check(by_phase.call("after")[-1] == "neutral", "after the result: neutral again")
	# 4. Blinks and glances keep going while the story plays (they are local and not synced, but must never stop).
	var played_blinks := {}
	var total_blinks := 0
	for entry in _blink_log:
		played_blinks[entry[0]] = int(played_blinks.get(entry[0], 0)) + 1
	for index in range(original_count):
		# Slowest habit: the ghost blinks every 4-8 s and its stare quirk holds the lids open for 6 s.
		_check(int(played_blinks.get(index, 0)) >= 2, "look %d kept blinking through the round (%d blinks in ~17 s)" % [index, int(played_blinks.get(index, 0))])
		total_blinks += int(played_blinks.get(index, 0))
	_check(total_blinks >= 20, "the six together blinked at least 20 times (%d)" % total_blinks)
	var blink_phases := {}
	for entry in _blink_log:
		blink_phases[entry[1]] = true
	_check(blink_phases.has("run") or blink_phases.has("stop") or blink_phases.has("jump") or blink_phases.has("fall"), "blinks also happen while moving or airborne")
	# 5. Blinks are not synchronised between soldiers (they are not a network message): the six do not blink together.
	var starts: Array = []
	for entry in _blink_log:
		if entry[0] < original_count:
			starts.append(entry)
	var phases_of_first: Array = []
	for index in range(original_count):
		var counts := 0
		for entry in starts:
			if entry[0] == index:
				counts += 1
		phases_of_first.append(counts)
	var distinct := {}
	for count in phases_of_first:
		distinct[count] = true
	_check(distinct.size() >= 2, "the looks do not blink in lockstep (blink counts %s)" % str(phases_of_first))
	if failures.is_empty():
		print("PASS: six looks + a late joiner show identical faces for the same snapshot stream; run, jump, land, fall, hurt, focus, dead, respawn, cheer and sad all appear in order; blinks continue")
		quit(0)
	else:
		for failure in failures:
			push_error(failure)
		quit(1)
