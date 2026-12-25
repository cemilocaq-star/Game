extends RefCounted
## Reads a server's GET /status answer (see server/render_entrypoint.py) and says whether this game can play on it.
## An unreadable or missing answer never blocks: servers that predate /status answer plain HTTP with a generic
## "ok" body (no protocol number) and must keep working.

## {"compatible": bool, "legacy": bool, "reason": String}
static func check(http_code: int, body: String, client_protocol: int) -> Dictionary:
	var result := {"compatible": true, "legacy": true, "reason": ""}
	if http_code < 200 or http_code >= 300:
		return result
	var json := JSON.new()
	if json.parse(body) != OK: # parse() reports the error as a value, it does not print an engine error
		return result
	var parsed: Variant = json.data
	if typeof(parsed) != TYPE_DICTIONARY:
		return result
	var status: Dictionary = parsed
	var protocol: Variant = status.get("protocol", null)
	if typeof(protocol) != TYPE_FLOAT and typeof(protocol) != TYPE_INT:
		return result # an older server: it has no protocol number, so nothing to compare
	result.legacy = false
	if int(protocol) > client_protocol:
		result.compatible = false
		result.reason = "This server is newer than your game: update OxenWar"
	elif int(protocol) < client_protocol:
		result.compatible = false
		result.reason = "This server is still being updated"
	elif str(status.get("status", "ok")) == "draining":
		result.compatible = false
		result.reason = "The server is restarting"
	elif str(status.get("status", "ok")) == "stale":
		result.compatible = false
		result.reason = "The server is not responding"
	elif status.has("free_slots") and int(status.get("free_slots", 1)) <= 0:
		result.compatible = false
		result.reason = "The server is full"
	return result
