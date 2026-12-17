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
