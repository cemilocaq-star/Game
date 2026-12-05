extends RefCounted
## Outer walls and wall-walks. Part of the CITADEL DISTRICT builder (scripts/maps/map_citadel.gd).

const BANNER_MODEL := preload("res://scripts/maps/citadel/models/banner_model.gd")
const K := preload("res://scripts/maps/citadel/citadel_kit.gd")

static func build() -> void:
	for sx: float in [1.0, -1.0]:
		K._side(sx, "CB" if sx > 0.0 else "CR")
		K._outer()
		K._b("CrownW", Vector3(0.5, 0.9, K.SIZE.y), Vector3(-59.75, 10.45, 0.0), K.C_STONE_D, false)
		for sz: float in [-1.0, 1.0]:
			var zn := "N" if sz < 0.0 else "S"
			K._cyl("Tower" + zn, 3.4, 15.0, Vector3(-57.0, 7.5, sz * 45.0), K.C_STONE)
			K._b("TowerCap" + zn, Vector3(7.4, 0.9, 7.4), Vector3(-57.0, 15.45, sz * 45.0), K.C_SLATE, false)
			K._b("TowerRoof" + zn, Vector3(4.8, 2.2, 4.8), Vector3(-57.0, 17.0, sz * 45.0), K.C_TERRA, false)
			for i in range(4):
				var bx := -54.0 + 17.0 * float(i)
				K._b("Butt%s%d" % [zn, i], Vector3(1.6, 10.0, 1.2), Vector3(bx, 5.0, sz * 47.4), K.C_STONE_D)
				BANNER_MODEL.build("WallBan%s%d" % [zn, i], bx + 6.0, 6.5, sz * 47.9, K._accent(), false)
	K._side(1.0, "C")
	K._b("CrownN", Vector3(K.SIZE.x, 0.9, 0.5), Vector3(0.0, 10.45, -48.25), K.C_STONE_D, false)
	K._b("CrownS", Vector3(K.SIZE.x, 0.9, 0.5), Vector3(0.0, 10.45, 48.25), K.C_STONE_D, false)
