extends SceneTree
## IP-7: the three overhaul profiles (Mobile-Low, Mobile-Mid, Desktop-High) are the existing quality tiers on a platform.
## Checks the names, that phones never get the desktop-only extras, that the cost knobs only go up with the tier, and that
## the water ripple follows the tier.

const GRAPHICS := preload("res://scripts/graphics_manager.gd")
const WATER := preload("res://scripts/maps/water_visuals.gd")

var failures: Array[String] = []


func _initialize() -> void:
	call_deferred("_run")


func _check(condition: bool, message: String) -> void:
	if not condition:
		failures.append(message)


func _run() -> void:
	_check(GRAPHICS.profile_name("LOW", true) == "Mobile-Low", "phone LOW is Mobile-Low")
	_check(GRAPHICS.profile_name("MEDIUM", true) == "Mobile-Mid", "phone MEDIUM is Mobile-Mid")
	_check(GRAPHICS.profile_name("HIGH", false) == "Desktop-High", "desktop HIGH is Desktop-High")
	var tiers := ["LOW", "MEDIUM", "HIGH", "ULTRA"]
	for quality in tiers:
		var phone: Dictionary = GRAPHICS.settings_for(quality, true)
		_check(not bool(phone.water_ripple) and not bool(phone.glow), quality + ": phone has no ripple / glow")
	_check(not bool(GRAPHICS.settings_for("LOW", false).water_ripple), "desktop LOW: no ripple")
	_check(bool(GRAPHICS.settings_for("HIGH", false).water_ripple) and bool(GRAPHICS.settings_for("MEDIUM", false).water_ripple), "desktop MEDIUM and up: ripple")
	# monotonic cost: render scale and crowd never go down with a higher tier on a phone
	var last_scale := 0.0
	var last_crowd := 0.0
	for quality in tiers:
		var s: Dictionary = GRAPHICS.settings_for(quality, true)
		_check(float(s.render_scale) >= last_scale and float(s.crowd) >= last_crowd, quality + ": phone cost knobs rise with the tier")
		last_scale = float(s.render_scale)
		last_crowd = float(s.crowd)
	_check(float(GRAPHICS.settings_for("LOW", true).render_scale) < 1.0, "Mobile-Low renders below native resolution")
	# ripple parameter really follows the flag
	var holder := Node3D.new()
	root.add_child(holder)
	var host := Node3D.new()
	host.name = "CanalWater_x"
	var piece := MeshInstance3D.new()
	var box := BoxMesh.new()
	box.size = Vector3(4, 0.1, 2)
	piece.mesh = box
	host.add_child(piece)
	holder.add_child(host)
	for ripple in [true, false]:
		WATER.apply(holder, not ripple)
		var material := piece.material_override as ShaderMaterial
		_check(is_equal_approx(float(material.get_shader_parameter("ripple")), 1.0 if ripple else 0.0), "ripple flag %s reaches the shader" % str(ripple))
	holder.queue_free()
	if failures.is_empty():
		print("Quality profile tests passed")
		quit(0)
	else:
		for failure in failures:
			push_error(failure)
		quit(1)
