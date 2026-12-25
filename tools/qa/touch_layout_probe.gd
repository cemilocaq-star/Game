extends RefCounted
## Builds the real in-game HUD with the phone controls for one screen shape and measures it. Shared by
## tools/qa/audit_touch_layout.gd (prints and screenshots) and tests/test_touch_layout.gd (pass/fail).
## All rectangles are in the HUD's own logical pixels (the phone interface is scaled by ui_scale).

const MAIN_SCRIPT := preload("res://scripts/main.gd")
const PLAYER := preload("res://scripts/player.gd")
const PLATFORM := preload("res://scripts/ui/ui_platform.gd")
const HUD_NAMES := ["VitalsPanel", "ScorePlate", "WeaponCard", "RoundPlate", "SystemBar", "KillFeed"]
## Reference phone: 1080 px tall, 420 dpi; the width follows the aspect ratio.
const PHONE_HEIGHT := 1080.0
const PHONE_DPI := 420.0


static func ensure_actions() -> void:
	for action in ["move_left", "move_right", "move_forward", "move_back", "jump", "slide", "dash", "sprint", "fire", "reload", "throw_grenade", "objective_interact"]:
		if not InputMap.has_action(action):
			InputMap.add_action(action)


## Returns {"view": Rect2, "ui_scale": float, "touch": [{name, rect}], "hud": [{name, rect}], "harness": Node, "player": Node}.
## The caller frees "harness" and "player" when done.
static func measure(tree: SceneTree, aspect: float, safe_inset: Vector2 = Vector2.ZERO) -> Dictionary:
	ensure_actions()
	OS.set_environment("OXENWAR_FORCE_TOUCH", "1")
	var window := Vector2(roundf(PHONE_HEIGHT * aspect), PHONE_HEIGHT)
	# project.godot: canvas_items stretch, aspect "expand", base 1280x720 -> a screen wider than 16:9 keeps 720 logical
	# px of height and gains width; a narrower one (4:3, 3:2 tablets and foldables) keeps 1280 px of width and gains height.
	var logical := Vector2(roundf(maxf(1280.0, 720.0 * aspect)), roundf(maxf(720.0, 1280.0 / aspect)))
	tree.root.size = Vector2i(window)
	var harness := Node3D.new()
	harness.set_script(MAIN_SCRIPT)
	var player = PLAYER.new()
	tree.root.add_child(player)
	harness.set("player", player)
	harness.set("graphics", GraphicsManager.new())
	tree.root.add_child(harness)
	harness.call("_build_hud")
	var ui_root = harness.get("_ui_root")
	ui_root.size = logical
	var scale := PLATFORM.ui_scale(true, PHONE_DPI, window)
	# safe_inset: a notch / rounded corners / gesture bar, in logical pixels of the whole screen.
	var safe := Rect2(safe_inset, logical - safe_inset * 2.0)
	ui_root.force_profile({"touch": true, "dpi": PHONE_DPI, "window": window, "scale": scale, "target": PLATFORM.touch_target(44.0, true, PHONE_DPI, window), "safe_rect": safe})
	for i in range(4):
		await tree.process_frame
	var content: Control = ui_root.content
	var touch: Array = []
	var hud: Array = []
	_collect(content, content, touch, hud)
	# The grenade chip is a tap target that lives inside the weapon card.
	var grenade := harness.get("grenade_button") as Control
	if grenade != null and grenade.is_visible_in_tree():
		var scale_factor := content.get_global_transform_with_canvas().get_scale()
		touch.append({"name": "GrenadeButton", "rect": Rect2((grenade.get_global_rect().position - content.get_global_rect().position) / scale_factor, grenade.get_global_rect().size / scale_factor)})
	return {"view": Rect2(Vector2.ZERO, content.size), "ui_scale": ui_root.ui_scale, "touch": touch, "hud": hud, "harness": harness, "player": player, "ui_root": ui_root}


## The start-up screens (account / guest menu and the lobby panel) cover the HUD before a match begins. Screenshots
## hide them so they show what a player sees while playing. Measurements are not affected.
static func hide_start_screens(tree: SceneTree, harness: Node) -> void:
	var lobby_panel = harness.get("lobby_panel")
	if lobby_panel != null:
		lobby_panel.visible = false
	var stack: Array[Node] = [tree.root]
	while not stack.is_empty():
		var node: Node = stack.pop_back()
		var script: Script = node.get_script()
		if script != null and String(script.resource_path).ends_with("oxenwar_menu.gd"):
			node.set("visible", false)
			continue
		stack.append_array(node.get_children())


static func gap(a: Rect2, b: Rect2) -> float:
	var dx := maxf(maxf(a.position.x - b.end.x, b.position.x - a.end.x), 0.0)
	var dy := maxf(maxf(a.position.y - b.end.y, b.position.y - a.end.y), 0.0)
	return sqrt(dx * dx + dy * dy)


static func edge_margin(rect: Rect2, view: Rect2) -> float:
	return minf(minf(rect.position.x - view.position.x, rect.position.y - view.position.y), minf(view.end.x - rect.end.x, view.end.y - rect.end.y))


static func _is_touch_control(node: Control) -> bool:
	var n := String(node.name)
	return n.begins_with("Touch") or n == "StandoffStyleMovementJoystick" or n.begins_with("Emote")


static func _collect(node: Node, content: Control, touch: Array, hud: Array) -> void:
	for child in node.get_children():
		var control := child as Control
		if control == null or not control.visible:
			continue
		var scale_factor := content.get_global_transform_with_canvas().get_scale()
		var rect := Rect2((control.get_global_rect().position - content.get_global_rect().position) / scale_factor, control.get_global_rect().size / scale_factor)
		if rect.size.x < 1.0 or rect.size.y < 1.0:
			continue
		if _is_touch_control(control):
			touch.append({"name": String(control.name), "rect": rect})
			continue
		if node == content and String(control.name) in HUD_NAMES:
			hud.append({"name": String(control.name), "rect": rect})
		_collect(control, content, touch, hud)
