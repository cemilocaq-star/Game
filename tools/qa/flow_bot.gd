extends SceneTree
## A second (and third...) player for tools/qa/measure_join_flow.gd and the captures: a headless guest that joins the
## quick match of OXENWAR_FLOW_MODE on a local open server and stands there. Lives for OXENWAR_BOT_SECONDS.

const NET := preload("res://scripts/oxenwar_network.gd")
const STUB := preload("res://tests/online/stub_player.gd")


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	for action in ["move_left", "move_right", "move_forward", "move_back", "jump", "slide", "dash", "sprint"]:
		if not InputMap.has_action(action):
			InputMap.add_action(action)
	var net := NET.new()
	net.name = "OxenWarNet"
	var holder := Node3D.new()
	holder.name = "Main" # RPC paths must match the server's scene (main.tscn)
	root.add_child(holder)
	holder.add_child(net)
	var stub := STUB.new()
	root.add_child(stub)
	var bot_name := OS.get_environment("OXENWAR_BOT_NAME")
	if bot_name.is_empty():
		bot_name = "Bot"
	net.set_local_player(stub, bot_name, Color.CYAN)
	var mode := OS.get_environment("OXENWAR_FLOW_MODE")
	if mode.is_empty():
		mode = "ffa"
	net.authentication_changed.connect(func(ok: bool, _message: String):
		if ok:
			net.request_quick_match(mode, 0))
	# The pre-match (newer servers) waits for every player to report loaded and ready; an older server has no such
	# calls. The bot presses ready a few seconds after entering (OXENWAR_BOT_READY_AFTER), like a person would.
	var told := {}
	net.room_state_changed.connect(func(state: Dictionary):
		if state.has("prematch") and net.has_method("request_match_loaded") and not told.has("loaded"):
			told["loaded"] = true
			net.request_match_loaded()
			var after := float(OS.get_environment("OXENWAR_BOT_READY_AFTER"))
			create_timer(after if after > 0.0 else 6.0).timeout.connect(func(): net.request_match_ready(true)))
	net.connect_as_guest("127.0.0.1", bot_name)
	var seconds := float(OS.get_environment("OXENWAR_BOT_SECONDS"))
	await create_timer(seconds if seconds > 0.0 else 30.0).timeout
	quit(0)
