extends SceneTree
## Weapon skins in the real game script: the arsenal lists them, a locked skin is refused, a free skin is
## put on the weapon in hand and saved, and the server's answer overrides what other players can see.

const MAIN := preload("res://scripts/main.gd")
const SKINS := preload("res://scripts/weapon_skins.gd")
const USER_SETTINGS := preload("res://scripts/user_settings.gd")

var failures: Array[String] = []
var game
var _saved_value: Variant


func _initialize() -> void:
	call_deferred("_run_tests")


func _check(condition: bool, message: String) -> void:
	if not condition:
		failures.append(message)


func _run_tests() -> void:
	_saved_value = USER_SETTINGS.read_value("loadout", "weapon_skins", "{}")
	USER_SETTINGS.write_value("loadout", "weapon_skins", "{}")
	OS.set_environment("OXENWAR_OFFLINE", "1") # hermetic: the game never looks for, or joins, the live server
	OS.set_environment("OXENWAR_NO_BOTS", "1") # offline starts at once now, and this test is not about the practice bots
	game = MAIN.new()
	root.add_child(game)
	for frame in range(30):
		await process_frame
	# The game starts at the main menu; pressing play (as a guest) builds the arena and the HUD.
	var menu = game.find_child("OxenWarMainMenu", true, false)
	if menu == null:
		failures.append("the game shows its main menu first")
		_finish()
		return
	menu.play_requested.emit({"display_name": "Tester", "guest": true, "game_mode": "ffa", "map_index": 0, "launch_action": "quick_match", "profile": {}})
	for frame in range(60):
		await process_frame
	if not is_instance_valid(game.player) or game._skin_buttons.is_empty():
		failures.append("the game built the player (%s) and the skin buttons (%d)" % [str(is_instance_valid(game.player)), game._skin_buttons.size()])
		_finish()
		return
	_check(game._skin_buttons.size() == SKINS.ORDER.size() + 1, "one button per skin plus the standard look (%d)" % game._skin_buttons.size())

	game._arsenal_choice = "assault_rifle"
	game._preview_arsenal_weapon("pistol")
	await process_frame
	_check(game._arsenal_choice == "pistol", "the arsenal previews the pistol")
	var locked_id := ""
	var free_id := ""
	for id in SKINS.ORDER:
		if SKINS.min_xp(id) > game._career_xp() and locked_id.is_empty():
			locked_id = id
		if SKINS.min_xp(id) == 0 and free_id.is_empty():
			free_id = id
	_check(not locked_id.is_empty() and not free_id.is_empty(), "the catalog has a locked and a free skin for a new player")
	var locked_button: Button = game._skin_buttons[locked_id]
	_check("[" in locked_button.text, "a locked skin shows the rank it needs (%s)" % locked_button.text)

	game._choose_skin(locked_id)
	_check(game._weapon_skins.is_empty(), "a locked skin cannot be chosen")
	game._choose_skin(free_id)
	_check(str(game._weapon_skins.get("pistol", "")) == free_id, "a free skin is chosen")
	_check(game.player.skin_for("pistol") == free_id, "the player remembers it")
	var saved := str(USER_SETTINGS.read_value("loadout", "weapon_skins", "{}"))
	_check(saved.contains(free_id), "the choice is saved (%s)" % saved)

	# Holding the weapon: the first-person model carries the skin.
	game.player.set_selected_weapon("pistol")
	game.player._setup_blaster()
	await process_frame
	_check(str(game.player._blaster_model.get_meta("skin_id", "?")) == free_id, "the weapon in hand wears the skin")
	game._choose_skin("")
	_check(str(game.player._blaster_model.get_meta("skin_id", "?")) == "" and game._weapon_skins.is_empty(), "choosing the standard look removes it")

	# The server's answer wins.
	game._choose_skin(free_id)
	game._on_skins_confirmed({})
	_check(game._weapon_skins.is_empty() and game.player.skin_for("pistol") == "", "a selection the server did not accept is taken off the own screen")
	game._on_skins_confirmed({"pistol": free_id})
	_check(game.player.skin_for("pistol") == free_id, "an accepted skin is shown")
	_finish()


func _finish() -> void:
	USER_SETTINGS.write_value("loadout", "weapon_skins", _saved_value)
	if failures.is_empty():
		print("PASS: weapon skins in the arsenal and on the weapon in hand")
		quit(0)
	else:
		for failure in failures:
			push_error(failure)
		quit(1)
