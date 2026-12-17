# Su və şəlalələr (İP-6)

Status: **PARTIAL**. Axan su shader-i, fəvvarə şəlaləsi, bənd (weir) aşması və splash diski IMPLEMENTED (VERIFIED-AUTO test + VERIFIED-DESKTOP software GL şəkil/video). Hissəcik splash-ları, su altı/boğulma zonası və səs NOT IMPLEMENTED. Android NOT VERIFIED.

## Nə dəyişdi
* `shaders/water_surface.gdshader`: opaque, 2 noise oxuması ilə axan səth, sahil və dalğa köpüyü; `flow` (m/s), `noise_scale`, `shape` (qutu/dairə), `ripple` (yalnız desktop, törəmə bump), `time_override` (deterministik kadr çəkilişi üçün).
* `shaders/waterfall.gdshader`: blend_mix, unshaded, `depth_draw_never`; UV.y boyunca düşən zolaqlar, aşağıya doğru köpük.
* `shaders/water_splash.gdshader`: düz köpük diski, genişlənən halqalar.
* `scripts/maps/water_visuals.gd`: `CanalWater*`, `FountWater*`, `WellWater*` host-larındakı mövcud meshlərə `material_override` qoyur (kölgə atmır); `WaterVisuals` qrupunda `FountainCascade` (konus + splash) və `WeirOverflow` (bənd üstündən aşan təbəqə + köpük zolağı) yaradır. `main.gd`-də xəritə qurulandan sonra, batcher-dən əvvəl çağırılır (ShaderMaterial parçalar batcher tərəfindən toxunulmur).
* Mobil: ripple söndürülür, ekran/depth teksturası oxunmur, işıq/hissəcik/collision əlavə olunmur.

## Yoxlama
* `tests/test_water_visuals.gd` (CI): hər su parçası shader alır, şəlalələr bir dəfə əlavə olunur (idempotent), collision/işıq/hissəcik yoxdur, kölgə söndürülüb, telefonda ripple 0, shader-lərdə screen/depth oxuması yoxdur, noise tikişsizdir, real Citadel-də collision shape sayı dəyişmir.
* `map_audit.py --check`: collision və LOS izi dəyişməyib; `verify_invariants` 29/29 (aşağıdakı STATUS-a bax).
* Sübut: `Evidence/overhaul/ip6-water/` (8 s video, stillər, əvvəl/sonra, perf).

## Dürüst boşluqlar
* Yalnız iki şəlalə var (fəvvarə, bənd). Xəritədə başqa şəlalə yoxdur; yenisini əlavə etmək xəritə quruluşunu dəyişərdi və toxunulmaz sayılıb.
* Splash yalnız düz disk; hissəcik splash-ı yoxdur (Android büdcəsi).
* Oyunda su damage/boğulma zonası yoxdur və əlavə edilmədi (gameplay qaydası).
* Səs (şəlalə audiosu) section-11 əlavəsidir, edilmədi.
* Android real cihazda yoxlanmayıb: NOT VERIFIED. Software GL kadr tezliyi ölçüsü deyil.
* Öz qiymətləndirmə ≈3.6/5 (su oxunaqlı və hərəkətlidir; bənd aşması kiçik, bir neçə kamera bucağında zəif görünür).
