extends RefCounted
## Main avenue and the bomb-site markings it carries. Part of the CITADEL DISTRICT builder (scripts/maps/map_citadel.gd).

const BOMB_SITES_ZONE := preload("res://scripts/maps/citadel/zones/bomb_sites_zone.gd")
const BRIDGE_MODEL := preload("res://scripts/maps/citadel/models/bridge_model.gd")
const K := preload("res://scripts/maps/citadel/citadel_kit.gd")
const LAMP_MODEL := preload("res://scripts/maps/citadel/models/lamp_model.gd")

static func build() -> void:
	K._side(1.0, "C")
	# The inlays lie 8 mm proud of the floor skin (top at 0.04): in one plane the two flicker.
	K._b("AvenueInlay", Vector3(K.SIZE.x - 12.0, 0.04, 12.0), Vector3(0.0, 0.028, 0.0), K.C_PAVE, false)
	K._b("CrossInlayS", Vector3(12.0, 0.04, 30.0), Vector3(0.0, 0.028, 31.0), K.C_PAVE, false)
	K._b("CrossInlayN", Vector3(12.0, 0.04, 24.0), Vector3(0.0, 0.028, -26.0), K.C_PAVE, false)
	K._cyl("SiteMarkA", 3.4, 0.05, Vector3(0.0, 0.03, -29.0), K.C_SAND, false)
	K._cyl("SiteMarkB", 3.4, 0.05, Vector3(0.0, 0.03, 28.0), K.C_SAND, false)
	BOMB_SITES_ZONE.build()
	BRIDGE_MODEL.build("SpanC", 0.0)
	for k in range(2):
		var bz := -1.0 if k == 0 else 1.0
		LAMP_MODEL.build("BrLamp%d" % k, bz * 3.4, -35.0)
