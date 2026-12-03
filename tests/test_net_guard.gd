extends SceneTree
## The server's abuse guards (scripts/net_guard.gd): rate limiting per peer and action, the sign-in
## tracker (one check at a time, a cap on tries, idle connections reported as overdue) and that the
## network script actually uses them.

const GUARD := preload("res://scripts/net_guard.gd")
const NET := preload("res://scripts/oxenwar_network.gd")

var failures: Array[String] = []


func _initialize() -> void:
	call_deferred("_run_tests")


func _check(condition: bool, message: String) -> void:
	if not condition:
		failures.append(message)


func _run_tests() -> void:
	_test_rate_limiter()
	_test_auth_tracker()
	_test_constants()
	if failures.is_empty():
		print("PASS: rate limiter, sign-in tracker and server limits")
		quit(0)
	else:
		for failure in failures:
			push_error(failure)
		quit(1)


func _test_rate_limiter() -> void:
	var limiter = GUARD.RateLimiter.new()
	_check(limiter.allow(1, "enter", 1000, 400), "the first action is allowed")
	_check(not limiter.allow(1, "enter", 1200, 400), "a second action 200 ms later is refused")
	_check(limiter.allow(1, "enter", 1400, 400), "an action exactly 400 ms after the allowed one is allowed")
	_check(not limiter.allow(1, "enter", 1500, 400), "a refused action does not restart the clock, the allowed one does")
	_check(limiter.allow(1, "invite", 1500, 1500), "another action name has its own clock")
	_check(limiter.allow(2, "enter", 1500, 400), "another peer has its own clock")
	limiter.forget(1)
	_check(limiter.allow(1, "enter", 1501, 400), "a forgotten peer starts fresh")
	_check(limiter.tracked_peers() == 2, "the limiter tracks the peers it has seen")
	limiter.forget(1)
	limiter.forget(2)
	_check(limiter.tracked_peers() == 0, "forgetting every peer leaves nothing behind")


func _test_auth_tracker() -> void:
	var tracker = GUARD.AuthTracker.new()
	tracker.max_attempts = 3
	tracker.connected(7, 0)
	_check(tracker.is_tracked(7) and not tracker.is_authenticated(7), "a new peer is tracked and not signed in")
	_check(tracker.begin(7, 100) == GUARD.AuthTracker.OK, "the first sign-in starts")
	_check(tracker.is_pending(7), "the check is pending")
	_check(tracker.begin(7, 200) == GUARD.AuthTracker.BUSY, "a second sign-in while one is running is refused")
	tracker.failed(7)
	_check(not tracker.is_pending(7), "a failed check is no longer pending")
	_check(tracker.begin(7, 300) == GUARD.AuthTracker.OK, "a retry after a failure starts")
	tracker.failed(7)
	_check(tracker.begin(7, 400) == GUARD.AuthTracker.OK, "the third try starts")
	tracker.failed(7)
	_check(tracker.begin(7, 500) == GUARD.AuthTracker.TOO_MANY, "the fourth try is over the cap")
	# A check that never answers is abandoned after the pending limit.
	tracker.connected(8, 0)
	_check(tracker.begin(8, 0) == GUARD.AuthTracker.OK, "peer 8 starts a check")
	_check(tracker.begin(8, tracker.pending_limit_ms - 1) == GUARD.AuthTracker.BUSY, "still busy just before the limit")
	_check(tracker.begin(8, tracker.pending_limit_ms + 1) == GUARD.AuthTracker.OK, "a stuck check no longer blocks a retry")
	tracker.succeeded(8)
	_check(tracker.is_authenticated(8) and not tracker.is_pending(8), "success marks the peer signed in")
	_check(tracker.begin(8, 10) == GUARD.AuthTracker.ALREADY, "a signed-in peer cannot sign in again")

	# Overdue: idle peers and stuck checks, never signed-in peers or fresh checks.
	var idle = GUARD.AuthTracker.new()
	idle.connected(1, 0)       # never tries
	idle.connected(2, 0)       # signed in
	idle.succeeded(2)
	idle.connected(3, 0)       # checking right now
	idle.begin(3, 19000)
	idle.connected(4, 15000)   # connected recently
	var due: Array[int] = idle.overdue(21000, 20000)
	_check(due.has(1), "an idle peer is overdue")
	_check(not due.has(2), "a signed-in peer is never overdue")
	_check(not due.has(3), "a peer with a fresh check is not dropped mid-check")
	_check(not due.has(4), "a peer inside the time limit is not overdue")
	var stuck: Array[int] = idle.overdue(19000 + idle.pending_limit_ms + 1, 20000)
	_check(stuck.has(3), "a check stuck past the limit makes the peer overdue")
	idle.forget(1)
	_check(not idle.is_tracked(1) and not idle.overdue(21000, 20000).has(1), "a forgotten peer is gone")
	_check(idle.tracked_peers() == 3, "forget removes only that peer")


func _test_constants() -> void:
	_check(NET.AUTH_TIMEOUT_SECONDS >= 10.0 and NET.AUTH_TIMEOUT_SECONDS <= 60.0, "sign-in timeout is sensible (%.0f s)" % NET.AUTH_TIMEOUT_SECONDS)
	_check(NET.MAX_ROOMS >= NET.MAX_CLIENTS / 2 and NET.MAX_ROOMS <= 256, "room cap fits the player cap (%d)" % NET.MAX_ROOMS)
	_check(NET.ROOM_ACTION_MIN_MS >= 200 and NET.ROOM_ACTION_MIN_MS <= 1000, "room-action limit does not annoy real players (%d ms)" % NET.ROOM_ACTION_MIN_MS)
	_check(NET.MAX_ROOM_CODE_LENGTH >= 6, "room codes are six characters")
	var source := FileAccess.get_file_as_string("res://scripts/oxenwar_network.gd")
	for needle in ["_guard_auth.begin(", "_guard_auth.forget(peer_id)", "_server_drop_unauthenticated(delta)", "_allow_action(peer_id, \"enter_room\"", "_allow_action(peer_id, \"invite\"", "_room_slot_available(", "_peer_is_connected(peer_id)"]:
		_check(source.contains(needle), "the network script uses the guard: " + needle)
