extends SceneTree
## Warm-up and countdown rules (scripts/pre_match.gd) with synthetic time: who has to be loaded and
## ready, when the countdown starts and stops, and that one silent client cannot hold a room.

const PRE := preload("res://scripts/pre_match.gd")

var failures: Array[String] = []
var checks := 0


func _initialize() -> void:
	call_deferred("_run")


func _check(condition: bool, message: String) -> void:
	checks += 1
	if not condition:
		failures.append(message)


## Steps `seconds` in small slices and returns every event in order.
func _run_for(pre, seconds: float, eligible: bool = true) -> Array[String]:
	var events: Array[String] = []
	var remaining := seconds
	while remaining > 0.0001:
		var step := minf(0.25, remaining)
		events.append_array(pre.step(step, eligible))
		remaining -= step
	return events


func _room_of(ids: Array) -> RefCounted:
	var pre := PRE.new()
	for id in ids:
		pre.add_player(str(id))
		pre.set_loaded(str(id))
	return pre


func _run() -> void:
	_test_solo_needs_ready()
	_test_all_ready_starts()
	_test_auto_start_with_two()
	_test_unready_cancels()
	_test_not_eligible()
	_test_loading_blocks_until_timeout()
	_test_next_round_and_reset()
	_test_message_shape()
	if failures.is_empty():
		print("PASS: pre-match rules (%d checks): ready, countdown, auto start, cancel, eligibility, load timeout, next round" % checks)
		quit(0)
	else:
		for failure in failures:
			push_error(failure)
		quit(1)


func _test_solo_needs_ready() -> void:
	var pre = _room_of(["a"])
	_check(_run_for(pre, 120.0).is_empty() and pre.stage == PRE.STAGE_WARMUP, "a player alone is never started by the clock")
	_check(float(pre.to_dict().auto_left) < 0.0, "alone there is no automatic start to show")
	pre.set_ready("a", true)
	_check(_run_for(pre, 0.25) == ["countdown_started"], "alone, READY starts the countdown")
	var events := _run_for(pre, PRE.COUNTDOWN_SECONDS - 0.5)
	_check(events.is_empty() and pre.stage == PRE.STAGE_COUNTDOWN, "the countdown lasts its whole time")
	_check(_run_for(pre, 0.5) == ["match_start"] and pre.is_live(), "then the match starts")
	_check(not pre.set_ready("a", false), "READY means nothing once the match runs")
	_check(_run_for(pre, 60.0).is_empty(), "a running match stays running")


func _test_all_ready_starts() -> void:
	var pre = _room_of(["a", "b"])
	pre.set_ready("a", true)
	_check(_run_for(pre, 2.0).is_empty(), "one of two ready is not enough before the time runs out")
	pre.set_ready("b", true)
	_check(_run_for(pre, 0.25) == ["countdown_started"] and not pre.forced, "everybody ready starts it at once")


func _test_auto_start_with_two() -> void:
	var pre = _room_of(["a", "b"])
	_check(_run_for(pre, PRE.WARMUP_MAX_SECONDS - 1.0).is_empty(), "nobody presses: warm-up goes on")
	var left := float(pre.to_dict().auto_left)
	_check(left > 0.5 and left < 1.5, "the automatic start is announced (%.2f s left)" % left)
	_check("countdown_started" in _run_for(pre, 1.5) and pre.forced, "two players are started after the warm-up limit")
	pre.set_ready("a", true)
	pre.set_ready("a", false)
	_check(_run_for(pre, PRE.COUNTDOWN_SECONDS + 0.5) == ["match_start"], "a forced countdown is not stopped by taking READY back")


func _test_unready_cancels() -> void:
	var pre = _room_of(["a", "b"])
	pre.set_ready("a", true)
	pre.set_ready("b", true)
	_run_for(pre, 1.0)
	pre.set_ready("b", false)
	_check(_run_for(pre, 0.25) == ["countdown_cancelled"] and pre.stage == PRE.STAGE_WARMUP, "taking READY back stops the count")
	pre.set_ready("b", true)
	_check(_run_for(pre, 0.25) == ["countdown_started"], "and it starts again")
	pre.add_player("c")
	_check(_run_for(pre, 1.0).is_empty() and pre.stage == PRE.STAGE_COUNTDOWN, "a newcomer does not stop a countdown")
	pre.remove_player("b")
	_check("match_start" in _run_for(pre, PRE.COUNTDOWN_SECONDS), "somebody leaving does not stop it either while a match can still start")


func _test_not_eligible() -> void:
	var pre = _room_of(["a", "b"])
	pre.set_ready("a", true)
	pre.set_ready("b", true)
	_check(_run_for(pre, 30.0, false).is_empty() and pre.stage == PRE.STAGE_WARMUP, "a mode that cannot start (one team) stays in warm-up")
	_check(is_zero_approx(pre.waited), "and the warm-up limit does not run meanwhile")
	_run_for(pre, 1.0, true)
	_check(_run_for(pre, 0.25, false) == ["countdown_cancelled"], "a team emptying during the count cancels it")


func _test_loading_blocks_until_timeout() -> void:
	var pre = _room_of(["a"])
	pre.add_player("slow")
	pre.set_ready("a", true)
	pre.set_ready("slow", true)
	_check(pre.is_loading("slow") and _run_for(pre, PRE.LOAD_TIMEOUT_SECONDS - 0.5).is_empty(), "the match waits for a loading player")
	var events := _run_for(pre, 1.0)
	_check(events.has("load_timeout") and events.has("countdown_started"), "but not for ever (%s)" % str(events))
	_check(pre.take_timed_out() == (["slow"] as Array[String]) and pre.take_timed_out().is_empty(), "who timed out is reported once")
	_check(not pre.set_loaded("slow"), "loading twice changes nothing")


func _test_next_round_and_reset() -> void:
	var pre = _room_of(["a", "b"])
	pre.begin_next_round()
	_check(pre.stage == PRE.STAGE_COUNTDOWN and is_equal_approx(pre.left, PRE.NEXT_ROUND_COUNTDOWN_SECONDS), "a next round only counts down")
	_check(_run_for(pre, PRE.NEXT_ROUND_COUNTDOWN_SECONDS + 0.25) == ["match_start"], "and starts without anybody pressing")
	pre.reset()
	_check(pre.stage == PRE.STAGE_WARMUP and pre.ready_count() == 0 and pre.loaded_count() == 2, "back to warm-up: ready is forgotten, loaded is not")


func _test_message_shape() -> void:
	var pre = _room_of(["a"])
	pre.add_player("b")
	var message: Dictionary = pre.to_dict()
	_check(message.stage == "warmup" and message.players == 2 and message.loaded == 1 and message.ready == 0, "the message counts players, loaded and ready: %s" % str(message))
