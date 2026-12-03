extends SceneTree
## The ten firearms: catalog consistency (names, numbers, classes, icons, audio, server stats), the model
## builder (orientation, grip, markers, size) and the ADS alignment computed from each model's sight line.

const CATALOG := preload("res://scripts/weapon_catalog.gd")
const MODEL := preload("res://scripts/weapon_model.gd")
const ANIM := preload("res://scripts/weapon_viewmodel_anim.gd")
const AUDIO := preload("res://scripts/weapon_audio.gd")
const ICONS := preload("res://scripts/ui/ui_icons.gd")
const NET := preload("res://scripts/oxenwar_network.gd")
const PLAYER := preload("res://scripts/player.gd")

const REQUIRED_KEYS := ["name", "role", "class", "damage", "cooldown_ms", "cooldown", "range", "pellets", "pellet_spread_deg", "color", "length", "grip", "fore", "bore", "sight", "reload", "reload_seconds"]

var failures: Array[String] = []


func _initialize() -> void:
	call_deferred("_run_tests")


func _check(condition: bool, message: String) -> void:
	if not condition:
		failures.append(message)


func _run_tests() -> void:
	var ids: Array = CATALOG.WEAPONS.keys()
	_check(ids.size() == 10, "the arsenal has exactly ten weapons (%d)" % ids.size())
	_check(CATALOG.ORDER.size() == 10, "the arsenal order lists ten weapons")
	for id in CATALOG.ORDER:
		_check(CATALOG.WEAPONS.has(id), "%s in the order is in the table" % id)
	_check(CATALOG.has(CATALOG.DEFAULT_ID) and CATALOG.ORDER.has(CATALOG.DEFAULT_ID), "the default weapon exists and is in the arsenal")
	_check(CATALOG.sanitize("aether") == CATALOG.DEFAULT_ID and CATALOG.sanitize("") == CATALOG.DEFAULT_ID, "an old or empty saved id falls back to the default")
	_check(not FileAccess.file_exists("res://scripts/arcade_weapon_visuals.gd"), "the old primitive weapon builder is gone")

	var names: Dictionary = {}
	for id: String in ids:
		var entry: Dictionary = CATALOG.WEAPONS[id]
		for key in REQUIRED_KEYS:
			_check(entry.has(key), "%s has %s" % [id, key])
		_check(not names.has(entry.name), "%s has a unique name" % id)
		names[entry.name] = true
		_check(int(entry.cooldown_ms) == int(round(float(entry.cooldown) * 1000.0)), "%s cooldown in ms matches seconds" % id)
		_check(float(entry.damage) > 0.0 and float(entry.range) > 5.0 and int(entry.pellets) >= 1, "%s has real numbers" % id)
		_check(ANIM.PROFILES.has(str(entry["class"])), "%s class has a handling profile" % id)
		_check(ANIM.RELOAD_STYLES.has(str(entry.reload)), "%s reload style exists" % id)
		_check(float(entry.reload_seconds) >= 1.0 and float(entry.reload_seconds) <= 3.0, "%s reload time is sensible" % id)
		_check(ResourceLoader.exists(CATALOG.model_path(id)), "%s model file exists" % id)
		_check(ICONS.has(ICONS.weapon_name(id)), "%s has an icon" % id)
		_check(AUDIO.weapon_ids().has(id), "%s has a sound profile" % id)
		_check(NET.WEAPON_STATS[id] == entry, "%s server stats are the catalog entry" % id)
		_check(PLAYER.WEAPON_STATS[id] == entry, "%s client stats are the catalog entry" % id)
	_check(AUDIO.weapon_ids().size() == 10, "no sound profile is left over from the old arsenal")
	# Balance sanity: shotguns are pellet weapons, one-shot rifles are not, and the heavy hitters are slow.
	_check(int(CATALOG.WEAPONS["pump_shotgun"].pellets) > 1 and int(CATALOG.WEAPONS["double_barrel"].pellets) > 1, "shotguns fire several pellets")
	_check(int(CATALOG.WEAPONS["sniper"].pellets) == 1 and float(CATALOG.WEAPONS["sniper"].damage) >= 90.0, "the sniper rifle is one big bullet")
	_check(float(CATALOG.WEAPONS["smg"].cooldown) < float(CATALOG.WEAPONS["pistol"].cooldown) and float(CATALOG.WEAPONS["sniper"].cooldown) > float(CATALOG.WEAPONS["marksman"].cooldown), "fire rates are ordered by weapon type")
	_check(CATALOG.full_damage("double_barrel") > 100.0 and CATALOG.full_damage("pump_shotgun") > 80.0, "a point-blank shotgun blast can kill")

	var signatures: Dictionary = {}
	for id: String in ids:
		var entry: Dictionary = CATALOG.WEAPONS[id]
		var weapon: Node3D = MODEL.build(id)
		_check(weapon.name == "Weapon_" + id, "%s root is named by id" % id)
		var body := weapon.get_node_or_null("Body") as Node3D
		_check(body != null, "%s has its body" % id)
		for marker_name in ["Grip", "ForeGrip", "Muzzle", "SightLine"]:
			_check(weapon.get_node_or_null(marker_name) is Marker3D, "%s has the %s marker" % [id, marker_name])
		_check(weapon.get_child(0).name == "Grip", "%s: the grip marker comes first (weapon_hold picks the first grip)" % id)
		var meshes := weapon.find_children("*", "MeshInstance3D", true, false)
		_check(meshes.size() >= 1, "%s has geometry" % id)
		# Flat-coloured low-poly materials (no textures needed); every surface must carry one.
		var painted := true
		for mesh: MeshInstance3D in meshes:
			for surface in range(mesh.mesh.get_surface_count()):
				if mesh.get_active_material(surface) == null:
					painted = false
		_check(painted, "%s has a material on every surface" % id)
		var box := _box_in(weapon, meshes)
		_check(absf(box.size.z - float(entry.length)) < float(entry.length) * 0.06, "%s is as long as the catalog says (%.2f vs %.2f)" % [id, box.size.z, float(entry.length)])
		_check(box.size.y < box.size.z * 1.1 and box.size.x < box.size.z * 0.5, "%s lies along the Z axis" % id)
		var grip := weapon.get_node("Grip") as Node3D
		var muzzle := weapon.get_node("Muzzle") as Node3D
		var fore := weapon.get_node("ForeGrip") as Node3D
		var sight := weapon.get_node("SightLine") as Node3D
		_check(grip.position.length() < 0.0001, "%s grip is the origin" % id)
		_check(muzzle.position.z < -0.08, "%s points forward (-Z)" % id)
		_check(absf(muzzle.position.z - box.position.z) < 0.03, "%s muzzle is at the front of the model" % id)
		_check(absf(muzzle.position.x) < 0.03, "%s muzzle is centred" % id)
		_check(sight.position.y > muzzle.position.y - 0.005, "%s sight line is at or above the bore" % id)
		_check(box.position.z <= -0.05 and box.end.z >= 0.02, "%s has a stock behind the grip" % id)
		_check(grip.position.y < sight.position.y and box.position.y < grip.position.y, "%s grip sits below the sights and above the bottom" % id)
		if fore.position.distance_to(grip.position) > 0.01:
			_check(fore.position.z <= grip.position.z + 0.0001, "%s support hand is ahead of the grip hand" % id)
		_check(box.size.z > 0.25 and box.size.z < 1.15 and box.size.y < 0.5, "%s is a believable first-person size" % id)
		var signature := "%.3f,%.3f" % [box.size.z, box.size.y]
		_check(not signatures.has(signature), "%s has its own silhouette (same box as %s)" % [id, signatures.get(signature, "")])
		signatures[signature] = id
		# ADS: the sight line lands under the screen centre.
		var rest := PLAYER.WEAPON_REST
		var offset: Vector3 = ANIM.ads_offset_for(rest, sight.position)
		var aimed := rest + offset + sight.position
		_check(absf(aimed.x) < 0.0001 and absf(aimed.y + ANIM.ADS_SIGHT_DROP) < 0.0001, "%s aims through the centre of the screen" % id)
		_check(offset.length() < 0.5, "%s ADS offset is a sensible move (%.2f)" % [id, offset.length()])
		weapon.free()
	var unknown := MODEL.build("not_a_weapon")
	_check(unknown.name == "Weapon_" + CATALOG.DEFAULT_ID, "an unknown id builds the default weapon")
	unknown.free()

	if failures.is_empty():
		print("PASS: 10 firearms: catalog, models, markers, sizes, icons, sounds, server numbers and ADS alignment agree")
		quit(0)
	else:
		for failure in failures:
			push_error(failure)
		quit(1)


## Bounds of the meshes in the weapon root's space.
func _box_in(root_node: Node3D, meshes: Array) -> AABB:
	var box := AABB()
	var first := true
	for node in meshes:
		var mesh := node as MeshInstance3D
		var transform := Transform3D.IDENTITY
		var walker: Node = mesh
		while walker != null and walker != root_node:
			transform = (walker as Node3D).transform * transform
			walker = walker.get_parent()
		var part := transform * mesh.mesh.get_aabb()
		box = part if first else box.merge(part)
		first = false
	return box
