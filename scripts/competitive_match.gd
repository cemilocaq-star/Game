extends RefCounted
## Round-based competitive match rules (the "demolition" / Bomb Rush room): warm-up, freeze (buy) time, a
## live round, the round end, a half-time side swap, a match end, and the money rules in between.
##
## Pure logic and no scene: the dedicated server owns one of these per room and acts on the events that
## `tick` and `end_round` return; tests/test_competitive_match.gd drives it with synthetic time. Numbers
## follow the pattern of the big round-based shooters (a pistol round, a loss bonus that grows with the
## losing streak, a capped bank, a swap of sides at half-time) with arcade-sized values.
##
## Teams are the colours the rest of the game already uses: "red" attacks (plants the energy core),
## "blue" defends. Swapping sides swaps the *scores* with the players, so "red" always means the team
## that is attacking now and every HUD / server rule that reads team_id keeps working unchanged.

const PHASE_WARMUP := "warmup"
const PHASE_FREEZE := "freeze"
const PHASE_LIVE := "live"
const PHASE_ROUND_END := "round_end"
const PHASE_HALFTIME := "halftime"
const PHASE_MATCH_END := "match_end"

## First to this many rounds wins; the match is at most 2 * HALF_ROUNDS rounds long.
const ROUNDS_TO_WIN := 7
const HALF_ROUNDS := 6
const MAX_ROUNDS := HALF_ROUNDS * 2

const FREEZE_SECONDS := 8.0
const LIVE_SECONDS := 105.0
const ROUND_END_SECONDS := 5.0
const HALFTIME_SECONDS := 10.0

const START_MONEY := 800
const MONEY_CAP := 16000
const WIN_REWARD := 3000
const LOSS_BASE := 1400
const LOSS_STEP := 500
const LOSS_MAX_STEPS := 4
## A losing attacking team that still planted the core gets this on top (it forced the defenders to react).
const PLANT_LOSS_BONUS := 800

## Money for a kill, by weapon class: close-range weapons pay more, the one-shot sniper pays little.
const KILL_REWARD_BY_CLASS := {
	"pistol": 300, "revolver": 300, "smg": 600, "rifle": 300, "shotgun": 900, "break_action": 900, "bolt": 100,
}
const KILL_REWARD_DEFAULT := 300
const GRENADE_KILL_REWARD := 300

var phase := PHASE_WARMUP
var phase_left := 0.0
## 1-based number of the round being played (or about to be played).
var round_no := 1
var score_red := 0
var score_blue := 0
var loss_streak_red := 0
var loss_streak_blue := 0
var sides_swapped := false
## "red", "blue", "draw" or "" while the match is undecided.
var match_winner := ""
var last_round_winner := ""
var last_round_reason := ""


func is_competitive_live() -> bool:
	return phase == PHASE_LIVE


## Weapons may be bought during freeze time and warm-up only.
func can_buy() -> bool:
	return phase == PHASE_FREEZE or phase == PHASE_WARMUP


## Shots, grenades and the bomb work in a live round and in warm-up; never while frozen, between rounds
## or after the match.
func combat_allowed() -> bool:
	return phase == PHASE_LIVE or phase == PHASE_WARMUP


## Players cannot walk during freeze time (they may still look around and buy).
func movement_locked() -> bool:
	return phase == PHASE_FREEZE


func is_pistol_round() -> bool:
	return round_no == 1 or round_no == HALF_ROUNDS + 1


## Starts the match from warm-up: round 1, everybody on START_MONEY. Returns the events to act on.
func begin_match() -> Array[String]:
	reset()
	return _enter_freeze()


## Back to an empty warm-up (a team emptied out, or a new match is set up).
func reset() -> void:
	phase = PHASE_WARMUP
	phase_left = 0.0
	round_no = 1
	score_red = 0
	score_blue = 0
	loss_streak_red = 0
	loss_streak_blue = 0
	sides_swapped = false
	match_winner = ""
	last_round_winner = ""
	last_round_reason = ""


## Advances the clock. Returns the events that happened, in order:
## "live_started", "round_timeout" (the live clock ran out), "next_round", "halftime" and "match_end".
## "round_timeout" asks the caller to decide the round (the bomb may still be ticking) via `end_round`.
func tick(delta: float) -> Array[String]:
	var events: Array[String] = []
	if phase == PHASE_WARMUP or phase == PHASE_MATCH_END or delta <= 0.0:
		return events
	phase_left = maxf(0.0, phase_left - delta)
	if phase_left > 0.0:
		return events
	match phase:
		PHASE_FREEZE:
			phase = PHASE_LIVE
			phase_left = LIVE_SECONDS
			events.append("live_started")
		PHASE_LIVE:
			# The caller resolves it; the clock stays at zero until it does.
			events.append("round_timeout")
		PHASE_ROUND_END:
			events.append_array(_after_round_end())
		PHASE_HALFTIME:
			events.append_array(_enter_freeze())
	return events


## Records the result of the live round. `winner` is "red" or "blue"; `bomb_planted` is whether the core
## was planted at any point (a losing attacker still earns the plant bonus). Returns
## {"red": money, "blue": money, "events": Array[String]}: the team rewards to add to every player of that
## colour. Does nothing outside a live round (the round can only be decided once).
func end_round(winner: String, reason: String, bomb_planted: bool = false) -> Dictionary:
	var result := {"red": 0, "blue": 0, "events": [] as Array[String]}
	if phase != PHASE_LIVE or (winner != "red" and winner != "blue"):
		return result
	last_round_winner = winner
	last_round_reason = reason
	if winner == "red":
		score_red += 1
		loss_streak_red = 0
		loss_streak_blue += 1
		result["red"] = WIN_REWARD
		result["blue"] = loss_reward(loss_streak_blue)
	else:
		score_blue += 1
		loss_streak_blue = 0
		loss_streak_red += 1
		result["blue"] = WIN_REWARD
		result["red"] = loss_reward(loss_streak_red) + (PLANT_LOSS_BONUS if bomb_planted else 0)
	phase = PHASE_ROUND_END
	phase_left = ROUND_END_SECONDS
	result["events"] = ["round_ended"] as Array[String]
	return result


## The money a team that just lost its `streak`-th round in a row gets (1 = first loss).
static func loss_reward(streak: int) -> int:
	var steps := clampi(streak - 1, 0, LOSS_MAX_STEPS)
	return LOSS_BASE + steps * LOSS_STEP


static func kill_reward(weapon_class: String) -> int:
	return int(KILL_REWARD_BY_CLASS.get(weapon_class, KILL_REWARD_DEFAULT))


## Adds `amount` to a bank and keeps it inside 0..MONEY_CAP.
static func add_money(current: int, amount: int) -> int:
	return clampi(current + amount, 0, MONEY_CAP)


## True when a player with `money` may pay `price`.
static func can_afford(money: int, price: int) -> bool:
	return price >= 0 and money >= price


## Who has won so far: "red" / "blue" once a team has ROUNDS_TO_WIN, "" otherwise.
func leader_with_enough_rounds() -> String:
	if score_red >= ROUNDS_TO_WIN:
		return "red"
	if score_blue >= ROUNDS_TO_WIN:
		return "blue"
	return ""


func rounds_played() -> int:
	return score_red + score_blue


## The compact dictionary sent to clients with the room state.
func to_dict() -> Dictionary:
	return {
		"phase": phase, "phase_left": phase_left, "round_no": round_no, "max_rounds": MAX_ROUNDS,
		"score_red": score_red, "score_blue": score_blue, "rounds_to_win": ROUNDS_TO_WIN,
		"sides_swapped": sides_swapped, "match_winner": match_winner,
		"last_round_winner": last_round_winner, "last_round_reason": last_round_reason,
		"pistol_round": is_pistol_round(),
	}


func _enter_freeze() -> Array[String]:
	phase = PHASE_FREEZE
	phase_left = FREEZE_SECONDS
	return ["next_round"] as Array[String]


## What follows a finished round's pause: the match end, half-time or the next round.
func _after_round_end() -> Array[String]:
	var leader := leader_with_enough_rounds()
	if not leader.is_empty():
		return _finish_match(leader)
	if rounds_played() >= MAX_ROUNDS:
		return _finish_match("red" if score_red > score_blue else ("blue" if score_blue > score_red else "draw"))
	round_no = rounds_played() + 1
	if rounds_played() == HALF_ROUNDS:
		swap_sides()
		phase = PHASE_HALFTIME
		phase_left = HALFTIME_SECONDS
		return ["halftime"] as Array[String]
	return _enter_freeze()


func _finish_match(winner: String) -> Array[String]:
	phase = PHASE_MATCH_END
	phase_left = 0.0
	match_winner = winner
	return ["match_end"] as Array[String]


## Teams change sides: the scores and loss streaks follow the team, so "red" stays the attacking colour.
## The caller swaps every player's team_id and resets the banks to START_MONEY.
func swap_sides() -> void:
	var held_score := score_red
	score_red = score_blue
	score_blue = held_score
	loss_streak_red = 0
	loss_streak_blue = 0
	sides_swapped = not sides_swapped
