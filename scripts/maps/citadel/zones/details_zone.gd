extends RefCounted
## Merlons, windows and keep details. Part of the CITADEL DISTRICT builder (scripts/maps/map_citadel.gd).

const K := preload("res://scripts/maps/citadel/citadel_kit.gd")
const WINDOW_MODEL := preload("res://scripts/maps/citadel/models/window_model.gd")

## Things shared by both halves: crenellations on the north and south walls, hall and inn windows.
static func build_center() -> void:
	if not K._full:
		return
	K._side(1.0, "C")
	var merlons := int((K.SIZE.x - 16.0) / 3.0) + 1
	for zn: float in [-48.25, 48.25]:
		for i in range(merlons):
			K._b("MerlonNS%d_%d" % [int(zn), i], Vector3(1.0, 1.1, 0.5), Vector3(-(K.SIZE.x - 16.0) * 0.5 + 3.0 * float(i), 11.45, zn), K.C_STONE, false)
	for i in range(3):
		var wx := -8.0 + 8.0 * float(i)
		WINDOW_MODEL.build("HallWinS%d" % i, Vector3(wx, 1.5, -15.67), true, i != 1)
		WINDOW_MODEL.build("HallWinN%d" % i, Vector3(wx, 1.5, -23.33), true, i == 1)
	WINDOW_MODEL.build("InnWinN", Vector3(0.0, 1.5, 36.67), true, true)
	WINDOW_MODEL.build("InnWinSA", Vector3(-3.5, 1.5, 43.33), true, true)
	WINDOW_MODEL.build("InnWinSB", Vector3(3.5, 1.5, 43.33), true, false)
	# Stone bands break up the tall perimeter walls (inner faces at x +-60 and z +-48).
	for by: float in [3.2, 8.0]:
		K._b("BandN%d" % int(by), Vector3(K.SIZE.x, 0.4, 0.3), Vector3(0.0, by, -47.85), K.C_STONE, false)
		K._b("BandS%d" % int(by), Vector3(K.SIZE.x, 0.4, 0.3), Vector3(0.0, by, 47.85), K.C_STONE, false)
	K._b("PlazaCurbN", Vector3(30.0, 0.12, 0.3), Vector3(0.0, 0.06, -14.2), K.C_STONE, false)
	K._b("PlazaCurbS", Vector3(30.0, 0.12, 0.3), Vector3(0.0, 0.06, 14.2), K.C_STONE, false)

## Things drawn once per team half (the other half is mirrored): west-wall merlons, keep and gate details, paving.
static func build_side() -> void:
	if not K._full:
		return
	K._by_x()
	for by: float in [3.2, 8.0]:
		K._b("BandW%d" % int(by), Vector3(0.3, 0.4, K.SIZE.y), Vector3(-59.85, by, 0.0), K.C_STONE, false)
	for i in range(27):
		K._b("MerlonW%d" % i, Vector3(0.6, 1.1, 1.0), Vector3(-59.7, 11.45, -39.0 + 3.0 * float(i)), K.C_STONE, false)
	for k in range(4):
		var kz := -7.2 if k == 0 else (-1.8 if k == 1 else (1.8 if k == 2 else 7.2))
		WINDOW_MODEL.build("KeepWin%d" % k, Vector3(-50.17, 2.4, kz), false, k % 2 == 0)
	for gz: float in [-14.0, -6.5, 6.5, 14.0]:
		K._b("GateSlit%d" % int(gz * 2.0), Vector3(0.06, 1.2, 0.25), Vector3(-34.42, 3.4, gz), K.C_IRON, false)
	K._b("CyPave", Vector3(20.0, 0.06, 33.0), Vector3(-47.5, 0.03, 0.0), K.C_PAVE.darkened(0.08), false)
	K._b("AlleyPave", Vector3(28.0, 0.06, 3.4), Vector3(-45.0, 0.03, 36.0), K.C_STONE_D.lightened(0.1), false)
	K._b("NBankPave", Vector3(58.0, 0.06, 2.6), Vector3(-30.0, 0.03, -44.8), K.C_STONE.lightened(0.1), false)
	K._b("NBankPaveW", Vector3(20.0, 0.06, 2.6), Vector3(-49.0, 0.03, -44.8), K.C_STONE.lightened(0.1), false)
	K._b("AvePaveStripe", Vector3(22.0, 0.06, 0.5), Vector3(-26.0, 0.036, 0.0), K.C_SAND, false)
