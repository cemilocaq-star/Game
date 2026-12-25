extends RefCounted
## More details: stalls extras, torches, door frames. Part of the CITADEL DISTRICT builder (scripts/maps/map_citadel.gd).

const K := preload("res://scripts/maps/citadel/citadel_kit.gd")
const DOOR_FRAME_MODEL := preload("res://scripts/maps/citadel/models/door_frame_model.gd")
const LAMP_MODEL := preload("res://scripts/maps/citadel/models/lamp_model.gd")
const STALL_MODEL := preload("res://scripts/maps/citadel/models/stall_model.gd")
const TORCH_MODEL := preload("res://scripts/maps/citadel/models/torch_model.gd")

static func build_center() -> void:
	if not K._full:
		return
	K._side(1.0, "C")
	# Fountain: rim, spouts.
	# a ring: the old full disc sat over the water and hid it; the hole is wider than the water (radius 3.0 at its foot)
	K._ring("FountRim", 3.6, 2.55, 0.15, Vector3(0.0, 0.97, 0.0), K.C_STONE.lightened(0.1))
	for k in range(4):
		var ang := PI * 0.5 * float(k)
		K._b("FountSpout%d" % k, Vector3(0.22, 0.22, 0.5), Vector3(sin(ang) * 0.8, 2.6, cos(ang) * 0.8), K.C_TEAL, false).rotation.y = ang
	# Plaza checker paving outside the sand ring.
	for ix in range(-8, 7):
		for iz in range(-7, 7):
			var tx := float(ix) * 2.0 + 1.0
			var tz := float(iz) * 2.0 + 1.0
			if absf(tx) < 7.5 and absf(tz) < 7.5:
				continue
			if (ix + iz) % 2 == 0:
				K._b("PlzTile_%d_%d" % [ix, iz], Vector3(1.9, 0.05, 1.9), Vector3(tx, 0.03, tz), K.C_PAVE.darkened(0.09), false)
	var k := 0
	var stall_colors: Array[Color] = [K.C_TERRA, K.C_TEAL, K.C_OCHRE, K.C_BRICK]
	for sx: float in [-1.0, 1.0]:
		for sz: float in [-1.0, 1.0]:
			STALL_MODEL.stall_extras("Stall%d" % k, sx * 8.0, sz * 9.5, PI * 0.25 * sx * sz, stall_colors[k])
			K._b("BenchBack%d" % k, Vector3(0.15, 0.6, 2.4), Vector3(sx * 13.95, 0.8, sz * 5.0), K.C_WOOD_D, false)
			K._b("PlanterTop%d" % k, Vector3(2.2, 0.25, 0.8), Vector3(sx * 5.5, 0.92, sz * 3.4), K.C_LEAF.darkened(0.22).lerp(K.C_MOSS, 0.3), false)
			for d in range(3):
				var fc: Color = K.C_TERRA if d != 1 else K.C_OCHRE
				K._b("PlanterBlos%d_%d" % [k, d], Vector3(0.22, 0.22, 0.22), Vector3(sx * 5.5 + (float(d) - 1.0) * 0.7, 1.15, sz * 3.4), fc, false)
			k += 1
	# Town hall: column bases and capitals, door frames, roof merlons, flags.
	for i in range(3):
		var px := -6.0 + 6.0 * float(i)
		K._b("HallPilBase%d" % i, Vector3(1.1, 0.25, 1.1), Vector3(px, 0.125, -19.5), K.C_STONE, false)
		K._b("HallPilCap%d" % i, Vector3(1.1, 0.25, 1.1), Vector3(px, 2.7, -19.5), K.C_STONE, false)
	for dx: float in [-3.5, 3.5]:
		DOOR_FRAME_MODEL.build("HallDoorS%d" % int(dx), dx, -15.62, 2.2, 2.2, true)
		DOOR_FRAME_MODEL.build("HallDoorN%d" % int(dx), dx, -23.38, 2.2, 2.2, true)
	for i in range(10):
		var mx := -8.1 + 1.8 * float(i)
		K._b("HallMerS%d" % i, Vector3(0.9, 0.6, 0.4), Vector3(mx, 4.4, -15.8), K.C_STONE, false)
		K._b("HallMerN%d" % i, Vector3(0.9, 0.6, 0.4), Vector3(mx, 4.4, -23.2), K.C_STONE, false)
	for fx: float in [-8.6, 8.6]:
		K._b("HallPole%d" % int(fx), Vector3(0.1, 4.0, 0.1), Vector3(fx, 5.2, -22.6), K.C_IRON, false)
		K._b("HallFlag%d" % int(fx), Vector3(1.3, 0.8, 0.05), Vector3(fx + signf(fx) * -0.7, 6.6, -22.6), Color("#3F6FD6") if fx < 0.0 else Color("#D2483A"), false)
	# Clock tower: corner pilasters, slit windows, hands.
	for cx: float in [-2.05, 2.05]:
		for cz: float in [-2.05, 2.05]:
			K._b("ClockPil%d%d" % [int(cx), int(cz)], Vector3(0.5, 11.0, 0.5), Vector3(cx, 8.7, -19.5 + cz), K.C_STONE_D, false)
	for f in range(2):
		var sgn := (float(f) - 0.5) * 2.0
		K._b("ClockHandMZ%d" % f, Vector3(0.1, 0.85, 0.05), Vector3(0.0, 11.9, -19.5 + sgn * 2.2), K.C_IRON, false)
		K._b("ClockHandHZ%d" % f, Vector3(0.7, 0.1, 0.05), Vector3(0.3, 11.5, -19.5 + sgn * 2.2), K.C_IRON, false)
		K._b("ClockHandMX%d" % f, Vector3(0.05, 0.85, 0.1), Vector3(sgn * 2.2, 11.9, -19.5), K.C_IRON, false)
		K._b("ClockHandHX%d" % f, Vector3(0.05, 0.1, 0.7), Vector3(sgn * 2.2, 11.5, -19.2), K.C_IRON, false)
		K._b("ClockSlitZ%d" % f, Vector3(0.7, 2.0, 0.08), Vector3(0.0, 7.5, -19.5 + sgn * 2.02), K.C_IRON, false)
		K._b("ClockSlitX%d" % f, Vector3(0.08, 2.0, 0.7), Vector3(sgn * 2.02, 7.5, -19.5), K.C_IRON, false)
	# Inn: door frames and a window box, hanging-sign arm.
	for dx: float in [-3.5, 3.5]:
		DOOR_FRAME_MODEL.build("InnDoorN%d" % int(dx), dx, 36.62, 1.8, 1.8, true)
	DOOR_FRAME_MODEL.build("InnDoorS", 0.0, 43.38, 1.8, 1.8, true)
	K._b("InnWinBox", Vector3(1.2, 0.25, 0.35), Vector3(0.0, 0.75, 36.5), K.C_WOOD_D, false)
	K._b("InnWinBoxTop", Vector3(1.1, 0.15, 0.3), Vector3(0.0, 0.92, 36.5), K.C_LEAF, false)
	K._b("InnSignArm", Vector3(0.1, 0.1, 0.9), Vector3(0.0, 3.4, 36.2), K.C_IRON, false)
	# Canal: stone courses on both linings, bridge lanterns, sewer grates.
	for cy: float in [-1.0, -1.6]:
		K._b("CanalCourseN%d" % int(cy * 10.0), Vector3(K.SIZE.x - 2.0, 0.12, 0.06), Vector3(0.0, cy, -41.96), K.C_STONE_D, false)
		K._b("CanalCourseS%d" % int(cy * 10.0), Vector3(K.SIZE.x - 2.0, 0.12, 0.06), Vector3(0.0, cy, -37.04), K.C_STONE_D, false)
	for lx: float in [-2.0, 2.0]:
		for lz: float in [-37.5, -41.5]:
			LAMP_MODEL.build("SpanCL%d%d" % [int(lx), int(lz)], lx, lz)
	# Stone bands on the hall shaft hint at floors.
	K._b("ClockBandLow", Vector3(4.4, 0.3, 4.4), Vector3(0.0, 6.0, -19.5), K.C_STONE_D, false)
	# Torches along the north and south walls (between the buttresses).
	for tx: float in [-65.5, -48.5, -31.5, -8.0, 8.0, 31.5, 48.5, 65.5]:
		TORCH_MODEL.build("TorchN%d" % int(tx), Vector3(tx, 6.3, -47.8), true)
		TORCH_MODEL.build("TorchS%d" % int(tx), Vector3(tx, 6.3, 47.8), true)
	# Arcade lanterns.
	for lx: float in [-29.0, -21.0]:
		K._b("ArcCord%d" % int(lx), Vector3(0.04, 0.5, 0.04), Vector3(lx, 2.55, -10.0), K.C_IRON, false)
		K._glow_box("ArcLantern%d" % int(lx), Vector3(0.3, 0.4, 0.3), Vector3(lx, 2.15, -10.0))

static func build_side() -> void:
	if not K._full:
		return
	K._by_x()
	# Avenue checker paving (blue half of the avenue, x -53..-17).
	for ix in range(0, 19):
		for iz in range(-3, 3):
			if (ix + iz) % 2 == 0:
				K._b("AveTile_%d_%d" % [ix, iz], Vector3(1.9, 0.05, 1.9), Vector3(-53.0 + 2.0 * float(ix), 0.03, 2.0 * float(iz) + 1.0), K.C_PAVE.darkened(0.1), false)
	# Courtyard checker paving, leaving the spawn pad clear.
	for ix in range(0, 10):
		for iz in range(-8, 8):
			var tx := -56.5 + 2.0 * float(ix)
			var tz := 2.0 * float(iz) + 1.0
			if tx > -51.0 and tx < -41.0 and absf(tz) < 7.0:
				continue
			if (ix + iz) % 2 == 0:
				K._b("CyTile_%d_%d" % [ix, iz], Vector3(1.9, 0.05, 1.9), Vector3(tx, 0.045, tz), K.C_PAVE.darkened(0.2), false)
	# West wall: pilasters and torches.
	for z: float in [-36.0, -24.0, -12.0, 12.0, 24.0, 36.0]:
		K._b("WestPil%d" % int(z), Vector3(1.2, 10.0, 1.6), Vector3(-59.4, 5.0, z), K.C_STONE_D, false)
		TORCH_MODEL.build("TorchW%d" % int(z), Vector3(-59.7, 6.3, z + 3.0), false)
	# Keep: door frames, corner turrets, arrow slits.
	for dz: float in [-4.0, 4.0]:
		DOOR_FRAME_MODEL.build("KeepDoor%d" % int(dz), -50.13, dz, 1.9, 2.5, false)
	for tz: float in [-8.3, 8.3]:
		K._cyl("KeepTur%d" % int(tz), 1.1, 2.4, Vector3(-56.3, 6.2, tz), K.C_STONE, false)
		K._b("KeepTurCap%d" % int(tz), Vector3(1.9, 0.25, 1.9), Vector3(-56.3, 7.5, tz), K.C_SLATE, false)
	for sz: float in [-9.33, 9.33]:
		for k in range(3):
			K._b("KeepSlit%d_%d" % [int(sz), k], Vector3(0.25, 1.1, 0.06), Vector3(-55.2 + 2.2 * float(k), 2.8, sz), K.C_IRON, false)
	# Gate: sconces beside the main gate and hay bales in the courtyard corner.
	for gz: float in [-3.7, 3.7]:
		TORCH_MODEL.build("GateTorch%d" % int(gz * 10.0), Vector3(-34.4, 3.2, gz), false)
	for hz in range(2):
		K._cyl("Hay%d" % hz, 0.55, 0.8, Vector3(-55.5 + 0.3 * float(hz), 0.4, 12.5 + 1.3 * float(hz)), K.C_SAND, false)
	# Sewer grate at the west end of the canal.
	for k in range(8):
		K._b("Grate%d" % k, Vector3(0.08, 1.6, 0.08), Vector3(-59.6, -1.1, -41.8 + 0.6 * float(k)), K.C_IRON, false)
	K._b("GrateTop", Vector3(0.1, 0.1, 5.0), Vector3(-59.6, -0.3, -39.5), K.C_IRON, false)
	# Bridge lanterns on the west span.
	for lx: float in [-32.0, -28.0]:
		for lz: float in [-37.5, -41.5]:
			LAMP_MODEL.build("SpanWL%d%d" % [int(lx), int(lz)], lx, lz)
	# Underpass: jambs and keystones on both mouths, a roof vent.
	for uz: float in [16.95, 26.05]:
		for jx: float in [-16.1, -12.9]:
			K._b("UbJamb%d%d" % [int(uz), int(jx)], Vector3(0.25, 2.8, 0.2), Vector3(jx, 1.4, uz), K.C_STONE_D, false)
		K._b("UbKey%d" % int(uz), Vector3(0.6, 0.5, 0.15), Vector3(-14.5, 2.95, uz), K.C_STONE, false)
	K._b("UbVent", Vector3(0.8, 1.2, 0.8), Vector3(-18.0, 4.8, 24.0), K.C_STONE_D, false)
	# Shed: a gabled roof over the flat slab.
	K._prism("ShedRoofP", Vector3(8.0, 1.4, 6.0), Vector3(-20.5, 3.8, -30.5), K.C_TERRA)
