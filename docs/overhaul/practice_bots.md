# Botlarla oflayn məşq (practice bots)

**Problem.** Server tapılmayanda START boş arena açırdı: hədəf, düşmən, zərər, ölüm yox idi. Telefonda tək oynayan üçün oyun "oyun" deyildi.

**Həll.** Oflayn rejimdə 4 v 4 bot döyüşü (oyunçu mavi; 3 komanda yoldaşı + 4 düşmən). Yalnız müştəri; server kodu dəyişməyib.

| Hissə | Fayl |
|---|---|
| Yol nöqtələri qrafı (2.6 m aralı, düz gediş kənarları) | `maps/citadel/bot_nav.json`, `scripts/bots/bot_nav.gd` (A*), `tools/qa/build_bot_nav.gd` (qurucu) |
| Atəş riyaziyyatı (kapsul + baş zonası ×1,5, serverlə eyni bədən) | `scripts/bots/bot_ballistics.gd` |
| Bot beyni, atəş, doğulma, oyunçunun HUD vəziyyəti | `scripts/bots/practice_bots.gd` |
| Qoşulma | `main.gd`: `_start_practice`, `_stop_practice`, `_apply_practice_state`; `player.gd`: siqnal `offline_shot` |

**Davranış.** Gəzir (hədəflər: oyunçu yeri, A/B sahələri, mərkəz, təsadüfi nöqtə); görmə sahəsi, məsafə və LOS ilə düşmən görür; reaksiya gecikməsi; silah sinfinə görə məsafə saxlayır, yan hərəkət edir; seriya + fasilə; səhv konusu məsafə və hərəkətlə böyüyür; vurulanda ətrafa baxır; ölən 4 saniyədən sonra düşməndən ən uzaq doğulma nöqtəsində doğulur (1,6 s qoruma). Oyunçu da eyni qaydada ölür/doğulur (kill cam öldürən bota baxır).

**Yoxlama.** `tests/test_practice_bots.gd` (atəş riyaziyyatı, hər qraf kənarı real collision-a qarşı, 150 s simulyasiya: 7/7 bot >40 m gəzir, ~1000 atəş, ~18 ölüm, heç biri yerə düşmür) və `tests/test_practice_integration.gd` (real `main.gd`: bot start, 7 avatar, hesab cədvəli, ölüm + kill cam + yenidən doğulma, onlayn otaq botları dayandırır). Şəkillər: `Evidence/overhaul/practice-bots/`.

**Məhdudiyyətlər (dürüst).** Android-də bot sayının kadr sürətinə təsiri və balans (çətinlik) **NOT VERIFIED**; botlar tullanmır, qum/su içində üzmür, qrenad atmır; yalnız Citadel (xəritə 0); qrafı xəritə dəyişəndə yenidən qurmaq lazımdır (test bunu tutur).

**Çətinlik seçimi.** Oflayn botlarla oynayanda pauza menyusunda **PRACTICE BOTS (offline)** bölməsində EASY / NORMAL / HARD düymələri var. Seçim dərhal tətbiq olunur və yadda qalır (`practice/bot_level`). `test_practice_integration` yoxlayır (VERIFIED-AUTO).
