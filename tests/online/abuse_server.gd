extends SceneTree
## Dedicated server for the abuse test: the production network script with short limits (3 s sign-in
## timeout, room cap from ABUSE_MAX_ROOMS). Needs OXENWAR_SERVER_SECRET in the environment.

const NET := preload("res://tests/online/network_under_test.gd")


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	var net := NET.new()
	net.name = "OxenWarNetwork"
	net.auth_timeout_seconds = 3.0
	var vote := float(OS.get_environment("ABUSE_VOTE_SECONDS"))
	if vote > 0.0:
		net.vote_seconds = vote
	var cap := int(OS.get_environment("ABUSE_MAX_ROOMS"))
	if cap > 0:
		net.max_rooms = cap
	root.add_child(net)
	if not net.start_server():
		quit(1)
		return
	print("ONLINE_SERVER_READY")
	await create_timer(90.0).timeout
	quit(0)
