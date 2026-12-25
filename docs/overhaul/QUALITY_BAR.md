# Keyfiyyət çubuğu (QUALITY_BAR)

Üslub qaydaları referans şəkildən yox, **mövcud kod + promptun mətnindən** çıxarılıb (referans verilməyib, bax ASSUMPTIONS.md №2).

## Üslub qaydaları
* **İdentitet:** low-poly, yumoristik, düz kölgəli (faceted) formalar; stilizə, foto-realistik yox. Böyük sadə formalar + az sayda oxunaqlı detal.
* **Siluet:** hər obyekt 30–50 m-də qara siluetdə tanınmalı; personajlarda papaq/çiyin/çanta forması, komanda rəngi aksenti qorunur.
* **Material sinifləri:** dəri, parça, metal, rezin, plastik ayrı roughness/metallic; emissive yalnız ekran, LED, enerji nüvəsi kimi mənalı yerlərdə.
* **Memarlıq səthi:** tikiş/məhlul xətti, real ölçü nisbəti, kərpic başına dəyər variasiyası, macro-noise ilə təkrarın gizlədilməsi; dağıntı görüntüsü yox.
* **Detal sıxlığı:** yaxın plan (30 sm–1 m) detallı, uzaqda sadə; açıq sahələri və görmə xətlərini doldurmayan detal.
* **Orijinallıq:** üçüncü tərəf IP/loqo/asset yoxdur; bomba tam uydurma «energy core» gadget-dir, real qurğu detalı yoxdur.

## Mövcud vəziyyət (baseline, `baseline/`)
| Göstərici | Dəyər |
|---|---|
| Personaj LOD0 üçbucaq | ghost 5824, neon 5560, operator 6048, scout 4948, sentinel 5496, vanguard 5928 (mövcud test tavanı 6500) |
| Personaj teksturası | albedo 512², normal 512², rough/metal 256² (6 look), ≤ 1024² atlas hədəfi daxilində |
| Skin | ≤ 2 influence/vertex, çəki cəmi 1, çəkisiz vertex 0 |
| Xəritə teksturası | 32×32 piksel (divar/ əşya), 128² (döşəmə) |
| Render (desktop, software GL) | LOW plaza ≈ 160–320 draw; MEDIUM plaza 265 draw / 140k prim; HIGH plaza 622 draw / 440k prim; 10 oyunçu update 1.18 ms/kadr |
| Render (phone profili) | LOW plaza 309 draw / 130k; MEDIUM 319 / 142k; HIGH 468 / 273k |
| Yaddaş (desktop sayğac) | static 125.9 MB, video 90.6 MB (phone: 127.2 / 105.7) |

## Təklif olunan büdcələr (baseline-a görə)
| Element | Büdcə | Əsaslandırma |
|---|---|---|
| Personaj LOD0 | ≤ 6500 tris (mövcud test tavanı) | baseline 4.9–6.0k; promptun 6–10k hədəfi mobil üçün yuxarı həddə lazım deyil |
| Personaj LOD1 | 3–5k tris | uzaq oyunçu; hazırda LOD0 üçün ayrıca LOD1 yoxdur (İP-1 bloklu) |
| Personaj atlası | ≤ 1024², ≤ 3 material | baseline 512² |
| Bomba | ≤ 2000 tris, 1 material, mobildə dinamik işıq YOX | hazırkı nüvədə `OmniLight3D` var ⇒ mobil profildə fake glow ilə əvəz |
| Viewmodel | əlavə kamera/SubViewport yox; ≤ +2 draw call | Android-first |
| Xəritə yeni səth | MEDIUM/LOW-da draw call artımı ≤ +5%, primitives ≤ +10%; HIGH-da ≤ +15% | baseline sayğacları |
| Su | mobil: yalnız shader (zərrəcik ≤ 24 sprite, ölçüb təsdiqlənəcək); reflection yalnız Desktop-High | |
| Tekstura yaddaşı | mobil əlavə ≤ 8 MB VRAM | baseline video 105.7 MB |
| Frame time | desktop: kadr başına CPU artımı ≤ 0.3 ms; Android: NOT VERIFIED | |

## Rubrika (1–5)
Siluet, material oxunaqlığı, detal sıxlığı, proporsiya, üz ifadəliliyi, OxenWar identiteti, texniki təmizlik (UV/normals/weights). DONE üçün heç bir kateqoriya < 3, orta ≥ 4. Cədvəl evidence/ ilə birlikdə saxlanır.
