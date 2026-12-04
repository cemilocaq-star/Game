extends SceneTree
## Scoreboard: team blocks with totals, best player first, report flag only on other players,
## the row limit and the report callback.

const PANEL := preload("res://scripts/ui/scoreboard_panel.gd")

var failures: Array[String] = []
var reported: Array = []


func _initialize() -> void:
	call_deferred("_run_tests")


func _check(condition: bool, message: String) -> void:
	if not condition:
		failures.append(message)


func _row(name: String, kills: int, score: int, team: String, peer: int, local: bool = false) -> Dictionary:
	return {"name": name, "kills": kills, "deaths": 1, "score": score, "team_id": team, "peer_id": peer, "is_local": local}


func _run_tests() -> void:
	_test_sections()
	_test_fill()
	if failures.is_empty():
		print("PASS: scoreboard team blocks, report flags and row limit")
		quit(0)
	else:
		for failure in failures:
			push_error(failure)
		quit(1)


func _test_sections() -> void:
	var ffa := PANEL.sections([_row("a", 2, 10, "", 2), _row("b", 5, 5, "", 3), _row("c", 5, 9, "", 4)])
	_check(ffa.size() == 1 and str(ffa[0].header) == "", "free for all is one block without a header")
	var names: Array = []
	for entry in ffa[0].entries:
		names.append(entry.name)
	_check(names == ["c", "b", "a"], "free for all: kills first, score breaks ties (%s)" % str(names))

	var team := PANEL.sections([
		_row("r1", 1, 5, "red", 2), _row("r2", 2, 5, "red", 3),
		_row("b1", 6, 9, "blue", 4), _row("b2", 0, 0, "blue", 5), _row("loner", 9, 9, "", 6)])
	_check(team.size() == 3, "two teams and the no-team block (%d)" % team.size())
	_check(str(team[0].team) == "blue" and "6 KILLS" in str(team[0].header), "the leading team comes first with its total")
	_check(str(team[1].team) == "red" and "3 KILLS" in str(team[1].header), "the other team follows with its total")
	_check(str(team[2].header) == "NO TEAM", "players without a team are listed last")
	_check(str(team[1].entries[0].name) == "r2", "best player first inside a team")
	var tie := PANEL.sections([_row("x", 1, 1, "red", 2), _row("y", 1, 1, "blue", 3)])
	_check(str(tie[0].team) == "blue", "equal totals have a stable order")
	_check(PANEL.sections([]).size() == 1, "an empty board is one empty block")


func _on_report(peer: int, player_name: String, _button: Control) -> void:
	reported.append([peer, player_name])


func _test_fill() -> void:
	var rows := VBoxContainer.new()
	root.add_child(rows)
	var entries: Array = [_row("me", 3, 9, "red", -1, true), _row("mate", 2, 4, "red", 7), _row("enemy", 1, 2, "blue", 9)]
	PANEL.fill(rows, entries, "me", _on_report)
	_check(rows.find_child("ReportButton_7", true, false) != null, "a teammate has a report flag")
	_check(rows.find_child("ReportButton_9", true, false) != null, "an enemy has a report flag")
	_check(rows.find_child("ReportButton_-1", true, false) == null, "the local player has no report flag")
	var flag: Button = rows.find_child("ReportButton_7", true, false)
	flag.pressed.emit()
	_check(reported == [[7, "mate"]], "pressing the flag reports that peer (%s)" % str(reported))
	var with_ping: Array = [_row("me", 3, 9, "red", -1, true), _row("mate", 2, 4, "red", 7)]
	with_ping[1]["ping"] = 85
	PANEL.fill(rows, with_ping, "me", _on_report)
	var shown := rows.find_children("Ping", "Label", true, false)
	var texts: Array = []
	for label: Label in shown:
		texts.append(label.text)
	_check(texts == ["-", "85"], "the ping column shows '-' until measured, then milliseconds (%s)" % str(texts))
	_check(PANEL.ping_color(30) != PANEL.ping_color(90) and PANEL.ping_color(90) != PANEL.ping_color(200), "ping is green, amber or red by quality")
	PANEL.fill(rows, entries, "me")
	_check(rows.find_child("ReportButton_7", true, false) == null, "no flags without a report callback (not signed in)")
	var many: Array = []
	for index in range(30):
		many.append(_row("p%d" % index, index, index, "", 100 + index))
	PANEL.fill(rows, many, "me", _on_report)
	var flags := 0
	for node in rows.find_children("ReportButton_*", "Button", true, false):
		flags += 1
	_check(flags == PANEL.MAX_ROWS, "the board shows at most %d rows (%d)" % [PANEL.MAX_ROWS, flags])
	PANEL.fill(rows, [], "me")
	_check(rows.get_child_count() == 1, "an empty board shows one hint row")
