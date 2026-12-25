extends SceneTree
## Lists solid axis-aligned boxes of the built Citadel that look like walls (for the trim pass): counts by height class.
const MAP_WORLD := preload("res://scripts/map_world_builder.gd")

func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	var holder := Node3D.new()
	root.add_child(holder)
	var world: Node3D = MAP_WORLD.build(holder, 0)
	var classes := {}
	var samples := {}
	var total := 0
	for child in world.get_children():
		var body := child as StaticBody3D
		if body == null:
			continue
		var shape: BoxShape3D = null
		for c in body.get_children():
			if c is CollisionShape3D and (c as CollisionShape3D).shape is BoxShape3D:
				shape = (c as CollisionShape3D).shape
		if shape == null or not body.basis.is_equal_approx(Basis.IDENTITY):
			continue
		total += 1
		var s := shape.size
		var bottom := body.position.y - s.y * 0.5
		var key := "h>=%s" % ("6" if s.y >= 6 else "4" if s.y >= 4 else "2.5" if s.y >= 2.5 else "<2.5")
		classes[key] = int(classes.get(key, 0)) + 1
		if s.y >= 2.5 and max(s.x, s.z) >= 3.0 and min(s.x, s.z) >= 0.3 and min(s.x, s.z) <= 3.0:
			var k2 := "wall_like"
			classes[k2] = int(classes.get(k2, 0)) + 1
			var grounded := "bottom<=0.1" if bottom <= 0.1 else "raised"
			classes[grounded] = int(classes.get(grounded, 0)) + 1
			if not samples.has(k2): samples[k2] = []
			if samples[k2].size() < 40: samples[k2].append("%s size=%s y0=%.1f" % [body.name, s, bottom])
	print("TOTAL boxes ", total, " ", classes)
	for line in samples.get("wall_like", []): print(line)
	quit()
