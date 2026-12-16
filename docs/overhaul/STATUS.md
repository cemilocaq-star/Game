# STATUS (canlı jurnal)

Branch: `competitive-rounds`. Başlanğıc: `471a20a` (tag `pre-visual-overhaul`, işçi ağac təmiz idi, snapshot commit lazım olmadı).
Mühit: bulud workspace, Godot 4.4.1 headless + software GL; **Android cihaz yox, referans şəkil yox**.

| İP | Ad | Status | Doğrulama | Commit | Sübut | Açıq problemlər |
|---|---|---|---|---|---|---|
| 0 | Hazırlıq: toolchain, baseline, invariantlar, sənədlər | DONE | VERIFIED-AUTO | (bu commit) | `baseline/`, `tools/verify_invariants/` | Android ölçüsü/export CI-yə qalır |
| 1 | Personajlar | BLOCKED | — | — | — | referans şəkil verilməyib; pilot başlamaq olar, amma keyfiyyət standartı referanssız təsdiqlənə bilməz |
| 2 | Birinci şəxs viewmodel | PARTIAL | VERIFIED-AUTO (`test_viewmodel`) + VERIFIED-DESKTOP (software GL, 48 yoxlama, aspect matrisi, 10 silah) | bu commit | `Evidence/overhaul/ip2-viewmodel/`, `docs/overhaul/viewmodel.md` | funksional hədəflər (ayrı qollar, sabit FOV, divar kəsilməsi yox) ödənir; keyfiyyət rubric orta ≈3.2 (<4); tək əlli silahlarda da iki əl; Android NOT VERIFIED |
| 3 | Bomba obyekti | PARTIAL | VERIFIED-AUTO (büdcə, vəziyyət, 2 client eyni pose) + VERIFIED-DESKTOP (software GL şəkillər) | bu commit | `Evidence/overhaul/ip3-bomb/`, `docs/overhaul/bomb_core.md` | daşıma/düşmə NOT IMPLEMENTED (server state yox); real 2-client şəbəkə NOT VERIFIED; Android NOT VERIFIED; 40 m oxunuşu zəif |
| 4 | Xəritə vizual auditi | PARTIAL | VERIFIED-AUTO (alət + `tests/test_map_audit.py`, real xəritədə işlədi) | bu commit | `maps/citadel/audit.json`, `docs/overhaul/map_audit.md` | alət və audit.json hazır; tapıntılar vizual təsdiqlənməyib və düzəldilməyib (İP-5-də); fırlanmış 90 mesh təhlildən kənar |
| 5 | Kərpic, daş, döşəmə | NOT STARTED | — | — | — | |
| 6 | Su və şəlalə | NOT STARTED | — | — | — | şəlalə hazırda yoxdur (ASSUMPTIONS №6) |
| 7 | İşıq, material, LOD, profillər | NOT STARTED | — | — | — | |

## Hazırlıq nəticələri (İP 0)
* Mövcud testlər: **91/92 keçir**; `live_proxy` yalnız `godot` PATH-da olmadığı üçün düşmüşdü, PATH ilə keçir. 6 testdə əvvəldən engine `ERROR:` sətirləri var (exit 0), toxunulmayıb: `baseline/README.md`.
* `tools/verify_invariants`: bone/rest-pose/klip hash, face+emote adları, Citadel collision hash (full+base), spawn/site nöqtələri, 35 RPC şeması, skin qaydaları. Təmiz vəziyyətdə 29/29; baseline qəsdən pozulanda 3 dəyişiklik tutuldu (neqativ test).
* Performans baseline: `baseline/perf/`. APK ölçüsü və Android export: NOT VERIFIED (şablonlar yoxdur; CI).

## İP-3 nəticələri
* Yeni nüvə: 958 üçbucaq, 1 mesh/1 material/tekstura yox; mobildə dinamik işıq yox. Əvvəlkindən (kürə+torus+OmniLight) bahalı deyil (`Evidence/overhaul/ip3-bomb/perf.md`).
* Test: `tests/test_energy_core.gd` (CI-yə əlavə olunub), `verify_invariants` 29/29, collision hash dəyişməyib.
* Köhnə `validate_project.py` markeri (`PlantedEnergyCore_`) silinmiş implementasiyaya bağlı idi; eyni niyyətli 4 yeni yoxlama ilə əvəz olundu (zəiflədilməyib).
* Flaky: `test_killcam_integration` engine-error sayı 0/1 arasında dəyişir, həm yeni, həm baseline checkout-da təkrarlandı (İP-3-ə aid deyil).

## İP-2 nəticələri
* Silah 100°→60° FOV-da eyni ölçüdə qalır (əvvəl 2.4× dəyişirdi); divar 0.1 m-də silah kəsilmir (əvvəl yarısı divarın içində idi).
* Yeni fayllar: `scripts/viewmodel_fx.gd`, `scripts/viewmodel_arms.gd`, `shaders/viewmodel_surface.gdshader`; `weapon_skin.gdshader` və `player.gd` (yalnız birinci şəxs silah quruluşu və vizual wall pull-back) dəyişib. Collision, şəbəkə, animasiya skeleti toxunulmayıb.

## İP-4 nəticələri
* `maps/citadel/audit.json`: 3019 mesh; 18 üzən, 103 dərin kəsişmə çütü, 551 z-fight namizədi, 0 flip normal. Collision izi 876 shape (baseline ilə eyni), LOS izi saxlanıb; `--check` bunu sonrakı hər vizual dəyişiklikdə yoxlayır.
