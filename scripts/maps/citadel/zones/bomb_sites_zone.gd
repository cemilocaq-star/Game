extends RefCounted
## Colour-coded bomb sites A and B (discs, letters, plant crates, B cover). Part of the CITADEL DISTRICT builder (scripts/maps/map_citadel.gd).

const K := preload("res://scripts/maps/citadel/citadel_kit.gd")
const CRATE_MODEL := preload("res://scripts/maps/citadel/models/crate_model.gd")
const HOARDING_MODEL := preload("res://scripts/maps/citadel/models/hoarding_model.gd")

## Colour coding of the two bomb sites (matches the callout zones): a wide warm disc and a big letter for A,
## a cool one for B, plus two "default plant" crates beside each site for post-plant cover.
static func build() -> void:
	K._side(1.0, "C")
	K._cyl("SiteZoneA", 7.5, 0.03, Vector3(0.0, 0.03, -29.0), K.C_OCHRE, false)
	K._cyl("SiteZoneB", 7.5, 0.03, Vector3(0.0, 0.03, 28.0), K.C_TEAL, false)
	if K._full:
		# Readable from the way players come: A from its south, B from the plaza (clear of the well behind the site).
		for site: Array in [["A", -33.6, Color("#FFD28A"), 0.0], ["B", 23.6, Color("#9BE8F5"), 180.0]]:
			var letter := Label3D.new()
			letter.name = "SiteLetter" + str(site[0])
			letter.text = str(site[0])
			letter.font_size = 220
			letter.pixel_size = 0.014
			letter.rotation_degrees = Vector3(-90.0, float(site[3]), 0.0)
			letter.position = Vector3(0.0, 0.09, float(site[1]))
			letter.modulate = site[2]
			letter.outline_size = 24
			letter.outline_modulate = Color(0.1, 0.1, 0.12, 0.85)
			letter.shaded = false
			letter.double_sided = false
			letter.no_depth_test = false
			K._root.add_child(letter)
	for sx: float in [-1.0, 1.0]:
		var n := 0 if sx < 0.0 else 1
		CRATE_MODEL.crate("ASiteBox%d" % n, sx * 2.3, -31.4, Vector3(1.3, 1.3, 1.3))
		CRATE_MODEL.crate("BSiteBox%d" % n, sx * 2.3, 30.9, Vector3(1.3, 1.3, 1.3))
	CRATE_MODEL.crate("BSiteBoxLow0", -2.2, 25.4, Vector3(1.1, 0.9, 1.1))
	CRATE_MODEL.crate("BSiteBoxLow1", 2.2, 25.4, Vector3(1.1, 0.9, 1.1))
	# Cover on the approaches of B (it was the more open site): four hoardings on the diagonals, turned
	# across the line to the site, so attackers and defenders each have something to stand behind.
	# A low stone screen in the middle of the way from the plaza (no straight shot from the fountain to the
	# site; two lanes either side of it, each more than 6 m wide).
	K._b("BSiteScreen", Vector3(5.0, 3.0, 0.8), Vector3(0.0, 1.5, 21.0), K.C_STONE_D)
	for sx: float in [-1.0, 1.0]:
		var n := 0 if sx < 0.0 else 1
		HOARDING_MODEL.build("BSiteCoverN%d" % n, sx * 6.6, 22.0, false, 3.2, K.C_WOOD_D)
		HOARDING_MODEL.build("BSiteCoverS%d" % n, sx * 6.6, 34.0, false, 3.2, K.C_WOOD_D)
		# Plaza side of B: a broken line of hoardings (gaps of 6 m or more stay open for running through).
		HOARDING_MODEL.build("BSiteCoverP%d" % n, sx * 4.8, 19.0, true, 2.6, K.C_WOOD_D)
		HOARDING_MODEL.build("BSiteCoverQ%d" % n, sx * 11.0, 20.5, true, 3.6, K.C_WOOD_D)
		HOARDING_MODEL.build("BSiteCoverL%d" % n, sx * 11.5, 28.0, false, 3.4, K.C_WOOD_D)
