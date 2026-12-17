# İP-5 sayğaclar (software GL, nisbi, real cihaz DEYİL)

Eyni kamera nöqtələri, `471a20a` əvvəl, yeni masonry sonra. Draw calls dəyişmir (normal-mapped parçalar batcher-də birləşir, tangent ilə).

| view | before draws / prims | after draws / prims | texture mem before → after |
|---|---|---|---|
| desktop_plaza_floor.png | 344 / 171420 | 354 / 172092 | 75.4 MB → 75.7 MB |
| desktop_avenue_west.png | 309 / 147458 | 309 / 147458 | 75.4 MB → 75.7 MB |
| desktop_avenue_east.png | 302 / 148244 | 302 / 148244 | 75.4 MB → 75.7 MB |
| desktop_south_alley.png | 181 / 69042 | 181 / 69042 | 75.4 MB → 75.7 MB |
| desktop_canal_bank.png | 287 / 120618 | 287 / 120618 | 75.4 MB → 75.7 MB |
| desktop_blue_gate.png | 223 / 99874 | 223 / 99874 | 75.4 MB → 75.7 MB |
| desktop_wall_closeup.png | 224 / 122710 | 224 / 122710 | 75.4 MB → 75.7 MB |
| desktop_wall_oblique.png | 230 / 122604 | 230 / 122604 | 75.4 MB → 75.7 MB |
| phone_plaza_floor.png | 286 / 104565 | 296 / 105237 | 90.9 MB → 91.0 MB |
| phone_avenue_west.png | 264 / 99047 | 264 / 99047 | 90.9 MB → 91.0 MB |
| phone_avenue_east.png | 258 / 96035 | 258 / 96035 | 90.9 MB → 91.0 MB |
| phone_south_alley.png | 178 / 38499 | 178 / 38499 | 90.9 MB → 91.0 MB |
| phone_canal_bank.png | 240 / 74519 | 240 / 74519 | 90.9 MB → 91.0 MB |
| phone_blue_gate.png | 219 / 79965 | 219 / 79965 | 90.9 MB → 91.0 MB |
| phone_wall_closeup.png | 206 / 79589 | 206 / 79589 | 90.9 MB → 91.0 MB |
| phone_wall_oblique.png | 217 / 83545 | 217 / 83545 | 90.9 MB → 91.0 MB |
