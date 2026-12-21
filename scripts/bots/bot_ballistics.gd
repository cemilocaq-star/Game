extends RefCounted
## Ray against a standing player capsule, for practice bots and the player's offline shots (pure maths, no scene).
## Same body as the server's hit test: radius 0.38 m, height 1.8 m (NET_SYNC), head zone = top fifth.

const NET_SYNC := preload("res://scripts/net_sync.gd")


## Distance along the ray to the first hit on the capsule standing at `base` (feet), or -1.0 for a miss.
static func ray_capsule(origin: Vector3, direction: Vector3, max_length: float, base: Vector3, radius: float = NET_SYNC.PLAYER_RADIUS, height: float = NET_SYNC.PLAYER_HEIGHT) -> float:
	var dir := direction.normalized()
	var low := base + Vector3.UP * radius
	var high := base + Vector3.UP * (height - radius)
	var best := INF
	# Side of the cylinder between the two sphere centres.
	var ox := origin.x - base.x
	var oz := origin.z - base.z
	var a := dir.x * dir.x + dir.z * dir.z
	if a > 0.000001:
		var b := 2.0 * (ox * dir.x + oz * dir.z)
		var c := ox * ox + oz * oz - radius * radius
		var disc := b * b - 4.0 * a * c
		if disc >= 0.0:
			var root := sqrt(disc)
			for t in [(-b - root) / (2.0 * a), (-b + root) / (2.0 * a)]:
				if t >= 0.0 and t <= max_length:
					var y: float = origin.y + dir.y * t
					if y >= low.y and y <= high.y:
						best = minf(best, t)
	for centre: Vector3 in [low, high]:
		var t := _ray_sphere(origin, dir, centre, radius)
		if t >= 0.0 and t <= max_length:
			best = minf(best, t)
	return -1.0 if best == INF else best


static func _ray_sphere(origin: Vector3, dir: Vector3, centre: Vector3, radius: float) -> float:
	var oc := origin - centre
	var b := oc.dot(dir)
	var c := oc.dot(oc) - radius * radius
	if c > 0.0 and b > 0.0:
		return -1.0
	var disc := b * b - c
	if disc < 0.0:
		return -1.0
	var t := -b - sqrt(disc)
	return maxf(t, 0.0)


## Damage of a confirmed hit at `point` on the capsule at `base` (headshots count 1.5x, as on the server).
static func damage(weapon_damage: float, point: Vector3, base: Vector3) -> float:
	return NET_SYNC.hit_damage(weapon_damage, point, base, NET_SYNC.PLAYER_HEIGHT)


static func is_head(point: Vector3, base: Vector3) -> bool:
	return NET_SYNC.is_headshot(point, base, NET_SYNC.PLAYER_HEIGHT)
