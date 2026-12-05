extends RefCounted
## The vote between two rounds: what the room plays next. Pure rules (tests/test_map_vote.gd).
##
## Citadel is the only map right now, so the options are "Citadel at <time of day>"; the option format
## already carries `map_index`, so more maps join the vote without changing the protocol.
## The first option is always "play again as it is", so a room that does not vote simply replays.

const TIME_OF_DAY := preload("res://scripts/time_of_day.gd")
const OPTION_COUNT := 3
const VOTE_SECONDS := 15.0


## [{"map_index": int, "time_of_day": String}] with the current setup first, then other times of day
## chosen with `rng` (no repeats). Never more options than there are distinct choices.
static func build_options(current_map: int, current_time: String, rng: RandomNumberGenerator, count: int = OPTION_COUNT) -> Array[Dictionary]:
	var options: Array[Dictionary] = [{"map_index": current_map, "time_of_day": TIME_OF_DAY.sanitize(current_time)}]
	var others: Array[String] = []
	for id in TIME_OF_DAY.ids():
		if id != TIME_OF_DAY.sanitize(current_time):
			others.append(id)
	# Fisher-Yates with the injected generator, so a seeded test is repeatable.
	for index in range(others.size() - 1, 0, -1):
		var swap := rng.randi_range(0, index)
		var held := others[index]
		others[index] = others[swap]
		others[swap] = held
	for id in others:
		if options.size() >= count:
			break
		options.append({"map_index": current_map, "time_of_day": id})
	return options


## `votes`: voter id -> option index. Invalid indexes are ignored. Returns per-option counts.
static func counts(option_count: int, votes: Dictionary) -> Array[int]:
	var result: Array[int] = []
	result.resize(option_count)
	result.fill(0)
	for voter in votes.keys():
		var index := int(votes[voter])
		if index >= 0 and index < option_count:
			result[index] += 1
	return result


## The winning option index: most votes; a tie is decided by `rng` among the tied options; nobody voting
## means option 0 (replay).
static func winner(option_count: int, votes: Dictionary, rng: RandomNumberGenerator) -> int:
	if option_count <= 0:
		return -1
	var tally := counts(option_count, votes)
	var best := 0
	for count in tally:
		best = maxi(best, count)
	if best == 0:
		return 0
	var tied: Array[int] = []
	for index in range(tally.size()):
		if tally[index] == best:
			tied.append(index)
	return tied[0] if tied.size() == 1 else tied[rng.randi_range(0, tied.size() - 1)]


## Whether a vote may be accepted: the voter is a member, the index exists.
static func is_valid_vote(option_count: int, index: int) -> bool:
	return index >= 0 and index < option_count


static func option_label(option: Dictionary, map_name: String) -> String:
	return "%s  •  %s" % [map_name.to_upper(), TIME_OF_DAY.label(str(option.get("time_of_day", "day")))]
