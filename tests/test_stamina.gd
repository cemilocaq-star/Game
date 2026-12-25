extends SceneTree
## Stamina and sprint rules (scripts/stamina_model.gd), checked on the pure model, on the real server body on a
## physics floor (speeds per game state) and as client/server parity (the same inputs give the same stamina).
## Absolute numbers, not only "greater than"; the endless-sprint bug is reproduced with the OLD rules to prove
## the test would have caught it.

const SERVER_PLAYER_SCRIPT := preload("res://scripts/oxenwar_server_player.gd")
const CLIENT_PLAYER_SCRIPT := preload("res://scripts/player.gd")
const DT := 1.0 / 60.0
const FORWARD := Vector2(0.0, -1.0)

var failures: Array[String] = []


func _initialize() -> void:
	call_deferred("_run")


func _check(condition: bool, message: String) -> void:
	if not condition:
		failures.append(message)


func _near(message: String, actual: float, expected: float, tolerance: float) -> void:
	if absf(actual - expected) > tolerance:
		failures.append("%s: expected %.3f +/- %.3f, got %.3f" % [message, expected, tolerance, actual])


func _run() -> void:
	_test_sprint_drain_and_exhaustion()
	_test_sprint_needs_forward_input()
	_test_exhausted_lock_and_recovery()
	_test_regen_delay_and_rate()
	_test_hold_sprint_cannot_be_endless()
	_test_server_sync_and_reset()
	_test_spending_sets_the_lock()
	await _test_server_body_speeds()
	await _test_game_states()
	await _test_client_server_parity()
	if failures.is_empty():
		print("PASS: stamina drain, exhausted lock, recovery, forward-only sprint, states and client/server parity")
		quit(0)
	else:
		for failure in failures:
			push_error(failure)
		quit(1)


## Simulates `seconds` of holding forward + sprint and returns {sprint_seconds, longest_run, locked_sprint_frames}.
func _hold_sprint(model: StaminaModel, seconds: float) -> Dictionary:
	var sprint_frames := 0
	var run := 0
	var longest := 0
	var locked_sprint_frames := 0
	for frame in range(int(seconds / DT)):
		var was_exhausted := model.exhausted
		var sprinting := model.can_sprint(true, FORWARD)
		if sprinting and was_exhausted:
			locked_sprint_frames += 1
		model.tick(DT, sprinting, false)
		if sprinting:
			sprint_frames += 1
			run += 1
			longest = maxi(longest, run)
		else:
			run = 0
	return {"sprint_seconds": float(sprint_frames) * DT, "longest_run": float(longest) * DT, "locked_sprint_frames": locked_sprint_frames}


func _test_sprint_drain_and_exhaustion() -> void:
	var model := StaminaModel.new()
	var frames := 0
	while model.can_sprint(true, FORWARD) and frames < 2000:
		model.tick(DT, true, false)
		frames += 1
	_near("a full bar sprints 100/15 s", float(frames) * DT, 100.0 / 15.0, 0.05)
	_near("full sprint length matches the helper", StaminaModel.full_sprint_seconds(), 6.667, 0.001)
	_check(model.exhausted and model.value <= 0.0, "emptying the bar sets the exhausted lock")
	_check(not model.can_sprint(true, FORWARD), "no sprint at 0 stamina even with the key held")


func _test_sprint_needs_forward_input() -> void:
	var model := StaminaModel.new()
	_check(not model.can_sprint(true, Vector2.ZERO), "standing still does not sprint")
	_check(not model.can_sprint(true, Vector2(0.0, 1.0)), "walking backwards does not sprint")
	_check(not model.can_sprint(true, Vector2(1.0, 0.0)), "pure strafing does not sprint")
	_check(not model.can_sprint(false, FORWARD), "no sprint without the key")
	_check(model.can_sprint(true, Vector2(0.7, -0.7)), "forward diagonal sprints")
	# Holding the key while standing still costs nothing and the bar stays full.
	for frame in range(120):
		model.tick(DT, model.can_sprint(true, Vector2.ZERO), false)
	_near("holding the key while standing drains nothing", model.value, 100.0, 0.001)


func _test_exhausted_lock_and_recovery() -> void:
	var model := StaminaModel.new()
	model.value = 0.0
	_check(model.exhausted, "0 stamina is exhausted")
	var frames := 0
	var sprint_while_locked := 0
	while model.exhausted and frames < 2000:
		if model.can_sprint(true, FORWARD):
			sprint_while_locked += 1
		model.tick(DT, false, false)
		frames += 1
	_check(sprint_while_locked == 0, "the key held during the lock never sprints (%d frames did)" % sprint_while_locked)
	var expected := StaminaModel.EXHAUSTED_DELAY + StaminaModel.RECOVER_AT / StaminaModel.EXHAUSTED_REGEN
	_near("the lock lasts the pause plus the refill to 40 %", float(frames) * DT, expected, 0.1)
	_near("the lock lasts about 4.1 s", float(frames) * DT, 4.13, 0.12)
	_check(model.can_sprint(true, FORWARD), "sprinting works again once recovered")
	_near("the bar is at the recovery level, not full", model.value, StaminaModel.RECOVER_AT, 0.5)


func _test_regen_delay_and_rate() -> void:
	var model := StaminaModel.new()
	model.value = 50.0
	for frame in range(int(0.45 / DT)):
		model.tick(DT, false, false)
	_near("no refill during the pause after spending", model.value, 50.0, 0.001)
	for frame in range(int(1.5 / DT)):
		model.tick(DT, false, false)
	# 0.5 s pause, then 20 per second for the remaining ~1.45 s.
	_near("refill speed is 20 per second after the pause", model.value, 50.0 + 20.0 * (1.95 - 0.5), 1.0)
	var full := StaminaModel.new()
	for frame in range(600):
		full.tick(DT, false, false)
	_near("the bar never goes above the maximum", full.value, 100.0, 0.0001)
	# A slide drains slowly and keeps the refill off.
	var slider := StaminaModel.new()
	for frame in range(60):
		slider.tick(DT, false, true)
	_near("a one second slide costs 5", slider.value, 95.0, 0.1)


func _test_hold_sprint_cannot_be_endless() -> void:
	var fixed := _hold_sprint(StaminaModel.new(), 60.0)
	_check(float(fixed["sprint_seconds"]) < 32.0, "holding sprint for 60 s sprints under 32 s (%.1f)" % float(fixed["sprint_seconds"]))
	_check(float(fixed["sprint_seconds"]) > 20.0, "but stamina is spent and refilled, not blocked for good (%.1f s)" % float(fixed["sprint_seconds"]))
	_check(int(fixed["locked_sprint_frames"]) == 0, "no sprint frame happened while locked")
	# After the first full bar a sprint lasts at most the 40 % that the recovery level allows.
	var second := StaminaModel.new()
	second.value = 0.0
	var tail := _hold_sprint(second, 30.0)
	_check(float(tail["longest_run"]) <= 2.8, "a sprint started after exhaustion lasts at most 2.7 s (%.2f)" % float(tail["longest_run"]))
	# Reproduce the OLD rules (sprint while stamina > 0, refill every frame it is not sprinting).
	var old_value := 100.0
	var old_sprint_frames := 0
	var old_locked_frames := 0
	var old_was_empty := false
	for frame in range(60 * 60):
		if old_value > 0.0:
			if old_was_empty and old_value < StaminaModel.RECOVER_AT:
				old_locked_frames += 1
			old_value = maxf(0.0, old_value - 15.0 * DT)
			old_sprint_frames += 1
		else:
			old_value = minf(100.0, old_value + 20.0 * DT)
		if old_value <= 0.0:
			old_was_empty = true
	_check(old_locked_frames > 100, "the old rules sprint again at once after emptying the bar (%d frames); the lock test above would have caught that" % old_locked_frames)
	_check(float(old_sprint_frames) * DT > float(fixed["sprint_seconds"]) + 5.0, "the old rules sprinted much longer (%.1f s vs %.1f s)" % [float(old_sprint_frames) * DT, float(fixed["sprint_seconds"])])


func _test_server_sync_and_reset() -> void:
	var model := StaminaModel.new()
	model.apply_server(0.0, true)
	_check(model.exhausted and not model.can_sprint(true, FORWARD), "the server says exhausted: no sprint")
	model.apply_server(55.0, false)
	_check(not model.exhausted and model.can_sprint(true, FORWARD), "the server says rested: sprint allowed")
	model.apply_server(12.0, false)
	_check(model.can_sprint(true, FORWARD), "a server that says not exhausted wins over the local guess")
	model.apply_server(10.0, true)
	_check(model.exhausted, "the server's lock is taken over")
	model.apply_server(NAN, false)
	_check(model.value == 10.0, "a non-finite value from the network is ignored")
	model.reset()
	_check(model.value == 100.0 and not model.exhausted and model.regen_wait == 0.0, "reset gives a full, unlocked bar")


func _test_spending_sets_the_lock() -> void:
	var model := StaminaModel.new()
	model.value -= 8.0
	_check(model.regen_wait >= StaminaModel.REGEN_DELAY - 0.001, "spending on a jump pauses the refill")
	_check(not model.exhausted, "a small cost does not exhaust")
	model.value = 3.0
	model.value -= 20.0
	_check(model.exhausted and model.value == 0.0, "a dash that empties the bar exhausts the player (bar clamps at 0)")
	_check(model.regen_wait >= StaminaModel.EXHAUSTED_DELAY - 0.001, "emptying adds the longer pause")


# ---- real bodies -----------------------------------------------------------------------------------------

func _make_floor() -> StaticBody3D:
	var floor_body := StaticBody3D.new()
	floor_body.collision_layer = 1
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(4000.0, 1.0, 4000.0)
	shape.shape = box
	floor_body.add_child(shape)
	floor_body.position = Vector3(0.0, -0.5, 0.0)
	root.add_child(floor_body)
	return floor_body


func _make_server_body(position: Vector3) -> CharacterBody3D:
	var body := CharacterBody3D.new()
	body.set_script(SERVER_PLAYER_SCRIPT)
	var collider := CollisionShape3D.new()
	collider.name = "CollisionShape3D" # the server body finds its collider by this name, as in the real room
	var capsule := CapsuleShape3D.new()
	capsule.radius = 0.38
	capsule.height = 1.8
	collider.shape = capsule
	collider.position.y = 0.9
	body.add_child(collider)
	body.collision_layer = 2
	body.collision_mask = 1
	body.position = position
	root.add_child(body)
	return body


func _speed(body: CharacterBody3D) -> float:
	return Vector2(body.velocity.x, body.velocity.z).length()


func _settle(body: CharacterBody3D) -> void:
	for i in range(40):
		await physics_frame
		if body.is_on_floor():
			break


func _test_server_body_speeds() -> void:
	var floor_body := _make_floor()
	var body := _make_server_body(Vector3(0.0, 0.2, 0.0))
	await _settle(body)
	# Walk: 6 m/s, no stamina cost.
	body.set("input_vector", FORWARD)
	for i in range(40):
		await physics_frame
	_near("walking speed", _speed(body), 6.0, 0.2)
	_near("walking costs no stamina", float(body.stamina), 100.0, 0.001)
	# Sprint to the end of a short bar: 2 s of sprint from 30 stamina.
	body.stamina = 30.0
	body.set("sprinting", true)
	var top_speed := 0.0
	var frames := 0
	while not body.stamina_model.exhausted and frames < 300:
		await physics_frame
		top_speed = maxf(top_speed, _speed(body))
		frames += 1
	_near("a sprint reaches 9 m/s", top_speed, 9.0, 0.25)
	_check(frames < 200, "30 stamina is spent in about 2 s (%d frames)" % frames)
	# Out of stamina: the sprint stops by itself and the key held does not bring it back.
	var locked_top := 0.0
	var sprint_flag_seen := false
	var locked_frames := 0
	while body.stamina_model.exhausted and locked_frames < 600:
		await physics_frame
		if locked_frames > 12:
			locked_top = maxf(locked_top, _speed(body))
		sprint_flag_seen = sprint_flag_seen or bool(body.sprint_active)
		locked_frames += 1
	_check(locked_top <= 6.3, "while exhausted the speed stays at walking speed (peak %.2f)" % locked_top)
	_check(not sprint_flag_seen, "sprint_active stays false during the lock")
	_near("the lock lasted the pause plus the refill to 40 %", float(locked_frames) * DT, StaminaModel.EXHAUSTED_DELAY + StaminaModel.RECOVER_AT / StaminaModel.EXHAUSTED_REGEN, 0.4)
	# Recovered: sprinting is possible again and speed goes back up smoothly (no jump in one frame).
	var previous := _speed(body)
	var biggest_step := 0.0
	var recovered_top := 0.0
	for i in range(30):
		await physics_frame
		var now := _speed(body)
		biggest_step = maxf(biggest_step, absf(now - previous))
		previous = now
		recovered_top = maxf(recovered_top, now)
	_check(recovered_top > 8.0, "sprinting works again after recovery (%.2f)" % recovered_top)
	_check(biggest_step < 0.7, "speed changes smoothly between walking and sprinting (largest frame step %.2f)" % biggest_step)
	body.queue_free()
	floor_body.queue_free()
	await physics_frame


func _test_game_states() -> void:
	var floor_body := _make_floor()
	var body := _make_server_body(Vector3(0.0, 0.2, 0.0))
	await _settle(body)
	body.set("sprinting", true)
	# Sprint key without moving: nothing happens.
	body.set("input_vector", Vector2.ZERO)
	for i in range(60):
		await physics_frame
	_near("sprint key while standing keeps the bar full", float(body.stamina), 100.0, 0.001)
	# Backwards with the key: walking speed, no drain.
	body.set("input_vector", Vector2(0.0, 1.0))
	for i in range(40):
		await physics_frame
	_near("backwards is walking speed", _speed(body), 6.0, 0.2)
	_near("backwards with the key held costs nothing", float(body.stamina), 100.0, 0.001)
	# The speed events scale the sprint, never the stamina rules.
	body.set("input_vector", FORWARD)
	body.apply_event("BONK_MODE")
	for i in range(50):
		await physics_frame
	_near("BONK_MODE sprint is 9 x 1.3", _speed(body), 11.7, 0.4)
	body.apply_event("NPC_MODE")
	for i in range(50):
		await physics_frame
	_near("NPC_MODE sprint is 9 x 0.78", _speed(body), 7.02, 0.3)
	_check(float(body.stamina) < 100.0, "an event sprint still costs stamina")
	# REVERSE_PANIC: the server flips the input vector, the player's intent is still "forward".
	body.apply_event("REVERSE_PANIC")
	body.stamina = 100.0
	body.set("input_vector", Vector2(0.0, 1.0))
	await physics_frame
	await physics_frame
	_check(bool(body.sprint_active), "REVERSE_PANIC: forward intent (flipped vector) still sprints")
	body.apply_event("")
	# Freeze time (movement lock): no movement, no sprint.
	body.set("movement_locked", true)
	body.set("input_vector", FORWARD)
	await physics_frame
	await physics_frame
	_check(not bool(body.sprint_active) and body.input_vector == Vector2.ZERO, "freeze time clears sprint and input")
	body.set("movement_locked", false)
	# Death and respawn: no sprint while dead, a full unlocked bar after respawn.
	body.stamina = 0.0
	_check(body.stamina_model.exhausted, "the body is exhausted at 0")
	body.apply_damage(1000.0)
	await physics_frame
	_check(not bool(body.sprint_active), "no sprint while dead")
	body.respawn_at(Vector3(0.0, 0.2, 0.0))
	_check(body.stamina == 100.0 and not body.stamina_model.exhausted, "respawn gives a full, unlocked bar")
	# A slide spends stamina and does not count as sprinting.
	body.set("input_vector", FORWARD)
	body.set("sprinting", true)
	for i in range(40):
		await physics_frame
	var before := float(body.stamina)
	body.set("slide_requested", true)
	await physics_frame
	_check(float(body.stamina) <= before - 11.0, "a slide costs 12 (%.1f -> %.1f)" % [before, float(body.stamina)])
	_check(not bool(body.sprint_active), "no sprint flag during a slide")
	body.queue_free()
	floor_body.queue_free()
	await physics_frame


func _test_client_server_parity() -> void:
	var floor_body := _make_floor()
	var server := _make_server_body(Vector3(-4.0, 0.2, 0.0))
	var client: CharacterBody3D = CLIENT_PLAYER_SCRIPT.new()
	client.collision_layer = 4
	client.collision_mask = 1
	client.position = Vector3(4.0, 0.2, 0.0)
	root.add_child(client)
	await _settle(server)
	for i in range(40):
		await physics_frame
	server.stamina = 40.0
	client.stamina = 40.0
	server.set("input_vector", FORWARD)
	server.set("sprinting", true)
	Input.action_press("move_forward")
	Input.action_press("sprint")
	var worst := 0.0
	var flag_mismatch := 0
	var server_exhausted_frames := 0
	var client_sprint_after_lock := 0
	for i in range(60 * 9):
		await physics_frame
		worst = maxf(worst, absf(float(server.stamina) - float(client.stamina)))
		if server.stamina_model.exhausted != client.stamina_model.exhausted:
			flag_mismatch += 1
		if server.stamina_model.exhausted:
			server_exhausted_frames += 1
			if bool(client.sprint_active):
				client_sprint_after_lock += 1
	Input.action_release("move_forward")
	Input.action_release("sprint")
	_check(server_exhausted_frames > 120, "the scenario really exhausted the server body (%d frames)" % server_exhausted_frames)
	_check(worst < 1.5, "client and server stamina stay within 1.5 over 9 s (worst %.2f)" % worst)
	_check(flag_mismatch <= 6, "the exhausted flag agrees except at the edges (%d frames differ)" % flag_mismatch)
	_check(client_sprint_after_lock <= 6, "the client does not sprint while the server is locked (%d frames)" % client_sprint_after_lock)
	client.queue_free()
	server.queue_free()
	floor_body.queue_free()
	await physics_frame
