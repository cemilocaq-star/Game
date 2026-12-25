extends Node3D
## Offline practice: when no online server is found the game used to open an empty arena. This node fills it with
## bots (a 4 v 4 team fight with the player on blue), all on the client, so the server and its rules are untouched.
##
##  - Movement follows the waypoint graph in maps/citadel/bot_nav.json (bot_nav.gd), straight between joined points.
##  - Seeing needs line of sight on the world layer, a field of view and a range; a reaction delay comes before
##    the first shot, then short bursts with a pause, aim error that grows with distance and movement.
##  - Shots use the same body (capsule, head zone x1.5) and the weapon catalog numbers of the real server.
##  - Bots are shown through the same path as online players (main.gd `_on_remote_player_state`), so avatars,
##    animation, name tags, scoreboard, kill cam, aim assist and sounds all work unchanged.
##  - The player's own health, kills and deaths are kept here and fed to the HUD through `_apply_practice_state`.
## Nothing here touches collision, the round lifecycle, rigs or the network code.

const NAV := preload("res://scripts/bots/bot_nav.gd")
const BALLISTICS := preload("res://scripts/bots/bot_ballistics.gd")
const WEAPON_CATALOG := preload("res://scripts/weapon_catalog.gd")
const WEAPON_FEEL := preload("res://scripts/weapon_feel.gd")
const ARENA_LAYOUT := preload("res://scripts/arena_layout.gd")
const COMBAT_FX := preload("res://scripts/combat_fx.gd")

const PLAYER_ID := 0
## Bot ids look like peer ids (positive, above any offline value): the kill cam and the banner treat peers > 0 as players.
const FIRST_BOT_ID := 101
const PLAYER_TEAM := "blue"
const ENEMY_TEAM := "red"
const ENEMY_COUNT := 4
const ALLY_COUNT := 3
const RESPAWN_SECONDS := 4.0
const SPAWN_PROTECT := 1.6
const PUBLISH_INTERVAL := 1.0 / 15.0
const PLAYER_START_HEALTH := 100.0
const DEFAULT_LEVEL := "normal"

## Difficulty. `error_deg` is the radius of the aim error cone at 0 m (it grows with range and movement).
const LEVELS := {
	"easy": {"reaction": 0.85, "error_deg": 6.5, "turn_dps": 190.0, "damage_scale": 0.55, "view_range": 45.0, "fov_deg": 120.0,
		"burst_min": 1, "burst_max": 3, "pause_min": 0.8, "pause_max": 1.6, "fire_scale": 2.0, "speed": 3.6, "head_chance": 0.05},
	"normal": {"reaction": 0.55, "error_deg": 4.0, "turn_dps": 280.0, "damage_scale": 0.7, "view_range": 55.0, "fov_deg": 140.0,
		"burst_min": 2, "burst_max": 4, "pause_min": 0.6, "pause_max": 1.2, "fire_scale": 1.5, "speed": 4.4, "head_chance": 0.12},
	"hard": {"reaction": 0.32, "error_deg": 2.4, "turn_dps": 420.0, "damage_scale": 0.9, "view_range": 70.0, "fov_deg": 160.0,
		"burst_min": 3, "burst_max": 6, "pause_min": 0.4, "pause_max": 0.8, "fire_scale": 1.2, "speed": 5.2, "head_chance": 0.25},
}
## How far from its target a bot of each weapon class likes to fight.
const IDEAL_RANGE := {"pistol": 14.0, "revolver": 16.0, "smg": 10.0, "rifle": 18.0, "shotgun": 6.0, "break_action": 5.0, "bolt": 30.0}
const BOT_WEAPONS: Array[String] = ["assault_rifle", "smg", "carbine", "pistol", "marksman", "pump_shotgun", "revolver"]
const BOT_NAMES: Array[String] = ["SIR HONKS", "CAPTAIN WAFFLE", "BONKERS", "GIZMO", "PICKLES", "TOFU", "SPARKY", "NOODLE", "MR BEANS", "YETI"]
const BOT_OUTFITS: Array[String] = ["outfit_default", "outfit_runner", "outfit_neon", "outfit_ghost_ops", "outfit_iron_vanguard", "outfit_web_sentinel"]
const BOT_ACCESSORIES: Array[String] = ["accessory_cap", "accessory_headphones"]
const BOT_COLORS: Array[Color] = [Color("#27D7E7"), Color("#9B70FF"), Color("#FF9B42"), Color("#A7E34B")]
const WORLD_MASK := 1


class Fighter extends RefCounted:
	var id := 0
	var is_player := false
	var display_name := ""
	var team := ""
	var color := Color.WHITE
	var outfit := "outfit_default"
	var accessory := "accessory_cap"
	var weapon := "assault_rifle"
	var pos := Vector3.ZERO
	var yaw := 0.0
	var pitch := 0.0
	var health := 100.0
	var dead := false
	var respawn_left := 0.0
	var protect_left := 0.0
	var kills := 0
	var deaths := 0
	var score := 0
	var streak := 0
	var shots_fired := 0
	var shots_hit := 0
	var headshots := 0
	var damage_dealt := 0.0
	var damage_taken := 0.0
	var killer_id := 0
	var killer_weapon := ""
	# --- bot brain ---
	var path := PackedInt32Array()
	var path_i := 0
	var goal := -1
	var repath_t := 0.0
	var wait_t := 0.0
	var has_target := false
	var target_id := 0
	var alert := 0.0
	var last_seen := Vector3.ZERO
	var last_seen_t := -100.0
	var investigate := false
	var perceive_t := 0.0
	var fire_cd := 0.0
	var pause_left := 0.0
	var burst_left := 0
	var head_aim := false
	var strafe_dir := 1.0
	var strafe_t := 0.0
	var blocked_t := 0.0
	var stuck_count := 0
	var aware_until := 0.0 ## sees all around until then (it was just shot)
	var moving := false
	var progress_mark := Vector3.ZERO
	var progress_t := 0.0


var nav: RefCounted
var level := DEFAULT_LEVEL
var rng := RandomNumberGenerator.new()
var fighters: Array[Fighter] = []
var bots: Array[Fighter] = []
var player_fighter: Fighter
var active := false
var time := 0.0

var _host: Node
var _player: Node3D
var _publish_t := 0.0
var _player_rid: Array[RID] = []


## `host` is main.gd (or a test double with the same few methods), `player` the local player body.
func setup(host_node: Node, player_node: Node3D, level_name: String = DEFAULT_LEVEL, nav_graph: RefCounted = null, seed_value: int = 0) -> void:
	_host = host_node
	_player = player_node
	level = level_name if LEVELS.has(level_name) else DEFAULT_LEVEL
	nav = nav_graph if nav_graph != null else NAV.load_default()
	if seed_value != 0:
		rng.seed = seed_value
	else:
		rng.randomize()
	if is_instance_valid(_player) and _player is CollisionObject3D:
		_player_rid = [(_player as CollisionObject3D).get_rid()]


## Creates the fighters and starts the fight. Returns false when there is no walking graph (no bots then).
func start() -> bool:
	if nav == null or not nav.is_ready() or not is_instance_valid(_player):
		return false
	fighters.clear()
	bots.clear()
	player_fighter = Fighter.new()
	player_fighter.id = PLAYER_ID
	player_fighter.is_player = true
	player_fighter.team = PLAYER_TEAM
	player_fighter.display_name = str(_host.get("local_player_name")) if is_instance_valid(_host) and _host.get("local_player_name") != null else "YOU"
	player_fighter.health = PLAYER_START_HEALTH
	player_fighter.protect_left = SPAWN_PROTECT
	fighters.append(player_fighter)
	var names := BOT_NAMES.duplicate()
	names.shuffle()
	var next_id := FIRST_BOT_ID
	for team_info: Array in [[PLAYER_TEAM, ALLY_COUNT], [ENEMY_TEAM, ENEMY_COUNT]]:
		for index in range(int(team_info[1])):
			var bot := Fighter.new()
			bot.id = next_id
			next_id += 1
			bot.team = str(team_info[0])
			bot.display_name = str(names.pop_back())
			bot.color = BOT_COLORS[rng.randi() % BOT_COLORS.size()]
			bot.outfit = BOT_OUTFITS[rng.randi() % BOT_OUTFITS.size()]
			bot.accessory = BOT_ACCESSORIES[rng.randi() % BOT_ACCESSORIES.size()]
			fighters.append(bot)
			bots.append(bot)
			_spawn(bot, index)
	_place_player(0)
	active = true
	_publish_t = 0.0
	_publish()
	return true


func stop() -> void:
	active = false


func fighter(id: int) -> Fighter:
	for f in fighters:
		if f.id == id:
			return f
	return null


func _physics_process(delta: float) -> void:
	if not active:
		return
	time += delta
	if is_instance_valid(_player):
		player_fighter.pos = _player.global_position
	if _paused():
		return
	for bot in bots:
		_tick_bot(bot, delta)
	_tick_player(delta)
	_publish_t -= delta
	if _publish_t <= 0.0:
		_publish_t = PUBLISH_INTERVAL
		_publish()


func _paused() -> bool:
	if not is_instance_valid(_host):
		return false
	if bool(_host.get("_round_finished")) or bool(_host.get("_is_loading")):
		return true
	return _host.has_method("_is_pause_open") and bool(_host.call("_is_pause_open"))


# ------------------------------------------------------------------------------------------------ spawning

func _spawn(bot: Fighter, slot: int) -> void:
	var candidates: Array[Vector3] = ARENA_LAYOUT.spawn_candidates(0, bot.team)
	var best := candidates[0]
	var best_score := -INF
	for index in range(candidates.size()):
		var c := candidates[index]
		var nearest := 1000.0
		for other in fighters:
			if other == bot or other.dead or other.team == bot.team:
				continue
			nearest = minf(nearest, other.pos.distance_to(c))
		# The first spawn uses distinct slots; later ones prefer the point farthest from enemies.
		var score := nearest + rng.randf() * 6.0
		if time < 0.5:
			score = -absf(float(index) - float(slot) * 1.5 - (4.0 if bot.team == PLAYER_TEAM else 0.0))
		if score > best_score:
			best_score = score
			best = c
	bot.pos = _ground(best + Vector3(rng.randf_range(-0.6, 0.6), 0.0, rng.randf_range(-0.6, 0.6)))
	var toward := (Vector3.ZERO - bot.pos)
	bot.yaw = atan2(-toward.x, -toward.z)
	bot.pitch = 0.0
	bot.health = 100.0
	bot.dead = false
	bot.protect_left = SPAWN_PROTECT
	bot.weapon = BOT_WEAPONS[rng.randi() % BOT_WEAPONS.size()]
	bot.path = PackedInt32Array()
	bot.path_i = 0
	bot.has_target = false
	bot.investigate = false
	bot.alert = 0.0
	bot.burst_left = 0
	bot.pause_left = rng.randf_range(0.3, 1.0)
	bot.progress_mark = bot.pos
	bot.progress_t = 0.0
	bot.wait_t = rng.randf_range(0.2, 1.2)


func _place_player(slot: int) -> void:
	var spawn := ARENA_LAYOUT.spawn_position(0, PLAYER_TEAM, slot)
	spawn = _ground(spawn)
	player_fighter.pos = spawn
	if is_instance_valid(_player):
		_player.global_position = spawn + Vector3.UP * 0.05
		if "velocity" in _player:
			_player.set("velocity", Vector3.ZERO)
		_player.rotation.y = -PI * 0.5 # looking along +X, toward the middle of the map


func _ground(p: Vector3) -> Vector3:
	var space := get_world_3d().direct_space_state if is_inside_tree() else null
	if space == null:
		return p
	var query := PhysicsRayQueryParameters3D.create(Vector3(p.x, p.y + 2.0, p.z), Vector3(p.x, p.y - 4.0, p.z), WORLD_MASK)
	query.exclude = _player_rid
	var hit := space.intersect_ray(query)
	if hit.is_empty():
		return p
	return Vector3(p.x, (hit.position as Vector3).y, p.z)


# ------------------------------------------------------------------------------------------------ the bot brain

func _lv(key: String) -> float:
	return float(LEVELS[level][key])


func _enemies_of(f: Fighter) -> Array[Fighter]:
	var result: Array[Fighter] = []
	for other in fighters:
		if other.team != f.team and not other.dead:
			result.append(other)
	return result


func _tick_bot(b: Fighter, dt: float) -> void:
	if b.dead:
		b.respawn_left -= dt
		if b.respawn_left <= 0.0:
			_spawn(b, 0)
		return
	b.protect_left = maxf(0.0, b.protect_left - dt)
	b.fire_cd -= dt
	b.pause_left -= dt
	b.perceive_t -= dt
	b.moving = false
	if b.perceive_t <= 0.0:
		b.perceive_t = rng.randf_range(0.16, 0.26)
		_perceive(b)
	var target := fighter(b.target_id) if b.has_target else null
	if target != null and target.dead:
		b.has_target = false
		target = null
	if target != null and time - b.last_seen_t <= 0.5:
		_engage(b, target, dt)
	else:
		if b.has_target and time - b.last_seen_t > 0.5:
			b.has_target = false
			b.investigate = true
			b.goal = -1
			b.path = PackedInt32Array()
		_roam(b, dt)
	_watch_progress(b, dt)


func _perceive(b: Fighter) -> void:
	var space := get_world_3d().direct_space_state
	var facing := Vector3(-sin(b.yaw), 0.0, -cos(b.yaw))
	var half_fov := deg_to_rad(_lv("fov_deg") * 0.5)
	var best: Fighter = null
	var best_distance := INF
	for e in _enemies_of(b):
		var to := e.pos - b.pos
		var distance := to.length()
		if distance > _lv("view_range") or distance >= best_distance:
			continue
		var flat := Vector3(to.x, 0.0, to.z)
		if distance > 6.0 and time > b.aware_until and flat.length() > 0.01 and facing.angle_to(flat.normalized()) > half_fov:
			continue
		var from := b.pos + Vector3.UP * 1.5
		var query := PhysicsRayQueryParameters3D.create(from, e.pos + Vector3.UP * 1.2, WORLD_MASK)
		query.exclude = _player_rid
		if not space.intersect_ray(query).is_empty():
			continue
		best = e
		best_distance = distance
	if best != null:
		if not b.has_target or b.target_id != best.id:
			b.alert = 0.0
			b.target_id = best.id
		b.has_target = true
		b.last_seen = best.pos
		b.last_seen_t = time
		b.investigate = false


func _engage(b: Fighter, t: Fighter, dt: float) -> void:
	var data := WEAPON_CATALOG.data(b.weapon)
	var eye := b.pos + Vector3.UP * 1.45
	var aim_point := t.pos + Vector3.UP * (1.62 if b.head_aim else 1.15)
	var to := aim_point - eye
	var want_yaw := atan2(-to.x, -to.z)
	var want_pitch := asin(clampf(to.normalized().y, -1.0, 1.0))
	var turn := deg_to_rad(_lv("turn_dps")) * dt
	b.yaw = _turn_toward(b.yaw, want_yaw, turn)
	b.pitch = move_toward(b.pitch, want_pitch, turn)
	b.alert += dt
	var flat_distance := Vector2(t.pos.x - b.pos.x, t.pos.z - b.pos.z).length()
	var ideal: float = float(IDEAL_RANGE.get(str(data["class"]), 16.0))
	var speed := _lv("speed")
	if flat_distance > ideal + 5.0:
		b.repath_t -= dt
		if b.repath_t <= 0.0 or b.path.is_empty():
			b.repath_t = 1.0
			_route_to(b, t.pos)
		_follow_path(b, dt, speed, false)
	elif flat_distance < ideal - 5.0 and str(data["class"]) != "shotgun":
		var away := Vector3(b.pos.x - t.pos.x, 0.0, b.pos.z - t.pos.z).normalized()
		_step(b, away, speed * 0.6, dt)
	else:
		b.strafe_t -= dt
		if b.strafe_t <= 0.0:
			b.strafe_t = rng.randf_range(0.7, 1.6)
			b.strafe_dir = -b.strafe_dir if rng.randf() < 0.7 else b.strafe_dir
		var right := Vector3(cos(b.yaw), 0.0, -sin(b.yaw))
		if not _step(b, right * b.strafe_dir, speed * 0.5, dt):
			b.strafe_dir = -b.strafe_dir
	var aim_error := absf(wrapf(want_yaw - b.yaw, -PI, PI))
	if b.alert >= _lv("reaction") and aim_error < deg_to_rad(5.0) and b.fire_cd <= 0.0 and b.pause_left <= 0.0:
		_bot_fire(b, aim_point, flat_distance)


func _bot_fire(b: Fighter, aim_point: Vector3, flat_distance: float) -> void:
	var data := WEAPON_CATALOG.data(b.weapon)
	b.fire_cd = float(data.get("cooldown", 0.2)) * _lv("fire_scale")
	if b.burst_left <= 0:
		b.burst_left = rng.randi_range(int(_lv("burst_min")), int(_lv("burst_max")))
		b.head_aim = rng.randf() < _lv("head_chance")
	b.burst_left -= 1
	if b.burst_left <= 0:
		b.pause_left = rng.randf_range(_lv("pause_min"), _lv("pause_max"))
	var origin := b.pos + Vector3.UP * 1.45
	var direction := (aim_point - origin).normalized()
	var error := _lv("error_deg") * (1.0 + flat_distance / 45.0) * (1.4 if b.moving else 1.0)
	direction = WEAPON_FEEL.apply_spread(direction, error, rng)
	b.shots_fired += 1
	_resolve_shot(b, origin, direction, b.weapon, _lv("damage_scale"))


func _roam(b: Fighter, dt: float) -> void:
	if b.wait_t > 0.0:
		b.wait_t -= dt
		b.yaw += sin(time * 1.3 + float(b.id)) * 0.6 * dt # a slow look around
		return
	if b.path.is_empty() or b.path_i >= b.path.size():
		if b.investigate:
			b.investigate = false
			_route_to(b, b.last_seen)
		else:
			b.wait_t = rng.randf_range(0.2, 1.4)
			_route_to(b, _pick_goal(b))
		if b.path.is_empty():
			b.wait_t = 0.5
			return
	_follow_path(b, dt, _lv("speed"), true)
	b.pitch = move_toward(b.pitch, 0.0, dt)


func _pick_goal(b: Fighter) -> Vector3:
	var roll := rng.randf()
	if b.team == ENEMY_TEAM and roll < 0.35 and is_instance_valid(_player):
		return player_fighter.pos + Vector3(rng.randf_range(-8, 8), 0.0, rng.randf_range(-8, 8))
	if roll < 0.55:
		return ARENA_LAYOUT.objective_site(0, "A" if rng.randf() < 0.5 else "B")
	if roll < 0.7:
		return Vector3(rng.randf_range(-12, 12), 0.1, rng.randf_range(-8, 8))
	var index: int = rng.randi() % int(nav.size())
	return nav.points[index]


func _route_to(b: Fighter, point: Vector3) -> void:
	var from: int = nav.nearest(b.pos)
	var to: int = nav.nearest(point)
	b.path = nav.path(from, to)
	b.path_i = 0
	b.goal = to


## Moves along the path; returns true while there is still path left.
func _follow_path(b: Fighter, dt: float, speed: float, face_motion: bool) -> bool:
	if b.path.is_empty() or b.path_i >= b.path.size():
		return false
	var wp: Vector3 = nav.points[b.path[b.path_i]]
	var flat := Vector3(wp.x - b.pos.x, 0.0, wp.z - b.pos.z)
	if flat.length() < 0.45:
		b.path_i += 1
		return b.path_i < b.path.size()
	var direction := flat.normalized()
	if face_motion:
		b.yaw = _turn_toward(b.yaw, atan2(-direction.x, -direction.z), deg_to_rad(540.0) * dt)
	if _step(b, direction, speed, dt):
		b.blocked_t = 0.0
	else:
		b.blocked_t += dt
		if b.blocked_t > 0.5:
			b.blocked_t = 0.0
			b.stuck_count += 1
			_unstick(b)
	return true


## One walking step: refused by a wall ahead or by a missing floor. Keeps the feet on the ground (stairs, ramps).
func _step(b: Fighter, direction: Vector3, speed: float, dt: float) -> bool:
	var step := direction * speed * dt
	var length := step.length()
	if length < 0.00001:
		return true
	var space := get_world_3d().direct_space_state
	var from := b.pos + Vector3.UP * 0.6
	var ahead := PhysicsRayQueryParameters3D.create(from, from + direction.normalized() * (length + 0.4), WORLD_MASK)
	ahead.exclude = _player_rid
	if not space.intersect_ray(ahead).is_empty():
		return false
	var next := b.pos + step
	var down := PhysicsRayQueryParameters3D.create(Vector3(next.x, b.pos.y + 0.8, next.z), Vector3(next.x, b.pos.y - 1.2, next.z), WORLD_MASK)
	down.exclude = _player_rid
	var hit := space.intersect_ray(down)
	if hit.is_empty():
		return false
	b.pos = Vector3(next.x, move_toward(b.pos.y, (hit.position as Vector3).y, 6.0 * dt + 0.02), next.z)
	b.moving = true
	return true


func _unstick(b: Fighter) -> void:
	b.path = PackedInt32Array()
	b.path_i = 0
	b.wait_t = 0.0
	if b.stuck_count >= 3:
		# Last resort: stand on the nearest waypoint of the graph.
		var near: int = nav.nearest(b.pos)
		if near >= 0:
			b.pos = nav.points[near]
		b.stuck_count = 0


func _watch_progress(b: Fighter, dt: float) -> void:
	b.progress_t += dt
	if b.progress_t < 2.5:
		return
	b.progress_t = 0.0
	var moved := Vector2(b.pos.x - b.progress_mark.x, b.pos.z - b.progress_mark.z).length()
	b.progress_mark = b.pos
	if moved < 0.4 and b.wait_t <= 0.0 and not b.path.is_empty() and not b.has_target:
		b.stuck_count += 1
		_unstick(b)


static func _turn_toward(current: float, wanted: float, max_step: float) -> float:
	var difference := wrapf(wanted - current, -PI, PI)
	return current + clampf(difference, -max_step, max_step)


# ------------------------------------------------------------------------------------------------ shooting

## A shot from `origin`: world ray, then every enemy body on the way. Applies damage, returns
## {"hits": int, "head": bool, "kill": bool, "ends": PackedVector3Array}.
func _resolve_shot(shooter: Fighter, origin: Vector3, direction: Vector3, weapon_id: String, damage_scale: float) -> Dictionary:
	var data := WEAPON_CATALOG.data(weapon_id)
	var weapon_range := float(data.get("range", 55.0))
	var pellets := clampi(int(data.get("pellets", 1)), 1, 16)
	var spread := float(data.get("pellet_spread_deg", 0.0))
	var ends := PackedVector3Array()
	var per_target: Dictionary = {}
	for pellet in range(pellets):
		var d: Vector3 = direction if pellet == 0 else WEAPON_FEEL.apply_spread(direction, spread, rng)
		var traced := _trace(shooter, origin, d, weapon_range)
		ends.append(traced.end)
		var victim: Fighter = traced.victim
		if victim != null:
			var entry: Dictionary = per_target.get(victim.id, {"damage": 0.0, "head": false, "victim": victim})
			entry["damage"] = float(entry.damage) + BALLISTICS.damage(float(data.get("damage", 20.0)) * damage_scale, traced.end, victim.pos)
			entry["head"] = bool(entry.head) or BALLISTICS.is_head(traced.end, victim.pos)
			per_target[victim.id] = entry
	var result := {"hits": 0, "head": false, "kill": false, "ends": ends}
	for key in per_target:
		var entry: Dictionary = per_target[key]
		var killed := _damage(entry.victim, float(entry.damage), shooter, bool(entry.head), weapon_id)
		result.hits = int(result.hits) + 1
		result.head = bool(result.head) or bool(entry.head)
		result.kill = bool(result.kill) or killed
	_shot_effects(shooter, origin, ends, weapon_id, int(result.hits) > 0)
	return result


func _trace(shooter: Fighter, origin: Vector3, direction: Vector3, weapon_range: float) -> Dictionary:
	var space := get_world_3d().direct_space_state
	var end := origin + direction * weapon_range
	var query := PhysicsRayQueryParameters3D.create(origin, end, WORLD_MASK)
	query.exclude = _player_rid
	var world := space.intersect_ray(query)
	var limit := weapon_range if world.is_empty() else origin.distance_to(world.position)
	var victim: Fighter = null
	var best := limit
	for e in _enemies_of(shooter):
		var t := BALLISTICS.ray_capsule(origin, direction, best, e.pos)
		if t >= 0.0 and t < best:
			best = t
			victim = e
	return {"end": origin + direction * best, "victim": victim}


func _damage(victim: Fighter, amount: float, shooter: Fighter, head: bool, weapon_id: String) -> bool:
	if victim.dead or victim.protect_left > 0.0:
		return false
	victim.health = maxf(0.0, victim.health - amount)
	victim.damage_taken += amount
	shooter.damage_dealt += amount
	victim.aware_until = time + 3.0
	if not victim.is_player and not victim.has_target:
		victim.last_seen = shooter.pos
		victim.last_seen_t = time - 0.4
		victim.investigate = true
	if shooter.is_player:
		shooter.score += 10
	if victim.health > 0.0:
		return false
	victim.dead = true
	victim.deaths += 1
	victim.streak = 0
	victim.respawn_left = RESPAWN_SECONDS
	victim.killer_id = shooter.id
	victim.killer_weapon = WEAPON_CATALOG.display_name(weapon_id)
	shooter.kills += 1
	shooter.streak += 1
	shooter.score += 50
	if head:
		shooter.headshots += 0 if not shooter.is_player else 0
	if is_instance_valid(_host) and _host.has_method("_on_kill_feed_received"):
		_host.call("_on_kill_feed_received", shooter.display_name, victim.display_name, WEAPON_CATALOG.display_name(weapon_id))
	if is_instance_valid(_host) and _host.has_method("_on_killstreak_received") and shooter.streak >= 3 and shooter.streak % 2 == 1:
		_host.call("_on_killstreak_received", shooter.display_name, shooter.streak, 25)
	return true


func _shot_effects(shooter: Fighter, origin: Vector3, ends: PackedVector3Array, weapon_id: String, hit_something: bool) -> void:
	if not is_instance_valid(_host):
		return
	if shooter.is_player:
		# The player's own tracer and sound are made by player.gd; add the pellets and the impacts.
		var color: Color = WEAPON_CATALOG.data(weapon_id).get("color", Color("#FFE7A3"))
		for index in range(ends.size()):
			if index > 0 and _host.has_method("_spawn_tracer"):
				_host.call("_spawn_tracer", origin, ends[index], color)
			if _host is Node3D and origin.distance_to(ends[index]) < 64.0 and (index == 0 or index % 2 == 0):
				COMBAT_FX.hit_impact(_host as Node3D, ends[index], weapon_id, color, 1.0 if ends.size() == 1 else 0.55)
		return
	if _host.has_method("_on_blaster_fx_received"):
		_host.call("_on_blaster_fx_received", shooter.id, origin, ends[0], weapon_id)
	if ends.size() > 1 and _host.has_method("_on_pellet_fx_received"):
		_host.call("_on_pellet_fx_received", shooter.id, origin, ends, weapon_id)


## The player's offline shot (player.gd emits it instead of asking a server).
func on_player_shot(origin: Vector3, direction: Vector3, weapon_id: String) -> void:
	if not active or player_fighter.dead:
		return
	player_fighter.shots_fired += 1
	var result := _resolve_shot(player_fighter, origin, direction, weapon_id, 1.0)
	if int(result.hits) > 0:
		player_fighter.shots_hit += 1
		if bool(result.head):
			player_fighter.headshots += 1
		_publish_player()


## Damage to the player is also how a grenade or fall would arrive; bots only use `_damage`.
func _tick_player(dt: float) -> void:
	player_fighter.protect_left = maxf(0.0, player_fighter.protect_left - dt)
	if player_fighter.dead:
		player_fighter.respawn_left -= dt
		if player_fighter.respawn_left <= 0.0:
			player_fighter.dead = false
			player_fighter.health = PLAYER_START_HEALTH
			player_fighter.protect_left = SPAWN_PROTECT
			player_fighter.respawn_left = 0.0
			var best_slot := 0
			var best_score := -INF
			for slot in range(8):
				var spot := ARENA_LAYOUT.spawn_position(0, PLAYER_TEAM, slot)
				var nearest := 1000.0
				for e in _enemies_of(player_fighter):
					nearest = minf(nearest, e.pos.distance_to(spot))
				nearest += rng.randf() * 5.0
				if nearest > best_score:
					best_score = nearest
					best_slot = slot
			_place_player(best_slot)
			_publish_player()
		return
	if is_instance_valid(_player) and _player.global_position.y < -25.0:
		# Fell out of the world: that is a death too.
		_damage(player_fighter, 1000.0, player_fighter, false, WEAPON_CATALOG.DEFAULT_ID)


# ------------------------------------------------------------------------------------------------ publishing

func _publish() -> void:
	if not is_instance_valid(_host):
		return
	if _host.has_method("_on_remote_player_state"):
		for b in bots:
			_host.call("_on_remote_player_state", b.id, bot_state(b))
	_publish_player()


func _publish_player() -> void:
	if is_instance_valid(_host) and _host.has_method("_apply_practice_state"):
		_host.call("_apply_practice_state", player_state())


func bot_state(b: Fighter) -> Dictionary:
	return {
		"display_name": b.display_name, "color": "#" + b.color.to_html(false), "outfit_id": b.outfit, "accessory_id": b.accessory,
		"equipped_weapon_id": b.weapon, "grounded": true, "skin_id": "", "pitch": b.pitch, "reload_left": 0.0,
		"position": b.pos, "yaw": b.yaw, "sliding": false, "health": b.health, "dead": b.dead, "team_id": b.team,
		"emote_id": "", "is_swimming": false, "kills": b.kills, "deaths": b.deaths, "score": b.score, "ping": 0,
		"shots_fired": b.shots_fired, "shots_hit": b.shots_hit, "damage_dealt": b.damage_dealt, "damage_received": b.damage_taken,
	}


func player_state() -> Dictionary:
	var p := player_fighter
	return {
		"display_name": p.display_name, "team_id": p.team, "health": p.health, "dead": p.dead, "respawn_left": maxf(0.0, p.respawn_left),
		"kills": p.kills, "deaths": p.deaths, "score": p.score, "kill_streak": p.streak, "shots_fired": p.shots_fired,
		"shots_hit": p.shots_hit, "headshots": p.headshots, "damage_dealt": p.damage_dealt, "damage_received": p.damage_taken,
		"spawn_protect_left": p.protect_left, "killer_peer": p.killer_id, "killer_weapon": p.killer_weapon,
		"match_xp": p.kills * 100 + p.headshots * 25,
	}
