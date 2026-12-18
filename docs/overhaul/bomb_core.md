# Bomba obyekti: «Energy Core» (İP-3)

Status: **PARTIAL** (aşağıdakı «Reallaşdırılmayanlar»ə bax). Bomba tam uydurma cizgi film cihazıdır: sarı-qara zolaqlı «batareya qutusu», rəqəmli ekran, 3 LED, antena, daşıma qulpu. Real partlayıcı qurğunun heç bir texniki təfərrüatı yoxdur; ekran yalnız geri sayımı göstərir.

## Silhuet açarı
Alçaq yastı yarım-kub gövdə + üstündə qalın qara daşıma qulpu + sağ küncdə bir uzun antena və qırmızı ucluq. Uzaqdan (20–40 m) tanıyan əsas əlamət: **şaquli qırmızı/narıncı işıq sütunu** (kamera göyə baxmasa belə, divar üstündən görünür), yaxından (≤5 m) isə sarı gövdə + 2 rəqəmli ekran.

## Palitra və material
| Hissə | Rəng | Qeyd |
|---|---|---|
| Gövdə | xardal-sarı `#FFD21A` ailəsi, hər kərpicdə kiçik ton fərqi | OxenWar sarı/mavi/qırmızı komanda dilinə uyğun |
| Qapaq | kəhrəba | |
| Künc dirəkləri, relslər | polad-mavi boz | |
| Daşıma qulpu | rezin qara | |
| Ekran | tünd şüşə + sarı-krem 7-seqmentli rəqəmlər | emissive qrup 4/5 |
| LED-lər | qırmızı / yaşıl / mavi | emissive qrup 1/2/3 |

**1 mesh, 1 surface, 1 ShaderMaterial** (`shaders/energy_core.gdshader`): rəng/roughness/metallic vertex atributlarındadır (COLOR, UV, UV2), tekstura yoxdur, yəni yaddaş ≈ 0 MB.

## Büdcə (ölçülüb, `tests/test_energy_core.gd`)
| | Hədəf | Faktiki |
|---|---|---|
| Üçbucaq (gövdə mesh) | ≤ 2000 | **958** |
| Material | 1 | 1 |
| Dinamik işıq (mobil) | yox | yox (`setup(site, with_light=false)`), desktop-da 1 OmniLight3D, range 7 |
| Əlavə mesh | | glow quad, yer halqası, işıq sütunu (qarşılıqlı iki quad); hamısı unshaded, collision yoxdur |

## Vəziyyətlər (hamısı server snapshot-dan törəyir, öz state-i yoxdur)
`phase_of(snapshot)`: HIDDEN / PLANTING / ARMED / DEFUSING / DEFUSED.
* PLANTING: nüvə yerdən qalxır (`rise_of`), halqa `objective_progress` ilə dolur, ekran `--`.
* ARMED: ekran `bomb_fuse` geri sayımı (35→0), vuruş tezliyi 1.1→8 /s (`beat_rate`), qırmızı ton, LED-lər, işıq sütunu bətnində vurur.
* DEFUSING: mavi ton, yaşıl LED dolur.
* DEFUSED: yaşıl ton, ekran `--`, sütun zəifləyir.
İki client eyni snapshot ardıcıllığını alanda eyni pose alır (unit test, VERIFIED-AUTO). Lokal fuse sayğacı yalnız serverdən gələn `bomb_fuse` ilə yenidən sinxronlaşır.

## Reallaşdırılmayanlar (dürüst siyahı)
* **Daşıma / yerə düşmə / götürmə animasiyaları: NOT IMPLEMENTED.** Serverdə belə state yoxdur, prompt yeni client-authoritative state qadağan edir (ASSUMPTIONS №5).
* **Real ≥2-client şəbəkə renderi: NOT VERIFIED.** Yalnız eyni snapshot → eyni pose unit testi var.
* **Android: NOT VERIFIED.** Telefon profili (işıqsız) software GL-də çəkilib; real cihaz ölçüsü yoxdur.
* 40 m-də sütun ağac boşluqlarından nazik zolaq kimi görünür (görünür, amma zəif).
* Yaxından (5 m) sütunun alt hissəsi krem rəngli «dirək» kimi oxunur; qəsdən gövdənin üstündən (0.9 m) başlayır ki, gövdəni dumanlamasın.

## Öz-qiymətləndirmə (rubric 1–5; müstəqil rəyçi və referans YOXDUR)
Silhuet 4 · Material oxunuşu 4 · Detal sıxlığı 4 · Proporsiya 4 · OxenWar kimliyi 4 · Texniki təmizlik 4 · 40 m oxunuşu 3. Orta ≈ 3.9, heç biri <3; «DONE» üçün orta ≥4 tələb olunduğundan İP-3 **PARTIAL** qalır.

## Fayllar
`scripts/objective/energy_core_model.gd` (mesh generatoru), `energy_core_visual.gd` (state → görünüş), `shaders/energy_core*.gdshader`, `tests/test_energy_core.gd`, `tools/qa/capture_energy_core_studio.gd`, `tools/qa/capture_core_in_map.gd`, `tools/qa/make_core_sheet.py`. `scripts/main.gd` yalnız `_update_objective_core` daxilində dəyişib.


## Daşıma (carry) — server-authoritative (İP-3, 2-ci keçid)
Qaydalar `scripts/objective/bomb_carry.gd`-dədir (şəbəkəsiz test olunan təmiz funksiyalar), `oxenwar_network.gd` onları çağırır. Müştəri **heç nə qərar vermir**: yalnız `request_objective_interact()` (F / telefonda Use) və `request_objective_drop()` (H / telefonda Drop) göndərir və snapshot-dakı `bomb_carry {carrier, dropped, position}`-i oxuyur.

| Qayda | Harada |
|---|---|
| Raund başlayanda canlı hücumçulardan ən kiçik peer-id nüvəni daşıyır; bütün raundlarda sıfırlanır | `BombCarry.assign`, `_reset_round_state`, `_comp_prepare_round` (+ ilk canlı tikdə ehtiyat təyinat) |
| Yalnız daşıyan plant edə bilər (`may_plant`), yalnız hücumçu götürə bilər | `_objective_interact_for`, `_server_step_objective` (saxta plant ləğv edilir) |
| Götürmə: hücumçu, canlı, `PICKUP_RANGE` 2.5 m, raund LIVE, nüvə plant olunmayıb | `BombCarry.try_pickup` |
| Atma: daşıyan istəyi ilə; **ölüm, çıxış (disconnect), komanda dəyişməsi, otaqdan çıxma** tikdə aşkarlanır və nüvə son server mövqeyində düşür | `BombCarry.try_drop`, `step` |
| Plant olunandan sonra daşıma vəziyyəti təmizlənir; yerdə qalan nüvə boşluğa düşərsə (y < −20) yenidən təyin olunur | `step` |
| Faza/rejim/mövqe/peer yoxlamaları: yalnız demolition/competitive, LIVE faza, bitməmiş raund, tanınan peer | `_objective_interact_for`, `_objective_drop_for` |

Müştəri tərəfi: HUD «YOU CARRY THE CORE», «CORE DROPPED • PICK IT UP», «ESCORT THE CORE CARRIER»; yerdə qalan nüvə 2 mesh-li (kürə + şüa) işarə ilə göstərilir; telefonda Drop düyməsi yalnız daşıyana görünür. Snapshot sahəsi `_sanitize_carry` ilə tiplərə və sonlu qiymətlərə salınır.

**Botlar:** layihədə server tərəfli bot yoxdur (`scripts/`-də bot yaradan kod yoxdur), ona görə bot ssenarisi tətbiq edilmir; qaydalar yalnız `team_id`, `is_dead`, `global_position` görür, yəni gələcək bot eyni funksiyalardan istifadə edə bilər.

Testlər: `tests/test_bomb_carry.gd` (49 yoxlama, 3000 əməliyyatlıq seed-li fuzz: etibarsız/mənfi/nəhəng peer-lər, NaN/INF mövqe, faza dəyişmələri; hər əməliyyatdan sonra invariantlar), `tests/online/competitive_client.gd` (real UDP: tək hücumçu daşıyır, səhv arqumentli RPC-lər heç nəyi dəyişmir, atma/götürmə, müdafiəçi heç vaxt daşıyıcı olmur), `tests/test_hud_overlap.gd` (HUD/düymə/işarə).
