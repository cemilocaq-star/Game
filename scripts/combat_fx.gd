extends RefCounted
## Lightweight client-only combat impact visuals. No collision or damage logic.

const WORLD_AUDIO := preload("res://scripts/world_audio.gd")
const SFX_BANK := preload("res://scripts/sfx_bank.gd")


static func grenade_explosion(parent: Node3D, world_position: Vector3) -> void:
	# The blast is heard through doors and around corners, muffled behind walls (WorldAudio).
	var ears := WORLD_AUDIO.listener_position(parent, world_position + Vector3.UP * 3.0)
	WORLD_AUDIO.play_at(parent, SFX_BANK.stream("explosion"), world_position, -2.0, 90.0, 16.0, ears, [], randf_range(0.95, 1.05), "GrenadeExplosionAudio")
	var root := Node3D.new()
	root.name = "GrenadeExplosionFX"
	parent.add_child(root)
	root.global_position = world_position

	var flash := OmniLight3D.new()
	flash.light_color = Color("#FF9B45")
	flash.light_energy = 5.0
	flash.omni_range = 10.0
	root.add_child(flash)

	var core_material := _fx_material(Color("#FF8A36"), 3.2)
	var core := MeshInstance3D.new()
	var core_mesh := SphereMesh.new()
	core_mesh.radius = 0.42
	core_mesh.height = 0.84
	core.mesh = core_mesh
	core.material_override = core_material
	root.add_child(core)

	var ring_material := _fx_material(Color("#FFD08A"), 2.2)
	var ring := MeshInstance3D.new()
	ring.name = "ExpandingShockRing"
	var ring_mesh := TorusMesh.new()
	ring_mesh.inner_radius = 0.34
	ring_mesh.outer_radius = 0.46
	ring.mesh = ring_mesh
	ring.rotation_degrees.x = 90.0
	ring.material_override = ring_material
	root.add_child(ring)

	# A second, cooler halo gives the arcade blast a readable two-stage pulse.
	var halo_material := _fx_material(Color("#8DEBFF"), 1.8)
	var halo := MeshInstance3D.new()
	halo.name = "SecondaryEnergyHalo"
	var halo_mesh := TorusMesh.new()
	halo_mesh.inner_radius = 0.48
	halo_mesh.outer_radius = 0.56
	halo.mesh = halo_mesh
	halo.rotation_degrees.x = 90.0
	halo.position.y = 0.08
	halo.material_override = halo_material
	root.add_child(halo)

	var smoke_material := _fx_material(Color(0.22, 0.27, 0.32, 0.56), 0.0)
	smoke_material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	for index in range(5):
		var smoke := MeshInstance3D.new()
		var smoke_mesh := SphereMesh.new()
		smoke_mesh.radius = 0.28 + float(index % 3) * 0.07
		smoke_mesh.height = smoke_mesh.radius * 2.0
		smoke.mesh = smoke_mesh
		smoke.material_override = smoke_material
		smoke.position = Vector3(
			cos(float(index) * TAU / 5.0) * 0.28,
			0.12 + float(index % 2) * 0.16,
			sin(float(index) * TAU / 5.0) * 0.28
		)
		root.add_child(smoke)
		var smoke_tween := root.create_tween()
		smoke_tween.set_parallel(true)
		smoke_tween.tween_property(smoke, "position", smoke.position + Vector3(0, 1.0 + float(index % 3) * 0.18, 0), 0.75)
		smoke_tween.tween_property(smoke, "scale", Vector3.ONE * 2.6, 0.75)
		smoke_tween.tween_property(smoke_material, "albedo_color:a", 0.0, 0.75)

	for index in range(10):
		var spark := MeshInstance3D.new()
		var spark_mesh := BoxMesh.new()
		spark_mesh.size = Vector3(0.045, 0.045, 0.22)
		spark.mesh = spark_mesh
		spark.material_override = _fx_material(Color("#FFD477"), 3.8)
		root.add_child(spark)
		var angle := TAU * float(index) / 10.0
		var direction := Vector3(cos(angle), 0.25 + float(index % 3) * 0.22, sin(angle)).normalized()
		spark.look_at(spark.global_position + direction, Vector3.UP)
		var spark_tween := root.create_tween()
		spark_tween.set_parallel(true)
		spark_tween.tween_property(spark, "position", direction * (2.0 + float(index % 4) * 0.28), 0.36)
		spark_tween.tween_property(spark, "scale", Vector3(0.2, 0.2, 0.2), 0.36)

	var tween := root.create_tween()
	tween.set_parallel(true)
	tween.tween_property(core, "scale", Vector3.ONE * 7.5, 0.30)
	tween.tween_property(core_material, "albedo_color:a", 0.0, 0.30)
	tween.tween_property(ring, "scale", Vector3.ONE * 8.0, 0.42)
	tween.tween_property(ring_material, "albedo_color:a", 0.0, 0.42)
	tween.tween_property(halo, "scale", Vector3.ONE * 10.5, 0.58)
	tween.tween_property(halo_material, "albedo_color:a", 0.0, 0.58)
	tween.tween_property(flash, "light_energy", 0.0, 0.30)
	tween.chain().tween_interval(0.42)
	tween.tween_callback(root.queue_free)


## A bullet strike: a quick warm flash, a handful of sparks thrown outward and a small dust puff.
## `power` scales the size (1 = a rifle round; a shotgun pellet passes 0.55, a sniper round 1.5).
static func hit_impact(parent: Node3D, world_position: Vector3, weapon_id: String = "assault_rifle", tint: Color = Color("#FFD9A0"), power: float = 1.0) -> void:
	var root := Node3D.new()
	root.name = "BulletImpactFX_" + weapon_id
	parent.add_child(root)
	root.global_position = world_position
	var flash := OmniLight3D.new()
	flash.light_color = tint
	flash.light_energy = 1.6 * power
	flash.omni_range = 2.2
	root.add_child(flash)

	var spark_material := _fx_material(tint.lightened(0.3), 3.0)
	var dust_material := StandardMaterial3D.new()
	dust_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	dust_material.albedo_color = Color(0.72, 0.68, 0.6, 0.45)
	dust_material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA

	var dust := MeshInstance3D.new()
	dust.name = "ImpactDust"
	var dust_mesh := SphereMesh.new()
	dust_mesh.radius = 0.07 * power
	dust_mesh.height = dust_mesh.radius * 2.0
	dust.mesh = dust_mesh
	dust.material_override = dust_material
	root.add_child(dust)

	var spark_count := clampi(int(round(5.0 * power)), 3, 8)
	for index in range(spark_count):
		var spark := MeshInstance3D.new()
		spark.name = "ImpactSpark_%02d" % index
		var bead := BoxMesh.new()
		bead.size = Vector3(0.012, 0.012, 0.05) * power
		spark.mesh = bead
		spark.material_override = spark_material
		var angle := TAU * float(index) / float(spark_count) + float(index) * 0.7
		var direction := Vector3(cos(angle), 0.35 + float(index % 3) * 0.25, sin(angle)).normalized()
		root.add_child(spark)
		spark.look_at_from_position(direction * 0.06, direction * 1.0, Vector3.UP)
		var spark_tween := root.create_tween()
		spark_tween.set_parallel(true)
		spark_tween.tween_property(spark, "position", direction * (0.32 + float(index % 3) * 0.08) * power, 0.16)
		spark_tween.tween_property(spark, "scale", Vector3.ONE * 0.1, 0.16)

	var tween := root.create_tween()
	tween.set_parallel(true)
	tween.tween_property(dust, "scale", Vector3.ONE * 3.2, 0.30)
	tween.tween_property(dust_material, "albedo_color:a", 0.0, 0.30)
	tween.tween_property(flash, "light_energy", 0.0, 0.10)
	tween.chain().tween_interval(0.05)
	tween.tween_callback(root.queue_free)


static func _fx_material(color: Color, emission_energy: float) -> StandardMaterial3D:
	var material := StandardMaterial3D.new()
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.albedo_color = color
	material.emission_enabled = emission_energy > 0.0
	material.emission = color
	material.emission_energy_multiplier = emission_energy
	return material
