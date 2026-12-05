extends RefCounted
## Callouts for CITADEL DISTRICT: every spot of the map has a short name that players can shout
## ("two at B site, one on the Inn roof"), the HUD shows the name of where you stand, and the sites
## and lanes are colour coded (A warm, B cool, middle neutral, each keep in its team colour).
##
## The map is mirrored in X (blue at -X, red at +X), so a region is written once with |x| and a
## "mirrored" name gets BLUE / RED in front of it. Regions are tried in order, the first match wins,
## and the last rows are catch-alls, so every point of the map has a name (tests/test_map_competitive.gd).

const ZONE_A := "a"
const ZONE_B := "b"
const ZONE_MID := "mid"
const ZONE_BLUE := "blue"
const ZONE_RED := "red"

const ZONE_COLORS := {
	ZONE_A: Color("#F2A33A"), ZONE_B: Color("#4CC9E8"), ZONE_MID: Color("#C9D3DC"),
	ZONE_BLUE: Color("#6C98FF"), ZONE_RED: Color("#FF7A6B"),
}

const ANY := 1000.0

## [name, mirrored, |x| min, |x| max, z min, z max, y min, y max, zone]
## zone "team" means the side's own colour.
const REGIONS := [
	# Canal across the whole north: the sewer bed (y < -0.4) and the bridges over it.
	["SEWER", true, 8.0, ANY, -42.5, -36.5, -10.0, -0.4, ZONE_A],
	["SEWER MID", false, 0.0, 8.0, -42.5, -36.5, -10.0, -0.4, ZONE_A],
	["CENTER BRIDGE", false, 0.0, 4.0, -42.5, -36.5, -0.4, 10.0, ZONE_A],
	["BRIDGE", true, 27.0, 33.0, -42.5, -36.5, -0.4, 10.0, ZONE_A],
	# The two bomb sites and the buildings next to them.
	["A SITE", false, 0.0, 9.0, -36.5, -23.5, -1.0, 2.4, ZONE_A],
	["HALL ROOF", false, 0.0, 15.0, -23.5, -15.5, 2.4, 30.0, ZONE_A],
	["TOWN HALL", false, 0.0, 9.5, -23.5, -15.5, -1.0, 2.4, ZONE_MID],
	["HALL STEPS", false, 9.5, 15.0, -23.5, -15.5, -1.0, 2.4, ZONE_MID],
	["B SITE", false, 0.0, 9.0, 23.0, 36.5, -1.0, 2.4, ZONE_B],
	["INN ROOF", false, 0.0, 17.0, 36.5, 43.5, 2.4, 30.0, ZONE_B],
	["INN", false, 0.0, 7.5, 36.5, 43.5, -1.0, 2.4, ZONE_B],
	["INN STEPS", false, 7.5, 17.0, 36.5, 43.5, -1.0, 2.4, ZONE_B],
	["FOUNTAIN PLAZA", false, 0.0, 15.0, -14.5, 14.5, -1.0, 30.0, ZONE_MID],
	# Each team's side (names get BLUE or RED in front).
	["KEEP ROOF", true, 69.5, 77.5, -10.0, 10.0, 4.0, 30.0, "team"],
	["WALL WALK", true, 77.5, ANY, -18.0, 18.0, 4.0, 30.0, "team"],
	["GATE WALK", true, 54.5, 57.5, -18.0, 18.0, 4.0, 30.0, "team"],
	["KEEP", true, 69.5, 77.5, -10.0, 10.0, -1.0, 4.0, "team"],
	["SPAWN", true, 57.5, 69.5, -17.5, 17.5, -1.0, 30.0, "team"],
	["COURTYARD", true, 57.5, ANY, -18.0, 18.0, -1.0, 30.0, "team"],
	["GATE", true, 54.5, 57.5, -18.0, 18.0, -1.0, 4.0, "team"],
	["BELL TOWER", true, 21.0, 34.0, 9.0, 20.0, 1.0, 30.0, ZONE_MID],
	["UNDERPASS ROOF", true, 9.0, 20.0, 16.5, 26.5, 3.5, 30.0, ZONE_B],
	["UNDERPASS", true, 9.0, 26.5, 16.5, 26.5, -1.0, 3.5, ZONE_B],
	["ARCADE", true, 17.0, 32.0, -14.0, -6.5, -1.0, 30.0, ZONE_MID],
	["AVENUE", true, 14.5, 34.5, -6.5, 8.0, -1.0, 30.0, ZONE_MID],
	["WAREHOUSE ROOF", true, 35.0, 55.0, -24.5, -16.5, 2.8, 30.0, ZONE_MID],
	["WAREHOUSE", true, 35.0, 55.0, -24.5, -16.5, -1.0, 2.8, ZONE_MID],
	["HALL YARD", true, 9.0, 30.0, -37.0, -23.0, -1.0, 30.0, ZONE_A],
	["INN YARD", true, 9.0, 30.0, 23.0, 37.0, -1.0, 30.0, ZONE_B],
	["MARKET", true, 34.5, 57.0, -14.5, 14.5, -1.0, 30.0, ZONE_MID],
	["CANAL ROW", true, 30.0, ANY, -37.0, -23.0, -1.0, 30.0, ZONE_A],
	["SOUTH ROW", true, 30.0, ANY, 23.0, 34.0, -1.0, 30.0, ZONE_B],
	["SOUTH ALLEY", true, 30.0, ANY, 34.0, 49.0, -1.0, 30.0, ZONE_B],
	["QUAY", true, 8.0, ANY, -49.0, -42.5, -1.0, 30.0, ZONE_A],
	["CENTER QUAY", false, 0.0, 8.0, -49.0, -42.5, -1.0, 30.0, ZONE_A],
	# Catch-alls.
	["NORTH LANE", true, 0.0, ANY, -49.0, -14.5, -10.0, 30.0, ZONE_A],
	["SOUTH LANE", true, 0.0, ANY, 14.5, 49.0, -10.0, 30.0, ZONE_B],
	["MIDFIELD", true, 0.0, ANY, -14.5, 14.5, -10.0, 30.0, ZONE_MID],
]


## {"name": String, "zone": String, "color": Color} for a world position. Never empty.
static func callout_at(position: Vector3) -> Dictionary:
	var ax := absf(position.x)
	for row: Array in REGIONS:
		if ax >= float(row[2]) and ax <= float(row[3]) and position.z >= float(row[4]) and position.z <= float(row[5]) \
				and position.y >= float(row[6]) and position.y <= float(row[7]):
			return _result(row, position.x)
	# Outside every box (above the walls, or a point just off the map): name the nearest lane.
	var side := "BLUE" if position.x <= 0.0 else "RED"
	if position.z < -14.5:
		return {"name": side + " NORTH LANE", "zone": ZONE_A, "color": ZONE_COLORS[ZONE_A]}
	if position.z > 14.5:
		return {"name": side + " SOUTH LANE", "zone": ZONE_B, "color": ZONE_COLORS[ZONE_B]}
	return {"name": side + " MIDFIELD", "zone": ZONE_MID, "color": ZONE_COLORS[ZONE_MID]}


static func _result(row: Array, x: float) -> Dictionary:
	var label := str(row[0])
	var zone := str(row[8])
	if bool(row[1]):
		var side := "BLUE" if x <= 0.0 else "RED"
		label = side + " " + label
		if zone == "team":
			zone = ZONE_BLUE if x <= 0.0 else ZONE_RED
	return {"name": label, "zone": zone, "color": ZONE_COLORS.get(zone, ZONE_COLORS[ZONE_MID])}


## Every name a player can be given, in table order (mirrored regions once per team).
static func names() -> Array[String]:
	var result: Array[String] = []
	for row: Array in REGIONS:
		if bool(row[1]):
			result.append("BLUE " + str(row[0]))
			result.append("RED " + str(row[0]))
		else:
			result.append(str(row[0]))
	return result


static func zone_color(zone: String) -> Color:
	return ZONE_COLORS.get(zone, ZONE_COLORS[ZONE_MID])
