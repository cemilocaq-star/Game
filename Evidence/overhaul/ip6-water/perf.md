# İP-6 sayğaclar (software GL, nisbi, real cihaz DEYİL)

Eyni kamera nöqtələri; əvvəl = `471a20a` (su materialı yoxdur), sonra = water_visuals tətbiq olunub.

| view | before draws / prims | after desktop draws / prims | after phone draws / prims |
|---|---|---|---|
| fountain_cascade | 352 / 178054 | 366 / 178172 | 316 / 114841 |
| fountain_close | 313 / 178376 | 317 / 177780 | 272 / 115931 |
| canal_flow | 346 / 159392 | 345 / 157446 | 280 / 98243 |
| canal_downstream | 320 / 141956 | 320 / 141504 | 278 / 94083 |
| weir | 292 / 128994 | 291 / 128584 | 258 / 85705 |
| well | 184 / 90252 | 185 / 89664 | 189 / 63647 |

Qeyd: «before» yalnız desktop profilidir (telefon baseline sayğacı bu işdə çəkilmədi; telefon sütunu başqa profil olduğu üçün before ilə birbaşa müqayisə edilməməlidir). Əlavə həndəsə: 2 şəlalə (konus 16 seqment + bir neçə düz zolaq), 1 splash diski. Frame time ölçülməyib (software GL cihaz FPS-i verməz).
