# İP-3 sayğaclar (software GL, nisbi; real cihaz kadr tezliyi DEYİL)

Eyni kamera nöqtələri; «before» = `471a20a` (köhnə kürə+torus+OmniLight), «after» = yeni nüvə. draws / primitives.

| Nöqtə | before | after desktop | after phone (işıqsız) |
|---|---|---|---|
| A 5 m | 325 / 173110 | 323 / 136308 | 262 / 84491 |
| A 20 m | 389 / 200576 | 386 / 172022 | 312 / 111951 |
| A 40 m | 401 / 203274 | 379 / 170484 | 314 / 111921 |
| B 5 m | 353 / 209514 | 329 / 162000 | 277 / 105775 |
| B 20 m | 403 / 224234 | 392 / 186132 | 318 / 119589 |
| B 40 m | 411 / 224862 | 409 / 195410 | 332 / 121485 |

Yeni nüvə köhnəsindən bahalı deyil. Səbəb tam təcrid olunmayıb (ehtimal: işıq radiusu 8 m → 7 m, energy 2.8 → daha aşağı).

## Birbaşa görünüş (visual LOS) 
Fiziki ray yalnız collision görür, dekor collision-sızdır; ona görə görünən meshlərin iki tərəfli trimesh proxy-ləri ilə (müvəqqəti layer 1<<19) 2.5 m şəbəkədə yoxlandı. A sayt: 115 açıq nöqtə, ən uzaq 77.8 m; B sayt: 77 açıq nöqtə, ən uzaq 45.5 m. Saytlar memarlıqla qapalı olduğuna görə B-də 40 m-dən uzaq görünüş yoxdur.
