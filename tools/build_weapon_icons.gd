extends SceneTree
## Renders assets/ui/icons/w_<id>.png: a white side silhouette of each catalog weapon on transparent,
## tinted in the game like every other icon. Rendered from the weapon models themselves so an icon can
## never show a different gun than the one the player holds.
## Usage (needs a display): xvfb-run godot --path . --rendering-driver opengl3 --script tools/build_weapon_icons.gd

const CATALOG := preload("res://scripts/weapon_catalog.gd")
const MODEL := preload("res://scripts/weapon_model.gd")
const OUT := "res://assets/ui/icons/"
const WIDTH := 320
const HEIGHT := 160

func _initialize() -> void:
	call_deferred("_run")

func _white(node: Node) -> void:
	for child in node.find_children("*", "MeshInstance3D", true, false):
		var material := StandardMaterial3D.new()
		material.albedo_color = Color.WHITE
		material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		(child as MeshInstance3D).material_override = material

func _run() -> void:
	root.size = Vector2i(WIDTH * 2, HEIGHT * 2)
	root.transparent_bg = true
	for id in CATALOG.ORDER:
		var world := Node3D.new()
		root.add_child(world)
		var weapon := MODEL.build(id)
		_white(weapon)
		world.add_child(weapon)
		var camera := Camera3D.new()
		camera.projection = Camera3D.PROJECTION_ORTHOGONAL
		camera.size = 0.8
		camera.far = 30.0
		world.add_child(camera)
		# Looking along -X, the screen's right is -Z: the muzzle (at -Z) ends up on the right. The camera
		# is centred on the middle of the weapon (the grip sits at the origin).
		var length := float(CATALOG.data(id).length)
		var grip_x: float = CATALOG.data(id).grip.x
		camera.position = Vector3(8.0, 0.0, length * (2.0 * grip_x - 1.0) * 0.5)
		camera.rotation_degrees = Vector3(0, 90, 0)
		await process_frame
		await process_frame
		await RenderingServer.frame_post_draw
		var image := root.get_texture().get_image()
		image.convert(Image.FORMAT_RGBA8)
		var used := image.get_used_rect()
		if used.size.x == 0:
			push_error("Empty icon for " + id)
			quit(1)
			return
		var cropped := image.get_region(used)
		# Fit into WIDTH x HEIGHT keeping the aspect, centred, with a small margin.
		var fit := minf(float(WIDTH - 16) / cropped.get_width(), float(HEIGHT - 16) / cropped.get_height())
		cropped.resize(maxi(1, int(cropped.get_width() * fit)), maxi(1, int(cropped.get_height() * fit)), Image.INTERPOLATE_LANCZOS)
		var canvas := Image.create(WIDTH, HEIGHT, false, Image.FORMAT_RGBA8)
		canvas.fill(Color(1, 1, 1, 0))
		canvas.blit_rect(cropped, Rect2i(Vector2i.ZERO, cropped.get_size()), Vector2i((WIDTH - cropped.get_width()) / 2, (HEIGHT - cropped.get_height()) / 2))
		var path := ProjectSettings.globalize_path(OUT + "w_" + id + ".png")
		canvas.save_png(path)
		print("ICON " + path)
		world.queue_free()
		await process_frame
	quit(0)
