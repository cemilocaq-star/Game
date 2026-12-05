extends SceneTree
## Prints the X/Z extent of everything each Citadel zone/model builds (blue half), for layout planning.
## godot --headless --path . --script tools/qa/citadel_extents.gd

const K := preload("res://scripts/maps/citadel/citadel_kit.gd")
const ZONES := {
	"perimeter": "res://scripts/maps/citadel/zones/perimeter_zone.gd",
	"canal": "res://scripts/maps/citadel/zones/canal_zone.gd",
	"plaza": "res://scripts/maps/citadel/zones/plaza_zone.gd",
	"avenue": "res://scripts/maps/citadel/zones/avenue_zone.gd",
	"base": "res://scripts/maps/citadel/zones/base_zone.gd",
	"north_lane": "res://scripts/maps/citadel/zones/north_lane_zone.gd",
	"mid_blocks": "res://scripts/maps/citadel/zones/mid_blocks_zone.gd",
	"south_district": "res://scripts/maps/citadel/zones/south_district_zone.gd",
	"props": "res://scripts/maps/citadel/zones/props_zone.gd",
	"town_hall": "res://scripts/maps/citadel/models/town_hall_model.gd",
	"inn": "res://scripts/maps/citadel/models/inn_model.gd",
	"bell_tower": "res://scripts/maps/citadel/models/bell_tower_model.gd",
}


func _initialize() -> void:
	call_deferred("_run")


func _extent(node: Node3D) -> Rect2:
	var rect := Rect2()
	var first := true
	for child in node.get_children():
		var n := child as Node3D
		if n == null:
			continue
		var half := Vector3.ZERO
		for sub in n.get_children():
			if sub is CollisionShape3D and sub.shape is BoxShape3D:
				half = sub.shape.size * 0.5
			elif sub is MeshInstance3D and sub.mesh is BoxMesh:
				half = sub.mesh.size * 0.5
		var r := Rect2(n.position.x - half.x, n.position.z - half.z, half.x * 2.0, half.z * 2.0)
		rect = r if first else rect.merge(r)
		first = false
	return rect


func _run() -> void:
	for key: String in ZONES.keys():
		var holder := Node3D.new()
		root.add_child(holder)
		K._root = holder
		K._full = true
		K._mats.clear(); K._meshes.clear(); K._shapes.clear(); K._glow = null
		K._side(1.0, "B")
		var script: GDScript = load(ZONES[key])
		if script.has_method("build_center"):
			script.build_center()
		script.build()
		var r := _extent(holder)
		print("EXT %-15s nodes=%4d  x %7.1f .. %7.1f   z %7.1f .. %7.1f" % [key, holder.get_child_count(), r.position.x, r.end.x, r.position.y, r.end.y])
		holder.queue_free()
		await process_frame
	quit(0)
