extends SceneTree
## Headshots: the top fifth of the player capsule takes 1.5x damage (standing and sliding), body hits
## do not, and the server counts them for the client's distinct hit marker.

const NET_SYNC := preload("res://scripts/net_sync.gd")
const SERVER_PLAYER := preload("res://scripts/oxenwar_server_player.gd")
const CROSSHAIR := preload("res://scripts/crosshair_overlay.gd")

var failures: Array[String] = []


func _initialize() -> void:
	call_deferred("_run")


func _check(ok: bool, label: String) -> void:
	if not ok:
		failures.append(label)


func _run() -> void:
	var base := Vector3(2.0, 0.0, -3.0)
	var h := NET_SYNC.PLAYER_HEIGHT
	_check(NET_SYNC.is_headshot(base + Vector3(0, h - 0.05, 0), base, h), "top of the capsule is a head hit")
	_check(NET_SYNC.is_headshot(base + Vector3(0, h * 0.81, 0), base, h), "just inside the head zone counts")
	_check(not NET_SYNC.is_headshot(base + Vector3(0, h * 0.79, 0), base, h), "just below the head zone is a body hit")
	_check(not NET_SYNC.is_headshot(base + Vector3(0, 0.9, 0), base, h), "chest is a body hit")
	var sliding := NET_SYNC.PLAYER_HEIGHT_SLIDING
	_check(NET_SYNC.is_headshot(base + Vector3(0, sliding - 0.1, 0), base, sliding), "a sliding player's head zone scales with the capsule")
	_check(not NET_SYNC.is_headshot(base + Vector3(0, 0.6, 0), base, sliding), "a sliding player's body is not the head")
	_check(is_equal_approx(NET_SYNC.hit_damage(34.0, base + Vector3(0, h - 0.1, 0), base, h), 51.0), "headshot damage is 1.5x (34 -> 51)")
	_check(is_equal_approx(NET_SYNC.hit_damage(34.0, base + Vector3(0, 0.9, 0), base, h), 34.0), "body damage is unchanged")
	# Two headshots with the default blaster kill a full-health player; three body shots are needed otherwise.
	_check(51.0 * 2.0 >= SERVER_PLAYER.MAX_HEALTH and 34.0 * 2.0 < SERVER_PLAYER.MAX_HEALTH, "two headshots kill, two body shots do not")

	var player = SERVER_PLAYER.new()
	_check(player.headshots == 0, "headshots start at zero")
	player.free()

	var overlay = CROSSHAIR.new()
	root.add_child(overlay)
	overlay.flash_hit(false, true)
	_check(overlay._hit_was_headshot and not overlay._hit_was_kill, "the overlay remembers a headshot marker")
	overlay.flash_hit(true, false)
	_check(not overlay._hit_was_headshot, "a normal hit clears the headshot marker")

	if failures.is_empty():
		print("PASS: headshot zone, damage multiplier, counters and marker flag")
		quit(0)
	else:
		for failure in failures:
			push_error(failure)
		quit(1)
