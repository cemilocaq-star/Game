# Birinci şəxs viewmodel (İP-2)

Status: **IMPLEMENTED + VERIFIED-DESKTOP/AUTO** (software GL, real Android cihazı YOX → Android NOT VERIFIED).

## Nə dəyişdi
| Tələb | Əvvəl (`471a20a`) | İndi |
|---|---|---|
| Ayrı qollar | Yalnız silah modeli, qol yox | `scripts/viewmodel_arms.gd`: orijinal low-poly əlcək + manşet + qol (hər silah üçün 2 qol, <900 tris), silahın uşağıdır (bütün sway/recoil/reload tween-ləri daşıyır), ayrı mesh/material |
| Viewmodel FOV | Silah kamera FOV-u ilə dəyişirdi (FOV 100→60: 7132→17128 piksel, 2.4×) | `shaders/viewmodel_surface.gdshader` + `weapon_skin.gdshader`-in `viewmodel_enabled` budağı: sabit 86° (istirahət FOV-u, yəni istirahətdəki görünüş dəyişmir) |
| Divara girməmə | Divar 0.1 m-də silah kəsilir (11561→8304 piksel, yarısı divarın içində) | Depth squash: bütün vertexlər gözdən 0.06–0.10 m qalınlığında nazik təbəqəyə sıxılır (xy eyni nisbətlə miqyaslanır, şəkil dəyişmir). Silah/qol heç vaxt səviyyə həndəsəsi ilə kəsilmir |
| Divara yaxınlıqda davranış | — | Yalnız oxuma rey (mask 1, world): silah aşağı/yuxarı əyilir və kənara çəkilir, gözə yaxınlaşmır (`wall_pose`). Collision/hərəkət/şəbəkəyə təsir etmir |
| ADS | — | Qollar ADS zamanı model-fəzada aşağı enir (`AIM_SINK`), nişan şəkli təmiz qalır |
| Lokal 3-cü şəxs bədən | artıq `cull_mask=1` ilə gizli idi | Dəyişməyib, `test_third_person_view` keçir |
| Kölgə | Silah kölgə atırdı | Viewmodel mesh-ləri kölgə atmır (shadow pass işıq proyeksiyası istifadə edir, viewmodel riyaziyyatı onu pozardı; həm də mobil qənaət) |

## Texniki qeydlər
* Compatibility renderer ekran hədəfində proyeksiya y-ni çevirir: shader `abs(PROJECTION_MATRIX[1][1])` istifadə edir (ilk versiyada silah tərs görünürdü, test bunu yoxlayır).
* Sabitlər (`VM_FOV_COT`, `VM_DEPTH_BASE`, `VM_DEPTH_SLOPE`) iki shaderdə və `viewmodel_fx.gd`-də təkrarlanır; `tests/test_viewmodel.gd` hamısının eyni olduğunu yoxlayır (`#include` istifadə edilmədi ki, export-da asılılıq riski olmasın).
* GLB materialları paylaşılan resursdur: konversiya yalnız həmin modelin surface override-ına yazır; test sonradan qurulan modelin stock materialı saxladığını yoxlayır.

## Aspect matrisi (960×540, 1080×540, 1200×540, 800×600)
Hər nisbətdə (istirahət + ADS): silah və qollar çəkilir, bbox kadr içində, sol 12%-dən və yuxarı 20%-dən kənarda, ADS silahı mərkəzə yaxınlaşdırır. Rəqəmlər: `Evidence/overhaul/ip2-viewmodel/report_after.json` (48 yoxlama: 28 ümumi + 20 silah başına, hamısı keçir); «əvvəl» nəticəsi `report_before.json`.

## Yoxlama səviyyələri
* VERIFIED-AUTO: `tests/test_viewmodel.gd` (CI-də), 10 silahın hamısı: stock material qalmır, qol büdcəsi, shader sabitləri, FOV-dan asılı olmayan ekran mövqeyi (4 aspect × 3 nöqtə × 4 FOV), depth təbəqəsi, divar əyrisi.
* VERIFIED-DESKTOP: `tools/qa/capture_viewmodel.gd` (həqiqi `player.gd`, software GL, 28 yoxlama).
* NOT VERIFIED: Android GPU-da POSITION override davranışı və kadr vaxtı; toxunma ekranında real aspect/notch; real oyunçu hissi.

## Məlum qüsurlar (dürüst)
* Qollar sərt cisimdir: çiyinə bağlı deyil, silahla birlikdə hərəkət edir (əl animasiyası/barmaq yoxdur). Sleeve rəngi kosmetik kostyumdan gəlir.
* Sol əl ForeGrip markerinə görə qoyulub; bəzi silahlarda (məs. tapança) iki əl rejimi əlavə baxış tələb edə bilər. 10 silahın hamısı çəkilib (`all_weapons_sheet.png`, 48 yoxlama: çəkilir, kadrdadır, divar 0.15 m-də kəsilmir). Ləkələr: tapança/revolverdə də iki əl görünür (təkəlli poza yoxdur); iri silahların (2-ci, 5-ci, 10-cu) qundağı sağ kənarda kadrı çatdırır, bu silah modellərinin əvvəlki ölçüsündən gəlir və dəyişdirilməyib.
* Özünü qiymətləndirmə (referans və müstəqil rəyçi yox): silhuet 3, material 3, detal 3, proporsiya 3, OxenWar kimliyi 3, texniki təmizlik 4. Orta ≈ 3.2 → **DONE deyil**, polish lazımdır.
