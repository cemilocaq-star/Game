extends RefCounted
## Chooses where a player (re)spawns. Rules from common multiplayer-FPS practice (Valve's spawn
## guidance and similar): never spawn where an enemy can see you, prefer points far from enemies,
## and never stack players on the same spot. Pure logic, so it is testable without a scene.

const CROWDED_RADIUS := 1.6
const SIGHT_RANGE := 45.0
const FAR_CAP := 60.0
const SEEN_PENALTY := 45.0


## `candidates`: possible spawn points. `enemies`: positions of living opponents. `occupied`:
## positions of every other living player. `can_see`: Callable(from: Vector3, to: Vector3) -> bool
## (line of sight). `salt` rotates the starting point so near-equal choices are spread out.
static func pick(candidates: Array, enemies: Array, occupied: Array, can_see: Callable, salt: int = 0) -> Vector3:
	if candidates.is_empty():
		return Vector3.ZERO
	var best: Vector3 = candidates[0]
	var best_score := -INF
	for step in range(candidates.size()):
		var candidate: Vector3 = candidates[(step + absi(salt)) % candidates.size()]
		var score := score_point(candidate, enemies, occupied, can_see)
		if score > best_score + 0.001:
			best_score = score
			best = candidate
	return best


static func score_point(candidate: Vector3, enemies: Array, occupied: Array, can_see: Callable) -> float:
	var score := 0.0
	var nearest := FAR_CAP
	for enemy: Vector3 in enemies:
		var distance := Vector2(candidate.x - enemy.x, candidate.z - enemy.z).length()
		nearest = minf(nearest, distance)
		if distance < SIGHT_RANGE and can_see.is_valid() and bool(can_see.call(candidate, enemy)):
			score -= SEEN_PENALTY
	score += nearest
	for other: Vector3 in occupied:
		if Vector2(candidate.x - other.x, candidate.z - other.z).length() < CROWDED_RADIUS:
			score -= 1000.0
	return score
