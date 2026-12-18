# OxenWar personaj art istiqaməti (İP-1)

İstinad şəkli şərti ləğv edildi; bu sənəd **mövcud kodun** özündən çıxarılıb (`scripts/soldier_looks.gd`, `soldier_builder.gd`, `soldier_mesh_kit.gd`, `skeletal_avatar.gd`, `player.gd`) və rəqəmlər `tests/test_art_direction.gd` ilə hər dəfə yoxlanır. Şəkillər: `Evidence/overhaul/ip1-characters/`.

## 1. Siluet və nisbət
* Üslub: low-poly, yumorlu taktiki əsgər. Böyük baş (`head_w` 0.94–1.06 × komik baş miqyası), geniş çiyin / dar bel (superellipse en kəsiklər, `n` 2.4–3.2), qara yumruq əlcəklər, qalın çəkmələr.
* Hündürlük: `SkeletalAvatar.HEIGHT = 1.78 m`. Oyunçu hitbox-ı kapsul **0.38 m radius × 1.8 m**; fiqur kapsulun içində, yuxarısından 2 sm aşağıdadır (test: 1.7 ≤ hündürlük ≤ 1.8).
* Altı görünüş (`SPEC` cədvəli; gövdənin ən geniş yarı eni / qol / ayaq / baş qalınlıq əmsalı):

| Görünüş | Yarı en (m, model) | Qol | Ayaq | Baş | Siluet işarəsi |
|---|---|---|---|---|---|
| operator | 0.222 | 1.00 | 1.08 | 1.00 | çiyin radiosu, arxa çanta, dəbilqə |
| scout | 0.185 | 0.86 | 0.88 | 1.06 | arıq, ponitel, qısa qol, zolaqlı köynək |
| neon | 0.212 | 0.92 | 0.94 | 0.98 | parlayan xətlər, antenli dəbilqə |
| ghost | 0.205 | 0.90 | 0.96 | 0.96 | tutqun, uca qapüşon (sivri baş) |
| vanguard | 0.275 | 1.22 | 1.20 | 0.94 | ən enli, plitə və çiyin zirehi |
| sentinel | 0.222 | 1.00 | 1.00 | 1.00 | plaş, torlu dəbilqə |

Altı profilin hamısı fərqlidir (test). Kapsula görə: gövdənin yarı eni (avatar miqyasından sonra) 0.21–0.32 m ≤ 0.38 m.

## 2. Komanda rəngi
* Rənglər: qırmızı `#F05A66`, mavi `#4C91FF` (`oxenwar_remote_player.gd`), HUD tonu `UiTheme.TEAM_RED/BLUE`.
* Komanda səthi (`TEAM`, 3-cü surface) emission ilə (`color.darkened(0.4)`), `set_team_color` ilə dəyişir, paylaşılan mesh-i yenidən qurmadan.
* Hər görünüşdə **eyni** komanda işarələri (təkcə sinif-spesifik deyil): hər qolda çiyin bandı (`ShoulderBand` ×2), hər yanda omba panel (`HipPanel` ×2), arxada panel (`BackPanel` ×1) + görünüşə məxsus qol bandı/sinə zolağı + yerdə `TeamRing`. Beləliklə komanda önəndən, yandan və arxadan oxunur.
* Minimum: komanda rənginin bədən səthi payı ≥ 2 % (ölçü: 5.0–6.4 %).

## 3. Material
* 3 surface: əsas (PBR atlas: parça/zireh/dəri/əlcək, `soldier_textures.gd`), parıltı (`GLOW`), komanda (`TEAM`). Hər görünüşdə ≤ 3 surface, ≤ 30 material (`test_soldier_meshes`).
* Aksesuarlar bədənin ≥ 4 % xaricində oturur (geyim bədənə batmır); sərt geyim tək sümüyə skin olunub.

## 4. Poliqon büdcəsi (görünüş başına, `test_art_direction`)
| Hissə | Limit | Ölçü (6 görünüş) |
|---|---|---|
| Əsgər gövdəsi | ≤ 6500 üçbucaq | 5236–6336 |
| TeamRing | ≤ 400 | 336 (əvvəl **4096**: standart torus 64×32) |
| Yaxın fiqur (gövdə + üz hissələri + ring) | ≤ 9500 | 7642–9064 |
| Uzaq fiqur (üz LOD söndürülüb, 70 m-dən uzaq) | ≤ 7000 | 5572–6672 |

## 5. Animasiya
KayKit klipləri (CC0): `Idle`, `Walking_A/B`, `Running_A/B`, strafe, `Death_A/B` (sonda saxlanılır). Test: yeriş addımı idle-dan, qaçış addımı yerişdən geniş (0.04 → 0.36 → 0.60 m), ölümdə baş hündürlüyü ayaqda olandan < 60 % (0.34 vs 1.20 m). Skelet, skin çəkiləri və klip faylları dəyişdirilmədi.

## 6. Məlum uyğunsuzluq (hitbox qadağan olduğu üçün düzəldilməyib)
Qollar animasiyada gövdə oxundan 0.5–0.7 m kənara çıxır (silahlı aim pozasında siluet eni ≈ 1.0 m, idle ≈ 1.4 m), kapsul isə 0.76 m enindədir: əlin/qolun görünən yerinə atəş hitbox-a düşməyə bilər. Hitbox/collision toxunulmaz olduğundan yalnız sənədləşdirilir.
