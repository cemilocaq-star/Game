# 7/24 server: vəziyyət, nə edildi, nə qaldı

## Canlı vəziyyət (2026-12-21, Render və Supabase API ilə yoxlanıb)

* Xidmət `oxenwar-game-server` (Frankfurt) **artıq `competitive-rounds` branch-ından qurulur**. Deploy `dep-dcknjik0916s73ev0qa0` (commit `db0a1c8`) 2026-12-21 19:14 UTC-də `live` oldu. `main` dəyişməyib (`0e678c1`).
* Render logu: `listening on WebSocket port 8081`, `open mode: guests may join...`, `server directory address: wss://oxenwar-game-server.onrender.com`.
* Supabase `oxenwar_servers` cədvəlində server sətri 15 saniyə əvvəl yenilənmişdi (`player_count 0`, `max_players 32`): **gizli açar (`OXENWAR_SERVER_SECRET`) doğrudur**, Edge Function imzalı sorğunu qəbul edir.
* Plan hələ **free**: 15 dəqiqə sorğu gəlməyəndə yatır (ilk qoşulmada oyun `/health` ilə onu oyadır, təxminən 1 dəqiqə).

## Mənim etdiklərim (Render panelinə toxunmadan, MCP Blueprint ilə)

1. `render.yaml`-a `branch: competitive-rounds` yazıldı, `create_blueprint(existingResources=adopt, autoSync=false)` ilə mövcud xidmət **yeni xidmət yaradılmadan** Blueprint `oxenwar-server` (`exs-dckj18d6e07s738854j0`) altına alındı. Plan göstərdi ki, tək dəyişiklik `UpdateBranch main → competitive-rounds`dır, gizli dəyişən tələb olunmadı; ondan sonra təsdiqləndi.
2. Starter plan cəhdi **rədd edildi**: `need_payment_info`. Render hesabında ödəniş kartı yoxdur. Bunu mən edə bilmərəm (kart məlumatı yalnız hesab sahibinindir).

## Blueprint nə deməkdir (bilmək lazımdır)
* Xidmət indi Blueprint-in idarəsindədir. Dashboard-da `render.yaml`-da yazılan sahələri (branch, plan, region, Dockerfile, health path, 3 sadə dəyişən) əllə dəyişsən, **növbəti sync onları geri yazır**.
* `OXENWAR_SERVER_SECRET` `render.yaml`-da `sync: false`-dur: Blueprint ona toxunmur, mövcud dəyər qalır.
* `autoSync` **söndürülüb**: `competitive-rounds`-a push canlı serveri özbaşına dəyişmir. Dəyişiklik üçün plan + təsdiq lazımdır (mən edirəm) və ya Dashboard → Blueprint → **Manual sync**.
* `competitive-rounds` `main`-ə birləşdirilərsə: `render.yaml`-dan `branch:` sətrini sil və Blueprint-in branch-ını `main` et (`update_blueprint`). Yoxsa xidmət silinmiş branch-a baxar.
* Blueprint-i silmək yalnız Dashboard-dadır; silinəndə xidmət qalır, sadəcə idarə olunmur.

## Starter (yatmayan server) — qalan yeganə addım sənindir
1. Render → Account/Workspace **Billing** → ödəniş kartı əlavə et. Starter qiyməti: **təxminən 7 $/ay** (0,5 CPU, 512 MB; saniyə üzrə hesablanır, istədiyin an `free`-yə qaytarıla bilər). Qiyməti özün Render qiymət səhifəsində təsdiq et.
2. Mənə "kart əlavə etdim" yaz. Mən `render.yaml`-da `plan: 0.5c-512mb` yazıb Blueprint planını çıxaracam, yoxlayıb tətbiq edəcəm və yeni deploy-u izləyəcəm.
RAM yoxlaması: yerli ölçmədə boş server prosesi **183 MB** (Python proksi ilə ≈200 MB). 512 MB-ın **~2,5 qat** altındadır. Çoxlu otaqda yük altında RAM ölçülməyib (**NOT VERIFIED**).

## Pulsuz yol (kart olmadan): pinqer
Render free plan ayda 750 saat verir; bir xidmət bütün ayı (≈744 saat) qapalı qala bilər, **əgər 15 dəqiqədən tez-tez sorğu gəlsə**.
1. Pulsuz xarici pinqer qur (UptimeRobot və ya cron-job.org).
2. URL: `https://oxenwar-game-server.onrender.com/status`, interval **10 dəqiqə**, GET.
3. Xəbərdarlıq e-poçtunu aç: `status` `ok` deyilsə sənə yazsın.
(Mən bunu qura bilmirəm: pulsuz Claude planında planlanmış tapşırıq yoxdur, GitHub-un planlı iş axını isə yalnız `main`-dən işləyir və `main`-ə toxunmaq qadağandır.)

## Kodda əlavə olunanlar
* `GET /status` (monitorinq, protokol versiyası, otaq kodu/ad yoxdur) və müştərinin qoşulmazdan əvvəl yoxlaması (protokol uyğunsuzluğu, dolu, donmuş və ya **yenidən başlayan** server → keçir və ya oflayn bot məşqinə düşür).
* **Özəl dinləyici:** Godot WebSocket dinləyicisi artıq yalnız `127.0.0.1`-də açılır (`OXENWAR_BIND`, entrypoint təyin edir; başqa yerdə susmaya görə `0.0.0.0`). Səbəb: Render logunda hər saniyə `Not enough response headers` xətası təkrarlanırdı (yerli testdə 0). **Xəta bununla dayanmadı** (proxy-ni əvvəl açmaq və `EXPOSE 8081`-i silmək də kömək etmədi), deməli kənardan gəlmir; ehtimal ki, Render-in daxili port yoxlamasıdır. Zərərsizdir.
* **Nəzarətli dayanma (drain):** Render redeploy zamanı `SIGTERM` göndərir. Entrypoint `OXENWAR_DRAIN_FILE` yazır; server yeni otaq/qoşulmanı səbəblə rədd edir (`Server is restarting, try again in a minute`), hər oyunçuya "Server is restarting in N seconds" göndərir (başlanğıcda və 3 saniyə qalanda), statusu `draining` edir və özü çıxır (oyunçu yoxdursa dərhal). Render 30 saniyədən sonra öldürür; drain 10 + 3 saniyədir.

## Gizli açar
`OXENWAR_SERVER_SECRET` Render-də və Supabase Edge Function-da eyni olmalıdır (README-yə bax). Heç vaxt söhbətə və ya GitHub-a yazma; mən də oxumuram və dəyişmirəm.

## Məhdudiyyətlər
* Otaq vəziyyəti yaddaşdadır: redeploy hələ də otaqları silir (artıq oyunçulara xəbərdarlıq gedir, amma matç saxlanmır).
* Real çox-cihazlı gecikmə/yenidən qoşulma testi cihazlarda aparılmayıb (**NOT VERIFIED**). Emulyasiya ilə (gecikmə, jitter, itki) yoxlanıb: `docs/overhaul/network_conditions.md`.
* Canlı `/status` cavabını bu mühitdən oxuya bilmirəm (şəbəkə icazə siyahısı və `robots`); canlılıq Render logu + Supabase sətri ilə yoxlandı.
