extends SceneTree
## Rules of the round-based competitive match (scripts/competitive_match.gd): phase order and timings,
## scoring, half-time side swap, match end, draw, money (win / loss bonus / plant bonus / cap, kill rewards)
## and what each phase allows. Pure logic, driven with synthetic time.

const MATCH := preload("res://scripts/competitive_match.gd")
const WEAPON_CATALOG := preload("res://scripts/weapon_catalog.gd")

var failures: Array[String] = []


func _initialize() -> void:
	call_deferred("_run")


func _check(condition: bool, message: String) -> void:
	if not condition:
		failures.append(message)


func _run() -> void:
	_test_documented_values()
	_test_warmup_does_nothing()
	_test_phase_order_and_timings()
	_test_round_can_only_be_decided_once()
	_test_phase_permissions()
	_test_scoring_and_streaks()
	_test_loss_bonus_curve_and_plant_bonus()
	_test_money_cap_and_afford()
	_test_kill_rewards_cover_catalog()
	_test_halftime_swap()
	_test_match_end_first_to_seven()
	_test_draw_after_twelve_rounds()
	_test_reset_returns_to_warmup()
	_test_to_dict()
	if failures.is_empty():
		print("PASS: competitive match phases, timings, scoring, half-time swap, match end, money and permissions")
		quit(0)
	else:
		for failure in failures:
			push_error(failure)
		quit(1)


func _new_match() -> RefCounted:
	var match_state: RefCounted = MATCH.new()
	match_state.begin_match()
	return match_state


## Runs the clock until the phase changes (or `limit` seconds pass); returns every event on the way.
func _run_until_phase_changes(match_state: RefCounted, limit: float = 200.0) -> Array[String]:
	var start_phase: String = match_state.phase
	var events: Array[String] = []
	var elapsed := 0.0
	while match_state.phase == start_phase and elapsed < limit:
		events.append_array(match_state.tick(0.1))
		elapsed += 0.1
		if "round_timeout" in events:
			break
	return events


## Plays one complete round: any half-time / freeze time -> live -> `winner` wins -> the round-end pause is over.
func _play_round(match_state: RefCounted, winner: String, planted: bool = false) -> Dictionary:
	var events: Array[String] = []
	var guard := 0
	while match_state.phase != MATCH.PHASE_LIVE and guard < 10:
		guard += 1
		events.append_array(_run_until_phase_changes(match_state))
	var result: Dictionary = match_state.end_round(winner, "test", planted)
	events.append_array(_run_until_phase_changes(match_state)) # round end -> next
	result["after_events"] = events
	return result


## Absolute numbers (not the constants themselves), so a silent rebalance of the rules fails here.
func _test_documented_values() -> void:
	_check(MATCH.ROUNDS_TO_WIN == 7 and MATCH.HALF_ROUNDS == 6 and MATCH.MAX_ROUNDS == 12, "first to 7, 6 rounds per half, 12 at most")
	_check(MATCH.START_MONEY == 800 and MATCH.WIN_REWARD == 3000 and MATCH.MONEY_CAP == 16000, "800 start, 3000 per win, 16000 cap")
	_check(MATCH.FREEZE_SECONDS == 8.0 and MATCH.LIVE_SECONDS == 105.0 and MATCH.ROUND_END_SECONDS == 5.0 and MATCH.HALFTIME_SECONDS == 10.0, "8 s freeze, 105 s round, 5 s pause, 10 s half-time")
	var expected := [1400, 1900, 2400, 2900, 3400, 3400]
	for streak in range(1, 7):
		_check(MATCH.loss_reward(streak) == expected[streak - 1], "loss bonus for streak %d is %d, got %d" % [streak, expected[streak - 1], MATCH.loss_reward(streak)])
	_check(MATCH.PLANT_LOSS_BONUS == 800, "plant bonus is 800")
	_check(MATCH.kill_reward("smg") == 600 and MATCH.kill_reward("shotgun") == 900 and MATCH.kill_reward("rifle") == 300 and MATCH.kill_reward("bolt") == 100, "kill rewards 600 / 900 / 300 / 100")


func _test_warmup_does_nothing() -> void:
	var match_state: RefCounted = MATCH.new()
	_check(match_state.phase == MATCH.PHASE_WARMUP, "a new match starts in warm-up")
	_check(match_state.tick(500.0).is_empty(), "warm-up never advances by itself")
	_check(match_state.phase == MATCH.PHASE_WARMUP, "warm-up stays until begin_match")
	_check(match_state.combat_allowed() and match_state.can_buy() and not match_state.movement_locked(), "warm-up allows fighting, buying and moving")


func _test_phase_order_and_timings() -> void:
	var match_state: RefCounted = MATCH.new()
	var events: Array[String] = match_state.begin_match()
	_check(events == ["next_round"], "begin_match announces the first round: %s" % str(events))
	_check(match_state.phase == MATCH.PHASE_FREEZE and match_state.round_no == 1, "round 1 starts with freeze time")
	_check(is_equal_approx(match_state.phase_left, MATCH.FREEZE_SECONDS), "freeze lasts FREEZE_SECONDS")
	_check(match_state.is_pistol_round(), "round 1 is a pistol round")
	match_state.tick(MATCH.FREEZE_SECONDS - 0.5)
	_check(match_state.phase == MATCH.PHASE_FREEZE, "still frozen just before the end")
	var live_events: Array[String] = match_state.tick(1.0)
	_check(live_events == ["live_started"], "freeze ends with live_started: %s" % str(live_events))
	_check(match_state.phase == MATCH.PHASE_LIVE and is_equal_approx(match_state.phase_left, MATCH.LIVE_SECONDS), "the live round gets LIVE_SECONDS")
	var timeout_events: Array[String] = match_state.tick(MATCH.LIVE_SECONDS + 1.0)
	_check(timeout_events == ["round_timeout"], "a live clock at zero asks for a decision: %s" % str(timeout_events))
	_check(match_state.phase == MATCH.PHASE_LIVE and match_state.phase_left == 0.0, "the live phase waits for end_round at 0")
	match_state.end_round("blue", "time", false)
	_check(match_state.phase == MATCH.PHASE_ROUND_END and is_equal_approx(match_state.phase_left, MATCH.ROUND_END_SECONDS), "the decided round pauses ROUND_END_SECONDS")
	var next_events: Array[String] = match_state.tick(MATCH.ROUND_END_SECONDS + 0.1)
	_check(next_events == ["next_round"], "after the pause the next round starts: %s" % str(next_events))
	_check(match_state.phase == MATCH.PHASE_FREEZE and match_state.round_no == 2, "round 2 begins in freeze time")
	_check(not match_state.is_pistol_round(), "round 2 is not a pistol round")


func _test_round_can_only_be_decided_once() -> void:
	var match_state := _new_match()
	_check(match_state.end_round("red", "early", false).events.is_empty(), "a frozen round cannot be decided")
	_check(match_state.score_red == 0, "no point for a frozen round")
	match_state.tick(MATCH.FREEZE_SECONDS + 0.1)
	match_state.end_round("red", "bomb", true)
	var second: Dictionary = match_state.end_round("blue", "late", false)
	_check(second.events.is_empty() and match_state.score_red == 1 and match_state.score_blue == 0, "a second end_round in the pause changes nothing")
	_check(match_state.end_round("green", "bad", false).events.is_empty(), "an unknown winner is ignored")


func _test_phase_permissions() -> void:
	var match_state := _new_match()
	_check(match_state.movement_locked() and match_state.can_buy() and not match_state.combat_allowed(), "freeze: locked, can buy, no combat")
	match_state.tick(MATCH.FREEZE_SECONDS + 0.1)
	_check(not match_state.movement_locked() and not match_state.can_buy() and match_state.combat_allowed(), "live: moving, no buying, combat")
	match_state.end_round("blue", "t", false)
	_check(not match_state.combat_allowed() and not match_state.can_buy(), "round end: no combat, no buying")
	_check(not match_state.movement_locked(), "players may walk during the round-end pause")


func _test_scoring_and_streaks() -> void:
	var match_state := _new_match()
	_play_round(match_state, "red")
	_check(match_state.score_red == 1 and match_state.score_blue == 0, "red scores round 1")
	_check(match_state.loss_streak_blue == 1 and match_state.loss_streak_red == 0, "blue's streak is 1 after losing")
	_play_round(match_state, "blue")
	_check(match_state.score_red == 1 and match_state.score_blue == 1, "blue scores round 2")
	_check(match_state.loss_streak_red == 1 and match_state.loss_streak_blue == 0, "a win clears the streak")
	_check(match_state.round_no == 3, "round 3 is next")


func _test_loss_bonus_curve_and_plant_bonus() -> void:
	_check(MATCH.loss_reward(1) == MATCH.LOSS_BASE, "first loss pays the base")
	_check(MATCH.loss_reward(2) == MATCH.LOSS_BASE + MATCH.LOSS_STEP, "second loss pays one step more")
	_check(MATCH.loss_reward(5) == MATCH.LOSS_BASE + MATCH.LOSS_STEP * MATCH.LOSS_MAX_STEPS, "the bonus tops out")
	_check(MATCH.loss_reward(50) == MATCH.loss_reward(5), "it stays capped")
	_check(MATCH.loss_reward(0) == MATCH.LOSS_BASE, "a zero streak is treated as the first loss")
	var match_state := _new_match()
	match_state.tick(MATCH.FREEZE_SECONDS + 0.1)
	var win: Dictionary = match_state.end_round("red", "bomb", true)
	_check(win.red == MATCH.WIN_REWARD and win.blue == MATCH.LOSS_BASE, "round 1 win/loss rewards: %s" % str(win))
	# Blue wins round 2 while red had planted: red gets loss bonus (2nd loss would be 1 here: streak was reset) + plant bonus.
	match_state.tick(MATCH.ROUND_END_SECONDS + 0.1)
	match_state.tick(MATCH.FREEZE_SECONDS + 0.1)
	var plant_loss: Dictionary = match_state.end_round("blue", "defused", true)
	_check(plant_loss.blue == MATCH.WIN_REWARD, "defenders get the win reward")
	_check(plant_loss.red == MATCH.loss_reward(1) + MATCH.PLANT_LOSS_BONUS, "a losing attacker that planted earns the plant bonus: %s" % str(plant_loss))
	match_state.tick(MATCH.ROUND_END_SECONDS + 0.1)
	match_state.tick(MATCH.FREEZE_SECONDS + 0.1)
	var no_plant: Dictionary = match_state.end_round("blue", "time", false)
	_check(no_plant.red == MATCH.loss_reward(2), "no plant bonus without a plant, and the streak grew: %s" % str(no_plant))
	# Defenders losing never get the plant bonus.
	match_state.tick(MATCH.ROUND_END_SECONDS + 0.1)
	match_state.tick(MATCH.FREEZE_SECONDS + 0.1)
	var def_loss: Dictionary = match_state.end_round("red", "bomb", true)
	_check(def_loss.blue == MATCH.loss_reward(match_state.loss_streak_blue), "defenders never get the plant bonus: %s" % str(def_loss))


func _test_money_cap_and_afford() -> void:
	_check(MATCH.add_money(15000, 3000) == MATCH.MONEY_CAP, "the bank is capped")
	_check(MATCH.add_money(100, -500) == 0, "the bank never goes below zero")
	_check(MATCH.add_money(MATCH.START_MONEY, 300) == 1100, "plain addition")
	_check(MATCH.can_afford(1200, 1200) and not MATCH.can_afford(1199, 1200), "exact price is affordable, one less is not")
	_check(MATCH.can_afford(0, 0), "free items are always affordable")
	_check(not MATCH.can_afford(5000, -1), "a negative price is invalid")


func _test_kill_rewards_cover_catalog() -> void:
	for weapon_id in WEAPON_CATALOG.ORDER:
		var weapon_class: String = WEAPON_CATALOG.weapon_class(weapon_id)
		_check(MATCH.KILL_REWARD_BY_CLASS.has(weapon_class), "kill reward exists for class %s (%s)" % [weapon_class, weapon_id])
	_check(MATCH.kill_reward("smg") > MATCH.kill_reward("rifle"), "SMG kills pay more than rifle kills")
	_check(MATCH.kill_reward("shotgun") > MATCH.kill_reward("smg"), "shotgun kills pay the most")
	_check(MATCH.kill_reward("bolt") < MATCH.kill_reward("rifle"), "sniper kills pay the least")
	_check(MATCH.kill_reward("unknown") == MATCH.KILL_REWARD_DEFAULT, "unknown class uses the default")


func _test_halftime_swap() -> void:
	var match_state := _new_match()
	# Red wins 4, blue wins 2 in the first half.
	for index in range(MATCH.HALF_ROUNDS - 1):
		_play_round(match_state, "red" if index < 4 else "blue")
	match_state.tick(MATCH.FREEZE_SECONDS + 0.1)
	match_state.end_round("blue", "t", false)
	var events: Array[String] = match_state.tick(MATCH.ROUND_END_SECONDS + 0.1)
	_check(events == ["halftime"], "after round 6 comes half-time: %s" % str(events))
	_check(match_state.phase == MATCH.PHASE_HALFTIME and is_equal_approx(match_state.phase_left, MATCH.HALFTIME_SECONDS), "half-time lasts HALFTIME_SECONDS")
	_check(match_state.sides_swapped, "sides are marked as swapped")
	_check(match_state.score_red == 2 and match_state.score_blue == 4, "the scores follow the teams to their new colour: %d-%d" % [match_state.score_red, match_state.score_blue])
	_check(match_state.round_no == MATCH.HALF_ROUNDS + 1 and match_state.is_pistol_round(), "round 7 is the second pistol round")
	_check(match_state.loss_streak_red == 0 and match_state.loss_streak_blue == 0, "loss streaks reset at half-time")
	var after: Array[String] = match_state.tick(MATCH.HALFTIME_SECONDS + 0.1)
	_check(after == ["next_round"] and match_state.phase == MATCH.PHASE_FREEZE, "half-time ends in freeze time of round 7: %s" % str(after))


func _test_match_end_first_to_seven() -> void:
	# The attackers win all of the first half (6-0); after the swap they are the blue team and need one more round.
	var clean: RefCounted = _new_match()
	for index in range(MATCH.HALF_ROUNDS):
		_play_round(clean, "red")
	_check(clean.phase == MATCH.PHASE_HALFTIME and clean.score_red == 0 and clean.score_blue == 6, "6-0 for the first-half attackers; after the swap they are blue")
	clean.tick(MATCH.HALFTIME_SECONDS + 0.1)
	clean.tick(MATCH.FREEZE_SECONDS + 0.1)
	clean.end_round("blue", "t", false)
	var end_events: Array[String] = clean.tick(MATCH.ROUND_END_SECONDS + 0.1)
	_check(end_events == ["match_end"], "the winning round ends the match: %s" % str(end_events))
	_check(clean.phase == MATCH.PHASE_MATCH_END and clean.match_winner == "blue" and clean.score_blue == 7, "the team ahead 6-0 wins the match 7-0 in round 7")
	_check(clean.rounds_played() == 7, "only seven rounds were needed")
	_check(clean.tick(100.0).is_empty(), "nothing happens after the match ended")
	_check(not clean.combat_allowed() and not clean.can_buy(), "no combat or buying after the match")
	# A close first half and a one-round second half cannot end the match before 7 wins either.
	var close: RefCounted = _new_match()
	for index in range(MATCH.HALF_ROUNDS):
		_play_round(close, "red" if index % 2 == 0 else "blue")
	_check(close.phase == MATCH.PHASE_HALFTIME and close.leader_with_enough_rounds() == "", "nobody has won at 3-3")


func _test_draw_after_twelve_rounds() -> void:
	var match_state := _new_match()
	# First half: red 3, blue 3 (after the swap the scores trade places but stay 3-3).
	for index in range(MATCH.HALF_ROUNDS):
		_play_round(match_state, "red" if index % 2 == 0 else "blue")
	_check(match_state.phase == MATCH.PHASE_HALFTIME and match_state.score_red == 3 and match_state.score_blue == 3, "3-3 at half-time")
	match_state.tick(MATCH.HALFTIME_SECONDS + 0.1)
	for index in range(MATCH.HALF_ROUNDS):
		_play_round(match_state, "red" if index % 2 == 0 else "blue")
	_check(match_state.phase == MATCH.PHASE_MATCH_END, "twelve rounds end the match")
	_check(match_state.match_winner == "draw", "6-6 is a draw: %s (%d-%d)" % [match_state.match_winner, match_state.score_red, match_state.score_blue])
	_check(match_state.rounds_played() == MATCH.MAX_ROUNDS, "all twelve rounds were played")


func _test_reset_returns_to_warmup() -> void:
	var match_state := _new_match()
	_play_round(match_state, "red")
	match_state.reset()
	_check(match_state.phase == MATCH.PHASE_WARMUP and match_state.round_no == 1, "reset returns to warm-up round 1")
	_check(match_state.score_red == 0 and match_state.score_blue == 0 and match_state.loss_streak_blue == 0, "reset clears scores and streaks")
	_check(not match_state.sides_swapped and match_state.match_winner == "", "reset clears sides and winner")


func _test_to_dict() -> void:
	var match_state := _new_match()
	var data: Dictionary = match_state.to_dict()
	for key in ["phase", "phase_left", "round_no", "max_rounds", "score_red", "score_blue", "rounds_to_win", "sides_swapped", "match_winner", "pistol_round"]:
		_check(data.has(key), "to_dict has %s" % key)
	_check(data.phase == "freeze" and data.round_no == 1 and data.pistol_round, "to_dict reflects freeze time of round 1")
