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

## 2-ci keçid: qollar artıq sərt deyil (`scripts/viewmodel_arm_rig.gd`)
| Tələb | Necə həll olundu | Sübut |
|---|---|---|
| Dirsək hərəkəti | Hər qolun dirsəyi kamera fəzasında ekran kənarından aşağıda (`ELBOW_CAMERA`) asılır və silahın hərəkətinin 35 %-ni izləyir (`ELBOW_FOLLOW`), 9/s yumşaldılır. Önqol biləkdən dirsəyə qədər uzanır: silah yaw/pitch/recoil/reload-da önqol dönür və uzanıb-qısalır | `test_viewmodel_rig.gd`: 10 silahın hamısında silah 24° dönəndə önqol >2° dönür |
| Bilək hərəkəti | Önqolun yan yellənməsinin 30 %-i əlin `rotation.z`-inə ötürülür, ±0.35 rad ilə məhdud | eyni test (bilək əyilir və limit aşılmır) |
| Təbii tapança tutuşu | Tapança/revolverdə dəstək əli irəlidə havada deyil, atəş əlinin altından-solundan sarılır (`Vector3(-0.056,-0.052,0.020)`); sarılmış əlin düyün lövhəsi ovucun içinə çəkilib (kritik 1: əvvəl yumruğun üstündə sallanan blok görünürdü) | `pair_pistol_hip_phone.jpg`; test: dəstək əli atəş əlindən <9 sm |
| Əl–silah boşluğu yox | Atəş əli qundaq mənşəyindədir; dəstək əli ForeGrip-ə <6 sm; önqol biləkdən başlayır (<2 sm) | `test_viewmodel_rig.gd` |
| Reload | Dəstək əli maqazinə `RELOAD_REACH × sin(π·t)` qədər uzanır, əvvəl/sonda sıfır, atəş əli qundaqda qalır | eyni test |
| Kəsişmə / kamera kəsilməsi | Mövcud depth-squash viewmodel texnikası dəyişməyib; `capture_viewmodel.gd` 48 yoxlama (divar 0.1/0.3/0.6/2 m) yenə keçir | `Evidence/overhaul/ip2-viewmodel/states/viewmodel_report.json` |
| Crosshair örtülmür | 10 silah × 8 vəziyyət × 2 ekran (160 kadr): qolların mərkəzdəki 26 px diskə düşən pikseli **0**; ADS xaric bütün vəziyyətlərdə silahın özü də 0. ADS-də arpacıq mərkəzdədir (nişan xətti, qəsdən) | `states/crosshair_metrics.json` |
| Geniş telefon ekranı (20:9) | Hər vəziyyət 1200×540-də də çəkilib | `states/*_phone.jpg`, `all_*_sheet.jpg` |

Animasiyalar (mövcud `weapon_viewmodel_anim.gd`): idle nəfəs, atəş recoil-i, reload (sinif üzrə poza), silah dəyişmə; yeni qollar hamısına qoşulur (`player.gd` hər kadr `drive(reload_t, switch_progress)` çağırır).

Ən zəif 3 nöqtə (özüm tənqid etdim) və nəticə:
1. Pistoletdə sarılmış dəstək əlinin düyün lövhəsi yumruğun üstündə ayrıca blok kimi görünürdü → ovucun içinə endirildi və kiçildildi (düzəldildi).
2. Əl sarğısı ilə atəş əli bir-birinə kəsişir (iki qlove blob birləşir) → mövqe 4 mm sola/aşağı çəkildi, kəsişmə azaldı, lakin tam aradan qalxmadı: iki əlcək bir-birinə toxunur (qəsdən; tapança tutuşunda əllər toxunur). Qalıq: əllərin ayrı barmaqları yoxdur.
3. Reload ortasında silah kadrın alt kənarına enir və önqollar kadrdan çıxır → bu mövcud reload poza əyrisinin (silah aşağı enir) nəticəsidir; poza dəyişdirilmədi, çünki silah animasiyası bu paketin sərhədində deyil. Qol sərtliyi yox, kadr kəsilməsidir.

## Məlum qüsurlar (dürüst)
* Dirsək ekranın aşağısındadır (görünmür): «dirsək hərəkəti» yalnız önqolun bucağı və uzunluğu ilə görünür; real çiyin/qol skeleti yoxdur və barmaqlar ayrıca animasiya olunmur.
* Sleeve rəngi kosmetik kostyumdan gəlir.
* Software GL şəkilləri ilə Android GPU-da görünüş fərqli ola bilər; qol hərəkətinin hissi NOT VERIFIED (real cihaz yoxdur).
* Sol əl ForeGrip markerinə görə qoyulub. 10 silahın hamısı çəkilib (`all_weapons_sheet.png`, 48 yoxlama: çəkilir, kadrdadır, divar 0.15 m-də kəsilmir). Ləkələr: tapança/revolverdə də iki əl görünür (təkəlli poza yoxdur); iri silahların (2-ci, 5-ci, 10-cu) qundağı sağ kənarda kadrı çatdırır, bu silah modellərinin əvvəlki ölçüsündən gəlir və dəyişdirilməyib.
* Özünü qiymətləndirmə (referans və müstəqil rəyçi yox): silhuet 3, material 3, detal 3, proporsiya 3, OxenWar kimliyi 3, texniki təmizlik 4. Orta ≈ 3.2 → **DONE deyil**, polish lazımdır.
