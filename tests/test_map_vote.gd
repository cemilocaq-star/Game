extends SceneTree
## Next-round vote (plurality, seeded tie-break, no votes = replay) and the time-of-day presets.

const VOTE := preload("res://scripts/map_vote.gd")
const TOD := preload("res://scripts/time_of_day.gd")

var failures: Array[String] = []


func _initialize() -> void:
	call_deferred("_run_tests")


func _check(condition: bool, message: String) -> void:
	if not condition:
		failures.append(message)


func _rng(seed_value: int) -> RandomNumberGenerator:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	return rng


func _luminance(color: Color) -> float:
	return 0.2126 * color.r + 0.7152 * color.g + 0.0722 * color.b


func _run_tests() -> void:
	# Options: the current setup first, distinct, valid, repeatable with a seed.
	for seed_value in range(1, 40):
		var options := VOTE.build_options(0, "night", _rng(seed_value))
		_check(options.size() == VOTE.OPTION_COUNT, "three options")
		_check(str(options[0].time_of_day) == "night" and int(options[0].map_index) == 0, "option 0 replays the current setup")
		var seen := {}
		for option in options:
			_check(TOD.is_valid(str(option.time_of_day)), "every option is a real time of day")
			seen[str(option.time_of_day)] = true
		_check(seen.size() == options.size(), "options are distinct (seed %d)" % seed_value)
	_check(VOTE.build_options(0, "day", _rng(5)) == VOTE.build_options(0, "day", _rng(5)), "the same seed gives the same options")
	_check(str(VOTE.build_options(0, "not_real", _rng(1))[0].time_of_day) == TOD.DEFAULT, "an unknown current time falls back to the default")
	_check(VOTE.build_options(0, "day", _rng(1), 10).size() == TOD.ids().size(), "never more options than distinct times of day")

	# Counting and winning.
	var votes := {11: 1, 12: 1, 13: 2, 14: 9, 15: -1}
	_check(VOTE.counts(3, votes) == [0, 2, 1], "counts ignore out-of-range votes (%s)" % str(VOTE.counts(3, votes)))
	_check(VOTE.winner(3, votes, _rng(1)) == 1, "the option with most votes wins")
	_check(VOTE.winner(3, {}, _rng(1)) == 0, "nobody voting replays option 0")
	_check(VOTE.winner(0, {}, _rng(1)) == -1, "no options, no winner")
	var tie_wins := {}
	for seed_value in range(1, 60):
		tie_wins[VOTE.winner(3, {1: 1, 2: 2}, _rng(seed_value))] = true
	_check(tie_wins.has(1) and tie_wins.has(2) and not tie_wins.has(0), "a tie is broken between the tied options only (%s)" % str(tie_wins.keys()))
	_check(VOTE.winner(3, {1: 2, 2: 2}, _rng(7)) == VOTE.winner(3, {1: 2, 2: 2}, _rng(7)), "a tie break is repeatable with the same seed")
	_check(VOTE.is_valid_vote(3, 0) and VOTE.is_valid_vote(3, 2) and not VOTE.is_valid_vote(3, 3) and not VOTE.is_valid_vote(3, -1), "vote index validation")

	# Presets keep the arena readable.
	_check(TOD.ids().size() >= 4, "at least four times of day")
	for id in TOD.ids():
		var p := TOD.preset(id)
		_check(float(p.sun_scale) * _luminance(p.sun_color) >= 0.3, "%s: the sun/moon is bright enough" % id)
		_check(float(p.ambient_scale) * _luminance(p.ambient_color) >= 0.4, "%s: the ambient light is bright enough" % id)
		_check(_luminance(p.sky_horizon) >= 0.06, "%s: the sky is not black" % id)
		_check(float(p.fog_scale) <= 2.5, "%s: haze never hides the arena" % id)
		_check(not TOD.label(id).is_empty(), "%s has a label" % id)
	_check(TOD.sanitize("nope") == TOD.DEFAULT and TOD.sanitize("night") == "night", "sanitize")
	var environment := Environment.new()
	var sun := DirectionalLight3D.new()
	var sky := ProceduralSkyMaterial.new()
	TOD.apply("night", environment, sun, sky, 0.9, 0.48, 0.002)
	_check(is_equal_approx(sun.light_energy, 0.9 * float(TOD.preset("night").sun_scale)), "apply scales the quality tier's sun energy")
	_check(sky.sky_top_color == TOD.preset("night").sky_top, "apply sets the sky")
	_check(environment.fog_density > 0.002, "night haze is denser than the base")
	sun.free()

	if failures.is_empty():
		print("PASS: next-round vote and time-of-day presets")
		quit(0)
	else:
		for failure in failures:
			push_error(failure)
		quit(1)
