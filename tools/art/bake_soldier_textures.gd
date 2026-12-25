extends SceneTree
## Bakes the PBR texture atlas of every soldier look to assets/characters/soldier/<look>_{albedo,normal,rm}.png.
## The game loads these files; soldier_textures.gd is the one implementation (also the runtime fallback).
##   godot --headless --path . --script tools/art/bake_soldier_textures.gd
## Afterwards run `godot --headless --path . --import` so the editor imports the new files.

const SOLDIER := preload("res://scripts/soldier_builder.gd")
const TEXTURES := preload("res://scripts/soldier_textures.gd")


func _initialize() -> void:
	var out := ProjectSettings.globalize_path(SOLDIER.TEXTURE_DIR)
	DirAccess.make_dir_recursive_absolute(out)
	for look: String in SOLDIER.LOOKS:
		var started := Time.get_ticks_msec()
		var baked: Dictionary = TEXTURES.bake(look, SOLDIER.STYLES[look])
		for kind: String in ["albedo", "normal", "rm"]:
			var image: Image = baked[kind]
			var path := out.path_join("%s_%s.png" % [look, kind])
			var error := image.save_png(path)
			print("BAKED %s %dx%d -> %s (%s)" % [kind, image.get_width(), image.get_height(), path.get_file(), "ok" if error == OK else "ERROR %d" % error])
		print("  %s took %d ms" % [look, Time.get_ticks_msec() - started])
	quit(0)
