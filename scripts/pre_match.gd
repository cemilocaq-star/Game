extends RefCounted
## What happens to a room before its match starts: warm-up (everybody can move and try the weapons,
## nothing is counted), one shared countdown, then the match. The dedicated server owns one per room and
## acts on the events `step` returns; clients only see `to_dict()`. Pure logic, no scene:
## tests/test_pre_match.gd drives it with synthetic time.
##
## A player is "loaded" once their client has built the map and compiled what it needs, and "ready" once
## they pressed the button. The countdown starts when everybody is loaded and either everybody is ready,
## or two or more players have waited WARMUP_MAX_SECONDS. A player who never reports is treated as
## loaded after LOAD_TIMEOUT_SECONDS, so one broken client cannot hold a room.

const STAGE_WARMUP := "warmup"
const STAGE_COUNTDOWN := "countdown"
const STAGE_LIVE := "live"

const WARMUP_MAX_SECONDS := 45.0
const COUNTDOWN_SECONDS := 5.0
## The next round of the same room (after the vote) needs no warm-up, only a short count.
const NEXT_ROUND_COUNTDOWN_SECONDS := 3.0
const LOAD_TIMEOUT_SECONDS := 15.0
## Protection of somebody who joins a running match, until their client says it has loaded.
const LATE_JOIN_PROTECT_SECONDS := 8.0

var stage := STAGE_WARMUP
## Seconds left of the countdown.
var left := 0.0
## Seconds two or more players have been waiting in warm-up.
var waited := 0.0
## True when the countdown started without waiting for "ready" (time ran out, or a next round):
## taking "ready" back does not stop it then.
var forced := false

var _players: Dictionary = {} # id -> {"loaded": bool, "ready": bool, "age": float}
var _unready_requested := false
var _timed_out: Array[String] = []


func add_player(id: String) -> void:
	_players[id] = {"loaded": false, "ready": false, "age": 0.0}


func remove_player(id: String) -> void:
	_players.erase(id)


func has_player(id: String) -> bool:
	return _players.has(id)


## True when the player's client still has to report that it finished loading.
func is_loading(id: String) -> bool:
	return _players.has(id) and not bool(_players[id].loaded)


func is_ready(id: String) -> bool:
	return _players.has(id) and bool(_players[id].ready)


## Returns true when this changed something.
func set_loaded(id: String) -> bool:
	if not is_loading(id):
		return false
	_players[id].loaded = true
	return true


## Returns true when this changed something. "Ready" means nothing once the match runs.
func set_ready(id: String, ready: bool) -> bool:
	if stage == STAGE_LIVE or not _players.has(id) or bool(_players[id].ready) == ready:
		return false
	_players[id].ready = ready
	if not ready and stage == STAGE_COUNTDOWN:
		_unready_requested = true
	return true


func is_live() -> bool:
	return stage == STAGE_LIVE


func player_count() -> int:
	return _players.size()


func loaded_count() -> int:
	var count := 0
	for entry in _players.values():
		count += 1 if bool(entry.loaded) else 0
	return count


func ready_count() -> int:
	var count := 0
	for entry in _players.values():
		count += 1 if bool(entry.ready) else 0
	return count


## Ids whose load timed out since the last call.
func take_timed_out() -> Array[String]:
	var ids := _timed_out
	_timed_out = [] as Array[String]
	return ids


## Back to warm-up (a team emptied out). Who has loaded stays loaded; "ready" has to be said again.
func reset() -> void:
	stage = STAGE_WARMUP
	left = 0.0
	waited = 0.0
	forced = false
	_unready_requested = false
	for entry in _players.values():
		entry.ready = false


## The next round of a room that has already played: a short countdown nobody has to confirm.
func begin_next_round() -> void:
	stage = STAGE_COUNTDOWN
	left = NEXT_ROUND_COUNTDOWN_SECONDS
	forced = true
	_unready_requested = false


## Advances the clocks. `eligible` says whether the room's mode could start a match with who is here
## (for a competitive match: somebody on both teams). Returns, in order, any of "countdown_started",
## "countdown_cancelled", "match_start" and "load_timeout" (see `take_timed_out`).
func step(delta: float, eligible: bool) -> Array[String]:
	var events: Array[String] = []
	if delta <= 0.0:
		return events
	for id in _players:
		var entry: Dictionary = _players[id]
		if not bool(entry.loaded):
			entry.age = float(entry.age) + delta
			if float(entry.age) >= LOAD_TIMEOUT_SECONDS:
				entry.loaded = true
				_timed_out.append(str(id))
	if not _timed_out.is_empty():
		events.append("load_timeout")
	if stage == STAGE_LIVE:
		return events
	var count := player_count()
	if stage == STAGE_COUNTDOWN:
		if not eligible or count == 0 or (_unready_requested and not forced):
			stage = STAGE_WARMUP
			left = 0.0
			waited = 0.0
			_unready_requested = false
			events.append("countdown_cancelled")
			return events
		left = maxf(0.0, left - delta)
		if left <= 0.0:
			stage = STAGE_LIVE
			events.append("match_start")
		return events
	if not eligible or count == 0:
		waited = 0.0
		return events
	waited = waited + delta if count >= 2 else 0.0
	if loaded_count() < count:
		return events
	var all_ready := ready_count() == count
	if all_ready or (count >= 2 and waited >= WARMUP_MAX_SECONDS):
		stage = STAGE_COUNTDOWN
		left = COUNTDOWN_SECONDS
		forced = not all_ready
		_unready_requested = false
		events.append("countdown_started")
	return events


## The compact dictionary sent to clients with the room state. "auto_left" is how long until the match
## starts even if not everybody presses ready (-1: it will not, somebody has to press).
func to_dict() -> Dictionary:
	var auto_left := -1.0
	if stage == STAGE_WARMUP and player_count() >= 2:
		auto_left = maxf(0.0, WARMUP_MAX_SECONDS - waited)
	return {
		"stage": stage, "left": left, "auto_left": auto_left,
		"players": player_count(), "loaded": loaded_count(), "ready": ready_count(),
	}
