extends Node3D
## Life in the tournament town. Everything here is client-side decoration added on top of the built Citadel (the map
## builder and its collision are untouched, so the server needs none of it):
##  - the clock tower's hands become real hands that turn: they count down the round (short hand = minutes left, long
##    hand = seconds left), and show the wall-clock time while no round is running;
##  - the bell in the bell tower swings and tolls when a round starts, changes phase or ends;
##  - the ox crest is set on every face of the clock tower;
##  - the tribune crowd (ox_crowd.gd) cheers for the side that scores.

const MODEL := preload("res://scripts/ox/ox_model.gd")
const CROWD := preload("res://scripts/ox/ox_crowd.gd")
const AUDIO := preload("res://scripts/ox/ox_audio.gd")
const AUDIO_BUSES := preload("res://scripts/audio_buses.gd")

## Crowd density by device: the stands are the one thing here with a real triangle cost (about 100 per spectator), so
## phones get a thinner crowd.
const DENSITY_DESKTOP := 0.75
const DENSITY_TOUCH := 0.45

const HAND_COLOR := Color("#2A2631")
const BELL_COLOR := Color("#B8873A")
## Height of the beam the bell hangs from, above the original bell blob's centre.
const BELL_HANG := 1.2
const SWING := 0.5
const SWING_DECAY := 2.2
const STRIKE_GAP := 2.0

var crowd: Node3D
var faces: Array[Dictionary] = []
var bell_pivot: Node3D
var bell_home := Vector3.ZERO
var crests: Array[Node3D] = []
var removed_hands := 0
var bell_swing := 0.0
var bell_age := 0.0
var strikes_rung := 0
var _strikes_left := 0
var _next_strike := 0.0
var _toll_player := AudioStreamPlayer3D.new()
var _seconds_left := -1.0
var _clock_time := 0.0
var _posed: Array = []
var _next_wall_read_ms := 0


static func density_for(touch: bool) -> float:
	return DENSITY_TOUCH if touch else DENSITY_DESKTOP


## `map_root` is the node the Citadel was built into. Must run before the static merge: it frees the painted
## hands, and a merged piece can no longer be removed on its own.
func setup(map_root: Node3D, density: float = 1.0) -> void:
	name = "OxTown"
	_build_clock(map_root)
	_build_bell(map_root)
	crowd = CROWD.new()
	add_child(crowd)
	crowd.setup(density)
	_toll_player.stream = AUDIO.stream("bell_toll")
	_toll_player.max_distance = 170.0
	_toll_player.unit_size = 30.0
	_toll_player.volume_db = -2.0
	_toll_player.bus = AUDIO_BUSES.bus_or_master(AUDIO_BUSES.EVENTS)
	add_child(_toll_player)


## Angles of the two hands in radians clockwise from 12: [short hand, long hand].
static func countdown_angles(seconds_left: float) -> Array:
	var seconds := maxf(0.0, seconds_left)
	var minutes := seconds / 60.0
	return [fposmod(minutes / 12.0, 1.0) * TAU, fposmod(seconds, 60.0) / 60.0 * TAU]


## The same for a wall clock reading hour:minute.
static func wall_angles(hour: int, minute: int) -> Array:
	return [(float(hour % 12) + float(minute) / 60.0) / 12.0 * TAU, float(minute) / 60.0 * TAU]


func _find(map_root: Node, pattern: String) -> Array[Node]:
	return map_root.find_children(pattern, "Node3D", true, false)


func _build_clock(map_root: Node3D) -> void:
	var found := _find(map_root, "ClockFace*")
	var hosts: Array[Node3D] = []
	for node in found:
		if node is Node3D and not node is MeshInstance3D:
			hosts.append(node)
	if hosts.size() < 4:
		return
	var centre := Vector3.ZERO
	for host in hosts:
		centre += host.global_position
	centre /= float(hosts.size())
	for host in hosts:
		var out := host.global_position - centre
		out.y = 0.0
		var normal := Vector3(signf(out.x), 0.0, 0.0) if absf(out.x) > absf(out.z) else Vector3(0.0, 0.0, signf(out.z))
		var pivot := Node3D.new()
		pivot.name = "ClockHands_%d" % faces.size()
		var basis := Basis(Vector3.UP.cross(normal), Vector3.UP, normal)
		pivot.transform = Transform3D(basis, host.global_position + normal * 0.1)
		add_child(pivot)
		var short := _hand(pivot, 0.62, 0.11, 0.045)
		var long := _hand(pivot, 0.92, 0.075, 0.07)
		var ticks := MeshInstance3D.new()
		ticks.name = "DialTicks"
		ticks.mesh = _tick_mesh()
		ticks.position.z = 0.02
		ticks.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		pivot.add_child(ticks)
		var hub := MeshInstance3D.new()
		var hub_mesh := SphereMesh.new()
		hub_mesh.radius = 0.09
		hub_mesh.height = 0.14
		hub_mesh.radial_segments = 6
		hub_mesh.rings = 3
		hub.mesh = hub_mesh
		hub.position.z = 0.09
		hub.material_override = _flat(MODEL.BRASS)
		pivot.add_child(hub)
		faces.append({"pivot": pivot, "short": short, "long": long, "normal": normal})
		# The crest sits under the dial, turned to face out of the same side.
		var crest := MODEL.crest(1.5)
		crest.name = "TowerCrest_%d" % crests.size()
		crest.position = host.global_position + Vector3(0.0, -2.15, 0.0) + normal * 0.08
		crest.rotation.y = atan2(normal.x, normal.z)
		crest.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(crest)
		crests.append(crest)
	# The painted hands of the builder are replaced by the real ones.
	for node in _find(map_root, "ClockHand*"):
		node.get_parent().remove_child(node)
		node.free()
		removed_hands += 1
	set_wall_time(12, 0)


static var _ticks: ArrayMesh


## Twelve hour marks around the dial, the quarter hours longer. One shared mesh for the four faces.
static func _tick_mesh() -> ArrayMesh:
	if _ticks != null:
		return _ticks
	var parts := MODEL._blank()
	for hour in range(12):
		var angle := float(hour) / 12.0 * TAU
		var quarter := hour % 3 == 0
		var length := 0.26 if quarter else 0.15
		var radius := 0.98 - length * 0.5
		var at := Vector3(sin(angle) * radius, cos(angle) * radius, 0.0)
		MODEL._add(parts, MODEL._box(Vector3(0.1 if quarter else 0.06, length, 0.03), at, Vector3(0.0, 0.0, -angle)), HAND_COLOR if not quarter else MODEL.BRASS.darkened(0.25))
	_ticks = MODEL._commit(parts, MODEL.material())
	return _ticks


func _hand(pivot: Node3D, length: float, width: float, depth: float) -> Node3D:
	var arm := Node3D.new()
	arm.name = "Hand"
	pivot.add_child(arm)
	var mesh := MeshInstance3D.new()
	var box := BoxMesh.new()
	box.size = Vector3(width, length, depth)
	mesh.mesh = box
	mesh.position = Vector3(0.0, length * 0.5 - 0.05, 0.03 + depth)
	mesh.material_override = _flat(HAND_COLOR)
	mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	arm.add_child(mesh)
	return arm


func _flat(color: Color) -> StandardMaterial3D:
	var material := StandardMaterial3D.new()
	material.albedo_color = color
	material.roughness = 0.9
	return material


func _build_bell(map_root: Node3D) -> void:
	var blobs := _find(map_root, "BellBell*")
	if blobs.is_empty():
		return
	var blob: Node3D = blobs[0]
	bell_home = blob.global_position
	blob.visible = false
	bell_pivot = Node3D.new()
	bell_pivot.name = "TownBell"
	bell_pivot.position = bell_home + Vector3(0.0, BELL_HANG, 0.0)
	add_child(bell_pivot)
	var parts := MODEL._blank()
	# Yoke, crown, waist, flared lip, and the clapper hanging inside.
	MODEL._add(parts, MODEL._box(Vector3(0.14, 0.5, 0.14), Vector3(0.0, -0.25, 0.0)), Color("#3A3430"))
	MODEL._add(parts, MODEL._tube(Vector3(0.0, -0.45, 0.0), Vector3(0.0, -0.8, 0.0), 0.3, 0.36, 8), BELL_COLOR)
	MODEL._add(parts, MODEL._tube(Vector3(0.0, -0.8, 0.0), Vector3(0.0, -1.35, 0.0), 0.36, 0.5, 8), BELL_COLOR.darkened(0.08))
	MODEL._add(parts, MODEL._tube(Vector3(0.0, -1.35, 0.0), Vector3(0.0, -1.62, 0.0), 0.5, 0.64, 8), BELL_COLOR.lightened(0.1))
	MODEL._add(parts, MODEL._sphere(0.11, 0.11, 0.11, Vector3(0.0, -1.58, 0.0), 3, 6), Color("#2B2622"))
	var bell := MeshInstance3D.new()
	bell.name = "BellBody"
	bell.mesh = MODEL._commit(parts, MODEL.material())
	bell.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	bell_pivot.add_child(bell)


## Poses the clock from the seconds left in the round (a negative number: no round, show the wall clock).
## Called every frame; the hands only move when the second changes.
func set_countdown(seconds_left: float) -> void:
	_seconds_left = seconds_left
	if seconds_left < 0.0:
		if Time.get_ticks_msec() < _next_wall_read_ms:
			return
		_next_wall_read_ms = Time.get_ticks_msec() + 1000
		var now := Time.get_time_dict_from_system()
		set_wall_time(int(now.hour), int(now.minute))
		return
	_next_wall_read_ms = 0
	_pose_hands(countdown_angles(ceilf(seconds_left)))


func set_wall_time(hour: int, minute: int) -> void:
	_pose_hands(wall_angles(hour, minute))


func _pose_hands(angles: Array) -> void:
	if angles == _posed:
		return
	_posed = angles
	for face in faces:
		# Clockwise seen from outside is a negative turn about the axis that points at the viewer.
		(face.short as Node3D).rotation.z = -float(angles[0])
		(face.long as Node3D).rotation.z = -float(angles[1])


## Rings the bell `count` times, one strike every STRIKE_GAP seconds.
func toll(count: int = 1) -> void:
	if _strikes_left == 0:
		_next_strike = 0.0
	_strikes_left = maxi(_strikes_left, count)


func _strike() -> void:
	bell_swing = SWING
	bell_age = 0.0
	strikes_rung += 1
	if is_inside_tree() and _toll_player.is_inside_tree():
		_toll_player.global_position = bell_home
		_toll_player.play()


func _process(delta: float) -> void:
	step(delta)


func step(delta: float) -> void:
	_clock_time += delta
	if _strikes_left > 0:
		_next_strike -= delta
		if _next_strike <= 0.0:
			_strikes_left -= 1
			_next_strike = STRIKE_GAP
			_strike()
	bell_age += delta
	if is_instance_valid(bell_pivot):
		var amplitude := bell_swing * exp(-bell_age / SWING_DECAY)
		bell_pivot.rotation.z = amplitude * sin(bell_age * 3.1)


## The graphics tier's share of the crowd.
func set_detail(fraction: float) -> void:
	if is_instance_valid(crowd):
		crowd.set_detail(fraction)


# --- match reactions (called by main.gd) -------------------------------------------------------------------------

func kill(team: String) -> void:
	if is_instance_valid(crowd):
		crowd.react(team, 0.55)


func streak(team: String) -> void:
	if is_instance_valid(crowd):
		crowd.react(team, 0.95, true)
		crowd.wave(team)


func phase_change() -> void:
	toll(1)


func round_start() -> void:
	toll(1)
	if is_instance_valid(crowd):
		crowd.react("", 0.5)


## `winner`: "blue", "red", or "" for a draw / no teams (both stands cheer).
func round_end(winner: String) -> void:
	toll(3)
	if is_instance_valid(crowd):
		crowd.react(winner, 1.0, true)
		crowd.wave(winner)
