extends SceneTree
## Client-side rules of the competitive match (scripts/competitive_hud.gd): header text per phase, the arsenal
## button (equip / buy / cannot), phase-change toasts and the local locks, which must agree with the
## server's CompetitiveMatch.

const HUD := preload("res://scripts/competitive_hud.gd")
const COMP := preload("res://scripts/competitive_match.gd")

var failures: Array[String] = []


func _initialize() -> void:
	call_deferred("_run")


func _check(condition: bool, message: String) -> void:
	if not condition:
		failures.append(message)


func _run() -> void:
	_test_header()
	_test_arsenal_action()
	_test_toasts()
	_test_locks_agree_with_server_rules()
	_test_cues()
	if failures.is_empty():
		print("PASS: competitive HUD header, arsenal buy button, phase toasts and client locks agree with the server rules")
		quit(0)
	else:
		for failure in failures:
			push_error(failure)
		quit(1)


func _state(phase: String, extra: Dictionary = {}) -> Dictionary:
	var state := {"phase": phase, "round_no": 3, "max_rounds": 12, "score_red": 2, "score_blue": 1, "pistol_round": false,
		"match_winner": "", "last_round_winner": "red", "last_round_reason": "ENERGY CORE DETONATED"}
	state.merge(extra, true)
	return state


func _test_header() -> void:
	_check("WAITING FOR BOTH TEAMS" in HUD.header(_state("warmup"), 0.0), "warm-up header")
	var freeze := HUD.header(_state("freeze"), 5.2)
	_check("ROUND 3/12" in freeze and "RED 2 - 1 BLUE" in freeze and "BUY TIME 6" in freeze and "PRESS V" in freeze, "freeze header shows round, score, rounded-up buy time: %s" % freeze)
	var live := HUD.header(_state("live"), 60.0, "PLANT THE ENERGY CORE")
	_check("ROUND 3/12" in live and "RED 2 - 1 BLUE" in live and live.ends_with("PLANT THE ENERGY CORE"), "live header carries the objective: %s" % live)
	_check("PISTOL ROUND" in HUD.header(_state("freeze", {"pistol_round": true, "round_no": 1}), 8.0), "pistol round is announced")
	var round_end := HUD.header(_state("round_end"), 3.0)
	_check(round_end.begins_with("RED WINS THE ROUND") and "ENERGY CORE DETONATED" in round_end, "round-end header: %s" % round_end)
	_check("HALF-TIME" in HUD.header(_state("halftime"), 4.0) and "NEXT 4" in HUD.header(_state("halftime"), 4.0), "half-time header")
	var banner := HUD.header(_state("match_end", {"match_winner": "blue", "score_red": 3, "score_blue": 7}), 0.0)
	_check(banner.begins_with("BLUE TEAM WINS THE MATCH") and "RED 3 - 7 BLUE" in banner, "match banner starts with the colour for tinting: %s" % banner)
	_check(HUD.match_banner(_state("match_end", {"match_winner": "draw", "score_red": 6, "score_blue": 6})).begins_with("MATCH DRAW"), "draw banner")
	_check(HUD.header({}, 0.0).contains("WARM-UP"), "an empty dictionary is treated as warm-up")


func _test_arsenal_action() -> void:
	var equipped: Dictionary = HUD.arsenal_action("pistol", true, true, 800, true)
	_check(equipped.caption == "Equipped" and equipped.disabled and equipped.action == "none", "the equipped weapon cannot be equipped again")
	var owned: Dictionary = HUD.arsenal_action("revolver", true, false, 0, false)
	_check(owned.caption == "Equip" and not owned.disabled and owned.action == "equip", "an owned weapon can be equipped, even outside buy time")
	var buy: Dictionary = HUD.arsenal_action("revolver", false, false, 800, true)
	_check(buy.caption == "Buy  $600" and not buy.disabled and buy.action == "buy", "an affordable weapon can be bought in buy time: %s" % buy.caption)
	var poor: Dictionary = HUD.arsenal_action("smg", false, false, 800, true)
	_check(poor.caption == "Need $1200" and poor.disabled and poor.action == "none", "an unaffordable weapon says what it costs")
	var exact: Dictionary = HUD.arsenal_action("smg", false, false, 1200, true)
	_check(exact.action == "buy", "the exact price is enough")
	var closed: Dictionary = HUD.arsenal_action("sniper", false, false, 16000, false)
	_check(closed.disabled and closed.action == "none", "nothing can be bought outside buy time")


func _test_toasts() -> void:
	_check(HUD.transition_toast("live", _state("live")) == "", "no toast when the phase did not change")
	_check("BUY TIME" in HUD.transition_toast("round_end", _state("freeze")), "freeze toast")
	_check(HUD.transition_toast("freeze", _state("live")) == "GO!", "live toast")
	_check(HUD.transition_toast("live", _state("round_end")) == "RED WINS THE ROUND", "round-end toast names the winner")
	_check("SIDES SWAP" in HUD.transition_toast("round_end", _state("halftime")), "half-time toast")
	_check("WARM-UP" in HUD.transition_toast("live", _state("warmup")), "back-to-warm-up toast")
	_check(HUD.transition_toast("round_end", _state("match_end")) == "", "the match end has its own results screen, no toast")


func _test_locks_agree_with_server_rules() -> void:
	# Put the server rules into every phase and compare them with the client's local locks.
	var seen := {}
	for phase in [COMP.PHASE_WARMUP, COMP.PHASE_FREEZE, COMP.PHASE_LIVE, COMP.PHASE_ROUND_END, COMP.PHASE_HALFTIME, COMP.PHASE_MATCH_END]:
		var server: RefCounted = COMP.new()
		server.phase = phase
		seen[phase] = true
		_check(HUD.movement_locked(phase) == server.movement_locked(), "movement lock agrees in %s" % phase)
		_check(HUD.combat_locked(phase) == (not server.combat_allowed()), "combat lock agrees in %s" % phase)
	_check(seen.size() == 6, "all six phases were compared")


func _test_cues() -> void:
	_check(HUD.transition_cue("live", _state("live"), "red") == "", "no cue when the phase did not change")
	_check(HUD.transition_cue("", _state("live"), "red") == "", "no cue for the very first state after joining")
	_check(HUD.transition_cue("round_end", _state("freeze"), "red") == "buy_time", "buy time cue")
	_check(HUD.transition_cue("freeze", _state("live"), "blue") == "round_go", "round start cue")
	_check(HUD.transition_cue("live", _state("round_end", {"last_round_winner": "red"}), "red") == "round_win", "winning side hears the win cue")
	_check(HUD.transition_cue("live", _state("round_end", {"last_round_winner": "red"}), "blue") == "round_lose", "losing side hears the lose cue")
	_check(HUD.transition_cue("live", _state("round_end", {"last_round_winner": "red"}), "") == "", "unknown team: no win/lose cue")
	_check(HUD.transition_cue("round_end", _state("halftime"), "red") == "halftime", "half-time cue")
	_check(HUD.transition_cue("round_end", _state("match_end"), "red") == "", "match end has its own screen, no cue")
	for id in ["buy_time", "round_go", "round_win", "round_lose", "halftime"]:
		_check(id in preload("res://scripts/sfx_bank.gd").IDS, "cue %s has a synthesized sound" % id)
