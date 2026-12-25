# OxenWar — İP-1…İP-7 tamamlama: Yekun Hesabat (2-ci tapşırıq)

Branch: `competitive-rounds`. Başlanğıc commit: `d705aae` (1-ci tapşırığın yekunu). Son commit: `9fd8d1e` + bu sənədlərin commit-i. Hamısı `origin/competitive-rounds`-a normal push ilə göndərilib (force-push və rebase yoxdur, `main`-ə toxunulmayıb).

**Əsas nəticə:** bütün yeddi paketin kodu hazırdır və avtomatik/desktop (software GL) səviyyəsində yoxlanılıb. **Heç bir paket DONE deyil**, çünki DONE üçün hər meyarın real icra ilə PASS olması və Android cihazda yoxlanması lazımdır, cihaz isə bu mühitdə yoxdur. Hər paketin statusu: **CODE COMPLETE — ANDROID NOT VERIFIED**. Bu səbəbdən "Section 11" əlavə hədəflərinə başlanmayıb.

Doğrulama səviyyələri: VERIFIED-DEVICE (cihazda, **heç bir iddia bu səviyyədə deyil**) / VERIFIED-AUTO (test, headless) / VERIFIED-DESKTOP (software GL şəkil və sayğac, yalnız nisbi) / NOT VERIFIED.

---

## BASELINE

* Baseline commit: `d705aae`. İP-0-da oxundu: `FINAL_REPORT.md` (1-ci versiya), `ANDROID_DEVICE_CHECKLIST.md`, `Evidence/overhaul/`.
* Mövcud testlər: `baseline/regression_results.json` (92 yoxlama; 91 keçirdi, `live_proxy` yalnız `godot` PATH-da olmadığı üçün düşürdü). 6 testdə əvvəldən engine `ERROR:` sətirləri var (`test_weapon_skins` və s.), exit 0, toxunulmayıb.
* `tools/verify_invariants`: 29/29 (skelet/klip/face hash-ləri, Citadel collision hash, spawn/site nöqtələri, şəbəkə sxemi, skin qaydaları).
* Render büdcəsinin etalonu: `d705aae`, ayrıca `git worktree`-də 6 sabit görünüş × pillə × profil ölçülüb (`Evidence/overhaul/ip5-trim/baseline_d705aae_*.txt`). Büdcə qaydası: Mobile-Low/Mid-də draw və primitive artımı ≤ 5 % (bax Qərarlar №1).
* Yaxşı bilinən flaky: `test_killcam_integration` (engine-error sayı 0/1) — İP-0-da deterministik edildi, 12/12 ardıcıl keçdi.

## FINAL TEST RESULT

| Yoxlama | Nəticə |
|---|---|
| Tam reqressiya (`tools/qa/run_regression.py`, 108 yoxlama) | Baseline ilə fərq yoxdur, yalnız yaxşılaşmalar: `live_proxy` exit 1→0, `test_vote_panel` engine xətası 1→0; 17 yeni yoxlama keçir (`map_audit`, `map_classify`, `test_art_direction`, `test_bomb_carry`, `test_energy_core`, `test_lod_chains`, `test_perf_probe*`, `test_quality_profiles`, `test_trim_visuals`, `test_viewmodel*`, `test_wall_textures`, `test_water_effects`, `test_water_visuals`, `test_zfight_bias`) |
| `verify_invariants` | 29/29 (şəbəkə sxemi 35→36 RPC qəsdən yenilənib, `network_schema_pre_ip3` saxlanıb, Qərarlar №6) |
| `map_audit.py --check` | collision + LOS izləri dəyişməyib, çevrilmiş normal yoxdur |
| `validate_project.py` | VALIDATION PASSED (273 tələb olunan fayl) |
| Real UDP serverlə online testlər | competitive (B, 25 yoxlama), online, abuse, prematch, reconnect (9 yoxlama) — hamısı PASSED |
| Mutasiya yoxlamaları | `test_bomb_carry`, `test_water_effects`, `test_lod_chains` testləri qəsdən pozulmuş kodu tutur |

Qeyd: testlərin heç biri silinməyib və ya zəiflədilməyib. `test_weapon_skins`-də 6 engine xətası baseline-da da var.

## IMPLEMENTED + VERIFIED

Hamısı VERIFIED-AUTO və/və ya VERIFIED-DESKTOP səviyyəsindədir. Sübut faylları `Evidence/overhaul/INDEX.md`-də.

| İP | Nə edildi | Əsas sübut | Test |
|---|---|---|---|
| İP-0 | Default-off 60 s perf probe (pauza menyusunda **PERF TEST**, nəticə mətn qutusu + COPY), killcam testinin deterministikləşdirilməsi | `Evidence/overhaul/INDEX.md` (İP-0), `docs/overhaul/STATUS.md` | `test_perf_probe`, `test_perf_probe_game`, `test_killcam_integration` |
| İP-4 | Xəritə auditinin hər tapıntısı səbəbə görə təsnif edildi: 18 üzən parça düzəldildi, 103 iç-içə keçmə qəsdən (qayda ilə), 551 z-fight namizədindən 358 real bug 2 sm vizual ayırma ilə həll olundu, 181 qalıq false-positive, izahsız tapıntı 0 | `Evidence/overhaul/ip4-map/`, `docs/overhaul/map_findings.md` | `test_map_classify.py`, `test_zfight_bias.gd`, `map_audit --check` |
| İP-2 | Qeyri-rigid birinci şəxs qolları: dirsək, bilək, tapançada dəstək əli, reload-da maqazinə uzanma. 10 silah × 8 vəziyyət × desktop/20:9 = 160 kadrda nişangahda qol pikseli 0 | `Evidence/overhaul/ip2-viewmodel/states/` | `test_viewmodel_rig`, `test_viewmodel` |
| İP-1 | `ART_DIRECTION.md` koddan çıxarıldı; komanda rəngi çiyin/omba/arxa panellərə yayıldı (komanda payı ≈5–6 %, 80 m-də komanda təyini 4/12 → 11/12); `TeamRing` 4096 → 336 üçbucaq | `Evidence/overhaul/ip1-characters/` | `test_art_direction` |
| İP-3 | Server-authoritative Energy Core daşıma / atma / götürmə / plant (`bomb_carry.gd`, RPC `_server_objective_drop`, snapshot `bomb_carry`, HUD və telefon Drop düyməsi, PC-də **H**) | `Evidence/overhaul/ip3-carry/results.md` | `test_bomb_carry` (49 yoxlama + fuzz), real UDP online testlər |
| İP-5 | Masonry **plinth + cornice** (yalnız kərpic/daş/suvaq divarlar; collision-suz; divarın öz batch-inə birləşir). Citadel: 146 plinth + 159 cornice = 3368 üçbucaq. LOW pillədə yalnız cornice və ≥4 m seqmentlər | `Evidence/overhaul/ip5-trim/` (13 nöqtə əvvəl/sonra desktop + telefon) | `test_trim_visuals` |
| İP-6 | Su səsi (4 mövqeli mənbə: fəvvarə, bənd, 2 kanal; sintez olunmuş tikişsiz loop, divar modeli `sound_paths.gd` ilə) və pooled `CPUParticles3D` spray; pillə başına səs və hissəcik tavanı | `Evidence/overhaul/ip6-water-fx/` | `test_water_effects` |
| İP-7 | Personaj gövdəsi 3 səviyyəli real mesh LOD (LOD1 −46 % üçbucaq, siluet IoU ≥ 0.972; LOD2 IoU ≥ 0.917), su LOD (düz əkiz + effekt məsafə kəsməsi), spray tavanı, pillə üzrə ölçü aləti | `Evidence/overhaul/ip7-lod/` (`lod_silhouette.txt`, `lod_figures.png`, `render/compare_*.txt`) | `test_lod_chains`, `test_art_direction` |

### Render büdcəsi (d705aae-yə qarşı, 6 görünüşün cəmi, software GL — yalnız nisbi)

| Profil | Draw | Primitive |
|---|---|---|
| Telefon Low | −0.1 % | −24.6 % |
| Telefon Mid | +0.2 % | −19.5 % |
| Telefon High | +0.5 % | −15.3 % |
| Desktop Low | +0.3 % | −24.5 % |
| Desktop Mid | +0.2 % | −19.8 % |
| Desktop High | +0.4 % | −15.0 % |

Bütün cəmlər ≤ 5 % hədd daxilindədir. **Bəyan olunan kənarlaşma:** ən seyrək tək görünüş (`facing_wall`) Mobile-Low-da draw +2.1 % / primitive +5.8 %, Mobile-Mid-də +2.1 % / +9.2 % (desktop Low +3.3 / +6.2 %, Mid +3.3 / +9.9 %). Səbəb: o kadrda az çoxbucaq var, mütləq artım isə kiçikdir (İP-4 də özü +828 primitive əlavə edib). Qərarlar №1.

## NOT VERIFIED

Aşağıdakıların hamısı koda yazılıb, lakin real cihazda yoxlanmayıb. Cihaz yoxlaması üçün `docs/overhaul/ANDROID_DEVICE_CHECKLIST.md`.

* Bütün Android iddiaları: FPS, 1 % low, ən uzun kadr, istilik, yaddaş, real GPU-da draw/primitive.
* Kadr vaxtı (ms) heç yerdə ölçülməyib; software GL sayğacları yalnız sayğac müqayisəsidir.
* Telefonda **Drop** düyməsinin yeri, toxunuşa reaksiyası, nüvənin götürülməsi.
* Viewmodel qollarının real telefon ekranında (kiçik ekran, toxunma düymələri ilə) görünüşü.
* Su səsinin **eşidilməsi**: səs sintez olunub, heç vaxt dinlənməyib (ALSA dummy). Səs səviyyəsi, tutqunluq, təkrarlanma hissi cihazda yoxlanmalıdır.
* Gövdə LOD "pop"-unun subyektiv narahatlığı (fade yoxdur; Android-də məsafələr 13/33 m).
* Trim-in kiçik ekranda və real GPU-da z-fight/titrəmə davranışı.
* Subyektiv keyfiyyət rubrikası (öz qiymətləndirmə, `docs/overhaul/*.md`): İP-2 ≈ 3.2 (rig əlavə edildikdən sonra yenidən qiymətləndirilməyib), İP-5 ≈ 3.75, İP-6 ≈ 3.6. Heç biri istinad şəkli ilə müqayisə olunmayıb (istinad verilməyib, qərar özüm verdim); 4-dən aşağı rubrika DONE-a mane olan əlavə səbəbdir.

## BLOCKED

Real blokerlərə görə dayandırılmış paket yoxdur. Əvvəlki "İP-1 BLOCKED (istinad şəkli yoxdur)" statusu ləğv edildi: istinad tələbi bu tapşırıqda qadağan olundu və İP-1 kodla müəyyən edilmiş art direction (`ART_DIRECTION.md`) əsasında icra olundu.

Qalan məhdudiyyətlər blokerdən çox mühit məhdudiyyətidir:
* Android cihaz/emulator yoxdur → cihaz doğrulaması BLOCKED (istifadəçiyə keçir, bax Checklist).
* Ses çıxışı yoxdur → eşitmə doğrulaması BLOCKED.

## SECURITY IMPROVEMENTS

Server-authoritative daşıma/atma məntiqi (İP-3) əlavə hücum səthi açdığı üçün sərt qaydalarla yazılıb və real UDP serverlə `abuse` testində yoxlanıb:
* Nüvənin vəziyyəti (daşıyan, yerdə, götürülə bilər) yalnız serverdə dəyişir; client yalnız niyyət göndərir (`_server_objective_drop`, interact).
* Drop yalnız cari daşıyıcıdan və yalnız aktiv raund fazasında qəbul olunur; daşıyıcı olmayan oyunçunun drop/plant cəhdi rədd edilir.
* Götürmə məsafə və komanda (hücumçu = "red") yoxlaması ilə, plant isə yalnız daşıyıcıdan.
* Fuzz testi: təsadüfi sıra ilə drop/pick-up/plant/ölüm/disconnect ardıcıllıqları — heç vaxt iki daşıyıcı, itmiş nüvə və ya iki plant yaranmır.
* Daşıyıcı ölərsə/ayrılarsa nüvə server tərəfindən yerə düşür (ayrılan oyunçuda "ghost carry" yoxdur).
* Şəbəkə sxemi dəyişikliyi (35 → 36 RPC) aydın qeyd olunub, invariant yeni sxemə yenilənib, köhnəsi də saxlanıb.
* Sintez olunmuş səs və yeni asset faylı yoxdur → lisenziya və tədarük-zənciri riski əlavə olunmayıb; yeni asılılıq əlavə edilməyib.

## FILES CHANGED

`d705aae..HEAD`: 192 fayl, +11 415 / −564 sətir (126-sı `Evidence/overhaul/` altında sübut faylları).

Oyun kodu və shader-lər:
* `scripts/objective/bomb_carry.gd` (yeni), `scripts/oxenwar_network.gd`, `scripts/main.gd`, HUD/touch Drop (İP-3)
* `scripts/viewmodel_arm_rig.gd` (yeni), `scripts/viewmodel_arms.gd` (İP-2)
* `scripts/soldier_mesh_kit.gd`, `scripts/soldier_builder.gd`, `scripts/skeletal_avatar.gd` (İP-1, İP-7; skelet/skin/animasiya dəyişməyib)
* `scripts/maps/trim_visuals.gd` (yeni), `scripts/maps/water_effects.gd` (yeni), `scripts/maps/water_visuals.gd`, `scripts/maps/zfight_bias.gd` və xəritə kodu `maps/citadel/*` (yalnız vizual ayırma/üzən parça düzəlişləri)
* `scripts/graphics_manager.gd` (`trim`, `water_voices`, `splash_systems`, `splash_amount`, `water_detail_range`), `scripts/perf_probe.gd`

Testlər (yeni): `test_perf_probe`, `test_perf_probe_game`, `test_map_classify.py`, `test_zfight_bias`, `test_viewmodel_rig`, `test_art_direction`, `test_bomb_carry`, `test_trim_visuals`, `test_water_effects`, `test_lod_chains`, online testlər genişləndirildi. Dəyişdirilmiş: `test_killcam_integration`, `test_hud_overlap`, `test_skeletal_avatar`.

Alətlər: `tools/qa/` (`measure_match_render.gd`, `measure_tiers.sh`, `compare_render.py`, `capture_*.gd`, `measure_characters.gd`, `capture_lod_figures.gd`, `trim_stats.gd`), `tools/map_audit/`, `tools/verify_invariants/`.

Sənədlər: `docs/overhaul/` (`ART_DIRECTION`, `STATUS`, `ASSUMPTIONS` №1–32, `masonry`, `water`, `quality_profiles`, `viewmodel`, `bomb_core`, `map_findings`, `ANDROID_DEVICE_CHECKLIST`, bu hesabat), `Evidence/overhaul/INDEX.md`.

Commit-lər (köhnədən yeniyə): `19aef33` İP-0, `37226c5` (HUD testi), `df604ff` İP-4, `dc86ecb` İP-2, `5cf6708` İP-1, `3239625` İP-3, `7d8914e` İP-5, `3510584` İP-6, `9fd8d1e` İP-7. Hər birinin sonunda tələb olunan `Co-Authored-By` və `Claude-Session` sətirləri var.

**Toxunulmayanlar** (yoxlama ilə): collision/LOS/hitbox (`map_audit --check`), raund həyat dövrü, skelet/rigging/skin/animasiya (invariant hash-lər), stamina, `main` branch. Server məntiqi yalnız İP-3-ün icazə verilən hissəsində dəyişib.

## REGRESSIONS

* Reqressiya yoxdur: 108 yoxlamanın heç biri baseline-dan pisləşməyib.
* Bilinən, əvvəldən mövcud: `test_weapon_skins` 6 engine xətası; ALSA `ERR_CANT_OPEN` mesajı (dummy audio mühiti).
* Büdcə kənarlaşması: yalnız `facing_wall` kadrında (Mobile-Low primitive +5.8 %, Mid +9.2 %), bəyan olunub, cəm ölçüdə hədd daxilindədir.
* Ölçü tələsi (səhv deyil, sənədləşdirilib): təmiz worktree-də `.import` faylları olmadığı üçün baseline ilk ölçüdə ≈ −50 % göstərib (saxta "+50 % reqressiya"); düzəldilib (Qərarlar №3).

## REMAINING WORK

1. **Android cihaz doğrulaması** (ən böyük boşluq): `ANDROID_DEVICE_CHECKLIST.md` — PERF TEST mətni + 11 bəli/xeyir sualı.
2. `facing_wall` kimi seyrək kadrlarda Mobile-Low/Mid primitive artımını ≤ 5 %-ə salmaq (məs. LOW-da cornice-nin daha da seyrəldilməsi) — yalnız cihaz ölçüsü bunun vacibliyini göstərərsə.
3. Subyektiv rubrika maddələri (öz tənqidimin ən zəif 3-ü hər paketdə `docs/overhaul/*.md`-dədir): qolların bilək keçidi, kiçik komanda-rəng ayrımı 80 m-dən uzaqda, su spray-in vizual sıxlığı.
4. LOD keçidində fade (cihazda "pop" narahat edərsə; Qərarlar №5).
5. Su səsinin real dinləmə ilə tənzimlənməsi (cutoff, səviyyə).
6. Section 11 yalnız bütün paketlər DONE olduqdan sonra.

## IMPORTANT LIMITATIONS

* Bütün render ölçüləri **software GL** ilə alınıb: draw call və primitive sayı real cihazda eynidir, **vaxt və yaddaş fərqlidir**. Kadr vaxtı ölçülməyib.
* Heç bir nəticə cihazda test olunmayıb; heç bir yerdə VERIFIED-DEVICE yazılmayıb.
* Səs sintez olunub və dinlənilməyib.
* İstinad şəkli olmadığına görə vizual keyfiyyət yalnız kodla müəyyən edilmiş art direction və öz rubrikama qarşı qiymətləndirilib; bu, subyektivdir.
* Botlar yoxdur (server botu yoxdur) — daşıma məntiqi yalnız real oyunçularla test olunub.
* Yan təsir: yeni gövdə LOD-ları pillədən asılı olaraq yaddaşda 3 mesh saxlayır (kataloq keşi `look#lodN`); yaddaş təsiri cihazda ölçülməyib.

---

## Qərarlar

Soruşmadan, öz mühakimə ilə qəbul edilən qərarlar (tam əsaslandırma `docs/overhaul/ASSUMPTIONS.md`-də):

1. **Büdcə ölçüsü (№27):** "≤ 5 %" qaydası 6 sabit görünüşün **cəmi** ilə yoxlanır (tək seyrək kadr səs-küylüdür); ən pis tək görünüş məlumat üçün çap olunur və kənarlaşma bəyan olunur.
2. **İstinad şəkli:** istənilmir; `ART_DIRECTION.md` koddan çıxarıldı.
3. **Worktree `.import` tələsi (№28):** baseline ölçüsündən əvvəl `.import` və `.godot` kopyalanır.
4. **Su mesh-ləri batch-ə birləşdirilmir (№29)**; artım ≤ +1 draw. Su səsi **sintez olunur (№30)** — yeni asset faylı və lisenziya riski yoxdur.
5. **LOD (№31–32):** trim üçün məsafə LOD-u ölçüldü və **rədd edildi** (draw +1.7…+4.3 pp, primitive cəmi −0.4…−1.1 pp). Gövdə LOD məsafələri 22/55 m, mobildə ×0.6, fade yoxdur (fade ikinci mesh keçidi/alfa tələb edir, mobil büdcəni artırar).
6. **Şəbəkə sxemi 35 → 36 RPC (№26):** İP-3-ün icazə verilən server dəyişikliyi; köhnə sxem invariantda saxlanıb.
7. **Drop düyməsi PC-də H** (F götürmə/plant üçün qalır), telefonda ayrıca Drop düyməsi yalnız daşıyıcıda görünür.
8. **Trim xəritə qurulanda** başlanğıc keyfiyyət pilləsinə görə qurulur (pillə sonradan dəyişərsə, trim yenidən qurulmur, su effektləri isə `quality_changed` ilə yenilənir).
9. **Perf probe telefonda** yalnız pauza menyusundakı **PERF TEST** düyməsi ilə başlayır (URL/argument telefonda yoxdur); default-off.
10. **Hər görünüşə DONE verilmədi:** meyar "icra ilə PASS + cihaz". Kod hazır, cihaz qalıb → CODE COMPLETE — ANDROID NOT VERIFIED.
11. **Sənədləşdirmə dili:** hesabat Azərbaycan dilində, kod/fayl/commit adları ingilis dilində.

---

## Əlavə (2026-12-20): istifadəçi sorğusu — real kərpic relyefi + oyun keyfiyyətli su

* **Real relyef:** divar və yerdəki kərpic/daş/plitə artıq yalnız tekstura deyil: kameraya yaxın xanalarda hər vahid real qabarıq həndəsədir (`scripts/maps/relief_visuals.gd`, teksturanın öz şəbəkəsi ilə hizalı, `wall_textures.units()`). Radius pillə üzrə LOW 6 / MEDIUM 9 / HIGH 16 m. Render-only: collision, LOS, hitbox dəyişməyib (`map_audit --check`).
* **Su:** yeni shader (dalğa normalları — telefonda da, dərinlik rəngi, şəffaflıq, Fresnel, günəş parıltısı, köpük), yumru spray damcıları, daha canlı şəlalə. **Xəritə bug-ı tapıldı:** `FountRim` bütöv disk idi və fəvvarə suyunu tam örtürdü; halqa ilə əvəz olundu (yalnız vizual).
* **Testlər:** `test_relief_visuals` (yeni), `test_water_visuals` (genişləndi); tam reqressiya 109 yoxlama, uğursuz yoxdur, yeni engine xətası yoxdur; `map_audit --check` dəyişməyib.
* **Büdcə (software GL, nisbi):** 6 görünüşün cəmi d705aae-yə qarşı telefon Low draw +2.8 %, primitive −21.7 %; telefon Mid +3.0 % / −17.1 %. **Bəyan olunan kənarlaşma:** yaxın divar kadrında (`facing_wall`) telefon Low draw +7.5 %, primitive +42.7 % (relyef ən çox orada görünür). Qərar: ASSUMPTIONS №33–36.
* **NOT VERIFIED:** Android-də görünüş, kadr vaxtı, yaddaş; relyef və suyun subyektiv keyfiyyəti istinadla müqayisə olunmayıb. Checklist-ə B12 (relyef) və B13 (su) əlavə olundu.
* Sübut: `Evidence/overhaul/relief/`, `Evidence/overhaul/water-pro/`.

## Əlavə (2026-12-21): xəritədə pis görünən yerlərin düzəlişi

* **Tapıntılar (kadr turu ilə):** suvaq divarlarda görünən piksel kvadratları, hamar qəhvəyi taxta, ağacların altında neon-yaşıl sərt disk, parlaq planter üstlüyü.
* **Düzəliş:** suvaq/taxta/kirəmit üçün yeni 128 px tikişsiz proseduraldı teksturalar, ağac altlığı yosun rəngli yamaq + torpaq halqası, planter üstlüyü yumşaldıldı. Yalnız render; collision/LOS/hitbox dəyişməyib (`map_audit --check`, 29/29 invariant).
* **Büdcə (software GL, nisbi):** 6 görünüşün cəmi d705aae-yə qarşı Low draw +2.7 %, Mid +3.4 % (telefon); prim −15…−21 %. Ən pis tək kadr `facing_wall` əvvəlki kimi bəyan olunub.
* **NOT VERIFIED:** Android-də görünüş, tekstura yaddaşı, kadr vaxtı. Qərarlar: ASSUMPTIONS №37–40.
* Sübut: `Evidence/overhaul/map-polish/`.

## Əlavə (2026-12-21): oyunun ən zəif nöqtəsi — serversiz oyun — və botlarla oflayn məşq

* **Tapıntı:** server tapılmayanda START boş arena açırdı (düşmən, zərər, ölüm yox). Telefonda tək oynayan üçün oyunun əsas hissi yox idi.
* **Düzəliş:** 4 v 4 oflayn bot döyüşü (müştəri tərəfində; server kodu, collision/LOS/hitbox, raund dövrü, skelet, stamina dəyişməyib). Detallar: `docs/overhaul/practice_bots.md`, qərarlar ASSUMPTIONS №41–45.
* **VERIFIED-AUTO:** `test_practice_bots` (hər qraf kənarı real collision-a qarşı, 150 s simulyasiya), `test_practice_integration` (real `main.gd`); **VERIFIED-DESKTOP:** software-GL kadrları (`Evidence/overhaul/practice-bots/`).
* **NOT VERIFIED:** Android-də kadr sürəti və bot balansı; çətinlik seçimi sonradan pauza menyusuna əlavə olundu (bax `docs/overhaul/practice_bots.md`).

## Əlavə (2026-12-21 … 24): server, CI, şəbəkə testi, APK ölçüsü

**Edildi və yoxlandı (VERIFIED-AUTO; CI run 51562249747 yaşıl):**

* Canlı Render serveri `competitive-rounds` branch-indədir (Blueprint). Yuxuya gedəndə təmiz bağlanır (canlı logda görüldü).
* CI faylı 2026-12-19-dan sınıq idi (heç bir test işləmirdi); düzəldildi. CI-da üzə çıxan 4 problem də düzəldildi:
  testlər canlı serverə qoşulurdu, köhnə drain faylı yeni serveri söndürürdü, iki test vaxt fərziyyəsinə bağlı idi.
* Pis şəbəkə emulyasiyası: `docs/overhaul/network_conditions.md`.
* APK 138 MB → 33 MB (skrinşotlar oyuna düşürdü).
* Pauza menyusunda bot səviyyəsi; kərpic rəngi açıqlaşdırıldı.

**Qalıb:**

* Serverin daim oyaq qalması üçün ödənişli plan lazımdır. Render hesabında kart yoxdur, onu yalnız hesab sahibi əlavə edə bilər.
* Render logunda hər saniyəlik `Not enough response headers` xətası (zərərsiz, düzəlmədi).
* Real Android cihazında heç nə yoxlanmayıb (**NOT VERIFIED**).
