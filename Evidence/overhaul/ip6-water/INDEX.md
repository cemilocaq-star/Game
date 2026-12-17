# İP-6 sübut indeksi

| Fayl | Nəyi göstərir | Əmr | Səviyyə |
|---|---|---|---|
| `fountain_sequence_{desktop,phone}.mp4` | 8.0 s (96 kadr, 12 fps) fəvvarə şəlaləsi; shader saatı əllə addımlanır | `tools/qa/capture_water.gd` + ffmpeg (`OXENWAR_FORCE_TOUCH=1` telefon üçün) | VERIFIED-DESKTOP (software GL) |
| `fountain_sequence_desktop_small.gif` | eyni ardıcıllığın kiçik GIF versiyası | `tools/qa/make_water_sheet.py` mənbəli kadrlar | VERIFIED-DESKTOP |
| `{desktop,phone}_{fountain_cascade,fountain_close,canal_flow,weir}.jpg` | stillər | `tools/qa/capture_water.gd` | VERIFIED-DESKTOP |
| `stills_{desktop,phone}.png` | 6 görünüşlük kontakt vərəqi | `tools/qa/make_water_sheet.py` | VERIFIED-DESKTOP |
| `compare_{fountain_close,canal_flow,weir}.jpg` | əvvəl (`471a20a`) / sonra | eyni alət, əvvəl üçün baseline checkout | VERIFIED-DESKTOP |
| `perf.md` | draw/primitive sayğacları | `WATER` sətirləri | VERIFIED-AUTO (nisbi) |
