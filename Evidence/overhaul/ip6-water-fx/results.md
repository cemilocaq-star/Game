# İP-6 su: səs + hissəcik splash (2-ci keçid)

Səviyyə: VERIFIED-AUTO (headless test, mutasiya yoxlaması) + VERIFIED-DESKTOP (software GL şəkillər). Android və real səs çıxışı NOT VERIFIED (cloud mühitdə ALSA yoxdur, dummy driver).

| # | Meyar | Nəticə | Sübut |
|---|---|---|---|
| 1 | Hissəcik splash pool-dan gedir, pillə başına limit sabitdir | PASS | `tests/test_water_effects.gd`: Mobile-Low 1 sistem × 8 hissəcik (cəmi 8), Mid 2 × 12 (24), High 3 × 28; 4 spray mənbəyində belə yalnız tier-in sistem sayı emit edir |
| 2 | Mövqeli su səsi mövcud audio sistemində (SFX bus, `sound_paths.gd` divar/künc modeli) | PASS | test: aydın xətt cutoff ≥20 kHz, divar arxasında cutoff <10 kHz və ≥3 dB sakit; fountain/weir/2 kanal mənbəyi |
| 3 | Eyni anda səslənən səs sayı limitli (Low 2, Mid 3, High 4) | PASS | test: 5 mənbə eşidiləndə dəqiq 2 səs; mutasiya (limit silinir) testi qırdı |
| 4 | Səs faylı/lisenziya yoxdur, loop tikişsizdir | PASS | kodda sintez (`stream(kind)`), test: tikiş sıçrayışı siqnalın öz addımı qədərdir, 3 növ fərqli parlaqlıq (fountain > weir > canal) |
| 5 | Mənbədən kənarda səssizlik və hissəcik yoxdur | PASS | test (30 m eşitmə, 34 m spray) |
| 6 | Collision / işıq / body əlavə olunmur; collision və LOS izi dəyişmir | PASS | test + `map_audit --check` + invariants 29/29 |
| 7 | Draw/primitive büdcəsi (d705aae-yə qarşı, kadr cəmi) | PASS | `render/compare_*.txt`: Mobile-Low draws +0.8 % prims −6.4 %, Mid +0.6 % / −4.1 %. Sprey görünəndə +1 draw, +36 primitive (fountain kadrı: 370→371) |
| 8 | CPU: yeniləmə 4 Hz | PASS | `update_now` ≈12 µs/çağırış (desktop headless, boş tracer); fiziki tracer ilə sound-path 3–7 ray |
| 9 | Əvvəl/sonra şəkillər | PASS | `views/cmp_*_fountain_spray.jpg`, `cmp_*_weir_spray.jpg` (sol əvvəl `7d8914e`, sağ sonra) |

Mutasiya yoxlamaları: səs limiti silinəndə, `PATHS.apply` silinəndə test qırıldı (ilk versiyada ikisi də sağ qalırdı: test gücləndirildi).

## Su mesh-lərinin birləşdirilməsi (qərar)
Hər su səthi öz `ShaderMaterial`-ı ilə ayrı draw-dır (≈12 draw). Onları birləşdirmək üçün parça başına `half_extent/radius` uniformlarını vertex məlumatına köçürmək lazımdır (şeyder dəyişikliyi + vizual reqressiya riski). İP-6 əlavələri yalnız ≤ +1 draw (görünəndə) verdiyi və kadr cəmi büdcə daxilində qaldığı üçün birləşdirmə edilmədi (ASSUMPTIONS №29). İP-7-də ölçüləcək.
