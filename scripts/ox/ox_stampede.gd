extends RefCounted
## OX STAMPEDE: the herd's route and timing, as a pure function of time. The server uses it to decide who gets
## trampled, every client uses it to draw the herd, so nothing but the event's clock has to travel over the network.
##
## Timeline (seconds since the event started): 0..WARNING the horn blows and the lane is marked, then the herd runs
## the lane once (RUN_TIME), then the dust settles. A variant is lane * 2 + direction.
##
## Routes are the two north-south avenues beside the plaza (x = -16 blue side, x = +16 red side). They are mirror
## images of each other, so neither team gets a better lane. tests/test_ox_stampede.gd checks against the real
## Citadel collision that a herd-wide corridor along each route is free of solid geometry, and
## tools/qa/find_stampede_lanes.gd is the scan the numbers came from.

const WARNING := 3.0
## Metres per second. A sprinting player does 9 m/s and a dash 15 m/s for 0.16 s, so a player who sees the herd
## coming can step aside, one who stands in the lane cannot outrun it.
const SPEED := 12.5
## Lanes: x of the centre line, z range of the clear stretch (metres). Width of the danger strip is 2 * LANE_HALF_WIDTH.
const LANES := [
	{"name": "BLUE AVENUE", "x": -16.0, "z0": -26.0, "z1": 15.0},
	{"name": "RED AVENUE", "x": 16.0, "z0": -26.0, "z1": 15.0},
]
const LANE_HALF_WIDTH := 1.5
## Horizontal reach of an ox around its centre line (body half width 0.45 + a player's body 0.35 + margin).
const HIT_RADIUS := 1.0
## Top of an ox's back. A player standing higher (on a crate or a ledge) is not touched.
const BACK_HEIGHT := 1.75
## The herd: [sideways offset from the lane centre, metres behind the leader, size].
const HERD := [
	[0.0, 0.0, 1.0], [-0.95, 2.1, 0.95], [0.95, 2.5, 1.0], [-0.35, 4.6, 0.9], [0.7, 5.2, 0.95],
]


static func variant_count() -> int:
	return LANES.size() * 2


static func lane_index(variant: int) -> int:
	return clampi(variant, 0, variant_count() - 1) / 2


## +1 runs toward +Z (south), -1 toward -Z (north).
static func direction(variant: int) -> float:
	return 1.0 if clampi(variant, 0, variant_count() - 1) % 2 == 0 else -1.0


static func lane_length(variant: int) -> float:
	var lane: Dictionary = LANES[lane_index(variant)]
	return float(lane.z1) - float(lane.z0)


## Seconds from the horn to the last ox leaving the lane.
static func run_time() -> float:
	var tail := 0.0
	for entry: Array in HERD:
		tail = maxf(tail, float(entry[1]))
	return (LANES[0].z1 - LANES[0].z0 + tail) / SPEED


static func total_time() -> float:
	return WARNING + run_time() + 1.0


static func phase(t: float) -> String:
	if t < 0.0:
		return "none"
	if t < WARNING:
		return "warning"
	if t < WARNING + run_time():
		return "running"
	return "done"


## Where an ox's centre is `t` seconds into the event, or an empty array while it is not in the lane yet / any more.
## Result: [Vector3 (y = 0), forward Vector3]. Index i is the herd member.
static func ox_state(variant: int, i: int, t: float) -> Array:
	var lane: Dictionary = LANES[lane_index(variant)]
	var entry: Array = HERD[i]
	var travelled := SPEED * (t - WARNING) - float(entry[1])
	var length := lane_length(variant)
	if travelled < -0.001 or travelled > length + 0.001:
		return []
	travelled = clampf(travelled, 0.0, length)
	var dir := direction(variant)
	var z := float(lane.z0) + travelled if dir > 0.0 else float(lane.z1) - travelled
	return [Vector3(float(lane.x) + float(entry[0]), 0.0, z), Vector3(0.0, 0.0, dir)]


static func ox_count() -> int:
	return HERD.size()


## Shortest horizontal distance from `point` to the segment a-b (the path an ox covered between two server steps, so
## a fast herd cannot jump over a player between two steps).
static func _distance_to_segment(point: Vector3, a: Vector3, b: Vector3) -> float:
	var flat_a := Vector2(a.x, a.z)
	var flat_b := Vector2(b.x, b.z)
	var flat_p := Vector2(point.x, point.z)
	var along := flat_b - flat_a
	var length_squared := along.length_squared()
	if length_squared < 0.000001:
		return flat_p.distance_to(flat_a)
	var u := clampf((flat_p - flat_a).dot(along) / length_squared, 0.0, 1.0)
	return flat_p.distance_to(flat_a + along * u)


## True if the herd trampled a body at `point` (feet position) between t0 and t1. Used by the server every step.
static func hits(variant: int, t0: float, t1: float, point: Vector3) -> bool:
	if point.y > BACK_HEIGHT:
		return false
	var lane: Dictionary = LANES[lane_index(variant)]
	if absf(point.x - float(lane.x)) > LANE_HALF_WIDTH + HIT_RADIUS:
		return false
	var from_t := minf(t0, t1)
	var to_t := maxf(t0, t1)
	for i in range(HERD.size()):
		# Clamp to the time this ox is in the lane, so it only counts where it really is.
		var entry: Array = HERD[i]
		var enter := WARNING + float(entry[1]) / SPEED
		var leave := enter + lane_length(variant) / SPEED
		if to_t < enter or from_t > leave:
			continue
		var a := ox_state(variant, i, clampf(from_t, enter, leave))
		var b := ox_state(variant, i, clampf(to_t, enter, leave))
		if a.is_empty() or b.is_empty():
			continue
		if _distance_to_segment(point, a[0], b[0]) <= HIT_RADIUS:
			return true
	return false


static func pick_variant(rng: RandomNumberGenerator) -> int:
	return rng.randi_range(0, variant_count() - 1)


## Lane x and z range as a rectangle on the ground, for the telegraph strip.
static func lane_rect(variant: int) -> Rect2:
	var lane: Dictionary = LANES[lane_index(variant)]
	return Rect2(float(lane.x) - LANE_HALF_WIDTH, float(lane.z0), LANE_HALF_WIDTH * 2.0, float(lane.z1) - float(lane.z0))
