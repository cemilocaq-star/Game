extends RefCounted
## The end-of-match screen: a result banner, five stat tiles for the local player (kills, deaths, score,
## accuracy, damage), a slot for the XP / rank card, the top of the table with icons for the columns and
## one button back to the menu. Same plates, type and icons as the HUD. main.gd fills it with data.

const THEME := preload("res://scripts/ui/ui_theme.gd")
const ICONS := preload("res://scripts/ui/ui_icons.gd")
const HUD := preload("res://scripts/ui/game_hud.gd")
const FPS_UI := preload("res://scripts/fps_ui.gd")

const NAME_COLUMN := 210.0
const NUMBER_COLUMN := 64.0
const MAX_ROWS := 6


## `data`: {title, banner, banner_color, mvp, local: {kills, deaths, score, accuracy, hits, shots, damage,
## received}, standings: [{name, kills, deaths, score, damage_dealt, is_local, team_id}], team_line}.
## Returns {overlay, column, xp_slot, back_button}.
static func build(parent: Node, data: Dictionary) -> Dictionary:
	var w: Dictionary = {}
	var overlay := Control.new()
	overlay.name = "MatchResultsOverlay"
	overlay.z_index = 70
	overlay.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	overlay.mouse_filter = Control.MOUSE_FILTER_STOP
	parent.add_child(overlay)
	w.overlay = overlay
	var dim := ColorRect.new()
	dim.color = Color(0.0, 0.01, 0.03, 0.72)
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	dim.mouse_filter = Control.MOUSE_FILTER_IGNORE
	overlay.add_child(dim)
	var scroll := ScrollContainer.new()
	scroll.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	overlay.add_child(scroll)
	var center := CenterContainer.new()
	center.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	center.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.add_child(center)
	var panel := PanelContainer.new()
	panel.name = "ResultsPanel"
	panel.custom_minimum_size = Vector2(600.0, 0.0)
	var style := StyleBoxFlat.new()
	style.bg_color = THEME.PANEL_DEEP
	var accent: Color = data.get("banner_color", THEME.ACCENT)
	style.border_color = accent
	style.set_border_width_all(1)
	style.border_width_top = 4
	style.shadow_color = Color(accent.r, accent.g, accent.b, 0.18)
	style.shadow_size = 20
	style.content_margin_left = 26
	style.content_margin_right = 26
	style.content_margin_top = 18
	style.content_margin_bottom = 20
	panel.add_theme_stylebox_override("panel", style)
	center.add_child(panel)
	var column := VBoxContainer.new()
	column.name = "ResultsColumn"
	column.add_theme_constant_override("separation", 10)
	panel.add_child(column)
	w.column = column

	var title_row := HBoxContainer.new()
	title_row.alignment = BoxContainer.ALIGNMENT_CENTER
	title_row.add_theme_constant_override("separation", 12)
	column.add_child(title_row)
	title_row.add_child(ICONS.make("trophy", 34.0, THEME.WARM))
	HUD.label(title_row, str(data.get("title", "MATCH RESULTS")), THEME.SIZE_XL, THEME.INK, "bold")

	var banner := HUD.label(column, str(data.get("banner", "")), THEME.SIZE_L, accent, "bold", HORIZONTAL_ALIGNMENT_CENTER)
	banner.name = "ResultBanner"
	var mvp_row := HBoxContainer.new()
	mvp_row.alignment = BoxContainer.ALIGNMENT_CENTER
	mvp_row.add_theme_constant_override("separation", 8)
	column.add_child(mvp_row)
	mvp_row.add_child(ICONS.make("crown", 22.0, THEME.WARM))
	var mvp := HUD.label(mvp_row, "MVP  •  %s" % str(data.get("mvp", "")), THEME.SIZE_M, THEME.WARM, "bold")
	mvp.name = "MvpLabel"

	var local: Dictionary = data.get("local", {})
	var tiles := HBoxContainer.new()
	tiles.name = "StatTiles"
	tiles.add_theme_constant_override("separation", 8)
	column.add_child(tiles)
	_tile(tiles, "kill", str(int(local.get("kills", 0))), "KILLS", THEME.DANGER)
	_tile(tiles, "death", str(int(local.get("deaths", 0))), "DEATHS", THEME.MUTED)
	_tile(tiles, "trophy", str(int(local.get("score", 0))), "SCORE", THEME.WARM)
	_tile(tiles, "aim", "%.0f%%" % float(local.get("accuracy", 0.0)), "ACCURACY", THEME.OK)
	_tile(tiles, "damage", "%.0f" % float(local.get("damage", 0.0)), "DAMAGE", THEME.ACCENT)

	w.xp_slot = VBoxContainer.new()
	w.xp_slot.name = "XpSlot"
	column.add_child(w.xp_slot)

	var standings: Array = data.get("standings", [])
	var table := _table(standings)
	column.add_child(table)

	var team_line := str(data.get("team_line", ""))
	if not team_line.is_empty():
		var teams := HUD.label(column, team_line, THEME.SIZE_S, THEME.MUTED, "semibold", HORIZONTAL_ALIGNMENT_CENTER)
		teams.name = "TeamLine"

	# The next-round vote is added here by the game when the server opens one.
	w.vote_slot = VBoxContainer.new()
	w.vote_slot.name = "VoteSlot"
	column.add_child(w.vote_slot)

	var back := FPS_UI.button("BACK TO MENU", "primary", 52.0, 18)
	back.name = "BackToMenuButton"
	back.icon = ICONS.texture("leave")
	back.add_theme_constant_override("icon_max_width", 22)
	for icon_state in ["icon_normal_color", "icon_hover_color", "icon_pressed_color", "icon_focus_color"]:
		back.add_theme_color_override(icon_state, FPS_UI.DARK_TEXT)
	back.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	back.custom_minimum_size.x = 240.0
	column.add_child(back)
	w.back_button = back
	return w


static func _tile(parent: Control, icon: String, value: String, caption: String, tint: Color) -> void:
	var tile := PanelContainer.new()
	tile.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var style := StyleBoxFlat.new()
	style.bg_color = Color(tint.r, tint.g, tint.b, 0.10)
	style.border_color = Color(tint.r, tint.g, tint.b, 0.55)
	style.border_width_bottom = 3
	style.content_margin_left = 6
	style.content_margin_right = 6
	style.content_margin_top = 8
	style.content_margin_bottom = 6
	tile.add_theme_stylebox_override("panel", style)
	parent.add_child(tile)
	var stack := VBoxContainer.new()
	stack.add_theme_constant_override("separation", 2)
	tile.add_child(stack)
	var icon_row := CenterContainer.new()
	icon_row.add_child(ICONS.make(icon, 22.0, tint))
	stack.add_child(icon_row)
	var number := HUD.label(stack, value, THEME.SIZE_L, THEME.INK, "bold", HORIZONTAL_ALIGNMENT_CENTER)
	number.name = "Value_" + caption
	HUD.label(stack, caption, THEME.SIZE_XS, THEME.MUTED, "bold", HORIZONTAL_ALIGNMENT_CENTER)


static func _header_cell(parent: Control, icon: String, tint: Color) -> void:
	var cell := CenterContainer.new()
	cell.custom_minimum_size = Vector2(NUMBER_COLUMN, 22.0)
	cell.add_child(ICONS.make(icon, 18.0, tint))
	parent.add_child(cell)


## Rank, name (team stripe), kills, deaths, score, damage for the top players. The local row is lit.
static func _table(standings: Array) -> VBoxContainer:
	var table := VBoxContainer.new()
	table.name = "ResultsTable"
	table.add_theme_constant_override("separation", 3)
	var header := HBoxContainer.new()
	header.add_theme_constant_override("separation", 0)
	table.add_child(header)
	var player_title := HUD.label(header, "PLAYER", THEME.SIZE_XS, THEME.FAINT, "bold")
	player_title.custom_minimum_size = Vector2(NAME_COLUMN + 34.0, 22.0)
	_header_cell(header, "kill", THEME.DANGER)
	_header_cell(header, "death", THEME.MUTED)
	_header_cell(header, "trophy", THEME.WARM)
	_header_cell(header, "damage", THEME.ACCENT)
	var rule := ColorRect.new()
	rule.color = Color(THEME.ACCENT_DIM.r, THEME.ACCENT_DIM.g, THEME.ACCENT_DIM.b, 0.6)
	rule.custom_minimum_size = Vector2(0.0, 1.0)
	table.add_child(rule)
	for index in range(mini(MAX_ROWS, standings.size())):
		var entry: Dictionary = standings[index]
		var is_local := bool(entry.get("is_local", false))
		var row_panel := PanelContainer.new()
		row_panel.name = "ResultRow_%d" % (index + 1)
		var style := StyleBoxFlat.new()
		style.bg_color = Color(THEME.ACCENT.r, THEME.ACCENT.g, THEME.ACCENT.b, 0.16) if is_local else Color(1.0, 1.0, 1.0, 0.03 if index % 2 == 0 else 0.0)
		var team_id := str(entry.get("team_id", ""))
		if team_id == "red" or team_id == "blue":
			style.border_width_left = 3
			style.border_color = THEME.team_color(team_id)
		style.content_margin_left = 6
		style.content_margin_right = 6
		style.content_margin_top = 4
		style.content_margin_bottom = 4
		row_panel.add_theme_stylebox_override("panel", style)
		table.add_child(row_panel)
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 0)
		row_panel.add_child(row)
		var rank := HUD.label(row, str(index + 1), THEME.SIZE_M, THEME.WARM if index == 0 else THEME.MUTED, "bold", HORIZONTAL_ALIGNMENT_CENTER)
		rank.custom_minimum_size = Vector2(34.0, 0.0)
		var tone: Color = THEME.INK if is_local else Color("#AFC4D4")
		var name_label := HUD.label(row, str(entry.get("name", "")), THEME.SIZE_M, tone, "bold")
		name_label.custom_minimum_size = Vector2(NAME_COLUMN, 0.0)
		name_label.clip_text = true
		var values := [int(entry.get("kills", 0)), int(entry.get("deaths", 0)), int(entry.get("score", 0)), int(round(float(entry.get("damage_dealt", 0.0))))]
		for value in values:
			var cell := HUD.label(row, str(value), THEME.SIZE_M, tone, "semibold", HORIZONTAL_ALIGNMENT_CENTER)
			cell.custom_minimum_size = Vector2(NUMBER_COLUMN, 0.0)
	return table
