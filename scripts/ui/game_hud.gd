extends RefCounted
## Builds the in-game HUD into a ScaledRoot's content and returns every widget the game updates.
## main.gd keeps the game logic and connects the handlers; this file is only layout and look.
##
## Layout (logical pixels, anchors keep it right on any aspect ratio):
##   top left      score, team, level and XP in one slim plate
##   top centre    round clock, event chip, objective, kill streak
##   top right     system icons (scoreboard, arsenal, lobby, menu, admin) and the kill feed under them
##   bottom left   health and stamina, small (PC). On touch they move under the score, because the
##                 movement stick lives at the bottom left.
##   bottom centre weapon card: icon, name, role, mastery, grenade chip with its cooldown

const THEME := preload("res://scripts/ui/ui_theme.gd")
const ICONS := preload("res://scripts/ui/ui_icons.gd")
const PLATE := preload("res://scripts/ui/hud_plate.gd")
const BUTTON := preload("res://scripts/ui/icon_button.gd")
const BAR := preload("res://scripts/ui/stat_bar.gd")


## Phone controls keep this much room from the screen edge and from each other (logical pixels); checked at
## 16:9, 18:9, 19.5:9 and 20:9 by tests/test_touch_layout.gd.
const TOUCH_EDGE := 20.0
const TOUCH_GAP := 12.0
const TOUCH_JOYSTICK_MIN := 164.0
## Kill-feed rows shown on a phone: three fit between the top-right buttons and the Jump button.
const TOUCH_KILL_FEED_ROWS := 3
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

	# --- top left: score, level and team (one slim plate) ----------------------------------------
	var score_plate := plate(root, "ScorePlate", 0.0, 0.0, 10.0, 6.0, 208.0, 52.0, THEME.ACCENT)
	var score_icon := ICONS.make("trophy", 18.0, THEME.WARM)
	score_icon.position = Vector2(12.0, 5.0)
	score_plate.add_child(score_icon)
	w.score_label = label(score_plate, "SCORE 0000", THEME.SIZE_M, THEME.INK, "bold")
	w.score_label.position = Vector2(34.0, 0.0)
	w.team_label = label(score_plate, "TEAM FREE", THEME.SIZE_XS, THEME.MUTED, "bold", HORIZONTAL_ALIGNMENT_RIGHT)
	w.team_label.position = Vector2(114.0, 3.0)
	w.team_label.size = Vector2(84.0, 18.0)
	w.team_label.clip_text = true
	w.level_label = label(score_plate, "LEVEL 1", THEME.SIZE_XS, THEME.MUTED)
	w.level_label.position = Vector2(12.0, 22.0)
	w.xp_bar = BAR.new()
	w.xp_bar.show_icon = false
	w.xp_bar.bar_color = THEME.XP
	w.xp_bar.show_number = false
	w.xp_bar.segments = 1
	w.xp_bar.bar_fraction = 1.0
	w.xp_bar.low_fraction = -1.0
	w.xp_bar.maximum = 100.0
	w.xp_bar.trail_enabled = false
	w.xp_bar.value = 0.0
	w.xp_bar._trail = 0.0
	w.xp_bar.custom_minimum_size = Vector2(0.0, 4.0)
	w.xp_bar.position = Vector2(12.0, 42.0)
	w.xp_bar.size = Vector2(184.0, 4.0)
	score_plate.add_child(w.xp_bar)

	# --- vitals: a small health bar over a thinner stamina bar --------------------------------------
	# Health is the thick green bar with its number; stamina is the thin amber bar underneath. When the
	# stamina runs out the bar turns red and shows where the sprint comes back (main.gd sets `locked`).
	var vitals_width := 172.0
	var vitals_height := 40.0
	var vitals: Control
	if touch:
		# Under the score plate; the movement stick lives at the bottom left.
		vitals = plate(root, "VitalsPanel", 0.0, 0.0, 10.0, 62.0, vitals_width, vitals_height, THEME.OK)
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

	# --- top centre: clock, event chip, objective, streak -----------------------------------------
	var clock := plate(root, "RoundPlate", 0.5, 0.0, -170.0, 8.0, 340.0, 70.0, THEME.ACCENT)
	var timer_icon := ICONS.make("timer", 24.0, THEME.ACCENT)
	timer_icon.position = Vector2(14.0, 8.0)
	clock.add_child(timer_icon)
	w.round_label = label(clock, "05:00", THEME.SIZE_XL, THEME.INK, "bold", HORIZONTAL_ALIGNMENT_CENTER)
	w.round_label.position = Vector2(0.0, -4.0)
	w.round_label.size = Vector2(clock.size.x, 40.0)
	w.event_icon = ICONS.make("e_confetti_storm", 22.0, THEME.WARM)
	w.event_icon.position = Vector2(14.0, 42.0)
	clock.add_child(w.event_icon)
	w.event_label = label(clock, "NEXT EVENT", THEME.SIZE_S, THEME.INK, "bold")
	w.event_label.position = Vector2(44.0, 41.0)
	w.event_label.size = Vector2(clock.size.x - 58.0, 22.0)
	w.event_label.clip_text = true
	w.event_plate = clock
	w.status_label = label(root, "PARKOUR ARENA", THEME.SIZE_XS, THEME.MUTED, "bold", HORIZONTAL_ALIGNMENT_CENTER)
	place(w.status_label, 0.5, 0.0, -170.0, 82.0, 340.0, 16.0)
	w.objective_label = label(root, "HILL NEUTRAL", THEME.SIZE_M, THEME.WARM, "bold", HORIZONTAL_ALIGNMENT_CENTER)
	place(w.objective_label, 0.5, 0.0, -300.0, 100.0, 600.0, 24.0)
	w.objective_label.visible = false
	w.killstreak_label = label(root, "", THEME.SIZE_L, THEME.WARM, "bold", HORIZONTAL_ALIGNMENT_CENTER)
	place(w.killstreak_label, 0.5, 0.0, -300.0, 128.0, 600.0, 32.0)
	w.killstreak_label.visible = false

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
	# On a phone only Scores and Menu stay on screen (the Arsenal and Lobby shortcuts live in the pause
	# menu); the two hidden buttons still exist so the rest of the game talks to the same objects.
	var phone_hidden := ["ArsenalButton", "LobbyButton"]
	var shown := 0
	for spec in system_keys:
		if not (touch and phone_hidden.has(str(spec[0]))):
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
		if touch and phone_hidden.has(str(spec[0])):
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
		place(w.kill_feed_container, 1.0, 0.0, -(TOUCH_KILL_FEED_WIDTH + TOUCH_EDGE), feed_top, TOUCH_KILL_FEED_WIDTH, float(TOUCH_KILL_FEED_ROWS) * 24.0)
		w.kill_feed_container.clip_contents = true
	root.add_child(w.kill_feed_container)

	# Fit the timer into the space between score and navigation on small screens.
	# It must be recalculated after safe-area or orientation changes.
	if touch:
		var arrange_clock := func():
			var left := 228.0
			var right := root.size.x - total - 18.0
			var width := right - left
			var top := 8.0
			if width < 150.0:
				width = minf(240.0, maxf(150.0, root.size.x - left - 12.0))
				top = 92.0
			place(clock, 0.0, 0.0, left, top, width, 70.0)
			w.round_label.size.x = width
			w.event_label.size.x = maxf(0.0, width - 58.0)
			timer_icon.visible = width >= 200.0
			place(w.status_label, 0.0, 0.0, left, top + 74.0, width, 16.0)
			place(w.objective_label, 0.0, 0.0, left, top + 94.0, width, 24.0)
			place(w.killstreak_label, 0.0, 0.0, left, top + 122.0, width, 32.0)
			# A narrow screen moves the clock under the score plate; the feed then stays clear of it.
			w.kill_feed_container.position.y = maxf(feed_top, top + 94.0) if top > 8.0 else feed_top
		root.resized.connect(arrange_clock)
		arrange_clock.call()

	# --- bottom centre: weapon card ---------------------------------------------------------------
	# On a phone the card is narrower and sits closer to the bottom edge, so the Slide / Reload buttons and the joystick
	# keep at least TOUCH_GAP from it on 4:3 .. 21:9 screens, with and without a notch (tests/test_touch_layout.gd).
	var card_width := 282.0 if touch else 384.0
	var card_height := 84.0
	var card_bottom := 8.0 if touch else 12.0
	var text_x := 64.0 if touch else 82.0
	var grenade_box := Vector2(side + 6.0, side + 6.0)
	var grenade_margin := 6.0 if touch else 10.0
	var text_width := card_width - text_x - (grenade_box.x + grenade_margin + 2.0)
	var card := plate(root, "WeaponCard", 0.5, 1.0, -card_width * 0.5, -(card_height + card_bottom), card_width, card_height, THEME.WARM)
	w.weapon_icon = ICONS.make("w_assault_rifle", 50.0 if touch else 58.0, THEME.INK)
	w.weapon_icon.position = Vector2(10.0 if touch else 14.0, 17.0 if touch else 13.0)
	card.add_child(w.weapon_icon)
	w.equipped_weapon_label = label(card, "ASSAULT RIFLE", THEME.SIZE_M, THEME.INK, "bold")
	w.equipped_weapon_label.position = Vector2(text_x, 6.0)
	w.equipped_weapon_label.size = Vector2(text_width, 24.0)
	w.equipped_weapon_label.clip_text = true
	w.weapon_role_label = label(card, "", THEME.SIZE_XS, THEME.WARM, "bold")
	w.weapon_role_label.position = Vector2(text_x, 30.0)
	w.weapon_role_label.size = Vector2(text_width, 18.0)
	w.weapon_role_label.clip_text = true
	w.weapon_mastery_label = label(card, "FIREARMS LEVEL 0  •  GRENADE LEVEL 0", THEME.SIZE_XS, THEME.XP, "bold")
	w.weapon_mastery_label.position = Vector2(text_x, 52.0)
	w.weapon_mastery_label.size = Vector2(text_width, 18.0)
	w.weapon_mastery_label.clip_text = true
	w.weapon_mastery_label.visible = not touch
	w.grenade_button = button(card, "GrenadeButton", "grenade", "", "" if touch else "G", THEME.WARM, grenade_box)
	w.grenade_button.position = Vector2(card_width - grenade_box.x - grenade_margin, (card_height - grenade_box.y) * 0.5)

	# --- death banner -----------------------------------------------------------------------------
	w.death_label = label(root, "", THEME.SIZE_XL, THEME.DANGER, "bold", HORIZONTAL_ALIGNMENT_CENTER)
	place(w.death_label, 0.5, 0.5, -300.0, -60.0, 600.0, 60.0)
	w.death_label.visible = false
	return w
