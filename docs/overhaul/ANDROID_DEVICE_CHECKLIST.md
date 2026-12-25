# Android yoxlama siyahısı — 5 dəqiqə, yalnız telefon

Bu siyahı Claude-un cloud mühitində yoxlaya bilmədiyi hər şeyi əhatə edir. Kompüter, `adb` və ya kabel lazım deyil.
Mənə yalnız **(A) PERF TEST mətnini** və **(B) aşağıdakı bəli/xeyir cavablarını** göndərin. Başqa şey (şəkil, log) tələb olunmur.

## A. PERF TEST (1 dəqiqə ölçü + 1 dəqiqə oxuma)
1. Oyunu açın, **Citadel** xəritəsində matça girin (istənilən rejim, botsuz tək matç və ya sınaq otağı).
2. Pauza menyusunu açın (sağ yuxarıda **MENU**) → **PERF TEST** düyməsinə basın.
3. Menyunu bağlayın və 60 saniyə **normal oynayın**: fəvvarə meydanından bəndə (kanal) və evlərin yanından qaçın, bir neçə atəş edin, 2–3 uzaq oyunçuya baxın (matç yoxdursa yalnız xəritəni gəzin).
4. Nəticə mətni özü açılacaq. **COPY** düyməsinə basın (işləməsə, mətnə uzun basıb "hamısını seç → kopyala"). Mətni mənə yapışdırın.

Mətn orta FPS-i, 1% low-nu, ən uzun kadrı, draw call və primitive sayını, GPU adını, piksel nisbətini və keyfiyyət profilini verir.
Gözlənti (hədəf, vədi deyil): Mobile-Low ≥ 30 FPS, Mobile-Mid ≥ 45 FPS, ən uzun kadr < 100 ms.

## B. Bəli / xeyir sualları (hər birinə 10–20 saniyə)
Cavabı "B1: bəli, B2: xeyir (qısa izahat)…" formasında yazmaq kifayətdir.

| # | Nəyə baxın | "Bəli" nə deməkdir |
|---|---|---|
| B1 | **Qollar və silah.** Silahı çıxarın, qaçın, atəş edin, yenidən doldurun (RELOAD), bir divara yaxın durun | Qollar silaha **bağlı görünür** (qol silahdan qopmur), nişangahın ortasında qol/əl yoxdur, divara girmir |
| B2 | **Komanda rəngi.** İkinci cihaz/uzaq oyunçu (və ya sınaq otağında rəqib) 30–60 m məsafədə | Qırmızı və mavi oyunçunu **uzaqdan** ayırd edə bilirəm (çiyin, bel və kürək paneli, ayaq altı halqa) |
| B3 | **Enerji nüvəsi (bomba) daşıma.** Hücum (qırmızı) tərəfində başlayın | Yalnız bir oyunçuda "YOU CARRY THE CORE" yazısı var; digərlərində "ESCORT THE CORE CARRIER" |
| B4 | **Drop düyməsi.** Daşıyıcıda sağ tərəfdə **Drop** düyməsi görünür; basın | Nüvə yerə düşür, "CORE DROPPED • PICK IT UP" yazılır, işıq dirəyi/markeri görünür, yaxınlaşıb **Use/F** ilə götürmək olur, bir başqa hücumçu da götürə bilir |
| B5 | **Plant yalnız daşıyıcıdan.** Daşıyıcı olmayan hücumçu A/B zonasında | Plant/Use düyməsi plant etmir (yalnız nüvəni götürə bilər) |
| B6 | **Divar tərtibatı.** Hall, qala və şəhər divarlarına baxın | Divarların altında tünd **bünövrə** və yuxarıda açıq **karniz** zolağı görünür; titrəyən (z-fight) və ya üzən zolaq yoxdur |
| B7 | **Su səsi.** Fəvvarəyə yaxınlaşın, sonra divarın arxasına keçin, bəndə (kanal) gedin | Fəvvarə/bənd **səsi** yaxınlaşdıqca güclənir, divarın arxasında tutqun olur, uzaqda kəsilir; səs çatlamır/təkrar kəsilmir |
| B8 | **Su sprey.** Fəvvarə dibinə və bəndin köpük hissəsinə baxın | Ağ kvadrat damcılar görünür və kadr donmur |
| B9 | **Uzaq personaj LOD.** Uzaq oyunçuya yaxınlaşıb-uzaqlaşın (≈20 m və ≈50 m ətrafında) | Modelin birdən **dəyişməsi (pop)** narahat edici deyil; əl, ayaq, dəbilqə və komanda rəngi hər məsafədə yerindədir |
| B10 | **Su LOD.** Kanalın və fəvvarənin uzaqdan görünüşü | Uzaqdan su düz mavi qalır, yanıb-sönmə yoxdur |
| B12 | **Real kərpic/daş/plitə.** Qırmızı kərpic evə və daş divara 3–6 m yaxınlaşın, döşəməyə baxın | Kərpiclər və plitələr **qabarıq** görünür (kənarları işıqlanır), mortar çatlarında titrəmə yoxdur, uzaqlaşanda qabarıqlıq ani itir, amma narahat etmir |
| B13 | **Su.** Fəvvarə hövzəsinə (yaxından və yuxarıdan) və kanala baxın | Hövzədə **su görünür** (dalğa, parıltı, kənarda köpük), şəlalənin damcıları **yumru**dur (kvadrat deyil), kanalda axın hiss olunur |
| B14 | **Botlarla məşq.** Serverə qoşulmadan START basın, 30 saniyə gəzin və atəş edin | Xəritədə **7 bot** (3 komanda yoldaşı, 4 düşmən) gəzir və atəş edir; onlara dəyəndə zərbə işarəsi çıxır, sağlamlıq azalır, ölüb 4 saniyə sonra doğulursunuz; PERF TEST-də kadr sürəti bot olmayan kadrdan çox düşmür |
| B11 | **İstilik/akıcılıq.** PERF TEST-dən sonra telefon | Həddindən artıq qızmayıb, oyun donmadı |

## Nəticəni necə qiymətləndirəcəyəm
* PERF mətni olmadan heç bir "Android performansı" iddiası **VERIFIED-DEVICE** olmayacaq.
* Hər "xeyir" sətri üçün aid İP açılacaq və düzəldiləcək; "bəli" cavabları STATUS.md-də "VERIFIED-DEVICE (istifadəçi, cihaz modeli)" kimi qeyd olunacaq.
* Cihaz modeli, Android versiyası və sabit/qeyri-sabit şəbəkə haqqında bir sətir yazsanız, PERF mətni ilə birlikdə kifayətdir.

## Texniki məlumat (oxumaq məcburi deyil)
* PERF TEST: `scripts/perf_probe.gd`; pauza menyusu düyməsi `PerfShortcut`. Masaüstündə `--perf` / `OXENWAR_PERF=1`.
* Keyfiyyət profili AUTO-dur; mətndə "profile" sətri Mobile-Low / Mobile-Mid göstərir. Gövdə LOD diapazonları Android-də ×0.6 (13 / 33 m).
* Hər İP-nin avtomatik sübutu: `Evidence/overhaul/INDEX.md`. Bu siyahının əhatə etdiyi iddialar hamısı hazırda **NOT VERIFIED** (Android) səviyyəsindədir.
