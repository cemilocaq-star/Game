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

## İP-6 (2-ci keçid): səs və hissəcik splash — `scripts/maps/water_effects.gd`
Status: **CODE COMPLETE — ANDROID NOT VERIFIED.**

* **Səs:** fayl yoxdur; 2 s tikişsiz loop kodda sintez olunur (süzülmüş küy + 2/3/5 tam dövrlü titrəyiş). Mənbələr: fəvvarə, bənd, kanalın iki hissəsi. Hər səs `PATHS.resolve/apply` (divar arxasında tutqun və sakit, küncdən açıqlıqdan gəlir), SFX bus-u. Eşitmə radiusu 30 m, yeniləmə 4 Hz, eyni anda ən çox `water_voices` səs (Low 2 / Mid 3 / High 4).
* **Splash:** `CPUParticles3D` **pool**-u: sistem sayı (`splash_systems` 1/2/3) və hissəcik sayı (`splash_amount` 8 / 12–14 / 18–28) pillədən asılıdır və xəritədəki mənbə sayından asılı deyil; pool listener-ə ən yaxın spray mənbələrinə (fəvvarə halqası, bənd köpüyü) verilir. Hissəciklər 30 fps sabit, kölgəsiz, 40 m-dən uzaqda görünmür. Pillə dəyişəndə (`quality_changed`) pool yenidən qurulur.
* **Qərarlar:** nə əlavə damage/boğulma, nə oyun məntiqi, nə şəbəkə. Səs `--server`-də qurulmur (client bloku).
* **Öz tənqidim (ən zəif 3):** (1) hissəciklər kvadrat low-poly parçalardır, yumşaq damcı yox, Android büdcəsinə görə sayları az olduğu üçün fəvvarə dibində yalnız seyrək ağ nöqtələr; (2) səs sintezdir: real su qeydindən daha "küylü" eşidilir, real cihazda qulaqla yoxlanmayıb; (3) kanal səsləri yalnız iki sabit nöqtədir, kanal boyu hərəkət edəndə yaxınlaşma-uzaqlaşma kobud ola bilər.

## Su: oyun keyfiyyəti (2026-12-20) — `shaders/water_surface.gdshader`, `water_visuals.gd`, `water_effects.gd`

İstifadəçi tələbi: su peşəkar oyunlardakı kimi olsun. Bu keçiddə:

* **Dalğa normalları:** prosedural 128 px tikişsiz dalğa xəritəsi (`wave_texture()`: RG = normal əyilməsi, B = hündürlük; 3 oktav). Desktop iki qat (müxtəlif miqyas və istiqamət), telefon və uzaq əkiz bir qat. Əvvəl telefonda normal yox idi; indi telefonda da piksel başına normal var (eyni sayda tekstura oxuması).
* **Dərinlik işarəsi:** sahilə məsafəyə görə turkuaz (dayaz) → tünd (dərin); dayazlıqda şəffaflıq (0.58) dibi göstərir, dərində 0.94. Ekran/depth teksturası **oxunmur**.
* **Fresnel + günəş parıltısı:** üfüqə baxdıqca səth səmaya çevrilir; aşağı roughness (0.05) ilə dalğalarda kəskin günəş parıltısı; dayazda yumşaq daxili işıq.
* **Köpük:** sahildə dalğa ilə irəli-geri çəkilən, hündürlük səs-küyü ilə qırılan köpük + sürətli axında parlaq təpələr.
* **Şəlalə təbəqəsi:** iki rəngli gövdə, ən sürətli zolaqlarda parıltı, yandan baxanda sıxlaşan və ağaran kənar (rim). **Spray:** kvadrat çiplər əvəzinə yumşaq dairəvi damcı sprite-ı (`droplet_texture()`), 0.24 m.
* **Fəvvarə hövzəsi nüvədən səhv idi:** xəritədəki `FountRim` bütöv daş disk idi və suyu **tam örtürdü** (hövzədə su heç vaxt görünmürdü). Vizual halqa ilə əvəz olundu (`citadel_style.low_ring`, `citadel_kit._ring`); collision yox idi və dəyişmədi.
* **Sübut:** `Evidence/overhaul/water-pro/` (`compare_*.jpg` əvvəl/sonra, `after_*_fountain_top.jpg`). Test: `tests/test_water_visuals.gd` (dalğa xəritəsi tikişsiz, halqa deşiklidir və kənardan saat istiqamətindədir, collision yoxdur).
* **Dürüst:** həqiqi refraksiya, yumşaq sahil (depth-fade) və ekran-məkan əksi yoxdur — mobil büdcə üçün qəsdən; "peşəkar" görünüş proseduraldır, istinad şəkli ilə müqayisə olunmayıb; hərəkət (axın sürəti, köpük ritmi) yalnız deterministik dondurulmuş kadrlarla baxıldı; Android-də görünüş və kadr vaxtı NOT VERIFIED.
