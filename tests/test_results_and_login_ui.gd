extends SceneTree
## The end-of-match screen (banner, stat tiles, table with the local row lit, XP slot, back button),
## the login card (icons, OR divider) and the icons on the menu tabs.

const RESULTS := preload("res://scripts/ui/results_screen.gd")
const MENU := preload("res://scripts/oxenwar_menu.gd")
const ICONS := preload("res://scripts/ui/ui_icons.gd")

var failures: Array[String] = []


func _initialize() -> void:
	call_deferred("_run_tests")


func _check(condition: bool, message: String) -> void:
	if not condition:
		failures.append(message)


func _run_tests() -> void:
	root.size = Vector2i(1280, 720)
	_test_results()
	await _test_menu()
	if failures.is_empty():
		print("PASS: results screen, login card and tab icons")
		quit(0)
	else:
		for failure in failures:
			push_error(failure)
		quit(1)


func _test_results() -> void:
	var layer := CanvasLayer.new()
	root.add_child(layer)
	var standings: Array = []
	for index in range(8):
		standings.append({"name": "Player%d" % index, "kills": 10 - index, "deaths": index, "score": 900 - index * 50, "damage_dealt": 1200.0 - index * 90.0, "is_local": index == 2, "team_id": "red" if index % 2 == 0 else "blue"})
	var screen: Dictionary = RESULTS.build(layer, {
		"title": "MATCH RESULTS", "banner": "RED TEAM WINS  •  30 - 20", "banner_color": Color.RED, "mvp": "Player0",
		"local": {"kills": 8, "deaths": 2, "score": 800, "accuracy": 41.6, "hits": 20, "shots": 48, "damage": 1020.0, "received": 400.0},
		"standings": standings, "team_line": "RED TEAM  30 KILLS     •     BLUE TEAM  20 KILLS",
	})
	var overlay: Control = screen.overlay
	_check(overlay.name == "MatchResultsOverlay" and overlay.mouse_filter == Control.MOUSE_FILTER_STOP, "the overlay blocks clicks to the game behind it")
	_check(overlay.find_child("ResultBanner", true, false) is Label and (overlay.find_child("ResultBanner", true, false) as Label).text.begins_with("RED TEAM"), "the banner shows the result")
	_check((overlay.find_child("Value_ACCURACY", true, false) as Label).text == "42%", "accuracy tile is rounded")
	_check((overlay.find_child("Value_KILLS", true, false) as Label).text == "8", "kills tile shows the local kills")
	_check(overlay.find_child("StatTiles", true, false).get_child_count() == 5, "five stat tiles")
	_check(overlay.find_child("ResultRow_6", true, false) != null and overlay.find_child("ResultRow_7", true, false) == null, "the table shows the top six")
	var local_row := overlay.find_child("ResultRow_3", true, false) as PanelContainer
	var plain_row := overlay.find_child("ResultRow_2", true, false) as PanelContainer
	_check((local_row.get_theme_stylebox("panel") as StyleBoxFlat).bg_color.a > 0.1, "the local player's row is lit")
	_check((plain_row.get_theme_stylebox("panel") as StyleBoxFlat).border_width_left == 3, "team rows carry a team stripe")
	_check(screen.xp_slot is VBoxContainer and screen.back_button is Button, "xp slot and back button are returned")
	_check((screen.back_button as Button).icon != null, "the back button has an icon")
	var empty: Dictionary = RESULTS.build(layer, {"standings": []})
	_check(empty.overlay.find_child("ResultRow_1", true, false) == null, "an empty board draws no rows")
	layer.free()


func _test_menu() -> void:
	var menu := MENU.new()
	root.add_child(menu)
	menu.locale = "en"
	menu.call("_build")
	await process_frame
	var card := menu.find_child("AuthCard", true, false)
	_check(card != null, "the login card exists")
	_check(menu.find_child("Icon_play", true, false) != null and menu.find_child("Icon_key", true, false) != null, "login headings carry icons")
	_check((menu.find_child("GuestPlayButton", true, false) as Button).icon != null, "the guest button has an icon")
	for icon_name in MENU.NAV_ICONS.values():
		_check(ICONS.has(icon_name), "tab icon %s exists" % icon_name)
	menu.authenticated = true
	menu.profile = {"username": "Tester", "display_name": "Tester"}
	menu.call("_build")
	await process_frame
	for tab in MENU.NAV_ICONS:
		var button := menu.find_child("Nav_" + tab, true, false) as Button
		_check(button != null and button.icon != null, "the %s tab has an icon" % tab)
	menu.free()
