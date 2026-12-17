# OxenWar — Vizual və Texniki Yüksəliş: Yekun Hesabat

Branch: `competitive-rounds` (origin-ə push edilib, force yoxdur, `main`-ə toxunulmayıb). Bütün ölçülər software GL ilə alınıb və yalnız **nisbidir**; heç bir Android nəticəsi VERIFIED-DEVICE deyil.

## 1. Ümumi status

| İş paketi | Status | Doğrulama səviyyəsi |
|---|---|---|
| İP-1 Personajlar | **BLOCKED** (istinad şəkli verilməyib; skelet/rigging/animasiya qadağandır) | — |
| İP-2 Viewmodel | PARTIAL (öz qiymət ≈3.2) | VERIFIED-AUTO (test + 48 yoxlamalı capture), VERIFIED-DESKTOP; Android NOT VERIFIED |
| İP-3 Bomba (Energy Core) | PARTIAL (≈3.9) | VERIFIED-AUTO, VERIFIED-DESKTOP; Android NOT VERIFIED |
| İP-4 Xəritə audit aləti | PARTIAL (alət hazırdır, tapıntılar düzəldilməyib) | VERIFIED-AUTO |
| İP-5 Kərpic/daş/döşəmə | PARTIAL (≈3.6; trim/karniz həndəsəsi yoxdur) | VERIFIED-AUTO, VERIFIED-DESKTOP; Android NOT VERIFIED |
| İP-6 Su/şəlalələr | PARTIAL (≈3.6) | VERIFIED-AUTO, VERIFIED-DESKTOP; Android NOT VERIFIED |
| İP-7 Keyfiyyət profilləri | PARTIAL | VERIFIED-AUTO (nisbi sayğaclar); frame time və Android NOT VERIFIED |

Heç bir paket DONE deyil: rubrika şərti (heç bir ölçü <3 və orta ≥4) yerinə yetməyib və ya Android doğrulaması yoxdur. Section 11 əlavə hədəfləri başlanmayıb (şərt: hamısı DONE).

## 2. Dəyişdirilən modellər, xəritələr və fayllar
* **Bomba:** `scripts/objective/energy_core_{model,visual}.gd` (958 üçbucaqlı orijinal cartoon qurğu), `shaders/energy_core*.gdshader`, `main.gd` `_update_objective_core`.
* **Viewmodel:** `shaders/viewmodel_surface.gdshader`, `shaders/weapon_skin.gdshader`, `scripts/viewmodel_fx.gd`, `scripts/viewmodel_arms.gd` (orijinal əlcəkli qollar), `scripts/player.gd` (divara yaxın geri çəkilmə, oxuma yalnız).
* **Xəritə görünüşü:** `scripts/maps/wall_textures.gd`, `citadel_style.gd`, `static_world_batcher.gd` (normal-map-lı parçaların birləşdirilməsi).
* **Su:** `scripts/maps/water_visuals.gd`, `shaders/water_{surface,splash}.gdshader`, `shaders/waterfall.gdshader`, `main.gd` qoşulması.
* **Profillər:** `scripts/graphics_manager.gd` (`profile_name`, `water_ripple`).
* **Alətlər/testlər:** `tools/verify_invariants`, `tools/map_audit`, `tools/qa/capture_*.gd`, `tests/test_{energy_core,viewmodel,wall_textures,water_visuals,quality_profiles,map_audit}`, CI (`.github/workflows/godot-ci.yml`), `tests/validate_project.py`.
* **Toxunulmayanlar:** xəritə collision-ları, şəbəkə/server məntiqi, raund həyat dövrü, bomba rejimi qaydaları, skelet/animasiya/üz, stamina, Tournament Town. Yoxlama: `verify_invariants` 29/29 və `map_audit --check` (collision + LOS izi dəyişməyib).

## 3. Commit-lər (`471a20a` baseline-dan sonra; hamısı `origin/competitive-rounds`-da)
* `04492f0` baseline, invariant aləti, planlaşdırma sənədləri
* `c1eb0cf` İP-3 Energy Core
* `3ef9434` İP-2 viewmodel
* `a1b7f1d` İP-4 xəritə audit aləti
* `733e893` İP-5 kərpic/daş/kobblestone
* `83cb414` İP-6 su və şəlalələr
* `cf66fc5` İP-7 profillər

Push: `git ls-remote origin competitive-rounds` HEAD-i `cf66fc5` göstərir (force-push və rebase olmayıb).

## 4. Performans cədvəli (software GL, nisbi; real cihaz yoxdur)
Mənbə: `Evidence/overhaul/ip7-profiles/perf_compare.md`. 6 görünüşün ortası, əvvəl `471a20a` → sonra HEAD:

| Profil | Draw | Primitive |
|---|---|---|
| Mobile-Low | 288 → 298 (+3.7 %) | 113 321 → 113 748 (+0.4 %) |
| Mobile-Mid | 300 → 310 (+3.3 %) | 121 328 → 120 608 (−0.6 %) |
| Desktop-High | 489 → 490 (+0.1 %) | 316 162 → 313 885 (−0.7 %) |

Video yaddaş: desktop 90.6 → 91.5 MB, telefon 105.7 → 105.7 MB. Draw artımı əsasən su (ShaderMaterial parçalar batcher-ə düşmür). Paket üzrə ölçülər: `Evidence/overhaul/ip3-bomb/perf.md`, `ip5-masonry/perf.md`, `ip6-water/perf.md`. **Kadr vaxtı (ms) ölçülməyib; Android: NOT VERIFIED.**

## 5. Test nəticələri
* `python3 tools/qa/run_regression.py --godot <godot> --output <dir>`: 98 yoxlama; yeni testlər (`map_audit`, `test_energy_core`, `test_viewmodel`, `test_wall_textures`, `test_water_visuals`, `test_quality_profiles`) exit 0. Baseline ilə yeganə fərq `test_killcam_integration` engine-error sayıdır (0/1) — baseline checkout-da da təkrarlanan **əvvəldən mövcud flaky** hal.
* `python3 tools/verify_invariants/verify_invariants.py` → 29/29.
* `python3 tools/map_audit/map_audit.py --check` → collision + LOS sha256 dəyişməyib, çevrilmiş normal 0/168.
* `python3 tests/validate_project.py` → 248 fayl keçdi (strukturaldır, Godot runtime/cihaz testi deyil).
* Log yolları sessiya scratchpad-indədir (`.../scratchpad/reg7/*.log`); təkrar üçün yuxarıdakı əmrlər kifayətdir.

## 6. Sübut yolları
`Evidence/overhaul/INDEX.md` və altındakı `ip2-viewmodel/`, `ip3-bomb/`, `ip5-masonry/`, `ip6-water/` (8 s video desktop+telefon), `ip7-profiles/`.

## 7. NOT VERIFIED və PARTIAL siyahısı
| Maddə | Səbəb | Bağlamaq üçün |
|---|---|---|
| İP-1 personajlar | istinad şəkli yoxdur | Şəkil verin; skelet/skin/animasiya toxunulmaz saxlanmaqla modelləmə |
| Bütün Android nəticələri | real cihaz yoxdur | `ANDROID_DEVICE_CHECKLIST.md`-ni cihazda icra edib FPS/frame time/istilik yazın |
| Bomba daşıma/götürmə/atma | serverdə carry/drop vəziyyəti yoxdur (qadağan zona) | Server dəyişikliyinə icazə verilərsə |
| Bomba 40 m oxunaqlılıq, 2 klientli şəbəkə render | zəif / yoxlanmayıb | 2 klientli real sınaq, rəng/ölçü artırılması |
| Viewmodel keyfiyyəti | qollar bərk, tapançalarda iki əl görünür | Qol animasiyası (rigging toxunulmaz olduğundan ayrıca icazə) |
| Xəritə audit tapıntıları (18 üzən, 103 dərin kəsişmə, 551 z-fight namizədi) | namizəddir, vizual təsdiqlənməyib, düzəldilməyib | Hər biri baxılıb xəritə kodunda düzəldilməli (collision-a toxunmadan) |
| Trim/karniz həndəsəsi (İP-5) | həyata keçirilməyib | Xəritə kitinə ayrıca parçalar |
| Su hissəcik splash, səs, boğulma | büdcə / qayda / section 11 | Android ölçüsündən sonra |
| LOD zənciri (İP-7) | əlavə edilməyib; normal map pillə ilə yox, platforma ilə bağlıdır | LOD qaydaları + normal map-ı tier-ə bağlamaq |

## 8. Məlum problemlər və növbəti addımlar
1. Android cihazda yoxlama (ən böyük boşluq; heç bir mobil iddia təsdiqlənməyib).
2. İP-1 üçün istinad şəkli.
3. Audit tapıntılarını vizual təsdiq + düzəliş.
4. Viewmodel qollarının keyfiyyətini 4-ə çatdırmaq; bomba oxunaqlılığı.
5. Su ölçüsünü və draw artımını (+≈10) cihazda yoxlamaq; lazım olsa su parçalarını batch-ə qaytarmaq.
6. `test_killcam_integration` flaky-sini ayrıca araşdırmaq (bu işin əhatəsindən kənar).
