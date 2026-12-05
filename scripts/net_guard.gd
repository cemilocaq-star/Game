extends RefCounted
## Abuse and housekeeping guards for the dedicated server. Pure logic with an injected clock, so the
## rules are covered by headless unit tests (tests/test_net_guard.gd) without opening a socket.
##
##   RateLimiter  per peer and per action: at most one action every `min_interval_ms`.
##   AuthTracker  per peer: when it connected, whether a ticket is being checked right now, how many
##                tries it has used. Peers that never authenticate are reported by `overdue`, so idle
##                connections cannot hold on to the server's connection slots.


class RateLimiter extends RefCounted:
	var _last: Dictionary = {} # peer id -> {action -> last allowed ms}

	## True (and the action is recorded) when the peer may do `action` now.
	func allow(peer_id: int, action: String, now_ms: int, min_interval_ms: int) -> bool:
		var actions: Dictionary = _last.get(peer_id, {})
		if actions.has(action) and now_ms - int(actions[action]) < min_interval_ms:
			return false
		actions[action] = now_ms
		_last[peer_id] = actions
		return true

	func forget(peer_id: int) -> void:
		_last.erase(peer_id)

	func tracked_peers() -> int:
		return _last.size()


class AuthTracker extends RefCounted:
	const OK := ""
	const ALREADY := "already_authenticated"
	const BUSY := "busy"
	const TOO_MANY := "too_many_attempts"

	var max_attempts := 5
	## A ticket check that has not answered after this long is abandoned (the HTTP request times out
	## at 12 s, so this is a backstop).
	var pending_limit_ms := 45000
	var _connected_ms: Dictionary = {} # peer id -> time it connected
	var _pending_since: Dictionary = {} # peer id -> time its ticket check started
	var _attempts: Dictionary = {} # peer id -> tickets sent
	var _authenticated: Dictionary = {} # peer id -> true

	func connected(peer_id: int, now_ms: int) -> void:
		_connected_ms[peer_id] = now_ms

	func is_tracked(peer_id: int) -> bool:
		return _connected_ms.has(peer_id)

	## Starts a ticket check. Returns OK, or why the peer may not try (the check is then not started).
	func begin(peer_id: int, now_ms: int) -> String:
		if _authenticated.has(peer_id):
			return ALREADY
		if _pending_since.has(peer_id) and now_ms - int(_pending_since[peer_id]) < pending_limit_ms:
			return BUSY
		var used := int(_attempts.get(peer_id, 0)) + 1
		_attempts[peer_id] = used
		if used > max_attempts:
			return TOO_MANY
		_pending_since[peer_id] = now_ms
		return OK

	func succeeded(peer_id: int) -> void:
		_pending_since.erase(peer_id)
		_authenticated[peer_id] = true

	func failed(peer_id: int) -> void:
		_pending_since.erase(peer_id)

	func is_authenticated(peer_id: int) -> bool:
		return _authenticated.has(peer_id)

	func is_pending(peer_id: int) -> bool:
		return _pending_since.has(peer_id)

	## Peers that connected more than `timeout_ms` ago and are neither signed in nor in the middle of
	## a ticket check (or whose check has been stuck for `pending_limit_ms`).
	func overdue(now_ms: int, timeout_ms: int) -> Array[int]:
		var result: Array[int] = []
		for peer_id in _connected_ms.keys():
			if _authenticated.has(peer_id):
				continue
			if now_ms - int(_connected_ms[peer_id]) <= timeout_ms:
				continue
			if _pending_since.has(peer_id) and now_ms - int(_pending_since[peer_id]) < pending_limit_ms:
				continue
			result.append(int(peer_id))
		return result

	func forget(peer_id: int) -> void:
		_connected_ms.erase(peer_id)
		_pending_since.erase(peer_id)
		_attempts.erase(peer_id)
		_authenticated.erase(peer_id)

	func tracked_peers() -> int:
		return _connected_ms.size()
