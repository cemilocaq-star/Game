extends RefCounted
## Player reports (cheating, team killing, griefing, being AFK, an offensive name). Pure rules with an
## injected clock, so they are unit-tested without a socket (tests/test_player_reports.gd).
##
## The server owns a ReportLedger per room. A report is accepted only when it is allowed by the rules
## below; nothing here punishes anybody. Accepted reports are logged and, when the identity service is
## set up for it, stored (supabase/migrations/..._player_reports.sql) so a human can review them.
## Automatic punishment from raw report counts is deliberately not done: a group could abuse it.

const REASONS := {
	"cheating": "Cheating",
	"team_killing": "Team killing",
	"griefing": "Griefing",
	"afk": "Away from keyboard",
	"offensive_name": "Offensive name",
}
const MAX_REPORTS_PER_MATCH := 3
const COOLDOWN_MS := 4000
## A player reported by this many different people in one match is flagged for review in the log.
const REVIEW_THRESHOLD := 3

const OK := ""
const ERR_SELF := "You cannot report yourself"
const ERR_REASON := "Pick a reason"
const ERR_TARGET := "That player is not in your room"
const ERR_DUPLICATE := "You already reported that player in this match"
const ERR_LIMIT := "Report limit reached for this match"
const ERR_COOLDOWN := "Wait a moment before sending another report"


static func reason_ids() -> Array[String]:
	var ids: Array[String] = []
	for id in REASONS.keys():
		ids.append(str(id))
	return ids


static func is_valid_reason(reason: String) -> bool:
	return REASONS.has(reason)


static func reason_label(reason: String) -> String:
	return str(REASONS.get(reason, reason))


class Ledger extends RefCounted:
	var _by_reporter: Dictionary = {} # reporter id -> {target id -> reason}
	var _last_ms: Dictionary = {} # reporter id -> time of the last accepted report
	var _against: Dictionary = {} # target id -> {reporter id -> reason}

	## Returns {"ok": bool, "error": String, "distinct": int (reporters against the target so far),
	## "review": bool (this report made the target reach the review threshold)}.
	## `target_in_room` is decided by the caller (the room's member list).
	func submit(reporter: int, target: int, reason: String, now_ms: int, target_in_room: bool) -> Dictionary:
		var fail := func(error: String) -> Dictionary:
			return {"ok": false, "error": error, "distinct": distinct_reporters(target), "review": false}
		if reporter == target:
			return fail.call(ERR_SELF)
		if not REASONS.has(reason):
			return fail.call(ERR_REASON)
		if not target_in_room:
			return fail.call(ERR_TARGET)
		var mine: Dictionary = _by_reporter.get(reporter, {})
		if mine.has(target):
			return fail.call(ERR_DUPLICATE)
		if mine.size() >= MAX_REPORTS_PER_MATCH:
			return fail.call(ERR_LIMIT)
		if _last_ms.has(reporter) and now_ms - int(_last_ms[reporter]) < COOLDOWN_MS:
			return fail.call(ERR_COOLDOWN)
		mine[target] = reason
		_by_reporter[reporter] = mine
		_last_ms[reporter] = now_ms
		var against: Dictionary = _against.get(target, {})
		against[reporter] = reason
		_against[target] = against
		var count := against.size()
		return {"ok": true, "error": OK, "distinct": count, "review": count == REVIEW_THRESHOLD}

	func distinct_reporters(target: int) -> int:
		return (_against.get(target, {}) as Dictionary).size()

	func reports_sent(reporter: int) -> int:
		return (_by_reporter.get(reporter, {}) as Dictionary).size()

	func has_reported(reporter: int, target: int) -> bool:
		return (_by_reporter.get(reporter, {}) as Dictionary).has(target)

	## A peer left the room: their reports stay on record, but their limits and cooldown go away.
	func forget_reporter(peer: int) -> void:
		_last_ms.erase(peer)


## One record for the review table / log line. Ids are account ids (empty for guests).
static func record(reporter_user: String, target_user: String, reporter_name: String, target_name: String, reason: String, room_code: String, mode: String, unix_time: int) -> Dictionary:
	return {
		"reporter_user_id": reporter_user, "target_user_id": target_user,
		"reporter_name": reporter_name.left(24), "target_name": target_name.left(24),
		"reason": reason, "room_code": room_code, "mode": mode, "reported_at": unix_time,
	}
