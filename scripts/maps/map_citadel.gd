extends RefCounted
## CITADEL DISTRICT - a large walled industrial-medieval town (160 x 96 m).
## Blue keep at -X, red keep at +X. Everything is authored for the blue (-X) half and mirrored in X
## (x -> -x), so both teams get identical ground. Centre pieces are symmetric and built once.
## Lanes: main avenue (z 0), north canal street + sunken canal bed (sewer route, z -40),
## south alley district with balconies (z 26..48), mid underpass tunnels through the south blocks.
## Elevations: wall-walks / keep roofs y=5 (ramps <= 27 deg), balconies y=3.2, bell tower y=6.5.
##
## This file is only the public interface and the build order. The code lives in scripts/maps/citadel/:
##   citadel_kit.gd   palette, per-side mirroring state, materials, boxes/ramps/walls/rooms
##   models/          one file per model (house, bridge, bell tower, town hall, inn, stall, lamp, tree, ...)
##   zones/           one file per area of the map (perimeter, canal, plaza, avenue, bomb sites, base, lanes, ...)
##                    ground_dressing_zone.gd fills the four yards that tools/qa/measure_map_emptiness.gd reports as empty

const K := preload("res://scripts/maps/citadel/citadel_kit.gd")
const AVENUE_ZONE := preload("res://scripts/maps/citadel/zones/avenue_zone.gd")
const BASE_ZONE := preload("res://scripts/maps/citadel/zones/base_zone.gd")
const BELL_TOWER_MODEL := preload("res://scripts/maps/citadel/models/bell_tower_model.gd")
const CANAL_ZONE := preload("res://scripts/maps/citadel/zones/canal_zone.gd")
const DETAILS_MORE_ZONE := preload("res://scripts/maps/citadel/zones/details_more_zone.gd")
const DETAILS_PROPS_ZONE := preload("res://scripts/maps/citadel/zones/details_props_zone.gd")
const DETAILS_ZONE := preload("res://scripts/maps/citadel/zones/details_zone.gd")
const GROUND_DRESSING_ZONE := preload("res://scripts/maps/citadel/zones/ground_dressing_zone.gd")
const INN_MODEL := preload("res://scripts/maps/citadel/models/inn_model.gd")
const MARKET_ZONE := preload("res://scripts/maps/citadel/zones/market_zone.gd")
const MID_BLOCKS_ZONE := preload("res://scripts/maps/citadel/zones/mid_blocks_zone.gd")
const NORTH_LANE_ZONE := preload("res://scripts/maps/citadel/zones/north_lane_zone.gd")
const PERIMETER_ZONE := preload("res://scripts/maps/citadel/zones/perimeter_zone.gd")
const PLAZA_ZONE := preload("res://scripts/maps/citadel/zones/plaza_zone.gd")
const PROPS_ZONE := preload("res://scripts/maps/citadel/zones/props_zone.gd")
const SOUTH_DISTRICT_ZONE := preload("res://scripts/maps/citadel/zones/south_district_zone.gd")
const TOWN_HALL_MODEL := preload("res://scripts/maps/citadel/models/town_hall_model.gd")

const SIZE := K.SIZE


static func base_boxes() -> Array[Dictionary]:
	var boxes: Array[Dictionary] = []
	var depth := 3.0
	# The floor is cut by the sunken canal (z -42..-37, bed top y=-2) that doubles as a sewer route.
	boxes.append({"name": "CitadelFloorSouth", "size": Vector3(SIZE.x, depth, 85.0), "position": Vector3(0.0, -depth * 0.5, 5.5), "role": "floor"})
	boxes.append({"name": "CitadelFloorNorthBank", "size": Vector3(SIZE.x, depth, 6.0), "position": Vector3(0.0, -depth * 0.5, -45.0), "role": "floor"})
	boxes.append({"name": "CitadelCanalBed", "size": Vector3(SIZE.x, 1.0, 5.0), "position": Vector3(0.0, -2.5, -39.5), "role": "floor"})
	var wall_h := K.WALL_H + 3.0
	boxes.append({"name": "CitadelNorthWall", "size": Vector3(SIZE.x + 2.0, wall_h, 1.0), "position": Vector3(0.0, K.WALL_H - wall_h * 0.5, -SIZE.y * 0.5 - 0.5), "role": "wall"})
	boxes.append({"name": "CitadelSouthWall", "size": Vector3(SIZE.x + 2.0, wall_h, 1.0), "position": Vector3(0.0, K.WALL_H - wall_h * 0.5, SIZE.y * 0.5 + 0.5), "role": "wall"})
	boxes.append({"name": "CitadelEastWall", "size": Vector3(1.0, wall_h, SIZE.y), "position": Vector3(SIZE.x * 0.5 + 0.5, K.WALL_H - wall_h * 0.5, 0.0), "role": "wall"})
	boxes.append({"name": "CitadelWestWall", "size": Vector3(1.0, wall_h, SIZE.y), "position": Vector3(-SIZE.x * 0.5 - 0.5, K.WALL_H - wall_h * 0.5, 0.0), "role": "wall"})
	return boxes


static func build(root: Node3D, include_landmarks: bool) -> void:
	K._root = root
	K._full = include_landmarks
	K._mats.clear()
	K._meshes.clear()
	K._shapes.clear()
	K._glow = null
	K._side(1.0, "C")
	PERIMETER_ZONE.build()
	CANAL_ZONE.build()
	PLAZA_ZONE.build()
	TOWN_HALL_MODEL.build()
	INN_MODEL.build()
	BELL_TOWER_MODEL.build()
	AVENUE_ZONE.build()
	DETAILS_ZONE.build_center()
	DETAILS_MORE_ZONE.build_center()
	DETAILS_PROPS_ZONE.build_center()
	for side in [1.0, -1.0]:
		K._side(side, "B" if side > 0.0 else "R")
		BASE_ZONE.build()
		NORTH_LANE_ZONE.build()
		MID_BLOCKS_ZONE.build()
		SOUTH_DISTRICT_ZONE.build()
		PROPS_ZONE.build()
		MARKET_ZONE.build()
		DETAILS_ZONE.build_side()
		DETAILS_MORE_ZONE.build_side()
		DETAILS_PROPS_ZONE.build_side()
		GROUND_DRESSING_ZONE.build_side()
	K._root = null


static func spawn_position(team_id: String, slot: int) -> Vector3:
	var side := -1.0
	if team_id == "red":
		side = 1.0
	elif team_id != "blue":
		side = -1.0 if absi(team_id.hash()) % 2 == 0 else 1.0
	var index := clampi(slot, 0, 7)
	var col := index % 4
	var row := floori(float(index) / 4.0)
	return Vector3(side * (64.5 + 3.0 * float(row)), 1.5, (float(col) - 1.5) * 3.0)


static func objective_site(site_id: String) -> Vector3:
	if site_id == "B":
		return Vector3(0.0, 0.0, 28.0)
	return Vector3(0.0, 0.0, -29.0)


static func sky_palette() -> Array:
	return [Color("#2F5F8F"), Color("#E3B887")]


static func ground_surface() -> String:
	return "stone"


static func in_swim_zone(_position: Vector3) -> bool:
	return false
