# 7/24 server: hazırkı vəziyyət və nə etmək lazımdır

**Yoxlanmış vəziyyət (2026-12-21, Render API ilə, yalnız oxuma):**
* Xidmət `oxenwar-game-server` (Frankfurt, **free** plan) `main` branch-ından qurulur; canlı deploy **5 dekabr** commit-idir (`0e678c1`). `competitive-rounds` (raund rejimi, bomba daşıma, yeni xəritə) orada **yoxdur**.
* Free plan 15 dəqiqə sorğu gəlməyəndə yatır; son 7 gündə heç bir log yoxdur, yəni server yatıb. Oyun ilk qoşulmada `/health` ilə onu oyadır (təxminən 1 dəqiqə).
* `autoDeploy` söndürülüb; deploy yalnız əl ilə/API ilə olur.

**Bu commit-də kodda nə əlavə olundu (deploy olunmayıb):**
* `GET /status` (`server/render_entrypoint.py` + `oxenwar_network.gd: build_status`): oyunçu sayı, boş yer, otaq sayı (faza/rejim üzrə), uptime, `protocol` versiyası. **Otaq kodu, istifadəçi ID-si və ad yoxdur** (endpoint açıqdır). Fayl 5 saniyədən bir yenilənir; 30 saniyədən köhnədirsə `"stale"` deyir (oyun prosesi donub). `tests/test_server_status.gd` və `tests/test_render_entrypoint.py` yoxlayır.
* Bu endpoint monitorinq və "yatmasın" pinqi üçün də yararlıdır.

## Yol A — pulsuz, praktiki olaraq 7/24 (pul yox)
Render free plan ayda 750 saat verir; bir xidmət bütün ayı (≈744 saat) qapalı qala bilər, **əgər 15 dəqiqədən tez-tez sorğu gəlsə**.
1. Pulsuz xarici pinqer qur (məsələn UptimeRobot və ya cron-job.org).
2. URL: `https://oxenwar-game-server.onrender.com/status`, interval **10 dəqiqə**, metod GET.
3. Xəbərdarlıq e-poçtunu aç: `status` `ok` deyilsə və ya cavab gəlmirsə sənə yazsın.
Qeyd: free plan hələ də CPU/RAM baxımından zəifdir (1 otaq 8 oyunçu üçün yetərli, çox otaq üçün yox) və redeploy zamanı otaqlar yaddaşdan silinir.

## Yol B — ödənişli (yatmayan, daha güclü)
1. Render Dashboard → `oxenwar-game-server` → **Settings → Instance Type** → **Starter** (və ya daha yüksək). Qiyməti Render səhifəsində özün gör və təsdiq et. Bu addımı API ilə etmək mümkün deyil.
2. Yatma bitir, pinqer lazım olmur.

## Yeni kodu canlı serverə çıxarmaq (yol A və B üçün eyni)
Canlı xidmət `main`-ə baxır, sən isə `main`-ə toxunulmasını istəmirsən. İki yol:
* **Dashboard → Settings → Branch** dəyərini `competitive-rounds` et, sonra **Manual Deploy → Deploy latest commit**. `main` dəyişmir.
* Yaxud `competitive-rounds`-u sınayıb razı qalandan sonra özün `main`-ə birləşdir.
Deploy-dan sonra yoxla: `https://oxenwar-game-server.onrender.com/status` cavabında `"status":"ok"` və `"protocol":1` görünməlidir (köhnə server `/status` bilmir və sadəcə `{"status":"ok","service":"oxenwar"}` qaytarır; bu, yeni kodun hələ çıxmadığını göstərir).

## Gizli açar
`OXENWAR_SERVER_SECRET` Render-də və Supabase Edge Function-da eyni olmalıdır (README-yə bax). Heç vaxt söhbətə və ya GitHub-a yazma.

## Məhdudiyyətlər
Otaq vəziyyəti yaddaşdadır (restart və ya redeploy otaqları silir). Real çox-cihazlı gecikmə/yenidən qoşulma testi hələ cihazlarda aparılmayıb (**NOT VERIFIED**).
