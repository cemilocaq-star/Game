extends RefCounted
## Builds the in-game HUD into a ScaledRoot's content and returns every widget the game updates.
## main.gd keeps the game logic and connects the handlers; this file is only layout and look.
##
## Layout (logical pixels, anchors keep it right on any aspect ratio). Only what is needed during a fight is
## on screen; everything else lives in the scoreboard or the pause menu.
##   top left      score (and team colour) in one slim plate
##   top centre    round clock (with a second line for an event or the warm-up), place name, objective,
##                 short notices (notice_center.gd)
##   top right     menu (PC) or scoreboard + menu (phone), admin, and the kill feed under them
##   bottom left   health and stamina, small (PC). On touch they move under the score, because the
##                 movement stick lives at the bottom left.
##   bottom centre weapon card: icon, name, money in competitive, grenade chip with its cooldown

const THEME := preload("res://scripts/ui/ui_theme.gd")
const ICONS := preload("res://scripts/ui/ui_icons.gd")
const PLATE := preload("res://scripts/ui/hud_plate.gd")
const BUTTON := preload("res://scripts/ui/icon_button.gd")
const BAR := preload("res://scripts/ui/stat_bar.gd")
const NOTICES := preload("res://scripts/ui/notice_center.gd")

## Width of the clock plate: just the time, or the time with a line under it (event, warm-up).
const CLOCK_NARROW := 176.0
const CLOCK_WIDE := 360.0
const CLOCK_SHORT := 42.0
const CLOCK_TALL := 66.0
const NOTICE_TOP := 150.0


## Phone controls keep this much room from the screen edge and from each other (logical pixels); checked at
## 16:9, 18:9, 19.5:9 and 20:9 by tests/test_touch_layout.gd.
const TOUCH_EDGE := 20.0
const TOUCH_GAP := 12.0
const TOUCH_JOYSTICK_MIN := 164.0
## Kill-feed rows shown on a phone: two whole lines between the top-right buttons and the Jump button, and
## clear of the middle of the view.
const TOUCH_KILL_FEED_ROWS := 2
const TOUCH_KILL_FEED_WIDTH := 340.0


static func label(parent: Control, text: String, size: int, color: Color = THEME.INK, weight: String = "semibold", align: int = HORIZONTAL_ALIGNMENT_LEFT) -> Label:
	var result := Label.new()
	result.text = text
	result.horizontal_alignment = align as HorizontalAlignment
	result.mouse_filter = Control.MOUSE_FILTER_IGNORE
	result.add_theme_font_override("font", THEME.font(weight))
	result.add_theme_font_size_override("font_size", size)
	result.add_theme_color_override("font_color", color)
	result.add_theme_color_override("font_outline_color", Color(0.0, 0.0, 0.0, 0.75))
	result.add_theme_constant_override("outline_size", 3)
	parent.add_child(result)
	return result


## Anchors `control` to a corner/edge point of its parent and gives it an exact box.
## (ax, ay) is the anchor (0..1); `left`/`top` are offsets from it.
static func place(control: Control, ax: float, ay: float, left: float, top: float, width: float, height: float) -> void:
	control.anchor_left = ax
	control.anchor_right = ax
	control.anchor_top = ay
	control.anchor_bottom = ay
	control.offset_left = left
	control.offset_top = top
	control.offset_right = left + width
	control.offset_bottom = top + height


static func plate(parent: Control, plate_name: String, ax: float, ay: float, left: float, top: float, width: float, height: float, accent: Color = THEME.ACCENT) -> Control:
	var result: Control = PLATE.new()
	result.name = plate_name
	result.accent = accent
	place(result, ax, ay, left, top, width, height)
	parent.add_child(result)
	return result


static func button(parent: Control, button_name: String, icon: String, caption: String, key: String, tint: Color, box: Vector2) -> Button:
	var result: Button = BUTTON.new()
	result.name = button_name
	result.icon_name = icon
	result.caption = caption
	result.key_hint = key
	result.tint = tint
	result.custom_minimum_size = box
	result.size = box
	parent.add_child(result)
	return result


## `touch` is true on a phone or tablet; `target` is the smallest comfortable touch size in logical px.
static func build(root: Control, touch: bool, target: float, options: Dictionary) -> Dictionary:
	var w: Dictionary = {}
	var side := maxf(target, 44.0) if touch else 44.0

	# --- top left: score (and the team in team modes), one slim plate ----------------------------
	var score_plate := plate(root, "ScorePlate", 0.0, 0.0, 10.0, 6.0, 168.0, 34.0, THEME.ACCENT)
	var score_icon := ICONS.make("trophy", 18.0, THEME.WARM)
	score_icon.position = Vector2(12.0, 8.0)
	score_plate.add_child(score_icon)
	w.score_label = label(score_plate, "0", THEME.SIZE_M, THEME.INK, "bold")
	w.score_label.position = Vector2(36.0, 4.0)
	w.team_label = label(score_plate, "", THEME.SIZE_S, THEME.MUTED, "bold", HORIZONTAL_ALIGNMENT_RIGHT)
	w.team_label.position = Vector2(90.0, 7.0)
	w.team_label.size = Vector2(68.0, 20.0)
	w.team_label.clip_text = true

	# --- vitals: a small health bar over a thinner stamina bar --------------------------------------
	# Health is the thick green bar with its number; stamina is the thin amber bar underneath. When the
	# stamina runs out the bar turns red and shows where the sprint comes back (main.gd sets `locked`).
	var vitals_width := 172.0
	var vitals_height := 40.0
	var vitals: Control
	if touch:
		# Under the score plate; the movement stick lives at the bottom left.
		vitals = plate(root, "VitalsPanel", 0.0, 0.0, 10.0, 46.0, vitals_width, vitals_height, THEME.OK)
	else:
		vitals = plate(root, "VitalsPanel", 0.0, 1.0, 10.0, -(vitals_height + 10.0), vitals_width, vitals_height, THEME.OK)
	var bar_width := vitals_width - 24.0
	w.health_bar = BAR.new()
	w.health_bar.icon_name = "health"
	w.health_bar.bar_color = THEME.OK
	w.health_bar.bar_fraction = 0.6
	w.health_bar.custom_minimum_size = Vector2(0.0, 16.0)
	w.health_bar.position = Vector2(12.0, 5.0)
	w.health_bar.size = Vector2(bar_width, 18.0)
	vitals.add_child(w.health_bar)
	w.stamina_bar = BAR.new()
	w.stamina_bar.icon_name = "stamina"
	w.stamina_bar.bar_color = THEME.WARM
	w.stamina_bar.low_fraction = -1.0
	w.stamina_bar.segments = 1
	w.stamina_bar.show_number = false
	w.stamina_bar.bar_fraction = 0.5
	w.stamina_bar.custom_minimum_size = Vector2(0.0, 10.0)
	w.stamina_bar.position = Vector2(12.0, 26.0)
	w.stamina_bar.size = Vector2(bar_width, 10.0)
	vitals.add_child(w.stamina_bar)

	# --- top centre: clock, place name, objective, notices -----------------------------------------
	var clock := plate(root, "RoundPlate", 0.5, 0.0, -CLOCK_NARROW * 0.5, 8.0, CLOCK_NARROW, CLOCK_SHORT, THEME.ACCENT)
	var timer_icon := ICONS.make("timer", 22.0, THEME.ACCENT)
	timer_icon.position = Vector2(12.0, 10.0)
	clock.add_child(timer_icon)
	w.round_label = label(clock, "05:00", THEME.SIZE_XL, THEME.INK, "bold", HORIZONTAL_ALIGNMENT_CENTER)
	w.round_label.position = Vector2(0.0, -4.0)
	w.round_label.size = Vector2(clock.size.x, 40.0)
	# The second line only exists while there is something to say (an event is running, or the warm-up).
	w.event_icon = ICONS.make("e_confetti_storm", 20.0, THEME.WARM)
	w.event_icon.position = Vector2(12.0, 41.0)
	clock.add_child(w.event_icon)
	w.event_label = label(clock, "", THEME.SIZE_S, THEME.INK, "bold", HORIZONTAL_ALIGNMENT_CENTER)
	w.event_label.position = Vector2(34.0, 40.0)
	w.event_label.clip_text = true
	w.event_label.visible = false
	w.event_icon.visible = false
	w.event_plate = clock
	w.status_label = label(root, "", THEME.SIZE_XS, THEME.MUTED, "bold", HORIZONTAL_ALIGNMENT_CENTER)
	w.objective_label = label(root, "", THEME.SIZE_M, THEME.WARM, "bold", HORIZONTAL_ALIGNMENT_CENTER)
	w.objective_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	w.objective_label.visible = false
	w.notices = NOTICES.new()
	w.notices.compact = touch
	root.add_child(w.notices)

	# --- top right: system icons + kill feed ------------------------------------------------------
	var system_keys := [
		["ScoreboardButton", "scoreboard", "Scores", "TAB", THEME.ACCENT],
		["ArsenalButton", "arsenal", "Arsenal", "V", THEME.ACCENT],
		["LobbyButton", "lobby", "Lobby", "", THEME.ACCENT],
		["PauseMenuButton", "menu", "Menu", "ESC", THEME.ACCENT],
	]
	if bool(options.get("admin", false)):
		system_keys.append(["AdminButton", "admin", "Admin", "F8", THEME.WARM])
	var box := Vector2(side + 14.0, side + 8.0)
	var gap := 6.0
	# Only Menu stays on a PC screen (scoreboard TAB, arsenal V, and all of them in the pause menu); a phone
	# also keeps Scores. The hidden buttons still exist so the rest of the game talks to the same objects.
	var hidden_buttons := ["ArsenalButton", "LobbyButton"]
	if not touch:
		hidden_buttons.append("ScoreboardButton")
	var shown := 0
	for spec in system_keys:
		if not hidden_buttons.has(str(spec[0])):
			shown += 1
	var total := shown * box.x + (shown - 1) * gap
	var system_bar := Control.new()
	system_bar.name = "SystemBar"
	system_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	place(system_bar, 1.0, 0.0, -(total + 12.0), 8.0, total, box.y)
	root.add_child(system_bar)
	var index := 0
	for spec in system_keys:
		var system_button := button(system_bar, str(spec[0]), str(spec[1]), str(spec[2]), "" if touch else str(spec[3]), spec[4] as Color, box)
		w[str(spec[0])] = system_button
		if hidden_buttons.has(str(spec[0])):
			system_button.visible = false
			continue
		system_button.position = Vector2(index * (box.x + gap), 0.0)
		index += 1
	w.lobby_button = w.LobbyButton
	w.lobby_button.badge = THEME.WARM
	w.kill_feed_container = VBoxContainer.new()
	w.kill_feed_container.name = "KillFeed"
	w.kill_feed_container.mouse_filter = Control.MOUSE_FILTER_IGNORE
	w.kill_feed_container.add_theme_constant_override("separation", 4)
	w.kill_feed_container.alignment = BoxContainer.ALIGNMENT_BEGIN
	place(w.kill_feed_container, 1.0, 0.0, -352.0, 8.0 + box.y + 10.0, 340.0, 190.0)
	var feed_top := 8.0 + box.y + 10.0
	if touch:
		# Under the Emote / Swap buttons (one row of touch targets below the system bar), shorter, clipped.
		var m := maxf(target, 56.0)
		feed_top = m + 26.0 + m + TOUCH_GAP
		place(w.kill_feed_container, 1.0, 0.0, -(TOUCH_KILL_FEED_WIDTH + TOUCH_EDGE), feed_top, TOUCH_KILL_FEED_WIDTH, float(TOUCH_KILL_FEED_ROWS) * 35.0)
		w.kill_feed_container.clip_contents = true
	root.add_child(w.kill_feed_container)

	# The clock grows for its second line, the lines under it follow. On a phone it also has to fit between
	# the score and the buttons, and the notices stay clear of the kill feed. Recalculated after a safe-area
	# or orientation change and whenever the second line appears or goes.
	var arrange := func():
		var chip: bool = w.event_label.visible
		var height := CLOCK_TALL if chip else CLOCK_SHORT
		var width := CLOCK_WIDE if chip else CLOCK_NARROW
		var top := 8.0
		var centre := root.size.x * 0.5
		var x := centre - width * 0.5
		if touch:
			var left := 188.0
			var right := root.size.x - total - 18.0
			if right - left < 150.0:
				# A narrow screen moves the clock under the score plate and the health bar.
				left = 188.0
				right = root.size.x - 12.0
				top = 92.0
			width = minf(width, right - left)
			x = clampf(centre - width * 0.5, left, maxf(left, right - width))
		place(clock, 0.0, 0.0, x, top, width, height)
		w.round_label.size.x = width
		w.event_label.size = Vector2(maxf(0.0, width - 46.0), 22.0)
		timer_icon.visible = width >= 170.0
		var middle := x + width * 0.5
		var status_width := minf(300.0, width)
		place(w.status_label, 0.0, 0.0, middle - status_width * 0.5, top + height + 2.0, status_width, 16.0)
		# The objective line stays between the score / health plates and the right edge; on a small screen
		# it wraps into a second line instead of running under them.
		var left_bound := 188.0 if touch else 8.0
		var objective_half := minf(300.0, minf(middle - left_bound, root.size.x - middle - 8.0))
		var objective_height := 24.0 if objective_half >= 260.0 else 44.0
		place(w.objective_label, 0.0, 0.0, middle - objective_half, top + height + 20.0, objective_half * 2.0, objective_height)
		var notice_top := maxf(NOTICE_TOP if not touch else 0.0, top + height + 24.0 + objective_height)
		var notice_left := 10.0
		var notice_right := root.size.x - 10.0
		if touch:
			notice_right = root.size.x - TOUCH_KILL_FEED_WIDTH - TOUCH_EDGE - 8.0
		var notice_width := minf(520.0, notice_right - notice_left)
		var notice_x := clampf(centre - notice_width * 0.5, notice_left, maxf(notice_left, notice_right - notice_width))
		place(w.notices, 0.0, 0.0, notice_x, notice_top, notice_width, 56.0)
		if touch:
			# A clock that moved down keeps the feed clear of itself.
			w.kill_feed_container.position.y = maxf(feed_top, top + 94.0) if top > 8.0 else feed_top
	root.resized.connect(arrange)
	w.event_label.visibility_changed.connect(arrange)
	arrange.call()

	# --- bottom centre: weapon card ---------------------------------------------------------------
	# On a phone the card is narrower and sits closer to the bottom edge, so the Slide / Reload buttons and the joystick
	# keep at least TOUCH_GAP from it on 4:3 .. 21:9 screens, with and without a notch (tests/test_touch_layout.gd).
	var card_width := 282.0 if touch else 300.0
	var grenade_box := Vector2(side + 6.0, side + 6.0)
	# The grenade chip is a thumb target, so on a phone it keeps TOUCH_EDGE from the bottom of the screen.
	var card_height := maxf(60.0, grenade_box.y + (12.0 if touch else 8.0))
	var card_bottom := TOUCH_EDGE - 6.0 if touch else 12.0
	var text_x := 64.0 if touch else 76.0
	var grenade_margin := 6.0
	var text_width := card_width - text_x - (grenade_box.x + grenade_margin + 2.0)
	var card := plate(root, "WeaponCard", 0.5, 1.0, -card_width * 0.5, -(card_height + card_bottom), card_width, card_height, THEME.WARM)
	w.weapon_icon = ICONS.make("w_assault_rifle", 46.0, THEME.INK)
	w.weapon_icon.position = Vector2(10.0 if touch else 14.0, (card_height - 46.0) * 0.5)
	card.add_child(w.weapon_icon)
	w.equipped_weapon_label = label(card, "ASSAULT RIFLE", THEME.SIZE_M, THEME.INK, "bold")
	w.equipped_weapon_label.position = Vector2(text_x, (card_height - 24.0) * 0.5)
	w.equipped_weapon_label.size = Vector2(text_width, 24.0)
	w.equipped_weapon_label.clip_text = true
	# Money of the competitive match, under the name; other modes have nothing to put there.
	w.money_label = label(card, "", THEME.SIZE_S, THEME.XP, "bold")
	w.money_label.position = Vector2(text_x, card_height * 0.5 + 2.0)
	w.money_label.size = Vector2(text_width, 20.0)
	w.money_label.clip_text = true
	w.money_label.visible = false
	var name_label: Label = w.equipped_weapon_label
	var money: Label = w.money_label
	money.visibility_changed.connect(func():
		name_label.position.y = card_height * 0.5 - 22.0 if money.visible else (card_height - 24.0) * 0.5)
	w.grenade_button = button(card, "GrenadeButton", "grenade", "", "" if touch else "G", THEME.WARM, grenade_box)
	w.grenade_button.position = Vector2(card_width - grenade_box.x - grenade_margin, (card_height - grenade_box.y) * 0.5)

	w.card_clearance = card_bottom + card_height + 10.0

	# --- death banner -----------------------------------------------------------------------------
	w.death_label = label(root, "", THEME.SIZE_XL, THEME.DANGER, "bold", HORIZONTAL_ALIGNMENT_CENTER)
	place(w.death_label, 0.5, 0.5, -300.0, -60.0, 600.0, 60.0)
	w.death_label.visible = false
	return w
