extends SceneTree
## Report rules: valid reasons, no self reports, one report per target, a per-match limit, a short
## cooldown, the review flag at three different reporters, and the stored record.

const REPORTS := preload("res://scripts/player_reports.gd")

var failures: Array[String] = []


func _initialize() -> void:
	call_deferred("_run_tests")


func _check(condition: bool, message: String) -> void:
	if not condition:
		failures.append(message)


func _run_tests() -> void:
	_check(REPORTS.reason_ids().size() == 5, "five report reasons")
	_check(REPORTS.is_valid_reason("cheating") and not REPORTS.is_valid_reason("because") and not REPORTS.is_valid_reason(""), "only listed reasons are valid")
	_check(REPORTS.reason_label("afk") == "Away from keyboard" and REPORTS.reason_label("zzz") == "zzz", "reason labels")

	var ledger = REPORTS.Ledger.new()
	var r: Dictionary = ledger.submit(1, 1, "cheating", 0, true)
	_check(not r.ok and r.error == REPORTS.ERR_SELF, "no self report")
	r = ledger.submit(1, 2, "nonsense", 0, true)
	_check(not r.ok and r.error == REPORTS.ERR_REASON, "bad reason refused")
	r = ledger.submit(1, 2, "cheating", 0, false)
	_check(not r.ok and r.error == REPORTS.ERR_TARGET, "target outside the room refused")
	r = ledger.submit(1, 2, "cheating", 1000, true)
	_check(r.ok and r.distinct == 1 and not r.review, "first report accepted")
	r = ledger.submit(1, 2, "griefing", 9000, true)
	_check(not r.ok and r.error == REPORTS.ERR_DUPLICATE, "the same target twice refused")
	r = ledger.submit(1, 3, "afk", 1500, true)
	_check(not r.ok and r.error == REPORTS.ERR_COOLDOWN, "a second report inside the cooldown refused")
	_check(ledger.reports_sent(1) == 1, "a refused report is not counted")
	r = ledger.submit(1, 3, "afk", 1000 + REPORTS.COOLDOWN_MS, true)
	_check(r.ok, "after the cooldown the next report is accepted")
	r = ledger.submit(1, 4, "afk", 20000, true)
	_check(r.ok, "third report accepted")
	r = ledger.submit(1, 5, "afk", 40000, true)
	_check(not r.ok and r.error == REPORTS.ERR_LIMIT, "the fourth report in a match is refused")
	_check(ledger.has_reported(1, 2) and not ledger.has_reported(1, 5), "has_reported")

	# Review flag fires exactly once, on the third different reporter.
	var many = REPORTS.Ledger.new()
	var reviews := 0
	for reporter in [10, 11, 12, 13]:
		var result: Dictionary = many.submit(reporter, 99, "cheating", reporter * 10000, true)
		_check(result.ok, "reporter %d accepted" % reporter)
		if result.review:
			reviews += 1
	_check(reviews == 1 and many.distinct_reporters(99) == 4, "the review flag is raised once (%d) with four reporters" % reviews)
	# Leaving clears the cooldown but not the record.
	many.forget_reporter(10)
	_check(many.distinct_reporters(99) == 4 and many.has_reported(10, 99), "a left reporter's report stays on record")

	var rec: Dictionary = REPORTS.record("u1", "u2", "A".repeat(40), "Bob", "cheating", "ABC123", "ffa", 1700000000)
	_check(str(rec.reporter_name).length() == 24 and rec.reason == "cheating" and rec.room_code == "ABC123", "record is trimmed and complete")

	if failures.is_empty():
		print("PASS: player report rules")
		quit(0)
	else:
		for failure in failures:
			push_error(failure)
		quit(1)
