extends SceneTree
## Regression checks for rounded character details, run-cycle pivots and emote poses.

const CHARACTER_VISUALS := preload("res://scripts/character_visuals.gd")
const CHARACTER_MOTION_RIG := preload("res://scripts/character_motion_rig.gd")
const REMOTE_PLAYER := preload("res://scripts/oxenwar_remote_player.gd")
const EMOTE_CATALOG := preload("res://scripts/emote_catalog.gd")

var failures: Array[String] = []


func _initialize() -> void:
	call_deferred("_run_tests")


func _run_tests() -> void:
	var host := Node3D.new()
	root.add_child(host)

	var details := CHARACTER_VISUALS.build(host, "outfit_default", Color("#27D7E7"))
	_assert_true("character detail root created", is_instance_valid(details))
	_assert_true("character has visual detail meshes", details.get_child_count() >= 10)
	for child in details.get_children():
		if child is MeshInstance3D:
			var mesh_instance := child as MeshInstance3D
			_assert_true("detail mesh exists: " + mesh_instance.name, mesh_instance.mesh != null)
			_assert_false("detail is not a square box: " + mesh_instance.name, mesh_instance.mesh is BoxMesh)

	var rig := CHARACTER_MOTION_RIG.build(host, Color("#27D7E7"))
	for node_path in [
		"ArmPivot_L", "ArmPivot_R",
		"ArmPivot_L/ElbowPivot", "ArmPivot_R/ElbowPivot",
		"LegPivot_L", "LegPivot_R",
		"LegPivot_L/KneePivot", "LegPivot_R/KneePivot"
	]:
		_assert_true("rig pivot exists: " + node_path, rig.get_node_or_null(node_path) is Node3D)

	# The run cycle must alternate left/right arms and legs.
	CHARACTER_MOTION_RIG.animate(rig, 0.37, 6.0, true, false, "", 1.0)
	var arm_left := rig.get_node("ArmPivot_L") as Node3D
	var arm_right := rig.get_node("ArmPivot_R") as Node3D
	var leg_left := rig.get_node("LegPivot_L") as Node3D
	var leg_right := rig.get_node("LegPivot_R") as Node3D
	_assert_true("run cycle alternates arms", arm_left.rotation.x * arm_right.rotation.x < 0.0)
	_assert_true("run cycle alternates legs", leg_left.rotation.x * leg_right.rotation.x < 0.0)

	# Every emote in the catalog must produce its own whole-body pose (both arms, elbows and legs).
	var emote_ids: Array = EMOTE_CATALOG.IDS
	_assert_true("eight emotes are selectable", emote_ids.size() == 8)
	var signatures: Dictionary = {}
	for emote in emote_ids:
		CHARACTER_MOTION_RIG.animate(rig, 0.37, 0.0, true, false, emote, 1.0)
		signatures[emote] = _pose_signature(rig)
	for first_index in range(emote_ids.size()):
		for second_index in range(first_index + 1, emote_ids.size()):
			var first_id: String = emote_ids[first_index]
			var second_id: String = emote_ids[second_index]
			var distance := 0.0
			for value_index in range((signatures[first_id] as Array).size()):
				distance += absf(float(signatures[first_id][value_index]) - float(signatures[second_id][value_index]))
			_assert_true("emotes have distinct poses: %s / %s" % [first_id, second_id], distance > 0.25)
	# The new emotes read as what they are.
	CHARACTER_MOTION_RIG.animate(rig, 0.37, 0.0, true, false, "salute", 1.0)
	_assert_true("salute raises only the right hand", (rig.get_node("ArmPivot_R") as Node3D).rotation.x > 1.2 and (rig.get_node("ArmPivot_L") as Node3D).rotation.x < 0.3)
	CHARACTER_MOTION_RIG.animate(rig, 0.37, 0.0, true, false, "flex", 1.0)
	_assert_true("flex bends both elbows high", (rig.get_node("ArmPivot_R/ElbowPivot") as Node3D).rotation.x > 1.7 and (rig.get_node("ArmPivot_L/ElbowPivot") as Node3D).rotation.x > 1.7)
	CHARACTER_MOTION_RIG.animate(rig, 0.1, 0.0, true, false, "spin", 1.0)
	var spin_start := rig.rotation.y
	CHARACTER_MOTION_RIG.animate(rig, 0.3, 0.0, true, false, "spin", 1.0)
	_assert_true("spin turns the whole body", absf(rig.rotation.y - spin_start) > 0.4)
	CHARACTER_MOTION_RIG.animate(rig, 0.3, 0.0, true, false, "", 1.0)
	_assert_true("body returns upright after the spin", absf(rig.rotation.y) <= PI)
	_assert_true("catalog validates ids", EMOTE_CATALOG.is_valid("clap") and not EMOTE_CATALOG.is_valid("hax") and EMOTE_CATALOG.sanitize("hax") == "")
	for emote in emote_ids:
		_assert_true("emote has a label, key and icon: " + str(emote), EMOTE_CATALOG.LABELS.has(emote) and EMOTE_CATALOG.KEYS.has(emote) and EMOTE_CATALOG.ICONS.has(emote))

	# Sliding has a stable pose even when an emote state is present.
	CHARACTER_MOTION_RIG.animate(rig, 1.0, 6.0, true, true, "wave", 1.0)
	_assert_close(
		"slide pose arm target",
		(rig.get_node("ArmPivot_R") as Node3D).rotation.x,
		-0.82,
		0.02
	)

	# Remote players use the same rig and emote timing; the first update must
	# not be interpreted as a full-speed sprint from world origin.
	var remote := Node3D.new()
	remote.set_script(REMOTE_PLAYER)
	remote.set("procedural_body", true)
	host.add_child(remote)
	remote.call("apply_network_state", Vector3(4.0, 0.0, 0.0), 0.5, false, 100.0, false, "", "wave", false)
	remote.call("_process", 0.016)
	var remote_rig := remote.get("_motion_rig") as Node3D
	_assert_true("remote motion rig created", is_instance_valid(remote_rig))
	var remote_arm := remote_rig.get_node("ArmPivot_R") as Node3D if is_instance_valid(remote_rig) else null
	_assert_true("remote wave pose begins", is_instance_valid(remote_arm) and remote_arm.rotation.x > 0.05)

	# The default character must not pick up any signature-troll footwear or gear.
	_assert_false("default outfit has no costume profile", CHARACTER_VISUALS.has_character_profile("outfit_default"))
	_assert_true("default suit color falls back to the player's color", CHARACTER_VISUALS.suit_color_for("outfit_default", Color("#27D7E7")).is_equal_approx(Color("#27D7E7")))
	_assert_true("default rig keeps plain boots", rig.get_node_or_null("LegPivot_L/KneePivot/FlipFlopSole") == null and rig.get_node_or_null("LegPivot_L/KneePivot/Toe_0") == null)

	_run_signature_troll_tests()
	_run_shared_slim_body_tests()
	_run_hero_skin_tests()
	_run_swimming_head_tests()
	_run_accessory_tests()

	host.free()
	if failures.is_empty():
		print("PASS: rounded character meshes, articulated pivots, alternating run cycle, four distinct emotes, slide pose, remote animation initialization, three signature troll costumes, slim body for every outfit and both hero skins, head kept while swimming and head-fitted accessories")
		quit(0)
	else:
		for failure in failures:
			push_error(failure)
		quit(1)


## Golden Pilot (outfit_runner), Ghost-Ops (outfit_ghost_ops) and Neon Cyan Riot
## (outfit_neon): each must have its own signature parts, skin color and footwear
## while keeping every pivot the run cycle and emotes animate.
func _run_signature_troll_tests() -> void:
	var signature := {
		"outfit_runner": ["HeadPivot/PilotCap", "HeadPivot/GoggleLens_L", "HeadPivot/GoggleLens_R", "PilotScarf", "PilotShorts", "HeadPivot/TrollTusk_L", "HeadPivot/TrollTusk_R"],
		"outfit_ghost_ops": ["HeadPivot/GhostBalaclava", "HeadPivot/SkullJawPatch", "HeadPivot/SkullTooth_0", "HeadPivot/SkullTooth_5", "VestSkullPatch", "ShoulderRadio", "CargoShorts", "HeadPivot/TrollTusk_L"],
		"outfit_neon": ["HeadPivot/RiotHelmet", "HeadPivot/RiotVisor", "RiotChestPlate", "RiotShield", "RiotShoulderArmor_L", "RiotShoulderArmor_R", "HeadPivot/TrollTusk_R"],
	}
	var skins: Array[Color] = []
	for outfit_key in signature.keys():
		var outfit: String = outfit_key
		_assert_true("outfit has a costume profile: " + outfit, CHARACTER_VISUALS.has_character_profile(outfit))
		var suit: Color = CHARACTER_VISUALS.suit_color_for(outfit, Color("#27D7E7"))
		_assert_false("costume suit color replaces the player's color: " + outfit, suit.is_equal_approx(Color("#27D7E7")))

		var troll_host := Node3D.new()
		root.add_child(troll_host)
		var details := CHARACTER_VISUALS.build(troll_host, outfit, Color("#27D7E7"))
		for node_path in signature[outfit]:
			var part := details.get_node_or_null(node_path)
			if node_path == "RiotShield":
				_assert_true("imported riot shield has render meshes", part != null and not part.find_children("*", "MeshInstance3D", true, false).is_empty())
			else:
				_assert_true("%s has signature part %s" % [outfit, node_path], part is MeshInstance3D)
		_assert_false("%s uses only rounded meshes" % outfit, _contains_box_mesh(details))

		var head_mesh := details.get_node_or_null("HeadPivot/TrollHead") as MeshInstance3D
		var head_material := head_mesh.material_override as StandardMaterial3D if head_mesh != null else null
		_assert_true("%s head has a skin material" % outfit, head_material != null)
		if head_material != null:
			var expected_skin: Color = CHARACTER_VISUALS.profile_for(outfit)["skin"]
			_assert_true("%s skin matches its profile" % outfit, head_material.albedo_color.is_equal_approx(expected_skin))
			skins.append(head_material.albedo_color)

		# Ghost-Ops hides the cartoon smile behind a skull mask; the others keep it.
		if outfit == "outfit_ghost_ops":
			_assert_true("ghost-ops replaces the smile with a skull mask", details.get_node_or_null("HeadPivot/Smile") == null)
		else:
			_assert_true("%s keeps the friendly smile" % outfit, details.get_node_or_null("HeadPivot/Smile") != null)

		# Slim troll body: reshaped capsule and lowered head.
		var shaped := MeshInstance3D.new()
		var shaped_capsule := CapsuleMesh.new()
		shaped_capsule.radius = 0.38
		shaped_capsule.height = 1.8
		shaped.mesh = shaped_capsule
		CHARACTER_VISUALS.apply_body_shape(shaped, outfit)
		_assert_true("%s body is slimmed to the troll torso" % outfit, is_equal_approx(shaped_capsule.radius, CHARACTER_VISUALS.TROLL_BODY_RADIUS) and is_equal_approx(shaped_capsule.height, CHARACTER_VISUALS.TROLL_BODY_HEIGHT))
		shaped.free()
		var troll_head := details.get_node("HeadPivot") as Node3D
		_assert_true("%s head sits on the slim torso" % outfit, is_equal_approx(troll_head.position.y, CHARACTER_VISUALS.TROLL_HEAD_Y))
		_assert_true("%s skips the generic tunic hidden inside the old capsule" % outfit, details.get_node_or_null("TrollTunic") == null)

		var troll_rig := CHARACTER_MOTION_RIG.build(troll_host, suit, outfit)
		var troll_arm_pivot := troll_rig.get_node("ArmPivot_R") as Node3D
		_assert_true("%s arms sit outside the slim torso" % outfit, absf(troll_arm_pivot.position.x - CHARACTER_VISUALS.TROLL_SHOULDER_X) < 0.001 and troll_arm_pivot.position.x > CHARACTER_VISUALS.TROLL_BODY_RADIUS)
		var troll_leg := troll_rig.get_node("LegPivot_L") as Node3D
		var troll_knee := troll_leg.get_node("KneePivot") as Node3D
		var troll_foot := troll_knee.get_node("Boot") as MeshInstance3D
		var sole_y := troll_leg.position.y + troll_knee.position.y + troll_foot.position.y - (troll_foot.mesh as SphereMesh).radius * troll_foot.scale.y
		_assert_true("%s soles reach the ground line (collider bottom is -0.9, got %.3f)" % [outfit, sole_y], sole_y >= -0.91 and sole_y <= -0.85)
		for pivot_path in [
			"ArmPivot_L", "ArmPivot_R", "ArmPivot_L/ElbowPivot", "ArmPivot_R/ElbowPivot",
			"LegPivot_L", "LegPivot_R", "LegPivot_L/KneePivot", "LegPivot_R/KneePivot"
		]:
			_assert_true("%s rig pivot exists: %s" % [outfit, pivot_path], troll_rig.get_node_or_null(pivot_path) is Node3D)
		CHARACTER_MOTION_RIG.animate(troll_rig, 0.37, 6.0, true, false, "", 1.0)
		var troll_arm_left := troll_rig.get_node("ArmPivot_L") as Node3D
		var troll_arm_right := troll_rig.get_node("ArmPivot_R") as Node3D
		_assert_true("%s run cycle alternates arms" % outfit, troll_arm_left.rotation.x * troll_arm_right.rotation.x < 0.0)

		match outfit:
			"outfit_runner":
				_assert_true("pilot has bare feet with toes", troll_rig.get_node_or_null("LegPivot_L/KneePivot/Toe_0") != null and troll_rig.get_node_or_null("LegPivot_R/KneePivot/Toe_2") != null)
				_assert_true("pilot has no flip-flops", troll_rig.get_node_or_null("LegPivot_L/KneePivot/FlipFlopSole") == null)
			"outfit_ghost_ops":
				var left_sole := troll_rig.get_node_or_null("LegPivot_L/KneePivot/FlipFlopSole") as MeshInstance3D
				var right_sole := troll_rig.get_node_or_null("LegPivot_R/KneePivot/FlipFlopSole") as MeshInstance3D
				_assert_true("ghost-ops wears flip-flops on both feet", left_sole != null and right_sole != null)
				if left_sole != null and right_sole != null:
					var left_color := (left_sole.material_override as StandardMaterial3D).albedo_color
					var right_color := (right_sole.material_override as StandardMaterial3D).albedo_color
					_assert_false("ghost-ops flip-flops are mismatched colors", left_color.is_equal_approx(right_color))
			"outfit_neon":
				_assert_true("riot troll has knee pads", troll_rig.get_node_or_null("LegPivot_L/KneePivot/RiotKneePad") != null and troll_rig.get_node_or_null("LegPivot_R/KneePivot/RiotKneePad") != null)
				_assert_true("riot troll keeps heavy boots", troll_rig.get_node_or_null("LegPivot_L/KneePivot/Toe_0") == null)
		troll_host.free()

	_assert_true("three signature skins were checked", skins.size() == 3)
	for first_index in range(skins.size()):
		for second_index in range(first_index + 1, skins.size()):
			_assert_false("signature trolls have distinct skin colors (%d/%d)" % [first_index, second_index], skins[first_index].is_equal_approx(skins[second_index]))


## Every outfit (default, hero skins and the signature trolls) shares the slim torso,
## so the head, arms, legs and footwear are never hidden inside a fat capsule and
## the soles land on the ground line.
func _run_shared_slim_body_tests() -> void:
	for outfit in ["outfit_default", "outfit_iron_vanguard", "outfit_web_sentinel", "outfit_runner", "outfit_ghost_ops", "outfit_neon"]:
		var shaped := MeshInstance3D.new()
		var shaped_capsule := CapsuleMesh.new()
		shaped_capsule.radius = 0.38
		shaped_capsule.height = 1.8
		shaped.mesh = shaped_capsule
		CHARACTER_VISUALS.apply_body_shape(shaped, outfit)
		_assert_true("%s uses the slim torso" % outfit, is_equal_approx(shaped_capsule.radius, CHARACTER_VISUALS.TROLL_BODY_RADIUS) and is_equal_approx(shaped_capsule.height, CHARACTER_VISUALS.TROLL_BODY_HEIGHT))
		shaped.free()

		var outfit_host := Node3D.new()
		root.add_child(outfit_host)
		var details := CHARACTER_VISUALS.build(outfit_host, outfit, Color("#27D7E7"))
		var head := details.get_node("HeadPivot") as Node3D
		_assert_true("%s head sits on the slim torso" % outfit, is_equal_approx(head.position.y, CHARACTER_VISUALS.TROLL_HEAD_Y))
		_assert_true("%s has no tunic capsule hidden inside the body" % outfit, details.get_node_or_null("TrollTunic") == null)
		_assert_false("%s uses only rounded meshes" % outfit, _contains_box_mesh(details))

		var outfit_rig := CHARACTER_MOTION_RIG.build(outfit_host, CHARACTER_VISUALS.suit_color_for(outfit, Color("#27D7E7")), outfit)
		var arm_pivot := outfit_rig.get_node("ArmPivot_R") as Node3D
		_assert_true("%s arms sit outside the slim torso" % outfit, absf(arm_pivot.position.x - CHARACTER_VISUALS.TROLL_SHOULDER_X) < 0.001 and arm_pivot.position.x > CHARACTER_VISUALS.TROLL_BODY_RADIUS)
		var leg := outfit_rig.get_node("LegPivot_L") as Node3D
		var knee := leg.get_node("KneePivot") as Node3D
		var foot := knee.get_node("Boot") as MeshInstance3D
		var sole_y := leg.position.y + knee.position.y + foot.position.y - (foot.mesh as SphereMesh).radius * foot.scale.y
		_assert_true("%s soles reach the ground line (collider bottom is -0.9, got %.3f)" % [outfit, sole_y], sole_y >= -0.91 and sole_y <= -0.85)
		outfit_host.free()


## Iron Vanguard and Web Sentinel add their armor through one shared builder so the
## local player, remote players and the customization preview all show the same pieces.
func _run_hero_skin_tests() -> void:
	var expected := {
		"outfit_iron_vanguard": ["HeroChestPlate", "HeroCore", "HeroShoulder_L", "HeroShoulder_R", "HeroHelmet", "HeroVisor"],
		"outfit_web_sentinel": ["HeroChestPlate", "HeroCore", "HeroShoulder_L", "HeroShoulder_R", "HeroHelmet", "HeroVisor", "HeroWebLine_L", "HeroWebLine_R"],
	}
	for outfit_key in expected.keys():
		var outfit: String = outfit_key
		_assert_true("%s is a hero outfit" % outfit, CHARACTER_VISUALS.is_hero_outfit(outfit))
		var hero_host := Node3D.new()
		root.add_child(hero_host)
		var armor := CHARACTER_VISUALS.add_hero_details(hero_host, outfit)
		_assert_true("%s builds hero armor" % outfit, armor != null)
		if armor != null:
			for part in expected[outfit]:
				_assert_true("%s has armor part %s" % [outfit, part], armor.get_node_or_null(part) is MeshInstance3D)
			_assert_false("%s armor uses only rounded meshes" % outfit, _contains_box_mesh(armor))
			var shoulder := armor.get_node("HeroShoulder_R") as Node3D
			_assert_true("%s shoulder armor sits on the slim torso's arm joint" % outfit, absf(shoulder.position.x - CHARACTER_VISUALS.TROLL_SHOULDER_X) < 0.001)
			var chest := armor.get_node("HeroChestPlate") as Node3D
			_assert_true("%s chest plate sits on the front of the slim torso" % outfit, chest.position.z < 0.0 and chest.position.z > -CHARACTER_VISUALS.TROLL_BODY_RADIUS)
			var helmet := armor.get_node("HeroHelmet") as Node3D
			_assert_true("%s helmet sits on the head" % outfit, helmet.position.y > CHARACTER_VISUALS.TROLL_HEAD_Y)
		hero_host.free()

	for plain_outfit in ["outfit_default", "outfit_runner", "outfit_ghost_ops", "outfit_neon"]:
		var plain_host := Node3D.new()
		root.add_child(plain_host)
		_assert_true("%s adds no hero armor" % plain_outfit, CHARACTER_VISUALS.add_hero_details(plain_host, plain_outfit) == null and plain_host.get_child_count() == 0)
		plain_host.free()

	# Remote players must show hero armor and drop it again when the outfit changes.
	var remote := Node3D.new()
	remote.set_script(REMOTE_PLAYER)
	remote.set("procedural_body", true)
	root.add_child(remote)
	remote.call("set_player_identity", "Hero", Color("#27D7E7"), "outfit_iron_vanguard", "accessory_headphones")
	var accessory := remote.find_child("FreeCosmeticAccessory", true, false)
	_assert_true("remote headphones follow selected accessory", accessory != null and accessory.has_node("AccessoryEar_L"))
	remote.call("set_player_identity", "Hero", Color("#27D7E7"), "outfit_iron_vanguard", "accessory_headphones")
	_assert_true("same remote identity reuses accessory", accessory == remote.find_child("FreeCosmeticAccessory", true, false))
	var visual := remote.get("_visual") as MeshInstance3D
	_assert_true("remote hero shows armor on its body", is_instance_valid(visual) and visual.get_node_or_null("HeroArmor") != null)
	var remote_capsule := visual.mesh as CapsuleMesh if is_instance_valid(visual) else null
	_assert_true("remote hero uses the slim torso", remote_capsule != null and is_equal_approx(remote_capsule.radius, CHARACTER_VISUALS.TROLL_BODY_RADIUS))
	remote.call("set_player_identity", "Hero", Color("#27D7E7"), "outfit_default")
	remote.call("_process", 0.016)
	var armor_nodes := 0
	if is_instance_valid(visual):
		for child in visual.get_children():
			if child.name == "HeroArmor" and not child.is_queued_for_deletion():
				armor_nodes += 1
	_assert_equal("remote armor is removed when switching to the default outfit", armor_nodes, 0)
	remote.free()


## While swimming the beach outfit replaces the clothes, but the head must stay visible.
func _run_swimming_head_tests() -> void:
	for outfit in ["outfit_default", "outfit_iron_vanguard", "outfit_runner", "outfit_ghost_ops", "outfit_neon"]:
		var swim_host := Node3D.new()
		root.add_child(swim_host)
		var details := CHARACTER_VISUALS.build(swim_host, outfit, Color("#27D7E7"))
		CHARACTER_VISUALS.set_clothing_visible(details, false)
		_assert_true("%s keeps its detail root visible while swimming" % outfit, details.visible)
		_assert_true("%s keeps its head visible while swimming" % outfit, (details.get_node("HeadPivot") as Node3D).visible)
		var hidden := 0
		var shown_clothes := 0
		for child in details.get_children():
			if child is Node3D and child.name != "HeadPivot":
				if (child as Node3D).visible:
					shown_clothes += 1
				else:
					hidden += 1
		_assert_true("%s hides its clothing while swimming" % outfit, hidden > 0)
		_assert_equal("%s leaves no clothing visible while swimming" % outfit, shown_clothes, 0)
		CHARACTER_VISUALS.set_clothing_visible(details, true)
		var restored := true
		for child in details.get_children():
			if child is Node3D and not (child as Node3D).visible:
				restored = false
		_assert_true("%s clothing returns after swimming" % outfit, restored)
		swim_host.free()

	CHARACTER_VISUALS.set_clothing_visible(null, false)

	var remote := Node3D.new()
	remote.set_script(REMOTE_PLAYER)
	remote.set("procedural_body", true)
	root.add_child(remote)
	remote.call("set_player_identity", "Swimmer", Color("#27D7E7"), "outfit_default")
	remote.call("apply_network_state", Vector3.ZERO, 0.0, false, 100.0, false, "", "", true)
	var remote_details := remote.get("_character_detail_root") as Node3D
	_assert_true("remote swimmer keeps its head", is_instance_valid(remote_details) and (remote_details.get_node("HeadPivot") as Node3D).visible)
	_assert_true("remote swimmer hides its tunic", is_instance_valid(remote_details) and not (remote_details.get_node("TunicFrontPanel") as Node3D).visible)
	remote.call("apply_network_state", Vector3.ZERO, 0.0, false, 100.0, false, "", "", false)
	_assert_true("remote player gets its tunic back after swimming", is_instance_valid(remote_details) and (remote_details.get_node("TunicFrontPanel") as Node3D).visible)
	# A rebuild while swimming (for example an outfit change) must not bring the clothes back.
	remote.call("apply_network_state", Vector3.ZERO, 0.0, false, 100.0, false, "", "", true)
	remote.call("set_player_identity", "Swimmer", Color("#27D7E7"), "outfit_default")
	var rebuilt := remote.get("_character_detail_root") as Node3D
	_assert_true("outfit change while swimming keeps the head", is_instance_valid(rebuilt) and (rebuilt.get_node("HeadPivot") as Node3D).visible)
	_assert_true("outfit change while swimming keeps the clothes hidden", is_instance_valid(rebuilt) and not (rebuilt.get_node("TunicFrontPanel") as Node3D).visible)
	remote.free()


## The cap and headphones must sit on the lowered head instead of floating or hiding inside it.
func _run_accessory_tests() -> void:
	var head_y := CHARACTER_VISUALS.TROLL_HEAD_Y
	var head_top := head_y + 0.315

	var cap_host := Node3D.new()
	root.add_child(cap_host)
	var cap_root := CHARACTER_VISUALS.add_accessory(cap_host, "accessory_cap", Color("#27D7E7"))
	_assert_true("cap accessory is created", cap_root != null and cap_root.name == "FreeCosmeticAccessory")
	if cap_root != null:
		var cap := cap_root.get_node("AccessoryCap") as MeshInstance3D
		var brim := cap_root.get_node("AccessoryBrim") as MeshInstance3D
		var cap_center := cap_root.position.y + cap.position.y
		var cap_mesh := cap.mesh as SphereMesh
		_assert_true("cap sits on the crown (center %.3f)" % cap_center, cap_center > head_y + 0.2 and cap_center < head_top + 0.1)
		_assert_true("cap covers the top of the head (top %.3f)" % (cap_center + cap_mesh.height * 0.5), cap_center + cap_mesh.height * 0.5 >= head_top)
		_assert_true("brim points forward", brim.position.z < -0.05)
		_assert_true("brim is at forehead height", cap_root.position.y + brim.position.y > head_y + 0.1 and cap_root.position.y + brim.position.y < head_top)
		_assert_false("cap uses only rounded meshes", _contains_box_mesh(cap_root))
	cap_host.free()

	var phones_host := Node3D.new()
	root.add_child(phones_host)
	var phones_root := CHARACTER_VISUALS.add_accessory(phones_host, "accessory_headphones", Color("#27D7E7"))
	_assert_true("headphones accessory is created", phones_root != null)
	if phones_root != null:
		var ear_left := phones_root.get_node("AccessoryEar_L") as Node3D
		var ear_right := phones_root.get_node("AccessoryEar_R") as Node3D
		_assert_true("headphone cups sit on both sides of the head", ear_left.position.x < -0.25 and ear_right.position.x > 0.25)
		_assert_true("headphone cups are at ear height", absf(phones_root.position.y + ear_left.position.y - head_y) < 0.1)
	phones_host.free()

	var none_host := Node3D.new()
	root.add_child(none_host)
	_assert_true("unknown accessory adds nothing", CHARACTER_VISUALS.add_accessory(none_host, "accessory_none", Color.WHITE) == null and none_host.get_child_count() == 0)
	_assert_true("empty accessory adds nothing", CHARACTER_VISUALS.add_accessory(none_host, "", Color.WHITE) == null and none_host.get_child_count() == 0)
	none_host.free()


func _contains_box_mesh(node: Node) -> bool:
	if node is MeshInstance3D and (node as MeshInstance3D).mesh is BoxMesh:
		return true
	for child in node.get_children():
		if _contains_box_mesh(child):
			return true
	return false


func _assert_true(label: String, actual: bool) -> void:
	if not actual:
		failures.append(label + ": expected true")


func _assert_false(label: String, actual: bool) -> void:
	if actual:
		failures.append(label + ": expected false")


func _assert_close(label: String, actual: float, expected: float, tolerance: float) -> void:
	if absf(actual - expected) > tolerance:
		failures.append("%s: expected %.3f ± %.3f, got %.3f" % [label, expected, tolerance, actual])


func _assert_equal(label: String, actual: Variant, expected: Variant) -> void:
	if actual != expected:
		failures.append("%s: expected %s, got %s" % [label, str(expected), str(actual)])


func _pose_signature(rig: Node3D) -> Array:
	var values: Array = []
	for arm_name in ["ArmPivot_L", "ArmPivot_R"]:
		var arm := rig.get_node(arm_name) as Node3D
		values.append(arm.rotation.x)
		values.append(arm.rotation.z)
		values.append((arm.get_node("ElbowPivot") as Node3D).rotation.x)
	for leg_name in ["LegPivot_L", "LegPivot_R"]:
		var leg := rig.get_node(leg_name) as Node3D
		values.append(leg.rotation.x)
		values.append(leg.rotation.z)
	return values
