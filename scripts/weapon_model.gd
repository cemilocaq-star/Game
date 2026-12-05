extends RefCounted
## Builds the 3D body of a weapon from its catalog entry (weapon_catalog.gd).
##
## Every model is a CC0 Quaternius gun (assets/weapons/models). They are authored lying along +X with
## the barrel pointing +X; the game wants every weapon pointing -Z with its grip hand at the origin, so
## this turns the model a quarter circle, scales it to the catalog length and shifts it so the grip is at
## (0, 0, 0). The same node is used in first person, on the third-person rig, on replicated players and
## in the arsenal preview, so they can never disagree.
##
## Markers (Marker3D children of the root, all in the root's space):
##   "Grip"      where the firing hand holds the weapon (the origin)
##   "ForeGrip"  where the support hand holds it
##   "Muzzle"    the end of the barrel (flash, tracer start)
##   "SightLine" a point on the sight line; ADS moves it onto the camera axis

const CATALOG := preload("res://scripts/weapon_catalog.gd")
const SKINS := preload("res://scripts/weapon_skins.gd")

static var _bounds_cache: Dictionary = {}


## The weapon as a node tree. `tint` is only stored (muzzle flash colour); the model keeps its own
## materials unless a skin id (weapon_skins.gd) is given.
static func build(weapon_id: String, tint: Color = Color.WHITE, skin_id: String = "") -> Node3D:
	var id := CATALOG.sanitize(weapon_id)
	var entry: Dictionary = CATALOG.data(id)
	var root := Node3D.new()
	root.name = "Weapon_" + id
	var packed := load(CATALOG.model_path(id)) as PackedScene
	if packed == null:
		push_error("Missing weapon model: " + CATALOG.model_path(id))
		return root
	var model := packed.instantiate() as Node3D
	if model == null:
		push_error("Weapon model is not a 3D scene: " + id)
		return root
	var raw := raw_bounds(id, model)
	SKINS.apply(model, skin_id, raw.size.x)
	var scale_factor := float(entry.length) / maxf(raw.size.x, 0.0001)
	var grip_fraction: Vector2 = entry.grip
	var fore_fraction: Vector2 = entry.fore
	var raw_grip := _raw_point(raw, grip_fraction.x, grip_fraction.y)
	# Grip marker first: weapon_hold.measure() takes the first node whose name contains "grip".
	var grip := Marker3D.new()
	grip.name = "Grip"
	root.add_child(grip)
	model.name = "Body"
	model.rotation.y = PI * 0.5
	model.scale = Vector3.ONE * scale_factor
	model.position = -(model.transform.basis * raw_grip)
	root.add_child(model)
	root.add_child(_marker("ForeGrip", model, _raw_point(raw, fore_fraction.x, fore_fraction.y)))
	root.add_child(_marker("Muzzle", model, _raw_point(raw, 1.0, float(entry.bore))))
	root.add_child(_marker("SightLine", model, _raw_point(raw, 0.40, float(entry.sight))))
	root.set_meta("weapon_id", id)
	root.set_meta("muzzle_color", tint)
	root.set_meta("scale_factor", scale_factor)
	root.set_meta("skin_id", SKINS.sanitize(skin_id))
	return root


static func _raw_point(raw: AABB, along: float, up: float) -> Vector3:
	return Vector3(raw.position.x + raw.size.x * along, raw.position.y + raw.size.y * up, raw.position.z + raw.size.z * 0.5)


static func _marker(marker_name: String, model: Node3D, raw_point: Vector3) -> Marker3D:
	var marker := Marker3D.new()
	marker.name = marker_name
	marker.position = model.transform * raw_point
	return marker


## Bounds of the model in its own (unrotated, unscaled) space, cached per weapon id.
static func raw_bounds(weapon_id: String, model: Node3D) -> AABB:
	if _bounds_cache.has(weapon_id):
		return _bounds_cache[weapon_id]
	var holder := {"box": AABB(), "any": false}
	_collect(model, Transform3D.IDENTITY, holder)
	var box: AABB = holder.box if bool(holder.any) else AABB(Vector3(-0.5, -0.1, -0.05), Vector3(1.0, 0.2, 0.1))
	_bounds_cache[weapon_id] = box
	return box


static func _collect(node: Node, transform: Transform3D, holder: Dictionary) -> void:
	for child in node.get_children():
		if not child is Node3D:
			continue
		var child3d := child as Node3D
		var child_transform := transform * child3d.transform
		if child3d is MeshInstance3D and (child3d as MeshInstance3D).mesh != null:
			var box: AABB = child_transform * (child3d as MeshInstance3D).mesh.get_aabb()
			holder["box"] = (holder.box as AABB).merge(box) if bool(holder.any) else box
			holder["any"] = true
		_collect(child3d, child_transform, holder)


static func clear_cache() -> void:
	_bounds_cache.clear()
