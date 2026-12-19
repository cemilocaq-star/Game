# İP-7 LOD zəncirləri — nəticələr (2-ci keçid)

Səviyyə: VERIFIED-AUTO (headless testlər, mutasiya yoxlaması) + VERIFIED-DESKTOP (software GL; saniyə/ms yox, yalnız nisbi sayğaclar). Android NOT VERIFIED.

## LOD zəncirləri
| Obyekt | Zəncir | Sübut |
|---|---|---|
| Personaj gövdəsi | 3 real mesh: 0–22 m tam (≈5.2–6.3 k üçbucaq), 22–55 m sadələşmiş (≈2.8–3.6 k, −46 %), 55 m+ siluet (≈1.9–2.6 k, −58…−68 %); aşağı keyfiyyətdə diapazonlar ×0.6 (üz LOD ilə eyni qayda). Komanda səthi, skin, ölçü (AABB ≤6 %) hər səviyyədə qalır; əl/ayaq/dəbilqə/jilet saxlanır | `tests/test_art_direction.gd` (CI): "eyni anda yalnız bir gövdə", komanda səthi, skin, AABB, hər pillə ≥25 % ucuz; `lod_silhouette.txt`: siluet IoU LOD1 ≥0.972, LOD2 ≥0.917; `lod_figures.png` |
| Su | səth: ripple (0–0.6·R) → yastı əkiz (0.6·R+); şəlalə, sprey disk, köpük R-dən uzaqda çəkilmir (Low 45 m / Mid 75 m / High 120 m); bənd tağı həmişə çəkilir | `tests/test_lod_chains.gd` (CI, mutasiya yoxlamalı) |
| Hissəciklər | spray pool: pillə tavanı (8 / 24 / 84 hissəcik), 40 m-dən uzaqda görünmür, boş sistemlər gizli | `tests/test_lod_chains.gd`, `tests/test_water_effects.gd` |
| Trim | pillə zənciri: Low yalnız cornice ≥4 m, Mid/High plinth + cornice; **məsafə ilə LOD yoxlandı və rədd edildi**: ayrı batch-lər draw artırır (+1.7…+4.3 pp), primitive qazancı cəmi −0.4…−1.1 pp | `experiment_trim_range90_*.txt`, ASSUMPTIONS №31 |

## Render büdcəsi (d705aae-yə qarşı, hər pillə ayrıca matç, 6 sabit kadrın cəmi)
```
WORST phone    HIGH   worst-view draws  +1.8% prims  +3.3% | TOTAL draws  +0.5% prims -15.3%  (not gated)
WORST phone    LOW    worst-view draws  +2.1% prims  +5.8% | TOTAL draws  -0.1% prims -24.6%  ok
WORST phone    MEDIUM worst-view draws  +2.1% prims  +9.2% | TOTAL draws  +0.2% prims -19.5%  ok
```
(desktop üçün `render/compare_desktop.txt`, hər kadr üçün sətirlər eyni fayllarda.)
Mobile-Low/Mid: draws −0.1…+0.2 %, primitive −24.6 / −19.5 % (əsasən personaj LOD-u və yenilənmiş team ring). Tək kadr: yalnız seyrək "facing_wall" kadrı Low +5.8 %, Mid +9.2 % primitive (ASSUMPTIONS №27).

## Ölçülməyənlər
Kadr vaxtı (ms), batareya, termal: software GL ilə ölçülmür, Android NOT VERIFIED (ANDROID_DEVICE_CHECKLIST.md).
