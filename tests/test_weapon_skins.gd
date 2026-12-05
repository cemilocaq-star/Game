extends SceneTree
## Weapon skins: the catalog, unlocking by XP, the cleaning the server applies to what a client sends,
## and that a skin recolours every weapon (metal and wood, never the scope glass) without touching its shape.

const SKINS := preload("res://scripts/weapon_skins.gd")
const CATALOG := preload("res://scripts/weapon_catalog.gd")
const MODEL := preload("res://scripts/weapon_model.gd")

var failures: Array[String] = []
## Models are kept until the test ends: freeing a model with shader materials one by one makes the
## headless (dummy) renderer print hundreds of harmless 'material is null' errors.
var _keep: Array = []


func _initialize() -> void:
	call_deferred("_run_tests")


func _check(condition: bool, message: String) -> void:
	if not condition:
		failures.append(message)


func _run_tests() -> void:
	_test_catalog()
	_test_cleaning()
	_test_apply()
	if failures.is_empty():
		print("PASS: weapon skins catalog, unlocking, server cleaning and model recolouring")
		quit(0)
	else:
		for failure in failures:
			push_error(failure)
		quit(1)


func _test_catalog() -> void:
	_check(SKINS.ORDER.size() == SKINS.SKINS.size(), "the display order lists every skin")
	for id in SKINS.ORDER:
		var skin: Dictionary = SKINS.SKINS[id]
		for key in ["name", "rarity", "min_xp", "pattern", "base", "accent", "wood", "metallic", "roughness", "glow", "glow_color"]:
			_check(skin.has(key), "%s has %s" % [id, key])
		_check(SKINS.RARITY_COLORS.has(str(skin.rarity)), "%s has a known rarity" % id)
		_check(int(skin.pattern) >= 0 and int(skin.pattern) <= 4, "%s uses a pattern the shader has" % id)
		_check(float(skin.metallic) >= 0.0 and float(skin.metallic) <= 1.0 and float(skin.roughness) >= 0.0 and float(skin.roughness) <= 1.0, "%s finish is in range" % id)
	var last := -1
	for id in SKINS.ORDER:
		_check(SKINS.min_xp(id) >= last, "skins are listed from the easiest to unlock (%s)" % id)
		last = SKINS.min_xp(id)
	_check(SKINS.unlocked(0).size() >= 2, "a new player has a choice of skins")
	_check(SKINS.unlocked(1 << 30).size() == SKINS.ORDER.size(), "a master has every skin")
	_check(SKINS.is_unlocked("", 0), "the standard look is always available")
	_check(not SKINS.is_unlocked("gold", 11999) and SKINS.is_unlocked("gold", 12000), "gold unlocks at 12000 XP")
	_check(not SKINS.is_unlocked("nope", 1 << 30), "an unknown skin is never unlocked")
	_check(SKINS.sanitize("nope") == "" and SKINS.sanitize("gold") == "gold", "sanitize keeps real skins only")
	_check(FileAccess.file_exists(SKINS.SHADER_PATH), "the skin shader file exists")
	var shader_source := FileAccess.get_file_as_string(SKINS.SHADER_PATH)
	for uniform_name in ["base_color", "accent_color", "pattern", "extent", "density", "metallic_amount", "roughness_amount", "emission_color", "emission_energy"]:
		_check(shader_source.contains("uniform") and shader_source.contains(uniform_name), "the shader has " + uniform_name)


func _test_cleaning() -> void:
	var weapons: Array = CATALOG.ORDER
	var good := SKINS.clean_selection({"pistol": "desert", "sniper": "gold"}, weapons, 12000)
	_check(good == {"pistol": "desert", "sniper": "gold"}, "a valid selection is kept (%s)" % str(good))
	var locked := SKINS.clean_selection({"pistol": "desert", "sniper": "gold"}, weapons, 100)
	_check(locked == {"pistol": "desert"}, "a skin the player has not unlocked is dropped (%s)" % str(locked))
	_check(SKINS.clean_selection({"laser_cannon": "desert"}, weapons, 100).is_empty(), "an unknown weapon is dropped")
	_check(SKINS.clean_selection({"pistol": "no_such"}, weapons, 100).is_empty(), "an unknown skin is dropped")
	_check(SKINS.clean_selection({"pistol": ""}, weapons, 100).is_empty(), "an empty skin id is not stored")
	_check(SKINS.clean_selection({"pistol": 5, 7: "desert", "smg": null}, weapons, 100).is_empty(), "wrong types are dropped")
	_check(SKINS.clean_selection({"pistol": "x".repeat(500)}, weapons, 100).is_empty(), "an oversized id is dropped")
	var flood := {}
	for index in range(100):
		flood["w%d" % index] = "desert"
	_check(SKINS.clean_selection(flood, weapons, 100).is_empty(), "an oversized dictionary is refused as a whole")
	_check(SKINS.clean_selection("pistol", weapons, 100).is_empty() and SKINS.clean_selection(null, weapons, 100).is_empty() and SKINS.clean_selection([1, 2], weapons, 100).is_empty(), "anything that is not a dictionary gives nothing")
	var source := FileAccess.get_file_as_string("res://scripts/oxenwar_network.gd")
	for needle in ["_server_set_skins", "WEAPON_SKINS.clean_selection(", "\"skin_id\"", "_client_skins_confirmed"]:
		_check(source.contains(needle), "the network script has " + needle)


func _material_names(model: Node) -> Dictionary:
	var result := {"overridden": 0, "glass_plain": 0, "glass_overridden": 0}
	for node in model.find_children("*", "MeshInstance3D", true, false):
		var piece := node as MeshInstance3D
		for surface in range(piece.mesh.get_surface_count()):
			var original := piece.mesh.surface_get_material(surface)
			var override := piece.get_surface_override_material(surface)
			var is_glass := original != null and original.resource_name == "Glass"
			if override is ShaderMaterial:
				result.overridden += 1
				if is_glass:
					result.glass_overridden += 1
			elif is_glass:
				result.glass_plain += 1
	return result


func _test_apply() -> void:
	for weapon_id in CATALOG.ORDER:
		var plain := MODEL.build(weapon_id)
		var plain_state := _material_names(plain)
		_check(int(plain_state.overridden) == 0, "%s: no skin leaves the model's own materials" % weapon_id)
		for skin_id in SKINS.ORDER:
			var skinned := MODEL.build(weapon_id, Color.WHITE, skin_id)
			var state := _material_names(skinned)
			_check(int(state.overridden) > 0, "%s + %s: surfaces are recoloured" % [weapon_id, skin_id])
			_check(int(state.glass_overridden) == 0, "%s + %s: the scope glass is left alone" % [weapon_id, skin_id])
			_check(skinned.get_meta("skin_id") == skin_id, "%s + %s: the model remembers its skin" % [weapon_id, skin_id])
			_check(skinned.get_node_or_null("Muzzle") != null and skinned.get_node_or_null("Grip") != null, "%s + %s: the markers are still there" % [weapon_id, skin_id])
			_check(skinned.get_node("Muzzle").position.is_equal_approx(plain.get_node("Muzzle").position), "%s + %s: the shape and the muzzle do not move" % [weapon_id, skin_id])
			_keep.append(skinned)
		_keep.append(plain)
	var unknown := MODEL.build("pistol", Color.WHITE, "no_such_skin")
	_check(int(_material_names(unknown).overridden) == 0 and str(unknown.get_meta("skin_id")) == "", "an unknown skin id is ignored")
	_keep.append(unknown)
