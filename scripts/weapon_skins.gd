extends RefCounted
## Weapon skins: cosmetic looks for the guns. They change colours and finish only, never the weapon's
## numbers. A skin is unlocked by career XP (the rank tiers in main.gd: bronze 0, silver 500, gold 1500,
## platinum 3500, diamond 7000, master 12000), and the server checks that before it tells other players.
##
## The gun models have flat colours per part (named materials: Metal, DarkMetal, LightMetal, Black, Wood,
## DarkWood, Glass). A skin recolours the metal and the wood; glass (scopes) is left alone. Patterns come
## from shaders/weapon_skin.gdshader.

const SHADER_PATH := "res://shaders/weapon_skin.gdshader"
const NONE := ""
const MAX_SKIN_ID_LENGTH := 24

const RARITY_COMMON := "common"
const RARITY_RARE := "rare"
const RARITY_EPIC := "epic"
const RARITY_LEGENDARY := "legendary"
const RARITY_COLORS := {
	RARITY_COMMON: Color("#B9C5D1"), RARITY_RARE: Color("#4FA8FF"),
	RARITY_EPIC: Color("#B070FF"), RARITY_LEGENDARY: Color("#FFB347"),
}

## pattern: 0 plain, 1 stripes, 2 camouflage, 3 grid lines, 4 chevrons.
const SKINS := {
	"factory": {"name": "FACTORY", "rarity": "common", "min_xp": 0, "pattern": 0, "base": Color("#4A4F57"), "accent": Color("#4A4F57"), "wood": Color("#5C4C42"), "metallic": 0.4, "roughness": 0.6, "glow": 0.0, "glow_color": Color.BLACK},
	"desert": {"name": "DESERT SAND", "rarity": "common", "min_xp": 0, "pattern": 2, "base": Color("#B59A6A"), "accent": Color("#7D6A45"), "wood": Color("#6B5535"), "metallic": 0.15, "roughness": 0.8, "glow": 0.0, "glow_color": Color.BLACK},
	"forest": {"name": "FOREST CAMO", "rarity": "common", "min_xp": 500, "pattern": 2, "base": Color("#46603A"), "accent": Color("#243320"), "wood": Color("#3A3024"), "metallic": 0.15, "roughness": 0.82, "glow": 0.0, "glow_color": Color.BLACK},
	"arctic": {"name": "ARCTIC", "rarity": "rare", "min_xp": 500, "pattern": 1, "base": Color("#D9E6F2"), "accent": Color("#8DB4D6"), "wood": Color("#9FB6C8"), "metallic": 0.3, "roughness": 0.45, "glow": 0.0, "glow_color": Color.BLACK},
	"crimson": {"name": "CRIMSON STRIPE", "rarity": "rare", "min_xp": 1500, "pattern": 1, "base": Color("#1D1F24"), "accent": Color("#D1304A"), "wood": Color("#3A1A20"), "metallic": 0.55, "roughness": 0.4, "glow": 0.0, "glow_color": Color.BLACK},
	"neon_grid": {"name": "NEON GRID", "rarity": "epic", "min_xp": 3500, "pattern": 3, "base": Color("#12161F"), "accent": Color("#27D7E7"), "wood": Color("#1A2230"), "metallic": 0.7, "roughness": 0.3, "glow": 1.6, "glow_color": Color("#27D7E7")},
	"royal": {"name": "ROYAL CHEVRON", "rarity": "epic", "min_xp": 7000, "pattern": 4, "base": Color("#2A1B4D"), "accent": Color("#B070FF"), "wood": Color("#1F1438"), "metallic": 0.75, "roughness": 0.28, "glow": 0.9, "glow_color": Color("#B070FF")},
	"gold": {"name": "GOLD PLATE", "rarity": "legendary", "min_xp": 12000, "pattern": 0, "base": Color("#D8A93A"), "accent": Color("#D8A93A"), "wood": Color("#6B4A1E"), "metallic": 0.95, "roughness": 0.22, "glow": 0.0, "glow_color": Color.BLACK},
}
const ORDER: Array[String] = ["factory", "desert", "forest", "arctic", "crimson", "neon_grid", "royal", "gold"]

const METAL_MATERIALS := ["Metal", "LightMetal", "Grey"]
const DARK_MATERIALS := ["DarkMetal", "Black", "Black2"]
const WOOD_MATERIALS := ["Wood", "DarkWood"]

static var _shader: Shader


static func is_valid(skin_id: String) -> bool:
	return skin_id.is_empty() or SKINS.has(skin_id)


## The skin id when it exists, otherwise "" (the weapon's own look).
static func sanitize(skin_id: String) -> String:
	return skin_id if SKINS.has(skin_id) else NONE


static func skin_name(skin_id: String) -> String:
	return str(SKINS[skin_id].name) if SKINS.has(skin_id) else "STANDARD"


static func rarity_color(skin_id: String) -> Color:
	return RARITY_COLORS.get(str(SKINS.get(skin_id, {}).get("rarity", RARITY_COMMON)), RARITY_COLORS[RARITY_COMMON])


static func min_xp(skin_id: String) -> int:
	return int(SKINS.get(skin_id, {}).get("min_xp", 0))


static func is_unlocked(skin_id: String, career_xp: int) -> bool:
	return skin_id.is_empty() or (SKINS.has(skin_id) and career_xp >= min_xp(skin_id))


## Skins a player with `career_xp` may use, in display order.
static func unlocked(career_xp: int) -> Array[String]:
	var result: Array[String] = []
	for id in ORDER:
		if career_xp >= min_xp(id):
			result.append(id)
	return result


## Keeps only entries that are a real weapon (per `weapon_ids`) with a real skin the player has unlocked;
## everything else (wrong types, unknown ids, locked skins, oversized input) is dropped. Used by the server
## on whatever a client sends, and by the client on its saved file.
static func clean_selection(raw: Variant, weapon_ids: Array, career_xp: int) -> Dictionary:
	var result := {}
	if not (raw is Dictionary):
		return result
	var source: Dictionary = raw
	if source.size() > 32:
		return result
	for key in source.keys():
		if not (key is String) or not (source[key] is String):
			continue
		var weapon_id: String = key
		var skin_id: String = source[key]
		if skin_id.length() > MAX_SKIN_ID_LENGTH or not weapon_ids.has(weapon_id) or skin_id.is_empty():
			continue
		if SKINS.has(skin_id) and career_xp >= min_xp(skin_id):
			result[weapon_id] = skin_id
	return result


static func _skin_shader() -> Shader:
	if _shader == null:
		_shader = load(SHADER_PATH) as Shader
	return _shader


## Recolours the meshes under `model` (a weapon_model.gd root). `extent` is the model's raw length, so the
## pattern has the same density on every gun. A empty or unknown skin leaves the model untouched.
static func apply(model: Node, skin_id: String, extent: float) -> void:
	if not SKINS.has(skin_id) or model == null:
		return
	var skin: Dictionary = SKINS[skin_id]
	var cache := {}
	for node in model.find_children("*", "MeshInstance3D", true, false):
		var piece := node as MeshInstance3D
		if piece.mesh == null:
			continue
		for surface in range(piece.mesh.get_surface_count()):
			var original := piece.get_active_material(surface)
			var material_name := original.resource_name if original != null else ""
			if material_name == "Glass":
				continue
			var group := "metal"
			if material_name in DARK_MATERIALS:
				group = "dark"
			elif material_name in WOOD_MATERIALS:
				group = "wood"
			if not cache.has(group):
				cache[group] = _make_material(skin, group, extent)
			piece.set_surface_override_material(surface, cache[group])


static func _make_material(skin: Dictionary, group: String, extent: float) -> ShaderMaterial:
	var material := ShaderMaterial.new()
	var shader := _skin_shader()
	if shader == null:
		return material
	material.shader = shader
	var base: Color = skin.base
	var accent: Color = skin.accent
	var pattern := int(skin.pattern)
	match group:
		"dark":
			base = base.darkened(0.55)
			accent = accent.darkened(0.45)
		"wood":
			base = skin.wood
			accent = Color(skin.wood).lightened(0.12)
			pattern = 0 if pattern != 2 else 2
	material.set_shader_parameter("base_color", base)
	material.set_shader_parameter("accent_color", accent)
	material.set_shader_parameter("pattern", pattern)
	material.set_shader_parameter("extent", maxf(extent, 0.0001))
	material.set_shader_parameter("density", 9.0)
	material.set_shader_parameter("metallic_amount", float(skin.metallic) * (0.6 if group == "wood" else 1.0))
	material.set_shader_parameter("roughness_amount", float(skin.roughness) + (0.15 if group == "wood" else 0.0))
	material.set_shader_parameter("emission_color", skin.glow_color)
	material.set_shader_parameter("emission_energy", float(skin.glow) if group != "wood" else 0.0)
	return material
