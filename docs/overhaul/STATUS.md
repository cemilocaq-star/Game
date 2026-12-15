# STATUS (canlı jurnal)

Branch: `competitive-rounds`. Başlanğıc: `471a20a` (tag `pre-visual-overhaul`, işçi ağac təmiz idi, snapshot commit lazım olmadı).
Mühit: bulud workspace, Godot 4.4.1 headless + software GL; **Android cihaz yox, referans şəkil yox**.

| İP | Ad | Status | Doğrulama | Commit | Sübut | Açıq problemlər |
|---|---|---|---|---|---|---|
| 0 | Hazırlıq: toolchain, baseline, invariantlar, sənədlər | DONE | VERIFIED-AUTO | (bu commit) | `baseline/`, `tools/verify_invariants/` | Android ölçüsü/export CI-yə qalır |
| 1 | Personajlar | BLOCKED | — | — | — | referans şəkil verilməyib; pilot başlamaq olar, amma keyfiyyət standartı referanssız təsdiqlənə bilməz |
| 2 | Birinci şəxs viewmodel | NOT STARTED | — | — | — | |
| 3 | Bomba obyekti | NOT STARTED | — | — | — | daşıma/yerə düşmə serverdə yoxdur (ASSUMPTIONS №5) |
| 4 | Xəritə vizual auditi | NOT STARTED | — | — | — | |
| 5 | Kərpic, daş, döşəmə | NOT STARTED | — | — | — | |
| 6 | Su və şəlalə | NOT STARTED | — | — | — | şəlalə hazırda yoxdur (ASSUMPTIONS №6) |
| 7 | İşıq, material, LOD, profillər | NOT STARTED | — | — | — | |

## Hazırlıq nəticələri (İP 0)
* Mövcud testlər: **91/92 keçir**; `live_proxy` yalnız `godot` PATH-da olmadığı üçün düşmüşdü, PATH ilə keçir. 6 testdə əvvəldən engine `ERROR:` sətirləri var (exit 0), toxunulmayıb: `baseline/README.md`.
* `tools/verify_invariants`: bone/rest-pose/klip hash, face+emote adları, Citadel collision hash (full+base), spawn/site nöqtələri, 35 RPC şeması, skin qaydaları. Təmiz vəziyyətdə 29/29; baseline qəsdən pozulanda 3 dəyişiklik tutuldu (neqativ test).
* Performans baseline: `baseline/perf/`. APK ölçüsü və Android export: NOT VERIFIED (şablonlar yoxdur; CI).
