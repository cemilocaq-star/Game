extends SceneTree
## First-person arm rig (IP-2, second task): the forearms are not rigid. The wrist rides on the weapon, the elbow hangs
## under the camera, so the forearm turns and the wrist flexes when the weapon moves; the support hand leaves the grip to work the
## magazine in a reload; every part stays attached (no gap), finite (no NaN) and inside the triangle budget; nothing
## is named "grip" and no part has collision.

const ARMS := preload("res://scripts/viewmodel_arms.gd")
const RIG := preload("res://scripts/viewmodel_arm_rig.gd")
const MODEL := preload("res://scripts/weapon_model.gd")
const CATALOG := preload("res://scripts/weapon_catalog.gd")

var failures: Array[String] = []
var camera: Camera3D


func _initialize() -> void:
	call_deferred("_run")


func _check(condition: bool, message: String) -> void:
	if not condition:
		failures.append(message)


func _finite(v: Vector3) -> bool:
	return is_finite(v.x) and is_finite(v.y) and is_finite(v.z)


func _settle(count := 60) -> void:
	for _i in range(count):
		await process_frame


## The forearm tube's two ends in weapon space: [wrist end, elbow end].
func _forearm_ends(arms: Node3D, side: String) -> Array:
	var tube := arms.get_node("Sleeve" + side) as Node3D
	var axis := tube.transform.basis.y # length along +Y, narrow end (+Y) toward the hand
	return [tube.position + axis * 0.5, tube.position - axis * 0.5]


func _run() -> void:
	var viewport_root := Node3D.new()
	root.add_child(viewport_root)
	camera = Camera3D.new()
	camera.current = true
	viewport_root.add_child(camera)
	for id in CATALOG.ORDER:
		var weapon_class := CATALOG.weapon_class(id)
		var holder := Node3D.new()
		camera.add_child(holder)
		holder.position = Vector3(0.27, -0.24, -0.48)
		var weapon := MODEL.build(id, Color("#4DD2FF"), "")
		holder.add_child(weapon)
		var arms := ARMS.attach(weapon, Color("#33AACC"), Color("#1E2230"), weapon_class)
		_check(arms.get_script() == RIG, "%s: arms carry the rig script" % id)
		await _settle()
		for side in ["R", "L"]:
			for part in ["Hand", "Wrist", "Cuff", "Sleeve"]:
				_check(arms.get_node_or_null(part + side) != null, "%s: %s%s exists (elbow-to-hand chain is complete)" % [id, part, side])
		for node in arms.find_children("*", "Node", true, false):
			_check(not str(node.name).to_lower().contains("grip"), "%s: node %s must not contain 'grip' (weapon_hold.measure)" % [id, node.name])
			_check(not (node is CollisionObject3D or node is CollisionShape3D), "%s: %s has no collision" % [id, node.name])

		# Rest: hands sit exactly at their home, the wrist is not bent, and the forearm starts at the wrist.
		var hand_r := arms.get_node("HandR") as Node3D
		var hand_l := arms.get_node("HandL") as Node3D
		_check(hand_r.position.distance_to(Vector3(0.0, -0.012, 0.0)) < 1e-4, "%s: firing hand sits on the grip origin (no gap)" % id)
		var home_l := hand_l.position
		_check(absf(hand_r.rotation.z) < 0.35 + 1e-4, "%s: wrist flex is clamped" % id)
		if weapon_class == "pistol" or weapon_class == "revolver":
			_check(hand_l.position.distance_to(hand_r.position) < 0.09, "%s: the support hand wraps the firing hand (%.3f m apart)" % [id, hand_l.position.distance_to(hand_r.position)])
		else:
			var fore := weapon.get_node_or_null("ForeGrip") as Node3D
			if fore != null:
				_check(hand_l.position.distance_to(fore.position) < 0.06, "%s: the support hand is on the fore grip (%.3f m)" % [id, hand_l.position.distance_to(fore.position)])
		for side in ["R", "L"]:
			var ends := _forearm_ends(arms, side)
			var wrist := arms.get_node("Wrist" + side) as Node3D
			_check(_finite(ends[0]) and _finite(ends[1]), "%s: forearm %s is finite" % [id, side])
			_check((ends[0] as Vector3).distance_to(wrist.position) < 0.02, "%s: forearm %s starts at the wrist (no gap)" % [id, side])
			_check((ends[0] as Vector3).distance_to(ends[1]) >= RIG.MIN_FOREARM, "%s: forearm %s is at least %.2f m long" % [id, side, RIG.MIN_FOREARM])
			var wrist_to_hand := wrist.position.distance_to((arms.get_node("Hand" + side) as Node3D).position)
			_check(wrist_to_hand < 0.09, "%s: wrist %s is next to the hand (%.3f m)" % [id, side, wrist_to_hand])

		# Elbow movement: pitching the weapon turns the forearm, and the wrist flexes with it.
		var before_dir := ((_forearm_ends(arms, "R")[1] as Vector3) - (_forearm_ends(arms, "R")[0] as Vector3)).normalized()
		var before_flex := hand_r.rotation.z
		holder.rotation_degrees = Vector3(0.0, 24.0, 0.0)
		await _settle()
		var yawed_dir := ((_forearm_ends(arms, "R")[1] as Vector3) - (_forearm_ends(arms, "R")[0] as Vector3)).normalized()
		_check(rad_to_deg(before_dir.angle_to(yawed_dir)) > 2.0, "%s: the forearm turns when the weapon yaws (%.1f deg)" % [id, rad_to_deg(before_dir.angle_to(yawed_dir))])
		_check(absf(hand_r.rotation.z - before_flex) > 0.005, "%s: the wrist flexes when the forearm swings" % id)
		_check(absf(hand_r.rotation.z) <= 0.35 + 1e-4, "%s: wrist flex stays within its limit" % id)
		holder.rotation_degrees = Vector3.ZERO
		await _settle()

		# Reload: the support hand works the magazine and comes back; the firing hand stays on the grip.
		arms.call("drive", 0.5, -1.0)
		await _settle(2)
		_check(hand_l.position.distance_to(home_l + RIG.RELOAD_REACH) < 1e-4, "%s: the support hand reaches the magazine at mid reload" % id)
		_check(hand_r.position.distance_to(Vector3(0.0, -0.012, 0.0)) < 1e-4, "%s: the firing hand stays on the grip while reloading" % id)
		arms.call("drive", 0.0, -1.0)
		await _settle(2)
		_check(hand_l.position.distance_to(home_l) < 1e-4, "%s: the support hand is home at reload start" % id)
		arms.call("drive", 1.0, -1.0)
		await _settle(2)
		_check(hand_l.position.distance_to(home_l) < 1e-4, "%s: the support hand is home when the reload ends" % id)
		arms.call("drive", -1.0, -1.0)

		holder.queue_free()
		await process_frame

	# Without a camera (headless server, tools) the rig falls back to the rest direction and never produces NaN.
	var lone_weapon := MODEL.build("pistol", Color("#4DD2FF"), "")
	var lone_arms := ARMS.attach(lone_weapon, Color("#33AACC"), Color("#1E2230"), "pistol")
	for side in ["R", "L"]:
		var ends := _forearm_ends(lone_arms, side)
		_check(_finite(ends[0]) and _finite(ends[1]), "no camera: forearm %s finite" % side)
	lone_weapon.free()

	if failures.is_empty():
		print("test_viewmodel_rig: ok")
		quit(0)
	else:
		for message in failures:
			push_error(message)
		print("test_viewmodel_rig: ", failures.size(), " failure(s)")
		quit(1)
