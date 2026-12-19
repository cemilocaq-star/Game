# Keyfiyyət profilləri (İP-7)

Status: **PARTIAL**. Yeni profil sistemi yaradılmadı: layihədə artıq `scripts/graphics_manager.gd` (LOW/MEDIUM/HIGH/ULTRA + telefon üçün ayrıca yüngül variant, AUTO seçim, FPS-ə görə düşmə) var. İP-7 onu üç profil adı ilə uyğunlaşdırır və ölçür.

| Prompt profili | Mövcud qarşılığı | Əsas düymələr (`settings_for`) |
|---|---|---|
| Mobile-Low | telefon + LOW | kölgə yox, glow yox, render scale 0.75, izdiham 0.5, normal map yox, ripple yox |
| Mobile-Mid | telefon + MEDIUM | kölgə yox, render scale 0.9, izdiham 0.75, normal map yox, ripple yox |
| Desktop-High | desktop + HIGH | kölgə 4 split / 80 m, glow, normal map (daş/kərpic/döşəmə), ripple |

Bu işdə əlavə olunanlar: `GraphicsManager.profile_name(quality, touch)`, `settings_for().water_ripple` (desktop və LOW-dan yuxarı), `main.gd`-də su ripple-ının pilləyə bağlanması, `tests/test_quality_profiles.gd` (CI).

## Ölçü (əvvəl `471a20a` → sonra HEAD, software GL, nisbi)
`Evidence/overhaul/ip7-profiles/perf_compare.md` və xam `render_{desktop,phone}.txt`. Xülasə (6 görünüşün orta draw / primitive):
* Mobile-Low: 288 → 298 draw (+3.7 %), primitive +0.4 %.
* Mobile-Mid: 300 → 310 (+3.3 %), primitive −0.6 %.
* Desktop-High: 489 → 490 (+0.1 %), primitive −0.7 %.
* Video yaddaş: desktop 90.6 → 91.5 MB, telefon 105.7 → 105.7 MB (texture yaddaşı yalnız bu ölçüdən bilinir; desktop-da normal map-lar ≈ +0.3 MB).
* Draw artımı əsasən su: ShaderMaterial parçalar batcher-ə düşmür (+ şəlalə/splash təbəqələri).

## Dürüst boşluqlar
* **Kadr vaxtı (frame time) ölçülmədi**: software GL cihaz FPS-i vermir; Android real cihazda ölçü NOT VERIFIED. `docs/overhaul/ANDROID_DEVICE_CHECKLIST.md` cihazda doldurulmalıdır.
* LOD: xəritə kodla qurulur və `static_world_batcher` + occlusion culling var; yeni LOD zənciri əlavə edilmədi (silah modelləri və xəritə parçaları üçün ayrıca LOD NOT IMPLEMENTED).
* Normal map hələ platforma (`is_touch`) ilə bağlıdır, pillə ilə yox; desktop LOW-da da normal map var.
* Uzaq oyunçu CPU update ölçüsündəki fərq (1177 → 887 µs) host səs-küyüdür, təkmilləşmə kimi təqdim edilmir.

## İP-7 (2-ci keçid): LOD zəncirləri
Status: **CODE COMPLETE — ANDROID NOT VERIFIED.** Əvvəlki "LOD NOT IMPLEMENTED" qeydi aradan qalxdı: personaj gövdəsi (3 mesh), su (ripple → yastı əkiz, effekt parçaları üçün məsafə həddi), hissəcik pool-u (tier tavanı) və trim (tier zənciri; məsafə ilə LOD ölçüldü və rədd edildi). Hər pillə ayrıca matç kimi ölçülür: `tools/qa/measure_tiers.sh` (`OXENWAR_MEASURE_TIER`), müqayisə `tools/qa/compare_render.py`. Nəticə: `Evidence/overhaul/ip7-lod/results.md`.

| Pillə | gövdə LOD aralıqları | su detalı | trim | spray (sistem × hissəcik) | su səsi |
|---|---|---|---|---|---|
| Mobile-Low | 13 / 33 m (Android) | 45 m | cornice ≥4 m | 1 × 8 | 2 |
| Mobile-Mid | 13 / 33 m (Android) | 75 m | plinth + cornice | 2 × 12 | 3 |
| Desktop-High | 22 / 55 m | 120 m | plinth + cornice | 3 × 28 | 4 |
Qeyd: gövdə aralıqlarının ×0.6 miqyası `set_face_distance(.., low_quality)` ilə gəlir; `low_quality` = `Engine.get_meta("oxenwar_low_quality", OS.has_feature("mobile"))`, yəni həqiqi Android quruluşunda hər iki mobil pillədə ×0.6. Masaüstündə `OXENWAR_FORCE_TOUCH=1` ilə aparılan ölçülər bu bayrağı açmır (22/55 m) — Android-də LOD qazancı ölçüdən böyük gözlənilir, amma NOT VERIFIED. Trim və su "xəritə qurulanda" tətbiq olunur (matçın başladığı pillə).
