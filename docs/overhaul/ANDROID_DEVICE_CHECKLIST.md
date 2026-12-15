# Android cihaz yoxlama siyahısı

Cihaz yoxdur ⇒ aşağıdakıların heç biri hələ VERIFIED-DEVICE deyil. Cihazda aparın və nəticəni STATUS.md-ə yazın.

**Hazırlıq.** `adb devices` cihazı göstərsin; cihaz modeli, Android versiyası və build ID-ni qeyd edin (`adb shell getprop ro.product.model`, `ro.build.version.release`). Cihazı doldurun, ekran parlaqlığı sabit, «Battery saver» söndürülü, otaq temperaturu.

**Quraşdırma.** CI-dan APK götürün (`workflow_dispatch`), `adb install -r`. Quraşdırma ölçüsünü və ilk açılış vaxtını yazın.

| # | Yoxlama | Necə | Ölçülən göstərici |
|---|---|---|---|
| 1 | Başlanğıc | soyuq start → menyu | yükləmə vaxtı (s) |
| 2 | Keyfiyyət profili | Settings → Mobile-Low / Mobile-Mid | seçilən profil adı |
| 3 | FPS / frame time | Citadel-də 3 dəq. (plaza, avenue, south alley, spawn) | orta və 1% low FPS, frame time (ms), `adb shell dumpsys gfxinfo <pkg> framestats` |
| 4 | Yaddaş | oyunda 5 dəq. | `adb shell dumpsys meminfo <pkg>` (PSS, Graphics) |
| 5 | Temperatur | 15 dəq. davamlı oyun | `adb shell dumpsys battery` (temperature, onda bir °C), throttling var/yox |
| 6 | Viewmodel | bütün silahlar × idle/yeriş/atəş/reload; divara yaxın | silah/qol kəsilir? divara girir? |
| 7 | Aspect | 16:9, 18:9, 19.5:9, 20:9 (cihaz və ya `wm size`) | qol/silah kadrda qalır? |
| 8 | Bomba | plant və defuse; 5/20/40 m məsafədən | oxunaqlıq, FPS düşməsi |
| 9 | Su | kanal və şəlalə yanında | shader FPS, flicker/banding |
| 10 | Material/LOD | xəritəni gəzin | popping, texture streaming, flicker |
| 11 | 2 client | iki cihaz/biri PC: bomba vəziyyəti, uzaq oyunçu modeli | eyni vəziyyət görünür? |

Hər sətir üçün: cihaz modeli, Android versiyası, build ID, nəticə, ekran görüntüsü/log yolu.
