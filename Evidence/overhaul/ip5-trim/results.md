# İP-5 trim / karniz — nəticələr (2-ci keçid)

Səviyyə: VERIFIED-AUTO (headless test, collision/LOS audit) + VERIFIED-DESKTOP (software GL şəkillər). Android NOT VERIFIED.

## Qəbul meyarları
| # | Meyar | Nəticə | Sübut |
|---|---|---|---|
| 1 | Trim yalnız vizualdır: collision shape, body, işıq, hissəcik əlavə olunmur | PASS | `tests/test_trim_visuals.gd` (fake + real Citadel: shape sayı eyni, trim altında CollisionObject3D 0) |
| 2 | Collision / LOS / hitbox dəyişmir | PASS | `map_audit.py --check`: "collision + LOS fingerprints unchanged"; `verify_invariants` 29/29 |
| 3 | Trim divarın öz batch-inə birləşir (yeni draw call yoxdur) | PASS | test: trim ilə/trimsiz eyni batch sayı; `render/compare_*.txt`: trim ucbatından draw artımı 0 (HEAD ilə eyni 324/395 …) |
| 4 | Mobile-Low/Mid cəmi (6 sabit kadrın cəmi) draw və primitive ≤ +5 % (d705aae-yə qarşı) | PASS | `render/compare_phone.txt`: Low draws +0.7 % prims −6.4 %; Mid draws +0.5 % prims −4.1 % (desktop eyni sıradadır) |
| 5 | Hər sabit kadr ayrıca ≤ +5 % | **FAIL (bəyan olunmuş sapma)** | yalnız seyrək "facing_wall" kadrı (23 k primitive): Low +5.8 %, Mid +9.2 % (HEAD artıq +4.0 % idi: İP-4-ün üzən parçaları düzəltməsi +828 prim). Qərarlar №27 |
| 6 | Z-fight yaratmır (cornice divar üst müstəvisindən 12 sm aşağıda, eyni rəngli kollinear parçalar birləşdirilir) | PASS | test: cornice üstü divar üstündən ≥0.12 m aşağıda; map_audit z-fight sayı dəyişmədi (181 qalıq, hamısı əvvəlki false-positive) |
| 7 | Pilləkən, taxta hoarding, kiçik/nazik parçalar trimsiz | PASS | test (hoarding, post, stub, fence), Citadel-də 164 pilləkən bloku tanınıb |
| 8 | Əvvəl/sonra şəkillər (desktop + telefon profili, 13 sabit nöqtə) | PASS | `views/cmp_*.jpg` (sol əvvəl `3239625`, sağ sonra) |
| 9 | Öz tənqidi: ən zəif 3 | PASS (yazılıb) | `docs/overhaul/masonry.md` "İP-5 trim" bölməsi |

Sayğaclar (Citadel): 146 plinth + 159 cornice = 3368 üçbucaq (merge-dən əvvəl), 29 qısa/nazik parça atlanıb, 164 pilləkən bloku istisna.

## Ölçmə tələsi (öyrənilib)
`git worktree` təmiz checkout-da `.import` faylları yoxdur → personajlar yüklənmir və baseline ≈ −50 % çıxır. Baseline `.import` faylları kopyalandıqdan sonra təkrar ölçüldü (`baseline_d705aae_*.txt`).
