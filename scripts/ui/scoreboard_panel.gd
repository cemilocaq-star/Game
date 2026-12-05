extends RefCounted
## The match scoreboard: a plate with a column header (kills, deaths, score as icons) and one row per
## player. The local player's row is highlighted.

const THEME := preload("res://scripts/ui/ui_theme.gd")
const ICONS := preload("res://scripts/ui/ui_icons.gd")
const HUD := preload("res://scripts/ui/game_hud.gd")

const NAME_COLUMN := 210.0
const NUMBER_COLUMN := 64.0
const PING_COLUMN := 52.0
const REPORT_COLUMN := 64.0
const MAX_ROWS := 16


static func _header_cell(parent: Container, icon: String, tint: Color) -> void:
	var cell := CenterContainer.new()
	cell.custom_minimum_size = Vector2(NUMBER_COLUMN, 22.0)
	cell.add_child(ICONS.make(icon, 20.0, tint))
	parent.add_child(cell)


static func build(root: Control) -> Dictionary:
	var w: Dictionary = {}
	var height := minf(440.0, maxf(root.size.y - 24.0, 240.0))
	var panel: Control = HUD.plate(root, "MatchScoreboard", 0.5, 0.5, -310.0, -height * 0.5, 620.0, height, THEME.ACCENT)
	panel.fill = THEME.PANEL_DEEP
	panel.visible = false
	panel.z_index = 22
	w.panel = panel
	var margin := MarginContainer.new()
	margin.set_anchors_preset(Control.PRESET_FULL_RECT)
	margin.add_theme_constant_override("margin_left", 20)
	margin.add_theme_constant_override("margin_right", 20)
	margin.add_theme_constant_override("margin_top", 14)
	margin.add_theme_constant_override("margin_bottom", 14)
	margin.mouse_filter = Control.MOUSE_FILTER_IGNORE
	panel.add_child(margin)
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 6)
	column.mouse_filter = Control.MOUSE_FILTER_IGNORE
	margin.add_child(column)
	var title_row := HBoxContainer.new()
	title_row.add_theme_constant_override("separation", 10)
	column.add_child(title_row)
	title_row.add_child(ICONS.make("scoreboard", 30.0, THEME.ACCENT))
	HUD.label(title_row, "SCOREBOARD", THEME.SIZE_L, THEME.INK, "bold")
	w.local_stats = HUD.label(column, "", THEME.SIZE_S, THEME.MUTED, "semibold")
	var header := HBoxContainer.new()
	header.add_theme_constant_override("separation", 0)
	column.add_child(header)
	var player_title := HUD.label(header, "PLAYER", THEME.SIZE_XS, THEME.FAINT, "bold")
	player_title.custom_minimum_size = Vector2(NAME_COLUMN + 34.0, 22.0)
	_header_cell(header, "kill", THEME.DANGER)
	_header_cell(header, "death", THEME.MUTED)
	_header_cell(header, "trophy", THEME.WARM)
	var ping_title := HUD.label(header, "PING", THEME.SIZE_XS, THEME.FAINT, "bold", HORIZONTAL_ALIGNMENT_CENTER)
	ping_title.custom_minimum_size = Vector2(PING_COLUMN, 22.0)
	var report_title := HUD.label(header, "", THEME.SIZE_XS, THEME.FAINT, "bold", HORIZONTAL_ALIGNMENT_CENTER)
	report_title.custom_minimum_size = Vector2(REPORT_COLUMN, 22.0)
	var rule := ColorRect.new()
	rule.color = Color(THEME.ACCENT_DIM.r, THEME.ACCENT_DIM.g, THEME.ACCENT_DIM.b, 0.6)
	rule.custom_minimum_size = Vector2(0.0, 1.0)
	column.add_child(rule)
	# Sixteen players do not fit a short phone screen, so the rows scroll.
	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	column.add_child(scroll)
	w.rows = VBoxContainer.new()
	w.rows.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	w.rows.add_theme_constant_override("separation", 3)
	scroll.add_child(w.rows)
	w.hint = HUD.label(column, "", THEME.SIZE_XS, THEME.FAINT, "semibold", HORIZONTAL_ALIGNMENT_CENTER)
	return w


## Order for display: in team modes each team is a block (the leading team first, players best first
## inside it); otherwise one list. Returns [{"header": String, "team": String, "entries": Array}].
## Pure, so the grouping is unit-tested (tests/test_scoreboard_panel.gd).
static func sections(entries: Array) -> Array[Dictionary]:
	var best_first := func(a: Dictionary, b: Dictionary) -> bool:
		if int(a.get("kills", 0)) == int(b.get("kills", 0)):
			return int(a.get("score", 0)) > int(b.get("score", 0))
		return int(a.get("kills", 0)) > int(b.get("kills", 0))
	var teams := {}
	var teamless: Array = []
	for entry: Dictionary in entries:
		var team := str(entry.get("team_id", ""))
		if team == "red" or team == "blue":
			if not teams.has(team):
				teams[team] = []
			(teams[team] as Array).append(entry)
		else:
			teamless.append(entry)
	var result: Array[Dictionary] = []
	if teams.is_empty():
		teamless.sort_custom(best_first)
		result.append({"header": "", "team": "", "entries": teamless})
		return result
	var order: Array = teams.keys()
	var totals := {}
	for team in order:
		(teams[team] as Array).sort_custom(best_first)
		var total := 0
		for entry: Dictionary in teams[team]:
			total += int(entry.get("kills", 0))
		totals[team] = total
	order.sort_custom(func(a, b) -> bool:
		if totals[a] == totals[b]:
			return str(a) < str(b)
		return int(totals[a]) > int(totals[b])
	)
	for team in order:
		result.append({"header": "%s  •  %d KILLS" % [str(team).to_upper(), int(totals[team])], "team": str(team), "entries": teams[team]})
	if not teamless.is_empty():
		teamless.sort_custom(best_first)
		result.append({"header": "NO TEAM", "team": "", "entries": teamless})
	return result


## `entries`: [{"name", "kills", "deaths", "score", "team_id", "peer_id", "is_local"}].
## `on_report` (optional) is called with (peer_id, player_name, button) when a report flag is pressed;
## the flag is not shown for the local player or for rows without a peer id.
static func fill(rows: VBoxContainer, entries: Array, local_name: String, on_report: Callable = Callable()) -> void:
	for child in rows.get_children():
		rows.remove_child(child)
		child.queue_free()
	if entries.is_empty():
		var empty := HUD.label(rows, "No players on the board yet", THEME.SIZE_S, THEME.FAINT, "semibold", HORIZONTAL_ALIGNMENT_CENTER)
		empty.custom_minimum_size = Vector2(0.0, 40.0)
		return
	var shown := 0
	for section in sections(entries):
		if shown >= MAX_ROWS:
			break
		var team := str(section.team)
		if not str(section.header).is_empty():
			var title := HUD.label(rows, str(section.header), THEME.SIZE_S, THEME.team_color(team) if not team.is_empty() else THEME.MUTED, "bold")
			title.custom_minimum_size = Vector2(0.0, 24.0)
		var index := 0
		for entry: Dictionary in section.entries:
			if shown >= MAX_ROWS:
				break
			_add_row(rows, entry, index, local_name, team, on_report)
			index += 1
			shown += 1


## "42" for a known round trip, "-" before the first measurement.
static func ping_text(ms: int) -> String:
	return "-" if ms <= 0 else str(ms)


static func ping_color(ms: int) -> Color:
	if ms <= 0:
		return THEME.FAINT
	if ms < 70:
		return THEME.OK
	if ms < 130:
		return THEME.WARM
	return THEME.DANGER


static func _add_row(rows: VBoxContainer, entry: Dictionary, index: int, local_name: String, team: String, on_report: Callable) -> void:
	var is_local := bool(entry.get("is_local", str(entry.name) == local_name))
	var row_panel := PanelContainer.new()
	var style := StyleBoxFlat.new()
	style.bg_color = Color(THEME.ACCENT.r, THEME.ACCENT.g, THEME.ACCENT.b, 0.16) if is_local else Color(1.0, 1.0, 1.0, 0.03 if index % 2 == 0 else 0.0)
	style.set_corner_radius_all(3)
	style.content_margin_left = 6
	style.content_margin_right = 6
	style.content_margin_top = 4
	style.content_margin_bottom = 4
	if not team.is_empty():
		style.border_color = THEME.team_color(team)
		style.border_width_left = 3
	row_panel.add_theme_stylebox_override("panel", style)
	rows.add_child(row_panel)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 0)
	row_panel.add_child(row)
	var rank_color := THEME.WARM if index == 0 else THEME.MUTED
	var rank := HUD.label(row, str(index + 1), THEME.SIZE_M, rank_color, "bold", HORIZONTAL_ALIGNMENT_CENTER)
	rank.custom_minimum_size = Vector2(34.0, 0.0)
	var name_label := HUD.label(row, str(entry.name), THEME.SIZE_M, THEME.INK if is_local else Color("#AFC4D4"), "bold")
	name_label.custom_minimum_size = Vector2(NAME_COLUMN, 0.0)
	name_label.clip_text = true
	for key in ["kills", "deaths", "score"]:
		var cell := HUD.label(row, str(int(entry[key])), THEME.SIZE_M, THEME.INK if is_local else Color("#AFC4D4"), "semibold", HORIZONTAL_ALIGNMENT_CENTER)
		cell.custom_minimum_size = Vector2(NUMBER_COLUMN, 0.0)
	var ping := int(entry.get("ping", 0))
	var ping_label := HUD.label(row, ping_text(ping), THEME.SIZE_S, ping_color(ping), "semibold", HORIZONTAL_ALIGNMENT_CENTER)
	ping_label.name = "Ping"
	ping_label.custom_minimum_size = Vector2(PING_COLUMN, 0.0)
	var peer_id := int(entry.get("peer_id", 0))
	if on_report.is_valid() and not is_local and peer_id > 0:
		var flag := Button.new()
		flag.name = "ReportButton_%d" % peer_id
		flag.text = "REPORT"
		flag.add_theme_font_size_override("font_size", 11)
		flag.tooltip_text = "Report " + str(entry.name)
		flag.focus_mode = Control.FOCUS_NONE
		flag.flat = true
		flag.custom_minimum_size = Vector2(REPORT_COLUMN, 30.0)
		flag.add_theme_color_override("font_color", THEME.MUTED)
		flag.pressed.connect(func(): on_report.call(peer_id, str(entry.name), flag))
		row.add_child(flag)
	else:
		var spacer := Control.new()
		spacer.custom_minimum_size = Vector2(REPORT_COLUMN, 0.0)
		row.add_child(spacer)
