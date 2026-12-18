# Xəritə audit tapıntıları: kök səbəb, sinif, düzəliş (İP-4, 2-ci keçid)

Alət: `python3 tools/map_audit/classify.py --godot <godot>` (qaydalar kodda, hər tapıntının yanında `rule`). Nəticə: `maps/citadel/findings.json`, əvvəlki vəziyyət: `Evidence/overhaul/ip4-map/findings_before_fix.json`. Meyar «izahsız tapıntı 0» **yerinə yetdi** (`unexplained: 0`). Qeyd: «düzəldildi» yalnız vizual həndəsə üçündür; collision, görmə xətti və hitbox dəyişməyib.

## 1. Üzən parçalar (18 → 0) — hamısı BUG idi
Aralarında real boşluq var idi (ölçülüb, `map_audit` toleransı 6 sm):

| Ailə | Say | Boşluq | Səbəb | Düzəliş (ortaq mənbə) |
|---|---|---|---|---|
| `BellBell` (zəng) | 2 | 0.6 m çatıdan | ip yox idi | `bell_tower_model.gd`: `BellRope` (non-solid) |
| `PWallBan` (bayraq) | 8 | 0.5 m divardan | `x=-59.4`, divar üzü 59.94 | `props_zone.gd`: `x=-59.9` (divara yapışıq) |
| `MkStall*` (kölgəlik) | 6 | 1.4 m piştaxtadan | bazar piştaxtalarına dirəklər çağırılmamışdı | `market_zone.gd`: `stall_extras(...)` |
| `WellBucket` (vedrə) | 2 | 0.4 m şaqulundan | ip yox idi | `details_props_zone.gd`: `WellRope` |

Hamısı non-solid dekordur; vizual yoxlama: bayraq/zəng/vedrə üçün yan görünüşlər (bax §5). Yenidən audit: `floating 0`.

## 2. İç-içə keçmələr (103) — hamısı QƏSDƏN, bug yox
Qayda: iki qutunun kəsişmə həcmi birliyin daxilindədir, yalnız eyni müstəvidə olan xarici üzlər görünə bilər və onlar z-fight siyahısında ayrıca təsnif olunur.

| Sinif | Say | Qayda |
|---|---|---|
| seam | 88 | ən dar kəsişmə ≤ 0.6 m: divar/pilləkən/döşəmə birləşməsi |
| deep, gizli | 13 | 0.6 m-dən dərin (məs. `ButtS×Tower`, `GateEnd×CmpSEnd`), amma ya xarici müstəvi paylaşmır, ya da paylaşılan üz artıq z-fight siyahısında həll olunub |
| embedded | 2 | kiçik qutu böyüyün içindədir |

İlk keçiddə 8 deep cütlük «izahsız» idi, çünki onların ortaq üzü z-fight edirdi; §3-dən sonra 0.

## 3. Z-fight namizədləri (551 → 181 qalıq, görünən 0)
| Sinif | Əvvəl | Sonra | Qayda |
|---|---|---|---|
| **bug / visible** | 358 | **0** | örtülməyən, rəngləri fərqli, düz üz |
| false-positive / hidden | 171 | 159 | üzün ≥ 90 %-i başqa qutu ilə örtülüb |
| false-positive / not_flat | 22 | 22 | prizma/xüsusi mesh: AABB düz üz deyil |

Düzəliş: `scripts/maps/citadel/zfight_bias.gd` (**yaradılmış** cədvəl, 153 ad). Hansı üz üstə çıxmalıdır: kiçik üz, bərabər olsa dekor, yenə bərabər olsa sonrakı parça. Qalib üz 2 sm × səviyyə qədər çölə çəkilir (`citadel_kit.gd` `_separate_coplanar_faces`: yalnız MeshInstance3D-nin `position/scale`-i, CollisionShape3D toxunulmaz). 2 sm seçilib, çünki 24-bit depth buferinin 100 m-də həlli ≈ 1 sm-dir. Birinci keçiddən sonra 18 yeni üz təsadüfən başqa üzlə eyni müstəviyə düşdü (balkon taxtası/hasar); `--merge-bias` ilə ikinci keçid əlavə etdi, üçüncüdə 0 qaldı.

## 4. Dəyişməzlik sübutu
* Yeni `geometry_sha256` (yol adından asılı olmayan collision hash-i): HEAD (`37226c5`) və dəyişiklikdən sonra **eynidir** (`583e2dd8…`), 876 shape. Köhnə yol-hash-i dəyişdi, çünki əlavə node-lar auto-adları yenidən nömrələyir; heç bir shape dəyişməyib.
* Görmə xətti hash-i (600 şüa) eynidir; `verify_invariants` 29/29; `map_audit --check` keçir.

## 5. Vizual təsdiq (dürüst)
* `Evidence/overhaul/ip4-map/float_*`: düzəlişdən əvvəl üzən zəng/bayraq/kölgəlik/vedrə (səhnədə görünür).
* `Evidence/overhaul/ip4-map/zf_*.jpg`: 6 z-fight nöqtəsi əvvəl/sonra. Software GL-də fərq 3 nöqtədə görünür (`AvenueInlay`, `CmpSEnd×GateEnd`, `MkSHouse balkon`), 3 nöqtədə piksel fərqi 0 (kamera məsafəsində flicker yoxdur və ya ox xəritənin xaricindədir). Z-fight görünməsi depth dəqiqliyindən asılıdır və software GL real GPU-nu təmsil etmir: **qəti sübut həndəsi auditdir (görünən 0), şəkillər yardımçıdır**. Android: NOT VERIFIED.

## 6. Məhdudiyyətlər
* 90 fırlanmış mesh audit-dən kənarda qalır (AABB analizi yoxdur).
* «hidden» qaydası yalnız fırlanmamış qutularla örtülməni nəzərə alır.
