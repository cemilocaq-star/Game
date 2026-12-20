# Sübut indeksi

Hər sətir: fayl, nəyi sübut edir, hansı əmrlə yaranıb, doğrulama səviyyəsi. Bütün sübut real build-dən (software GL) gəlir; montaj yoxdur.

| Fayl | Nəyi sübut edir | Əmr | Səviyyə |
|---|---|---|---|
| `baseline/regression_results.json`, `baseline/logs/` | 91/92 mövcud yoxlama keçir (1-i PATH problemi) | `python3 tools/qa/run_regression.py --godot <godot> --output <dir>` | VERIFIED-AUTO |
| `baseline/invariants.json` | rig/klip/face/collision/şəbəkə baseline hash-ləri | `python3 tools/verify_invariants/verify_invariants.py --godot <godot> --update` | VERIFIED-AUTO |
| `baseline/perf/render_{desktop,phone}.txt` | əvvəlki draw call / primitive / yaddaş sayğacları | `tools/qa/measure_match_render.gd` (xvfb, software GL) | VERIFIED-AUTO (sayğac; kadr tezliyi deyil) |
| `ip3-bomb/studio/*.png`, `lifecycle_sheet.png`, `lifecycle.gif` | nüvənin 6 görünüşü, 3 ekran dəyəri, plant→armed→defuse→defused həyat dövrü | `tools/qa/capture_energy_core_studio.gd` + `tools/qa/make_core_sheet.py` | VERIFIED-DESKTOP (software GL) |
| `ip3-bomb/map/{before,after_desktop,after_phone}_site{A,B}_{5,20,40}m.jpg`, `compare_site{A,B}.png` | real Citadel-də 5/20/40 m görünüş, əvvəl/sonra | `tools/qa/capture_core_in_map.gd` (`OXENWAR_FORCE_TOUCH=1` telefon üçün) | VERIFIED-DESKTOP |
| `ip3-bomb/perf.md` | draw/primitive əvvəl-sonra, visual LOS statistikası | eyni skript, `CAPTURE` sətirləri | VERIFIED-AUTO (nisbi) |
| `docs/overhaul/bomb_core.md` | büdcə, vəziyyətlər, dürüst boşluqlar, öz-qiymətləndirmə | | — |
| `ip2-viewmodel/compare_{fov,wall,aspects,aim}.png`, `before_*/after_*.jpg` | viewmodel əvvəl/sonra: FOV 100/60, divar 0.1/0.3 m, 4 aspect, ADS | `tools/qa/capture_viewmodel.gd` (əvvəl: `OXENWAR_BASELINE=1` ilə `471a20a` checkout) | VERIFIED-DESKTOP (software GL) |
| `ip2-viewmodel/report_{before,after}.json` | piksel sayı, bbox, 28 yoxlama | eyni alət | VERIFIED-DESKTOP |
| `maps/citadel/audit.json` | xəritə auditi: üzən, kəsişmə, z-fight, texel, normal, collision+LOS izi | `tools/map_audit/map_audit.py --godot ...` | VERIFIED-AUTO (statik analiz; tapıntılar vizual təsdiqlənməyib) |
| `ip5-masonry/compare_{desktop_1,desktop_2,phone}.jpg`, `before_*/after_*.jpg`, `textures_albedo_normal.jpg`, `perf.md` | real Citadel-də 8 görünüş əvvəl/sonra, tekstura vərəqi, draw/primitive/texture-mem | `tools/qa/capture_map_views.gd` (əvvəl: `471a20a` checkout) | VERIFIED-DESKTOP (software GL) |
| `ip6-water/` (video, stillər, compare, perf) | su shader-i, fəvvarə şəlaləsi, bənd aşması; 8 s ardıcıllıq desktop+telefon | `tools/qa/capture_water.gd` (ətraflı `ip6-water/INDEX.md`) | VERIFIED-DESKTOP (software GL) |
| `ip7-profiles/` (`perf_compare.md`, `render_*.txt`) | profil başına draw/primitive/yaddaş, əvvəl/sonra | `tools/qa/measure_match_render.gd` (phone: `OXENWAR_FORCE_TOUCH=1`) | VERIFIED-AUTO (software GL, nisbi) |
| `ip3-carry/results.md` | nüvə daşıma: test nəticələri, mutasiya yoxlamaları, real UDP online test | `tests/test_bomb_carry.gd`, `tests/online/competitive_client.gd` | VERIFIED-AUTO |
| `ip1-characters/` | personajlar: 6 görünüşün arxa/yan siluetləri, komanda rəngi əvvəl (`d705aae`)/sonra 25–80 m, ölçü JSON-ları (komanda piksel payı, üçbucaqlar, siluet eni) | `tools/qa/measure_characters.gd`, `tests/test_art_direction.gd` | VERIFIED-DESKTOP (software GL) / VERIFIED-AUTO |
| `ip2-viewmodel/states/` | qol rig: əvvəl (`d705aae`) / sonra, 10 silah × 8 vəziyyət, desktop + 20:9, crosshair ölçüsü, 48-yoxlamalı hesabat | `tools/qa/capture_viewmodel_states.gd`, `tools/qa/capture_viewmodel.gd` | VERIFIED-DESKTOP (software GL) / VERIFIED-AUTO |
| `ip4-map/` | audit tapıntılarının sinifləndirilməsi və düzəlişi | `tools/map_audit/classify.py`, `tools/qa/capture_spots.gd` | VERIFIED-AUTO / VERIFIED-DESKTOP (qismən) |
| `ip5-trim/` | trim/karniz: baseline `d705aae` və HEAD ölçüləri, per-pillə render müqayisəsi, 13 nöqtə əvvəl/sonra (desktop + telefon), results.md | `scripts/maps/trim_visuals.gd`, `tools/qa/measure_tiers.sh`, `tools/qa/compare_render.py`, `tools/qa/capture_map_views.gd` | VERIFIED-AUTO / VERIFIED-DESKTOP |
| `ip6-water-fx/` | su səsi + pooled spray: əvvəl/sonra şəkillər (fəvvarə, bənd; desktop + telefon), per-pillə render müqayisəsi, results.md | `scripts/maps/water_effects.gd`, `tests/test_water_effects.gd`, `tools/qa/capture_map_views.gd` | VERIFIED-AUTO / VERIFIED-DESKTOP |
| `ip7-lod/` | LOD zəncirləri: personaj 3 səviyyə (şəkil + siluet IoU), su/hissəcik, trim məsafə təcrübəsi (rədd), per-pillə render müqayisəsi | `scripts/soldier_mesh_kit.gd`, `scripts/soldier_builder.gd`, `scripts/maps/water_visuals.gd`, `tests/test_lod_chains.gd`, `tools/qa/capture_lod_figures.gd` | VERIFIED-AUTO / VERIFIED-DESKTOP |
| `relief/` | real kərpic/daş/plitə relyefi: əvvəl/sonra 6 görünüş (desktop + telefon), kərpic yaxın planı, per-pillə render cədvəli (`render_summary.txt`, `render_off/`, `render_final/`) | `scripts/maps/relief_visuals.gd`, `tests/test_relief_visuals.gd`, `tools/qa/capture_map_views.gd`, `tools/qa/measure_tiers.sh` | VERIFIED-AUTO + VERIFIED-DESKTOP (software GL, nisbi); Android NOT VERIFIED |
| `water-pro/` | oyun keyfiyyətli su: əvvəl/sonra (fəvvarə, kanal, bənd, quyu), fəvvarə yuxarıdan | `shaders/water_surface.gdshader`, `scripts/maps/water_visuals.gd`, `tools/qa/capture_water.gd`, `tests/test_water_visuals.gd` | VERIFIED-DESKTOP (dondurulmuş kadrlar); Android NOT VERIFIED |
| `map-polish/` | xəritə turu: suvaq/taxta/kirəmit teksturaları, ağac altlığı, planter; əvvəl/sonra kadrlar, render cədvəli (`render_desktop.txt`, `render_phone.txt`) | `scripts/maps/wall_textures.gd`, `scripts/maps/citadel_style.gd`, `scripts/maps/citadel/models/tree_model.gd`, `tools/qa/capture_map_views.gd` | VERIFIED-AUTO + VERIFIED-DESKTOP (software GL, nisbi); Android NOT VERIFIED |
