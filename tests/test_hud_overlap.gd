extends SceneTree
## Everything the HUD can show at once, on a PC and on phones of seven shapes (with and without a notch):
## no part covers another, the middle of the view stays free, texts fit their boxes. Also the rules of the
## short notices (priority, at most two lines, stale ones dropped), the plant / defuse prompt and Use
## button, and the shortcuts that moved into the pause menu.

const PROBE := preload("res://tools/qa/touch_layout_probe.gd")
const MAIN_SCRIPT := preload("res://scripts/main.gd")
const PLAYER := preload("res://scripts/player.gd")
const NOTICE_CENTER := preload("res://scripts/ui/notice_center.gd")
const WORLD := preload("res://scripts/map_world_builder.gd")
const RATIOS := {"4:3": 4.0 / 3.0, "3:2": 1.5, "16:9": 16.0 / 9.0, "18:9": 2.0, "19.5:9": 19.5 / 9.0, "20:9": 20.0 / 9.0, "21:9": 21.0 / 9.0}

## Counts the requests the HUD would send; nothing goes over a network.
class FakeNetwork extends "res://scripts/oxenwar_network.gd":
	var objective_requests := 0
	var drop_requests := 0
	func _ready() -> void:
		pass
	func _process(_delta: float) -> void:
		pass
	func _physics_process(_delta: float) -> void:
		pass
	func request_objective_interact() -> void:
		objective_requests += 1
	func request_objective_drop() -> void:
		drop_requests += 1

var failures: Array[String] = []
var checks := 0


func _check(ok: bool, message: String) -> void:
	checks += 1
	if not ok:
		failures.append(message)
		print("FAIL: ", message)


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	_test_notice_rules()
	for label in RATIOS.keys():
		for inset in [Vector2.ZERO, Vector2(44.0, 0.0)]:
			var tag := "phone %s%s" % [label, " +notch" if inset != Vector2.ZERO else ""]
			var result: Dictionary = await PROBE.measure(self, RATIOS[label], inset)
			await _check_screen(tag, result.harness, true)
			result.harness.queue_free()
			result.player.queue_free()
			await process_frame
	for size in [Vector2(1280, 720), Vector2(1600, 720), Vector2(1280, 960)]:
		OS.set_environment("OXENWAR_FORCE_TOUCH", "0")
		root.size = Vector2i(size)
		var harness := _harness()
		harness.call("_build_hud")
		var ui_root = harness.get("_ui_root")
		ui_root.size = size
		ui_root.refresh()
		for i in range(3):
			await process_frame
		await _check_screen("PC %dx%d" % [size.x, size.y], harness, false)
		harness.get("player").queue_free()
		harness.queue_free()
		await process_frame
	await _test_objective_and_menu()
	OS.set_environment("OXENWAR_FORCE_TOUCH", "0")
	if failures.is_empty():
		print("PASS: %d HUD overlap, notice, objective and shortcut checks" % checks)
	quit(0 if failures.is_empty() else 1)


func _harness() -> Node3D:
	PROBE.ensure_actions()
	var harness := Node3D.new()
	harness.set_script(MAIN_SCRIPT)
	var player = PLAYER.new()
	root.add_child(player)
	harness.set("player", player)
	harness.set("graphics", GraphicsManager.new())
	root.add_child(harness)
	return harness


## The visible parts of the HUD as rectangles in the content's logical pixels.
func _parts(harness: Node) -> Dictionary:
	var content: Control = harness.get("_ui_root").content
	var to_content := content.get_global_transform().affine_inverse()
	var parts := {}
	var controls := {}
	for node_name in ["ScorePlate", "VitalsPanel", "RoundPlate", "SystemBar", "WeaponCard"]:
		controls[node_name] = content.get_node(node_name)
	controls["place name"] = harness.get("status_label")
	controls["objective"] = harness.get("objective_label")
	controls["ready"] = content.get_node("MatchStart/ReadyButton")
	controls["notices"] = harness.get("_notices")
	controls["use"] = harness.get("_touch_use_button")
	for child in content.get_children():
		if str(child.name).begins_with("Touch") or str(child.name) in ["StandoffStyleMovementJoystick", "EmoteButton"]:
			if str(child.name) != "Touch_objective_interact":
				controls[str(child.name)] = child
	var feed: VBoxContainer = harness.get("kill_feed_container")
	for index in range(feed.get_child_count()):
		controls["kill %d" % index] = (feed.get_child(index) as Control).get_child(0)
	for key: String in controls:
		var control := controls[key] as Control
		if control == null or not control.is_visible_in_tree():
			continue
		var rect := Rect2(to_content * control.get_global_transform().origin, control.size)
		if key.begins_with("kill") and feed.clip_contents:
			# Only what the clipped feed really draws.
			rect = rect.intersection(Rect2(to_content * feed.get_global_transform().origin, feed.size))
			_check(rect.size.y >= control.size.y - 0.5, "%s is not cut off by the feed (%.0f of %.0f px)" % [key, rect.size.y, control.size.y])
		parts[key] = rect
	return parts


func _check_screen(tag: String, harness: Node, touch: bool) -> void:
	var content: Control = harness.get("_ui_root").content
	var view := Rect2(Vector2.ZERO, content.size)
	var lobby: Control = harness.get("lobby_panel")
	lobby.visible = false
	for i in range(8):
		harness.call("_on_kill_feed_received", "Rasim_Longname", "Orxan_Longname", "ASSAULT RIFLE")
	var notices: Node = harness.get("_notices")
	harness.call("_notice", "OX STAMPEDE • CLEAR THE MARKED AVENUE", NOTICE_CENTER.CRITICAL)
	harness.call("_notice", "PLAYERNAME_LONG  •  UNSTOPPABLE x7  •  +60 SCORE", NOTICE_CENTER.IMPORTANT)
	var ready: Button = content.get_node("MatchStart/ReadyButton")
	var round_label: Label = harness.get("round_label")
	var event_label: Label = harness.get("event_label")
	var objective: Label = harness.get("objective_label")
	var status: Label = harness.get("status_label")
	var use: Button = harness.get("_touch_use_button")
	# The two busiest moments: the warm-up (READY button) and a live objective round (objective, Use button).
	for state in ["warm-up", "live round"]:
		var warm: bool = state == "warm-up"
		ready.visible = warm
		round_label.text = "WARM-UP" if warm else "04:59"
		event_label.text = "3/16 READY  •  STARTS IN 45" if warm else "LEBRON JAMES: YOU ARE MY SUNSHINE  45"
		event_label.visible = true
		status.text = "BLUE SPAWN"
		objective.visible = not warm
		objective.text = "ROUND 12/12  •  RED 6 - 5 BLUE  •  PLANT AT A OR B"
		if use != null:
			use.visible = not warm
		for i in range(4):
			await process_frame
		notices.call("tick", 0.2)
		var parts := _parts(harness)
		_check(parts.has("notices") and parts.has("kill 0") and parts.has("RoundPlate"), "%s %s: notices, kill feed and clock are on screen" % [tag, state])
		var names := parts.keys()
		for i in range(names.size()):
			var a: Rect2 = parts[names[i]]
			_check(view.grow(0.5).encloses(a), "%s %s: %s stays on screen %s of %s" % [tag, state, names[i], str(a), str(view.size)])
			for j in range(i + 1, names.size()):
				var b: Rect2 = parts[names[j]]
				_check(not a.intersects(b), "%s %s: %s %s overlaps %s %s" % [tag, state, names[i], str(a), names[j], str(b)])
		# The crosshair and a small box around it stay clear of the HUD.
		var centre := Rect2(view.size * 0.5 - Vector2(60.0, 20.0), Vector2(120.0, 40.0))
		for key: String in names:
			if key != "use":
				_check(not centre.intersects(parts[key]), "%s %s: %s leaves the middle of the view free %s" % [tag, state, key, str(parts[key])])
		_check(_text_width(round_label) <= round_label.size.x, "%s %s: '%s' fits the clock" % [tag, state, round_label.text])
		if view.size.x >= 1100.0:
			_check(_text_width(event_label) <= event_label.size.x, "%s %s: '%s' fits the clock's second line (%.0f of %.0f)" % [tag, state, event_label.text, _text_width(event_label), event_label.size.x])
	# Without a second line the clock is small again.
	event_label.visible = false
	for i in range(2):
		await process_frame
	var plate: Control = content.get_node("RoundPlate")
	_check(plate.size.y <= 44.0 and plate.size.x <= 180.0, "%s: the clock alone is compact %s" % [tag, str(plate.size)])
	# A PC keeps only Menu on screen, a phone Scores and Menu.
	var on_screen: Array[String] = []
	for button in content.get_node("SystemBar").get_children():
		if (button as Control).visible:
			on_screen.append(str(button.name))
	var expected: Array[String] = ["PauseMenuButton"]
	if touch:
		expected.push_front("ScoreboardButton")
	_check(on_screen == expected, "%s: system buttons on screen are %s" % [tag, str(on_screen)])


func _text_width(label: Label) -> float:
	return label.get_theme_font("font").get_string_size(label.text, HORIZONTAL_ALIGNMENT_LEFT, -1, label.get_theme_font_size("font_size")).x


func _test_notice_rules() -> void:
	var box: Node = NOTICE_CENTER.new()
	root.add_child(box)
	box.set_process(false)
	box.push("first", NOTICE_CENTER.INFO)
	box.push("first", NOTICE_CENTER.INFO)
	_check(box.shown_texts() == ["first"], "the same message is not shown twice")
	box.push("second", NOTICE_CENTER.INFO)
	box.push("third", NOTICE_CENTER.INFO)
	_check(box.shown_texts() == ["first", "second"] and box.waiting_count() == 1, "at most two lines; a third message of the same kind waits")
	box.push("warning", NOTICE_CENTER.CRITICAL)
	_check("warning" in box.shown_texts() and box.shown_texts().size() == 2, "a warning is shown at once %s" % str(box.shown_texts()))
	box.push("round", NOTICE_CENTER.IMPORTANT)
	_check(box.shown_texts() == ["warning", "round"], "important news pushes ordinary chatter out, not the warning %s" % str(box.shown_texts()))
	for i in range(10):
		box.push("chatter %d" % i, NOTICE_CENTER.INFO)
	_check(box.waiting_count() <= NOTICE_CENTER.MAX_WAITING, "the queue stays short (%d)" % box.waiting_count())
	for i in range(200):
		box.tick(0.05)
	_check(box.shown_texts().is_empty() and box.waiting_count() == 0 and box.get_child_count() == 0, "after ten seconds nothing is left")
	box.push("old chatter", NOTICE_CENTER.INFO)
	box.tick(5.0)
	box.held = true
	box.push("stale", NOTICE_CENTER.INFO)
	box.push("kept", NOTICE_CENTER.CRITICAL)
	_check(not box.visible and box.shown_texts().is_empty(), "nothing is drawn while the countdown owns the screen")
	for i in range(100):
		box.tick(0.05)
	box.held = false
	box.tick(0.05)
	_check(box.visible and box.shown_texts() == ["kept"], "after it, the warning is still there and old chatter is not %s" % str(box.shown_texts()))
	for i in range(NOTICE_CENTER.MAX_WAITING + 4):
		box.push("warning %d" % i, NOTICE_CENTER.CRITICAL)
	_check(box.shown_texts().size() == NOTICE_CENTER.MAX_VISIBLE, "even warnings never take more than two lines")
	box.clear()
	_check(box.get_child_count() == 0 and box.waiting_count() == 0, "clear() empties it")
	box.queue_free()


func _test_objective_and_menu() -> void:
	for touch in [false, true]:
		var tag := "touch" if touch else "PC"
		OS.set_environment("OXENWAR_FORCE_TOUCH", "1" if touch else "0")
		var harness := _harness()
		var fake := FakeNetwork.new()
		fake.is_authenticated = true
		harness.add_child(fake)
		harness.set("network", fake)
		harness.call("_build_hud")
		for i in range(3):
			await process_frame
		var player: Node3D = harness.get("player")
		var label: Label = harness.get("objective_label")
		var site: Vector3 = WORLD.objective_site(0, "A") + Vector3(0.0, 1.5, 0.0)
		harness.set("active_map_index", 0)
		harness.set("active_room_mode", "demolition")
		harness.set("_local_team_id", "red")
		# IP-3: only the carrier can plant, so the prompt and Use button need the server to name this peer as carrier.
		harness.set("_local_peer_override", 7)
		var carry_state := {"planted": false, "site": "", "fuse": 0.0, "action": "", "progress": 0.0, "result": "PLANT THE ENERGY CORE", "carrier": 7, "dropped": false, "drop_position": Vector3.ZERO}
		harness.set("_objective", carry_state)
		player.global_position = site + Vector3(30.0, 0.0, 0.0)
		harness.call("_update_hud")
		_check(label.text.begins_with("YOU CARRY THE CORE  •  PLANT AT A OR B"), "%s: the carrier sees the job and that they carry (%s)" % [tag, label.text])
		var use: Button = harness.get("_touch_use_button")
		if touch:
			_check(use != null and not use.visible, "touch: no Use button away from a site")
		player.global_position = site
		harness.call("_update_hud")
		_check(label.text.begins_with("YOU CARRY THE CORE  •  PLANT AT A OR B") and (touch or label.text.contains("PRESS F")), "%s: the prompt appears at a site (%s)" % [tag, label.text])
		if touch:
			_check(use.visible, "touch: Use appears at a site")
			use.button_down.emit()
			_check(fake.objective_requests == 1, "touch: Use asks the server to plant (%d requests)" % fake.objective_requests)
			player.global_position = site + Vector3(30.0, 0.0, 0.0)
			harness.call("_update_hud")
			_check(not use.visible and not Input.is_action_pressed("objective_interact"), "touch: walking away hides Use and lets the action go")
		# Somebody else carries: standing at the site does nothing for this attacker.
		var other := carry_state.duplicate()
		other["carrier"] = 9
		harness.set("_objective", other)
		player.global_position = site
		harness.call("_update_hud")
		_check(label.text == "ESCORT THE CORE CARRIER", "%s: a non-carrier is told to escort (%s)" % [tag, label.text])
		if touch:
			_check(not use.visible, "touch: no Use at a site for a non-carrier")
			_check(not (harness.get("_touch_drop_button") as Button).visible, "touch: no Drop button for a non-carrier")
		# The core lies near this attacker: pick-up prompt; far away: no Use.
		var dropped := carry_state.duplicate()
		dropped["carrier"] = 0
		dropped["dropped"] = true
		dropped["drop_position"] = player.global_position + Vector3(1.0, 0.0, 0.0)
		harness.set("_objective", dropped)
		harness.call("_update_hud")
		_check(label.text.begins_with("CORE DROPPED  •  PICK IT UP"), "%s: a dropped core nearby offers the pick-up (%s)" % [tag, label.text])
		if touch:
			_check(use.visible, "touch: Use appears next to a dropped core")
		dropped["drop_position"] = player.global_position + Vector3(25.0, 0.0, 0.0)
		harness.set("_objective", dropped)
		harness.call("_update_hud")
		_check(not bool(harness.call("_can_use_objective")), "%s: far from the dropped core there is nothing to use" % tag)
		if touch:
			# The carrier gets a Drop button that asks the server; it goes away with the core.
			harness.set("_objective", carry_state)
			harness.call("_update_hud")
			var drop_button: Button = harness.get("_touch_drop_button")
			_check(drop_button.visible, "touch: the carrier has a Drop button")
			drop_button.button_down.emit()
			_check(fake.drop_requests == 1, "touch: Drop asks the server (%d requests)" % fake.drop_requests)
			harness.set("_objective", dropped)
			harness.call("_update_hud")
			_check(not drop_button.visible, "touch: Drop is hidden once the core is dropped")
		# The dropped core is drawn where the snapshot says, and only while it is dropped.
		var snap := {"mode": "demolition", "bomb_carry": {"carrier": 0, "dropped": true, "position": Vector3(3, 1, 4)}}
		harness.call("_update_dropped_core", snap)
		var marker: Node3D = harness.get("_dropped_core_marker")
		_check(marker != null and marker.global_position.distance_to(Vector3(3, 1, 4)) < 0.01 and marker.get_child_count() == 2, "%s: the dropped core is marked at the server's position with two meshes" % tag)
		snap["bomb_carry"] = {"carrier": 7, "dropped": false, "position": Vector3.ZERO}
		harness.call("_update_dropped_core", snap)
		_check(harness.get("_dropped_core_marker") == null, "%s: the marker goes away when somebody carries the core" % tag)
		harness.set("_local_team_id", "blue")
		harness.set("_objective", {"planted": true, "site": "A", "fuse": 22.4, "action": "defuse", "progress": 1.5, "result": "ENERGY CORE PLANTED • SITE A"})
		player.global_position = site
		harness.call("_update_hud")
		_check(label.text == "CORE AT A  •  23 SEC  •  DEFUSING 50%", "%s: defuse progress (%s)" % [tag, label.text])
		harness.set("active_room_mode", "ffa")
		harness.set("_objective", {})
		harness.call("_update_hud")
		_check(not label.visible, "%s: free-for-all has no objective line" % tag)
		# The shortcuts that left the screen are in the pause menu and work.
		var menu: Node = harness.get("pause_menu")
		var row: Node = menu.find_child("Shortcuts", true, false)
		var names: Array[String] = []
		if row != null:
			for button in row.get_children():
				names.append(str(button.name))
		var wanted: Array[String] = ["ArsenalShortcut", "LobbyShortcut", "PerfShortcut"]
		if touch:
			wanted.append("ViewShortcut")
		else:
			wanted.push_front("ScoresShortcut")
		_check(names == wanted, "%s: pause menu shortcuts %s" % [tag, str(names)])
		if not touch and row != null:
			var board: Control = harness.get("scoreboard_panel")
			(row.get_node("ScoresShortcut") as Button).pressed.emit()
			_check(board.visible, "PC: the Scores shortcut opens the scoreboard")
			var stats: Label = harness.get("scoreboard_local_stats")
			_check("FIREARMS" in stats.text, "PC: the scoreboard carries level and weapon mastery (%s)" % stats.text)
		player.queue_free()
		harness.queue_free()
		await process_frame
