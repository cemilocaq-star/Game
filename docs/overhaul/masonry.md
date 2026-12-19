# Kərpic / daş / döşəmə (İP-5)

Status: **PARTIAL**: tekstura, bond, AO və normal map IMPLEMENTED (VERIFIED-AUTO + VERIFIED-DESKTOP software GL); trim/karniz həndəsəsi **NOT IMPLEMENTED**; Android NOT VERIFIED.

## Nə dəyişdi
`scripts/maps/wall_textures.gd` (yeni, saf funksiyalar, fayl yox) + `citadel_style.gd` (bağlantı) + `static_world_batcher.gd` (normal-mapped parçaların birləşməsi).

| Səth | Əvvəl | İndi |
|---|---|---|
| Kərpic (`brick`) | 32 px/2 m = 16 px/m, 1 px mortar, boz | 128 px/2 m = 64 px/m: 0.50×0.25 m kərpic, 6 sm mortar, **running bond** (hər ikinci sıra yarım kərpic sürüşür), hər kərpicin ayrıca ton və incə rəng fərqi, bevel, çip/çuxurlar, mortar dənəsi |
| Daş (`stone`) | 32 px/4 m = 8 px/m, 16×8 blok | 128 px/4 m = 32 px/m: 4 sıralı ashlar (1.25 / 1.0 / 0.875 / 0.875 m), hər sırada fərqli enli bloklar, sıralar arası vertikal birləşmələr üst-üstə düşmür, bevel |
| Döşəmə (`cobble`) | 128 px/4 m, çox yumşaq birləşmə | eyni 1 m plitə ölçüsü, 9 sm birləşmə, plitə bevel-i, plitə başına ton fərqi, aşağı kontrast (böyük sahədə titrəməsin) |
| AO | yox | albedo-ya bişirilib (birləşmələrə yaxın tündləşmə) + yuxarı-soldan yumşaq işıq vurğusu: telefonda da görünür |
| Normal map | yox | yalnız desktop (`UI_PLATFORM.is_touch()` false): hündürlük xəritəsindən Sobel, 3 növ; telefon normal map-siz |
| World/triplanar UV | var | saxlanıb; texel sıxlığı: kərpic 64, daş 32, döşəmə 32 px/m (audit zolağı 4–64 daxilində) |

**Batcher.** Normal-mapped materiallar əvvəl birləşdirilmirdi: ilk versiyada draw calls 300 → 1500 oldu. `static_world_batcher.gd` indi dünya-triplanar normal-mapped parçaları birləşdirir və hər vertex-ə triplanar proyeksiya oxlarına uyğun tangent yazır (`triplanar_tangent`). Birləşmiş və birləşməmiş render orta mütləq fərq <1/255 səviyyəsində (0.25–0.93 / 255, parlaqlıq) → işıqlandırma eynidir. Draw calls əvvəlki ilə eyni (`Evidence/overhaul/ip5-masonry/perf.md`).

## Yoxlama
* `tests/test_wall_textures.gd` (CI): 128 px, deterministik, tile kənarında tikişsizlik, mortar payı 8–30%, ton yayılması, rəng sürüşməsinin kiçikliyi, normal vektorların vahid uzunluğu, running bond (qonşu sıralarda eyni vertikal birləşmə yoxdur), desktop normal map / telefon yox, batcher normal-mapped parçaları birləşdirir və hər vertex-də tangent var.
* `tests/test_static_world_batcher.gd` keçir (3025 mesh → 89 batch).
* `tools/map_audit/map_audit.py --check`: collision və LOS izləri dəyişməyib; `verify_invariants` 29/29.
* Şəkillər: `Evidence/overhaul/ip5-masonry/` (8 görünüş əvvəl/sonra desktop, telefon profili, tekstura vərəqi).

## Dürüst qeydlər
* **Trim/karniz/plinth həndəsəsi edilməyib.** Divar parçaları çoxdur; əlavə həndəsə z-fight/kəsişmə auditini artırar və yenidən qruplaşdırma tələb edir. Gələcək iş: yalnız vizual (collision-suz) plinth, `--check` ilə.
* Telefonda yaxından baxanda 1.5 sm texel + xətti filtr bir az yumşaq görünür (normal map yoxdur, AO və vurğu qalır).
* Normal map-in işıq istiqaməti həqiqi cihazda yoxlanmayıb; yalnız software GL.
* Texture yaddaşı: +0.3 MB desktop (3 normal map + 128 px tekstura), telefonda ≈ +0.1 MB.
* Özünü qiymətləndirmə (referans və müstəqil rəyçi yox): material oxunuşu 4, detal sıxlığı 4, OxenWar kimliyi 3, texniki təmizlik 4, silhuet (trimsiz) 3. Orta ≈ 3.6 → DONE deyil.

## İP-5 (2-ci keçid): trim / karniz — `scripts/maps/trim_visuals.gd`
Status: **CODE COMPLETE — ANDROID NOT VERIFIED.**

* **Nə:** hər kərpic/daş/suvaq divar qutusuna (0.3–3 m qalınlıq, ≥1 m uzunluq) plinth (0.5 m hündür, 9 sm çıxıntı, tünd ton ×0.58, yalnız yerdən qalxan ≥2 m divarlar) və cornice (0.3 m, 16 sm çıxıntı, açıq ton ×1.2, divar üstündən 12 sm aşağı, qapı lintelləri üstündən də keçir). Kollinear bitişik qutular bir parçaya birləşdirilir (daxildə gömülü uc üzləri yoxdur). Pilləkən blokları (hündürlüyü fərqli qonşu, eyni en) və taxta/çiçək/dam materialı istisnadır.
* **Necə:** `main.gd`-də xəritə qurulduqdan sonra, batcher-dən əvvəl çağırılır; hər parça divarın öz materialının (eyni tekstura/look) rəngi dəyişdirilmiş nüsxəsidir → batcher onları divarın mövcud batch-inə qatır (yeni draw call yoxdur). Collision shape, body, işıq, hissəcik əlavə olunmur. Server (collision-only) bu yolu işlətmir.
* **Pillələr:** `GraphicsManager.settings_for().trim`: LOW = yalnız cornice və yalnız ≥4 m uzunluqlu parçalar, MEDIUM/HIGH = plinth + cornice (≥1 m). Trim xəritə ilə birlikdə qurulur, yəni matçın başladığı pilləyə uyğundur (AUTO-nun sonradan endirməsi trimi dəyişmir).
* **Büdcə:** `Evidence/overhaul/ip5-trim/results.md` (draw +0.5…0.7 %, primitive cəmi −4…−6 % d705aae-yə qarşı; seyrək kadrda +5.8/+9.2 %, Qərarlar №27).
* **Öz tənqidim (ən zəif 3):** (1) mavi komanda daşlarında plinth tonu kontrastı aşağıdır (rəng divardan törədilir; sabit daş palitrası daha oxunaqlı, amma qonşu rəngli parçalarda z-fight riski gətirərdi); (2) dam (prism) saçaqları və tikinti künclərində (pilaster) trim yoxdur: siluet yalnız divar xəttində zənginləşir; (3) qapı yanlarında plinth açılışa 9 sm girir (vizual, kapsul keçir), yaxından baxanda qapı bir az dar görünür.
* **Rubric (özüm, referanssız):** oxunuş 4, silhuet 3.5, texniki təmizlik 4, büdcə 3.5 (seyrək kadr sapması). Orta ≈ 3.75.
