extends RefCounted
## The single source of truth for every weapon: name, role, balance numbers, the model file and where the
## hands go on it. The server (damage, cooldown, range, pellets), the client (feel, animation, HUD,
## arsenal), the audio profiles and the tests all read this table; nothing else lists weapons.
##
## Models are CC0 Quaternius bodies (assets/weapons/models/CREDITS.md). Fractions are measured on the
## unrotated model: `grip` and `fore` are (along the barrel from the rear 0..1, up from the bottom 0..1),
## `bore` and `sight` are heights (0..1) of the barrel axis and of the sight line. `length` is the model's
## first-person length in metres.

const DEFAULT_ID := "assault_rifle"
const MODEL_DIR := "res://assets/weapons/models/"

## Weapon classes drive the animation set (weapon_viewmodel_anim.gd) and the arsenal grouping.
const CLASS_PISTOL := "pistol"
const CLASS_REVOLVER := "revolver"
const CLASS_SMG := "smg"
const CLASS_RIFLE := "rifle"
const CLASS_SHOTGUN := "shotgun"
const CLASS_BREAK := "break_action"
const CLASS_BOLT := "bolt"

## Display order: also the 1..9, 0 key order.
const ORDER: Array[String] = [
	"assault_rifle", "pistol", "smg", "carbine", "pump_shotgun",
	"combat_shotgun", "double_barrel", "revolver", "marksman", "sniper",
]

## What a weapon costs in the round-based competitive mode (money, see competitive_match.gd). The service
## pistol is free: everybody starts every life with it. Other modes ignore prices.
const PRICES := {
	"pistol": 0, "revolver": 600, "double_barrel": 900, "pump_shotgun": 1100, "smg": 1200,
	"combat_shotgun": 1700, "carbine": 1800, "marksman": 2500, "assault_rifle": 2700, "sniper": 4750,
}
## The weapon every player carries for free in the competitive mode.
const FREE_ID := "pistol"

const WEAPONS := {
	"pistol": {
		"name": "SERVICE PISTOL", "role": "Sidearm", "class": "pistol",
		"damage": 26.0, "cooldown_ms": 220, "cooldown": 0.22, "range": 55.0, "pellets": 1, "pellet_spread_deg": 0.0,
		"color": Color("#FFE7A3"), "length": 0.30,
		"grip": Vector2(0.20, 0.28), "fore": Vector2(0.30, 0.30), "bore": 0.90, "sight": 0.97, "reload": "pistol", "reload_seconds": 1.35,
	},
	"revolver": {
		"name": "MAGNUM REVOLVER", "role": "Heavy sidearm", "class": "revolver",
		"damage": 54.0, "cooldown_ms": 650, "cooldown": 0.65, "range": 62.0, "pellets": 1, "pellet_spread_deg": 0.0,
		"color": Color("#FFD79A"), "length": 0.34,
		"grip": Vector2(0.14, 0.31), "fore": Vector2(0.30, 0.35), "bore": 0.87, "sight": 0.97, "reload": "revolver", "reload_seconds": 2.3,
	},
	"smg": {
		"name": "COMPACT SMG", "role": "Close range, rapid fire", "class": "smg",
		"damage": 13.0, "cooldown_ms": 80, "cooldown": 0.08, "range": 40.0, "pellets": 1, "pellet_spread_deg": 0.0,
		"color": Color("#FFC27A"), "length": 0.54,
		"grip": Vector2(0.48, 0.39), "fore": Vector2(0.85, 0.25), "bore": 0.84, "sight": 1.0, "reload": "smg", "reload_seconds": 1.55,
	},
	"carbine": {
		"name": "TACTICAL CARBINE", "role": "Mid range, versatile", "class": "rifle",
		"damage": 19.0, "cooldown_ms": 105, "cooldown": 0.105, "range": 52.0, "pellets": 1, "pellet_spread_deg": 0.0,
		"color": Color("#9FF0D0"), "length": 0.66,
		"grip": Vector2(0.70, 0.24), "fore": Vector2(0.87, 0.53), "bore": 0.89, "sight": 1.0, "reload": "rifle", "reload_seconds": 1.65,
	},
	"assault_rifle": {
		"name": "ASSAULT RIFLE", "role": "All-rounder", "class": "rifle",
		"damage": 22.0, "cooldown_ms": 120, "cooldown": 0.12, "range": 70.0, "pellets": 1, "pellet_spread_deg": 0.0,
		"color": Color("#FFE08A"), "length": 0.86,
		"grip": Vector2(0.30, 0.50), "fore": Vector2(0.63, 0.50), "bore": 0.87, "sight": 0.98, "reload": "rifle", "reload_seconds": 1.85,
	},
	"pump_shotgun": {
		"name": "PUMP SHOTGUN", "role": "Close range, heavy", "class": "shotgun",
		"damage": 12.0, "cooldown_ms": 850, "cooldown": 0.85, "range": 28.0, "pellets": 8, "pellet_spread_deg": 3.4,
		"color": Color("#FFB070"), "length": 0.98,
		"grip": Vector2(0.34, 0.47), "fore": Vector2(0.70, 0.65), "bore": 0.92, "sight": 0.98, "reload": "shell", "reload_seconds": 2.5,
	},
	"combat_shotgun": {
		"name": "COMBAT SHOTGUN", "role": "Close range, fast", "class": "shotgun",
		"damage": 9.0, "cooldown_ms": 520, "cooldown": 0.52, "range": 26.0, "pellets": 7, "pellet_spread_deg": 3.8,
		"color": Color("#FFB070"), "length": 0.78,
		"grip": Vector2(0.12, 0.26), "fore": Vector2(0.72, 0.63), "bore": 0.86, "sight": 0.98, "reload": "shell", "reload_seconds": 2.1,
	},
	"double_barrel": {
		"name": "DOUBLE BARREL", "role": "Point blank, devastating", "class": "break_action",
		"damage": 14.0, "cooldown_ms": 1100, "cooldown": 1.1, "range": 20.0, "pellets": 10, "pellet_spread_deg": 4.6,
		"color": Color("#FF9C5C"), "length": 0.62,
		"grip": Vector2(0.12, 0.40), "fore": Vector2(0.56, 0.65), "bore": 0.89, "sight": 0.98, "reload": "break", "reload_seconds": 2.2,
	},
	"marksman": {
		"name": "MARKSMAN RIFLE", "role": "Long range, precise", "class": "rifle",
		"damage": 48.0, "cooldown_ms": 420, "cooldown": 0.42, "range": 95.0, "pellets": 1, "pellet_spread_deg": 0.0,
		"color": Color("#BFD4FF"), "length": 0.92,
		"grip": Vector2(0.37, 0.22), "fore": Vector2(0.60, 0.30), "bore": 0.71, "sight": 1.0, "reload": "rifle", "reload_seconds": 1.95,
	},
	"sniper": {
		"name": "SNIPER RIFLE", "role": "Extreme range, one hit", "class": "bolt",
		"damage": 95.0, "cooldown_ms": 1300, "cooldown": 1.3, "range": 110.0, "pellets": 1, "pellet_spread_deg": 0.0,
		"color": Color("#C8D8FF"), "length": 1.05,
		"grip": Vector2(0.26, 0.40), "fore": Vector2(0.51, 0.72), "bore": 0.82, "sight": 1.0, "reload": "bolt", "reload_seconds": 2.7,
	},
}


static func price(weapon_id: String) -> int:
	return int(PRICES.get(weapon_id, 0))


## Bit `index` of the mask is set when ORDER[index] is owned; one small integer carries a whole loadout.
static func owned_mask(owned: Dictionary) -> int:
	var mask := 0
	for index in range(ORDER.size()):
		if owned.has(ORDER[index]):
			mask |= 1 << index
	return mask


static func owned_from_mask(mask: int) -> Array[String]:
	var result: Array[String] = []
	for index in range(ORDER.size()):
		if mask & (1 << index) != 0:
			result.append(ORDER[index])
	return result


static func has(weapon_id: String) -> bool:
	return WEAPONS.has(weapon_id)


## The entry for an id, or the default weapon's when the id is unknown (old saves, corrupted data).
static func data(weapon_id: String) -> Dictionary:
	return WEAPONS.get(weapon_id, WEAPONS[DEFAULT_ID])


## An id that is certainly in the catalog.
static func sanitize(weapon_id: String) -> String:
	return weapon_id if WEAPONS.has(weapon_id) else DEFAULT_ID


static func display_name(weapon_id: String) -> String:
	return str(data(weapon_id).name)


static func role(weapon_id: String) -> String:
	return str(data(weapon_id).role)


static func weapon_class(weapon_id: String) -> String:
	return str(data(weapon_id)["class"])


## One line of numbers for the arsenal card: damage (pellets x damage for shotguns), range, fire interval.
static func summary(weapon_id: String) -> String:
	var entry := data(weapon_id)
	var damage := "%.0f dmg" % float(entry.damage)
	if int(entry.pellets) > 1:
		damage = "%d x %.0f dmg" % [int(entry.pellets), float(entry.damage)]
	return "%s  •  %.0f m  •  %.2f s" % [damage, float(entry.range), float(entry.cooldown)]


static func cooldown(weapon_id: String) -> float:
	return float(data(weapon_id).cooldown)


## Seconds the reload takes (also what the server uses to hold fire and tell other players).
static func reload_seconds(weapon_id: String) -> float:
	return float(data(weapon_id).reload_seconds)


static func model_path(weapon_id: String) -> String:
	return MODEL_DIR + sanitize(weapon_id) + ".glb"


## Damage a perfect, all-pellets-hit shot does (the shotguns' headline number).
static func full_damage(weapon_id: String) -> float:
	var entry := data(weapon_id)
	return float(entry.damage) * float(entry.pellets)
