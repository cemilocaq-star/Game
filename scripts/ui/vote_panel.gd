extends RefCounted
## The next-round vote on the results screen: a countdown and one button per option showing its votes.
## `build` creates the nodes once; `update` refreshes them from the room state (options, counts, own vote,
## seconds left). Pure presentation: main.gd sends the vote (tests/test_vote_panel.gd).

const THEME := preload("res://scripts/ui/ui_theme.gd")
const HUD := preload("res://scripts/ui/game_hud.gd")
const FPS_UI := preload("res://scripts/fps_ui.gd")
const VOTE := preload("res://scripts/map_vote.gd")


## `on_vote` is called with the option index. Returns {root, title, timer, buttons: Array[Button]}.
static func build(parent: Control, on_vote: Callable) -> Dictionary:
	var w: Dictionary = {}
	var card := PanelContainer.new()
	card.name = "NextRoundVote"
	var style := StyleBoxFlat.new()
	style.bg_color = Color(THEME.ACCENT.r, THEME.ACCENT.g, THEME.ACCENT.b, 0.08)
	style.border_color = Color(THEME.ACCENT.r, THEME.ACCENT.g, THEME.ACCENT.b, 0.55)
	style.set_border_width_all(1)
	style.border_width_left = 4
	style.content_margin_left = 16
	style.content_margin_right = 16
	style.content_margin_top = 10
	style.content_margin_bottom = 12
	card.add_theme_stylebox_override("panel", style)
	parent.add_child(card)
	var stack := VBoxContainer.new()
	stack.add_theme_constant_override("separation", 8)
	card.add_child(stack)
	var head := HBoxContainer.new()
	head.alignment = BoxContainer.ALIGNMENT_CENTER
	head.add_theme_constant_override("separation", 10)
	stack.add_child(head)
	w.title = HUD.label(head, "VOTE FOR THE NEXT ROUND", THEME.SIZE_M, THEME.ACCENT, "bold")
	w.timer = HUD.label(head, "", THEME.SIZE_M, THEME.WARM, "bold")
	w.timer.name = "VoteTimer"
	var row := HBoxContainer.new()
	row.name = "VoteOptions"
	row.add_theme_constant_override("separation", 8)
	stack.add_child(row)
	var buttons: Array[Button] = []
	for index in range(VOTE.OPTION_COUNT):
		var button := FPS_UI.button("", "secondary", 56.0, 15)
		button.name = "VoteOption%d" % index
		button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		button.clip_text = true
		button.pressed.connect(func(): on_vote.call(index))
		row.add_child(button)
		buttons.append(button)
	w.buttons = buttons
	w.root = card
	return w


## `options`: [{"map_index", "time_of_day"}], `counts` per option, `my_vote` -1 for none.
static func update(w: Dictionary, options: Array, counts: Array, my_vote: int, seconds_left: float, map_name: String) -> void:
	var timer: Label = w.timer
	timer.text = "%d" % int(ceil(maxf(0.0, seconds_left)))
	var buttons: Array = w.buttons
	for index in range(buttons.size()):
		var button: Button = buttons[index]
		button.visible = index < options.size()
		if index >= options.size():
			continue
		var votes := int(counts[index]) if index < counts.size() else 0
		var tag := "  (YOUR VOTE)" if index == my_vote else ""
		button.text = "%s%s\n%d %s" % [VOTE.option_label(options[index], map_name), tag, votes, "VOTE" if votes == 1 else "VOTES"]
		button.disabled = false
		button.modulate = Color(1.0, 1.0, 1.0, 1.0) if index == my_vote or my_vote < 0 else Color(0.82, 0.86, 0.92, 1.0)
