extends RefCounted
## Shared arena description. The client (main.gd) draws it, and the dedicated server builds the
## same collision for every room, so both sides always agree on the walls, floors and spawn points.
## OxenWar currently ships one large map, CITADEL DISTRICT; `map_index` stays in the API so rooms,
## menus and the network protocol keep working when more maps are added.

const MAP_WORLD_SCRIPT := preload("res://scripts/map_world_builder.gd")
const CITADEL := preload("res://scripts/maps/map_citadel.gd")
const CALLOUTS := preload("res://scripts/maps/citadel_callouts.gd")

const MAP_NAMES := ["CITADEL DISTRICT"]
const MAP_COUNT := 1
const DEFAULT_MAP := 0


static func sanitize_map(map_index: int) -> int:
	if map_index >= 0 and map_index < MAP_COUNT:
		return map_index
	return DEFAULT_MAP


static func map_name(map_index: int) -> String:
	return MAP_NAMES[sanitize_map(map_index)]


## The name of the spot a world position is in ("B SITE", "BLUE GATE", "INN ROOF"...), its zone
## ("a", "b", "mid", "blue", "red") and the colour of that zone: {"name", "zone", "color"}.
static func callout_at(_map_index: int, position: Vector3) -> Dictionary:
	return CALLOUTS.callout_at(position)


## Every callout name of the map.
static func callout_names(_map_index: int) -> Array[String]:
	return CALLOUTS.names()


## Floor-level centre of an energy site ("A" or "B") for the demolition mode.
static func objective_site(map_index: int, site_id: String) -> Vector3:
	return MAP_WORLD_SCRIPT.objective_site(map_index, site_id)


## Where a player appears. `slot` spreads players that spawn together a little.
static func spawn_position(_map_index: int, team_id: String, slot: int = 0) -> Vector3:
	return CITADEL.spawn_position(team_id, slot)


## Every spawn point a player of `team_id` may use: its own side's eight slots, or both sides
## for free-for-all (no team). The server picks the safest one with spawn_selector.gd.
static func spawn_candidates(map_index: int, team_id: String) -> Array[Vector3]:
	var points: Array[Vector3] = []
	var teams: Array = [team_id] if team_id == "blue" or team_id == "red" else ["blue", "red"]
	for team: String in teams:
		for slot in range(8):
			points.append(spawn_position(map_index, team, slot))
	return points


## The solid base of the arena: {name, size, position, role}. Role is "floor", "wall", "stage" or
## "platform" so the client can pick a color for it.
static func base_boxes(_map_index: int) -> Array[Dictionary]:
	return CITADEL.base_boxes()


## Builds the collision of a whole map (base boxes plus the map layout) under `parent`. The server
## calls this once per room, inside that room's own physics world. Returns the holder node.
static func build_collision(parent: Node, map_index: int) -> Node3D:
	map_index = sanitize_map(map_index)
	var holder := Node3D.new()
	holder.name = "RoomArena"
	parent.add_child(holder)
	for box in base_boxes(map_index):
		var body := StaticBody3D.new()
		body.name = str(box.name)
		body.position = box.position
		var shape_node := CollisionShape3D.new()
		var shape := BoxShape3D.new()
		shape.size = box.size
		shape_node.shape = shape
		body.add_child(shape_node)
		holder.add_child(body)
	MAP_WORLD_SCRIPT.build(holder, map_index, false)
	return holder
