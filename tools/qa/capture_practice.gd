extends SceneTree
## Offline practice in the real game scene: the bots start, roam and fight; screenshots of what the player sees.
##   OXENWAR_CAPTURE_DIR=<dir> xvfb-run -a -s "-screen 0 1280x720x24" env LIBGL_ALWAYS_SOFTWARE=1 godot --path . \
##       --rendering-driver opengl3 --script tools/qa/capture_practice.gd
## Writes start.png (spawn), bot_close.png (looking at the nearest enemy), fight.png (a bot firing), overview.png.

class OfflineGame extends "res://scripts/main.gd":
	func _request_player_identity() -> void:
		local_player_name = "Practice capture"
		player_profile = {"avatar_color_id": "color_cyan", "outfit_id": "outfit_default"}
		selected_map_index = 0
		pending_launch_action = "practice"

	func _start_multiplayer_client() -> void:
		network = NETWORK_SCRIPT.new()
		network.name = "OxenWarNet"
		add_child(network)

	func _send_presence_heartbeat() -> void:
		pass

var out := "/tmp/practice_capture"
var game: Node3D


func _initialize() -> void:
	call_deferred("_run")


func _shot(name: String) -> void:
	await process_frame
	await process_frame
	var image := root.get_texture().get_image()
	image.save_png("%s/%s.png" % [out, name])
	print("PRACTICE saved ", name)


func _run() -> void:
	var dir := OS.get_environment("OXENWAR_CAPTURE_DIR")
	if not dir.is_empty():
		out = dir
	DirAccess.make_dir_recursive_absolute(out)
	game = OfflineGame.new()
	root.add_child(game)
	for i in range(120):
		await process_frame
	game._start_practice()
	var bots = game._practice
	if bots == null:
		print("PRACTICE no bots started")
		quit(1)
		return
	for i in range(60):
		await process_frame
	await _shot("start")
	# Stage the picture: an enemy 11 m ahead of the player, in the open. The bots are frozen while it is staged.
	bots.set_physics_process(false)
	var enemy = bots.bots[3]
	var ally = bots.bots[1]
	var spot := Vector3(-12.0, 0.0, 0.0)
	game.player.global_position = bots._ground(spot) + Vector3.UP * 0.05
	game.player.rotation.y = -PI * 0.5
	enemy.pos = bots._ground(spot + Vector3(11.0, 0.0, 1.5))
	enemy.yaw = PI * 0.5
	ally.pos = bots._ground(spot + Vector3(5.0, 0.0, -3.5))
	ally.yaw = -PI * 0.5
	bots.player_fighter.protect_left = 60.0
	enemy.protect_left = 60.0
	for i in range(30):
		bots._publish()
		await process_frame
	await _shot("bot_close")
	# The bot shoots at the player: tracer, sound, impact, muzzle animation.
	var aim: Vector3 = game.player.global_position + Vector3.UP * 1.15
	for i in range(3):
		enemy.fire_cd = 0.0
		enemy.pause_left = 0.0
		enemy.burst_left = 5
		bots._bot_fire(enemy, aim, 11.0)
		bots._publish()
		await process_frame
	await _shot("fight")
	# Overview from above.
	var cam := Camera3D.new()
	game.add_child(cam)
	cam.global_position = Vector3(0, 95, 62)
	cam.look_at(Vector3(0, 0, 4), Vector3.UP)
	cam.fov = 60
	cam.make_current()
	for i in range(10):
		await process_frame
	await _shot("overview")
	for b in bots.bots:
		print("PRACTICE bot %s team %s pos %s dead %s kills %d weapon %s" % [b.display_name, b.team, str(b.pos), str(b.dead), b.kills, b.weapon])
	quit(0)
