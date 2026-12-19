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
| 5 | Kərpic / daş / döşəmə | PARTIAL | VERIFIED-AUTO (`test_wall_textures`, batcher testi, audit `--check`) + VERIFIED-DESKTOP (software GL) | bu commit | `Evidence/overhaul/ip5-masonry/`, `docs/overhaul/masonry.md` | trim/karniz həndəsəsi NOT IMPLEMENTED; Android NOT VERIFIED; rubric orta ≈3.6 |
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

## İP-5 nəticələri
* Kərpic 64 px/m running bond, daş 4 sıralı ashlar, döşəmə plitələri; AO baked; normal map yalnız desktop. Draw calls dəyişməyib (batcher normal-mapped parçalara öyrədildi, əks halda 300→1500 olurdu). Collision/LOS izi eyni, invariants 29/29.

## İP-6 nəticələri
* Su shader-i (axın, köpük, ripple yalnız desktop), fəvvarə şəlaləsi + splash, bənd aşması. 8 s video desktop və telefon profili üçün, əvvəl/sonra şəkillər, `tests/test_water_visuals.gd` CI-də. Draw calls əvvəlkinə yaxın (±14 fəvvarə kadrında), collision/LOS izi eyni. Status PARTIAL: hissəcik splash, audio, boğulma zonası yoxdur; Android NOT VERIFIED. Bax `docs/overhaul/water.md`.

## İP-7 nəticələri
* Mövcud keyfiyyət pillələri Mobile-Low/Mid və Desktop-High adlarına uyğunlaşdırıldı, su ripple pilləyə bağlandı, `tests/test_quality_profiles.gd` CI-də. Əvvəl/sonra: draw +0.1…+3.7 %, primitive ±1 %, video yaddaş ≤ +0.9 MB (software GL, nisbi). Status PARTIAL: frame time və Android NOT VERIFIED, yeni LOD zənciri yoxdur. Bax `docs/overhaul/quality_profiles.md`.

## Yekun
`docs/overhaul/FINAL_REPORT.md` yazıldı. Heç bir paket DONE deyil (İP-1 BLOCKED, qalanları PARTIAL); Android NOT VERIFIED.

## İP-0 (2-ci tapşırıq)
* `test_killcam_integration` 12/12 ardıcıl keçdi, engine xətası 0 (əvvəl 6 işdən 3-də «2 resources still in use»). `scripts/perf_probe.gd` + pauza menyusunda PERF TEST; testlər `test_perf_probe`, `test_perf_probe_game`. Səviyyə: VERIFIED-AUTO (desktop headless); telefonda NOT VERIFIED.

## İP-4 (2-ci keçid)
* 18 üzən parça düzəldildi (ip/dirək/bayraq mövqeyi), 103 iç-içə keçmə hamısı qəsdən (qayda ilə), 551 z-fight namizədindən 358 real bug 2 sm vizual ayırma ilə həll olundu (cədvəl `zfight_bias.gd`, 153 ad), 181 qalıq false-positive (hidden/not_flat). İzahsız tapıntı 0. Collision `geometry_sha256` HEAD ilə eynidir. Testlər: `test_map_classify.py`, `test_zfight_bias.gd`. Sübut: `Evidence/overhaul/ip4-map/`, sənəd `map_findings.md`. Səviyyə: VERIFIED-AUTO (həndəsi audit); şəkillər VERIFIED-DESKTOP qismən; Android NOT VERIFIED.

## İP-2 (2-ci keçid)
* `viewmodel_arm_rig.gd` + yenidən yazılmış `viewmodel_arms.gd`: dirsək (önqol dönür/uzanır), bilək əyilməsi, tapançada dəstək əlinin atəş əlinə sarılması, reload-da dəstək əli maqazinə. `test_viewmodel_rig.gd` (10 silah) və `test_viewmodel.gd` keçir; 160 kadr (10 silah × 8 vəziyyət × desktop/20:9) crosshair-də qol pikseli 0. Sübut: `Evidence/overhaul/ip2-viewmodel/states/`, sənəd `viewmodel.md`. Səviyyə: VERIFIED-AUTO + VERIFIED-DESKTOP (software GL); **CODE COMPLETE — ANDROID NOT VERIFIED**.

## İP-1 (2-ci keçid)
* İstinad şərti ləğv edildi: `ART_DIRECTION.md` koddan çıxarıldı (siluet, nisbət cədvəli, komanda rəngi, material, poliqon büdcəsi). Mövcud 6 görünüş yenidən qurulmadı (skelet/skin/klip toxunulmaz); əvəzinə ölçüldü və iki real çatışmazlıq düzəldildi: (1) komanda rəngi kiçik qol bandına bağlı idi → hər görünüşə çiyin bandı ×2, omba panel ×2, arxa panel (bədən sahəsində komanda payı ≈ 5–6 %, 80 m-də komanda təyini 4/12 → 11/12), (2) `TeamRing` hər personajda 4096 üçbucaq idi → 336. `tests/test_art_direction.gd` (CI), `tools/qa/measure_characters.gd`. Sübut `Evidence/overhaul/ip1-characters/`. Səviyyə: VERIFIED-AUTO + VERIFIED-DESKTOP (software GL); **CODE COMPLETE — ANDROID NOT VERIFIED**. Qalıq: qollar kapsuldan geniş (hitbox toxunulmaz).

## İP-3 (2-ci keçid)
* Server-authoritative Energy Core daşıma/atma/götürmə/plant: `bomb_carry.gd`, `oxenwar_network.gd` (`_objective_interact_for`, `_objective_drop_for`, snapshot `bomb_carry`), `main.gd` (F pick-up/plant, H drop, telefonda Drop, HUD, yerdəki nüvə işarəsi). Sübut: `Evidence/overhaul/ip3-carry/results.md` — `test_bomb_carry` (49 + fuzz), 4 mutasiya yoxlaması, real UDP online test keçir. Bot yoxdur (sənədləşdirildi). Səviyyə: VERIFIED-AUTO (headless + localhost UDP); **CODE COMPLETE — ANDROID NOT VERIFIED** (telefon düyməsi cihazda yoxlanmayıb).

## İP-5 (2-ci keçid)
* `scripts/maps/trim_visuals.gd`: plinth + cornice, collision-suz, divarın öz batch-inə birləşir (draw artımı 0). `tests/test_trim_visuals.gd` (CI), `tools/qa/compare_render.py`, `measure_tiers.sh` (hər pillə ayrıca matç, `OXENWAR_MEASURE_TIER`), `trim_stats.gd`. Sübut `Evidence/overhaul/ip5-trim/` (13 nöqtə əvvəl/sonra desktop+telefon, render ölçüləri, results.md). Büdcə d705aae-yə qarşı (cəm): Mobile-Low draws +0.7 % / prims −6.4 %, Mobile-Mid +0.5 % / −4.1 %; seyrək "facing_wall" kadrında prims +5.8 / +9.2 % (bəyan olunub, ASSUMPTIONS №27). collision/LOS audit və invariants 29/29 dəyişməyib. Səviyyə: VERIFIED-AUTO + VERIFIED-DESKTOP; **CODE COMPLETE — ANDROID NOT VERIFIED**.

## İP-6 (2-ci keçid)
* `scripts/maps/water_effects.gd`: sintez olunmuş tikişsiz su loop-u, 4 mövqeli səs mənbəyi (sound-path divar modeli ilə), pooled `CPUParticles3D` spray (pillə başına sabit sistem/hissəcik sayı). `GraphicsManager.settings_for()`: `water_voices`, `splash_systems`, `splash_amount`. `tests/test_water_effects.gd` (CI, mutasiya yoxlamalı). Sübut `Evidence/overhaul/ip6-water-fx/` (əvvəl/sonra şəkillər, per-pillə render müqayisəsi). Büdcə d705aae-yə qarşı (cəm): Mobile-Low draws +0.8 % / prims −6.4 %, Mid +0.6 % / −4.1 %. Səviyyə: VERIFIED-AUTO + VERIFIED-DESKTOP; **CODE COMPLETE — ANDROID NOT VERIFIED** (real səs çıxışı və cihaz performansı yoxlanmayıb).

## İP-7 (2-ci keçid)
* Personaj gövdəsi: 3 səviyyəli real mesh LOD (`soldier_mesh_kit.gd` `lod`, `soldier_builder.gd` `LOD_RANGES`, `set_lod_scale`), su LOD (`water_visuals.gd` `detail_range`, ripple → yastı əkiz), spray pool tavanı. Testlər: `test_art_direction.gd` (genişləndi), `tests/test_lod_chains.gd` (CI). Sübut `Evidence/overhaul/ip7-lod/`. d705aae-yə qarşı Mobile-Low draws −0.1 % / prims −24.6 %, Mid +0.2 % / −19.5 % (kadr cəmi); seyrək kadrda Low +5.8 %, Mid +9.2 % prim (bəyan olunub). Trim üçün məsafə LOD-u ölçüldü, rədd edildi. **CODE COMPLETE — ANDROID NOT VERIFIED.**
