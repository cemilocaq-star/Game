extends RefCounted
## Text and button rules of the round-based competitive match on the client: the one-line match header,
## what the arsenal's action button says for a weapon, and the toast when the phase changes. Pure functions
## over the dictionary the server sends (CompetitiveMatch.to_dict), so they are tested without a scene.

const WEAPON_CATALOG := preload("res://scripts/weapon_catalog.gd")

const PHASE_WARMUP := "warmup"
const PHASE_FREEZE := "freeze"
const PHASE_LIVE := "live"
const PHASE_ROUND_END := "round_end"
const PHASE_HALFTIME := "halftime"
const PHASE_MATCH_END := "match_end"


static func score_text(match_state: Dictionary) -> String:
	return "RED %d - %d BLUE" % [int(match_state.get("score_red", 0)), int(match_state.get("score_blue", 0))]


static func round_text(match_state: Dictionary) -> String:
	var pistol := "  •  PISTOL ROUND" if bool(match_state.get("pistol_round", false)) else ""
	return "ROUND %d/%d%s" % [int(match_state.get("round_no", 1)), int(match_state.get("max_rounds", 12)), pistol]


## The line shown under the clock. `objective_text` is what the plant / defuse code says during a live round.
static func header(match_state: Dictionary, phase_left: float, objective_text: String = "") -> String:
	var phase := str(match_state.get("phase", PHASE_WARMUP))
	var seconds := maxi(0, ceili(phase_left))
	match phase:
		PHASE_WARMUP:
			return "WARM-UP  •  WAITING FOR BOTH TEAMS  •  FREE WEAPONS (V)"
		PHASE_FREEZE:
			return "%s  •  %s  •  BUY TIME %d  •  PRESS V" % [round_text(match_state), score_text(match_state), seconds]
		PHASE_LIVE:
			var tail := "" if objective_text.is_empty() else "  •  " + objective_text
			return "%s  •  %s%s" % [round_text(match_state), score_text(match_state), tail]
		PHASE_ROUND_END:
			var winner := str(match_state.get("last_round_winner", "")).to_upper()
			var reason := str(match_state.get("last_round_reason", ""))
			return "%s WINS THE ROUND  •  %s%s" % [winner, score_text(match_state), "  •  " + reason if not reason.is_empty() else ""]
		PHASE_HALFTIME:
			return "HALF-TIME  •  SWITCHING SIDES  •  %s  •  NEXT %d" % [score_text(match_state), seconds]
		PHASE_MATCH_END:
			return match_banner(match_state)
	return ""


## "RED TEAM WINS THE MATCH  •  RED 7 - 3 BLUE" (or a draw); the colour word comes first so the results
## screen can tint it.
static func match_banner(match_state: Dictionary) -> String:
	var winner := str(match_state.get("match_winner", ""))
	if winner == "red" or winner == "blue":
		return "%s TEAM WINS THE MATCH  •  %s" % [winner.to_upper(), score_text(match_state)]
	return "MATCH DRAW  •  %s" % score_text(match_state)


## Whether a buy request makes sense right now and what the arsenal button should say.
## Returns {"caption": String, "disabled": bool, "action": "equip" | "buy" | "none"}.
static func arsenal_action(weapon_id: String, owned: bool, equipped: bool, money: int, can_buy: bool) -> Dictionary:
	if equipped:
		return {"caption": "Equipped", "disabled": true, "action": "none"}
	if owned:
		return {"caption": "Equip", "disabled": false, "action": "equip"}
	var price := WEAPON_CATALOG.price(weapon_id)
	if not can_buy:
		return {"caption": "Buy in freeze time", "disabled": true, "action": "none"}
	if money < price:
		return {"caption": "Need $%d" % price, "disabled": true, "action": "none"}
	return {"caption": "Buy  $%d" % price, "disabled": false, "action": "buy"}


## A short banner when the phase changes ("" when nothing needs saying).
static func transition_toast(previous_phase: String, match_state: Dictionary) -> String:
	var phase := str(match_state.get("phase", ""))
	if phase == previous_phase:
		return ""
	match phase:
		PHASE_FREEZE:
			return "%s  •  BUY TIME  •  PRESS V" % round_text(match_state)
		PHASE_LIVE:
			return "GO!"
		PHASE_ROUND_END:
			return "%s WINS THE ROUND" % str(match_state.get("last_round_winner", "")).to_upper()
		PHASE_HALFTIME:
			return "HALF-TIME  •  SIDES SWAP"
		PHASE_WARMUP:
			return "WARM-UP  •  WAITING FOR THE OTHER TEAM"
	return ""


## The sound that goes with a phase change ("" for none). `local_team` is "red" or "blue" ("" when unknown):
## the round result is a win or a loss cue depending on which side the local player is on.
static func transition_cue(previous_phase: String, match_state: Dictionary, local_team: String) -> String:
	var phase := str(match_state.get("phase", ""))
	if phase == previous_phase or previous_phase.is_empty():
		return ""
	match phase:
		PHASE_FREEZE:
			return "buy_time"
		PHASE_LIVE:
			return "round_go"
		PHASE_ROUND_END:
			var winner := str(match_state.get("last_round_winner", ""))
			if local_team.is_empty() or winner.is_empty():
				return ""
			return "round_win" if winner == local_team else "round_lose"
		PHASE_HALFTIME:
			return "halftime"
	return ""


## The money line of the weapon card: "$ 2300".
static func money_text(money: int) -> String:
	return "$ %d" % money


## Whether the local player may walk / shoot in this phase (mirrors CompetitiveMatch, which the server enforces).
static func movement_locked(phase: String) -> bool:
	return phase == PHASE_FREEZE


static func combat_locked(phase: String) -> bool:
	return phase in [PHASE_FREEZE, PHASE_ROUND_END, PHASE_HALFTIME, PHASE_MATCH_END]
