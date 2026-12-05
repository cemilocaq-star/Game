extends SceneTree
## Kill cam and spectate target rules.

const SPEC := preload("res://scripts/spectator.gd")

var failures: Array[String] = []


func _initialize() -> void:
	call_deferred("_run_tests")


func _check(condition: bool, message: String) -> void:
	if not condition:
		failures.append(message)


func _run_tests() -> void:
	var states := {
		7: {"team_id": "red", "dead": false}, 3: {"team_id": "red", "dead": false},
		9: {"team_id": "blue", "dead": false}, 5: {"team_id": "blue", "dead": true}, 4: {"team_id": "red", "dead": true},
	}
	var red: Array[int] = SPEC.candidates(states, "red")
	_check(red == [3, 7], "a red player may watch living red players, sorted (%s)" % str(red))
	var blue: Array[int] = SPEC.candidates(states, "blue")
	_check(blue == [9], "dead teammates are skipped")
	var none_left := {1: {"team_id": "red", "dead": true}, 2: {"team_id": "blue", "dead": false}}
	_check(SPEC.candidates(none_left, "red") == [2], "with no living teammate any living player is shown")
	var ffa: Array[int] = SPEC.candidates({3: {"team_id": "", "dead": false}, 1: {"team_id": "", "dead": false}, 2: {"team_id": "", "dead": true}}, "")
	_check(ffa == [1, 3], "free-for-all: every living player")
	_check(SPEC.candidates({}, "red").is_empty(), "nobody to watch in an empty room")

	_check(SPEC.first_target(9, states, red) == 9, "the kill cam starts on a living killer, even an enemy")
	_check(SPEC.first_target(5, states, red) == 3, "a dead killer falls back to the first candidate")
	_check(SPEC.first_target(0, states, red) == 3, "no killer (fall, event) falls back to the first candidate")
	_check(SPEC.first_target(0, {}, []) == -1, "no one at all gives -1")

	var list: Array[int] = [3, 7, 12]
	_check(SPEC.step(list, 3, 1) == 7 and SPEC.step(list, 12, 1) == 3, "next wraps around")
	_check(SPEC.step(list, 3, -1) == 12 and SPEC.step(list, 7, -1) == 3, "previous wraps around")
	_check(SPEC.step(list, 99, 1) == 3 and SPEC.step(list, 99, -1) == 12, "an unknown current picks an end of the list")
	_check(SPEC.step([8], 8, 1) == 8, "a single target stays")
	_check(SPEC.step([], 8, 1) == -1, "an empty list gives -1")

	_check(SPEC.needs_new_target(-1, states), "no target needs a new one")
	_check(SPEC.needs_new_target(42, states), "a target that left needs a new one")
	_check(not SPEC.needs_new_target(5, states, 0.5), "a target that just died is kept for the grace time")
	_check(SPEC.needs_new_target(5, states, 1.5), "...then replaced")
	_check(not SPEC.needs_new_target(3, states, 9.0), "a living target is kept")

	var pose: Dictionary = SPEC.eye_pose(Vector3(1, 0, 2), 0.0, 0.0)
	_check((pose.origin as Vector3).is_equal_approx(Vector3(1, 1.55, 2)), "eye height standing")
	_check(((pose.basis as Basis) * Vector3.FORWARD).is_equal_approx(Vector3.FORWARD), "yaw 0, pitch 0 looks down -Z")
	var up: Dictionary = SPEC.eye_pose(Vector3.ZERO, 0.0, 0.5)
	_check(((up.basis as Basis) * Vector3.FORWARD).y > 0.4, "positive pitch looks up")
	var left: Dictionary = SPEC.eye_pose(Vector3.ZERO, PI * 0.5, 0.0)
	_check(((left.basis as Basis) * Vector3.FORWARD).is_equal_approx(Vector3(-1, 0, 0)), "yaw +90 degrees looks along -X")
	_check((SPEC.eye_pose(Vector3.ZERO, 0, 0, true).origin as Vector3).y < 1.2, "eye is lower while sliding")

	_check(SPEC.killer_line("Ali", "SNIPER RIFLE", 31.6) == "KILLED BY  Ali  •  SNIPER RIFLE  •  32 m", "killer line")
	_check(SPEC.killer_line("Ali", "", 0.2) == "KILLED BY  Ali", "killer line without weapon or distance")

	if failures.is_empty():
		print("PASS: kill cam and spectate rules")
		quit(0)
	else:
		for failure in failures:
			push_error(failure)
		quit(1)
