extends SceneTree
## Kill cam and spectate camera: it starts on the killer, follows their eyes, cycles teammates,
## replaces a dead or departed target, and hands the camera back on respawn.

const VIEW := preload("res://scripts/spectate_view.gd")

var failures: Array[String] = []


func _initialize() -> void:
	call_deferred("_run_tests")


func _check(condition: bool, message: String) -> void:
	if not condition:
		failures.append(message)


func _run_tests() -> void:
	var hud := Control.new()
	hud.size = Vector2(1280, 720)
	root.add_child(hud)
	var world := Node3D.new()
	root.add_child(world)
	var own_camera := Camera3D.new()
	world.add_child(own_camera)
	own_camera.make_current()
	var states := {
		7: {"position": Vector3(10, 0, 0), "yaw": 1.0, "pitch": 0.2, "dead": false, "team_id": "blue", "display_name": "Killer"},
		8: {"position": Vector3(0, 0, 12), "yaw": 0.0, "pitch": 0.0, "dead": false, "team_id": "red", "display_name": "Mate"},
		9: {"position": Vector3(5, 0, 5), "yaw": 0.0, "pitch": 0.0, "dead": false, "team_id": "red", "display_name": "Mate2"},
	}
	var view = VIEW.new()
	root.add_child(view)
	view.setup(hud, world, states, {})

	view.begin(7, "Killer", "SMG", 42.0, own_camera, "red")
	_check(view.active, "spectating starts after a death")
	_check(view.target_peer == 7, "the killer is shown first (even from another team)")
	var banner: Label = hud.find_child("KillCamBanner", true, false)
	_check(banner != null and banner.visible and "Killer" in banner.text and "42" in banner.text, "the kill banner names the killer and the distance")
	view._process(0.1)
	_check(view.camera.current, "the spectate camera is the current one")
	_check(view.camera.global_position.distance_to(Vector3(10, 1.55, 0)) < 0.6, "the camera sits at the killer's eyes (%s)" % str(view.camera.global_position))

	view.cycle(1)
	_check(view.target_peer == 8 or view.target_peer == 9, "next switches to a teammate of the local team")
	var first_mate: int = view.target_peer
	view.cycle(1)
	_check(view.target_peer != first_mate and (view.target_peer == 8 or view.target_peer == 9), "the cycle covers teammates")

	# The watched player dies: after the grace time another one is shown.
	states[view.target_peer]["dead"] = true
	var dying: int = view.target_peer
	for step in range(30):
		view._process(0.1)
	_check(view.target_peer != dying and view.target_peer > 0, "a dead target is replaced (%d -> %d)" % [dying, view.target_peer])

	# The watched player leaves.
	var leaving: int = view.target_peer
	states.erase(leaving)
	view._process(0.1)
	_check(view.target_peer != leaving, "a departed target is replaced")

	view.end()
	_check(not view.active and own_camera.current, "the player's own camera is current again after respawn")
	_check(not banner.visible, "the banner goes away on respawn")

	# Nobody to watch: no camera change, the banner still shows.
	var alone = VIEW.new()
	root.add_child(alone)
	var hud2 := Control.new()
	root.add_child(hud2)
	alone.setup(hud2, world, {}, {})
	alone.begin(0, "", "", 0.0, own_camera, "red")
	_check(not alone.active, "no spectating when nobody else is in the room")
	_check(own_camera.current, "the player's camera is kept when there is nobody to watch")

	if failures.is_empty():
		print("PASS: kill cam and spectate camera")
		quit(0)
	else:
		for failure in failures:
			push_error(failure)
		quit(1)
