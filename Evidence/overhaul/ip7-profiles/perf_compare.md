# İP-7 profil sayğacları (software GL, nisbi, real cihaz DEYİL)

Əvvəl = `baseline/perf/render_*.txt` (`471a20a`); sonra = HEAD (İP-2…İP-6 tətbiq olunub). Eyni alət: `tools/qa/measure_match_render.gd` (10 oyunçu, Citadel). Mobile-Low = telefon+LOW, Mobile-Mid = telefon+MEDIUM, Desktop-High = desktop+HIGH.


## phone

| profil | 6 görünüşün orta draw: əvvəl → sonra | orta primitive: əvvəl → sonra |
|---|---|---|
| Mobile-Low | 288 → 298 (+3.7%) | 113321 → 113748 (+0.4%) |
| Mobile-Mid | 300 → 310 (+3.3%) | 121328 → 120608 (-0.6%) |
| Mobile-High (əlavə) | 397 → 406 (+2.2%) | 202112 → 202603 (+0.2%) |

Video yaddaş: 105.7 MB → 105.7 MB; static yaddaş: 127.2 → 129.6 MB; node sayı: 4879 → 4915; 10 uzaq oyunçu CPU update: 1138 → 885 µs/kadr (software-GL host, yalnız nisbi).

## desktop

| profil | 6 görünüşün orta draw: əvvəl → sonra | orta primitive: əvvəl → sonra |
|---|---|---|
| Desktop-Low (əlavə) | 234 → 244 (+4.4%) | 111704 → 112057 (+0.3%) |
| Desktop-Mid (əlavə) | 245 → 256 (+4.6%) | 118450 → 118880 (+0.4%) |
| Desktop-High | 489 → 490 (+0.1%) | 316162 → 313885 (-0.7%) |

Video yaddaş: 90.6 MB → 91.5 MB; static yaddaş: 125.9 → 129.0 MB; node sayı: 4837 → 4857; 10 uzaq oyunçu CPU update: 1177 → 887 µs/kadr (software-GL host, yalnız nisbi).
