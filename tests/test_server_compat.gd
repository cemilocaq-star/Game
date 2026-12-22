extends SceneTree
## Server /status compatibility rules (client protocol 1).

const STATUS := preload("res://scripts/server_status.gd")


func _initialize() -> void:
	var failures: Array[String] = []
	var cases := [
		["same protocol", 200, '{"status":"ok","protocol":1,"free_slots":5}', true, false],
		["old server, generic ok body", 200, '{"status":"ok","service":"oxenwar"}', true, true],
		["old server, html", 200, "<html>hi</html>", true, true],
		["http error never blocks", 503, "", true, true],
		["server newer than the game", 200, '{"status":"ok","protocol":2,"free_slots":5}', false, false],
		["server older than the game", 200, '{"status":"ok","protocol":0,"free_slots":5}', false, false],
		["stuck game process", 200, '{"status":"stale","protocol":1,"free_slots":5}', false, false],
		["server is restarting (planned shutdown)", 200, '{"status":"draining","protocol":1,"free_slots":5}', false, false],
		["full server", 200, '{"status":"ok","protocol":1,"free_slots":0}', false, false],
		["no free_slots field", 200, '{"status":"ok","protocol":1}', true, false],
	]
	for case in cases:
		var verdict: Dictionary = STATUS.check(int(case[1]), str(case[2]), 1)
		if bool(verdict.compatible) != bool(case[3]) or bool(verdict.legacy) != bool(case[4]):
			failures.append("%s: got %s" % [case[0], str(verdict)])
		if not bool(verdict.compatible) and str(verdict.reason).is_empty():
			failures.append("%s: an incompatible server needs a reason" % case[0])
	if failures.is_empty():
		print("PASS: server compatibility check (protocol, full, stuck, restarting; legacy and unreadable answers never block)")
		quit(0)
	else:
		for failure in failures:
			push_error(failure)
		quit(1)
