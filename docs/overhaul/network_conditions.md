# Pis şəbəkə şəraiti testi (gecikmə, jitter, paket itkisi)

**Status: VERIFIED-AUTO yalnız emulyasiyada** (bir kompüterdə, localhost). Real mobil şəbəkə və real cihaz **NOT VERIFIED**.

## Necə işləyir

`tests/net_proxy.py` klient ilə server arasında UDP ötürücüdür: hər istiqamətdə gecikmə, ± jitter (paketlərin sırası da pozulur),
paket itkisi (təsadüfi və ya dəstə halında) və istəyə görə tam kəsilmə əlavə edir. Real server və real klient skriptləri işləyir.

```
tests/run_netcond_test.sh <godot> <profil> <ssenari>
```

| Profil | Bir istiqamətdə gecikmə | Jitter | İtki |
|---|---|---|---|
| `lan` | 0 | 0 | 0 |
| `mobile4g` | 40 ms | ±15 ms | 1 % |
| `badwifi` | 70 ms | ±40 ms | 4 %, dəstə halında (ölçülən 6–9 %) |
| `rural` | 120 ms | ±50 ms | 6 % |
| `blackout` | 40 ms | ±15 ms | 1 % + 6-cı saniyədə 2 s tam kəsilmə |

## Nəticələr

| Ssenari | Keçən profillər |
|---|---|
| `online` (vuruş yoxlaması, mövqe uzlaşdırması) | lan, mobile4g, badwifi, rural, blackout |
| `competitive` (raund, alış, öldürmə) | lan, mobile4g, badwifi, rural, blackout |
| `prematch` (isinmə, ortaq sayğac, gec qoşulma) | badwifi, rural (aşağıdakı qeydlə) |
| `stamina` | badwifi, rural |
| `reconnect` | mobile4g, badwifi, rural |

Cədvəldə olmayan cütlər işə salınmayıb.

## Tapıntılar

* **Matç sayğacı pis şəbəkədə iki oyunçuda eyni anda görünmür.** `rural` profilində fərq ~0,5 s oldu. Sayğac mesajı etibarlı
  kanalla gedir; paket itəndə təkrar göndərilir və bir oyunçuya gec çatır. Klient gecikmənin yarısını çıxır, amma təkrar göndərmə
  vaxtını bilmir. Server özü düzgün sayır. Raund dövrünə toxunulmayıb; bu test profillərində icazə verilən fərq `badwifi` üçün
  450 ms, `rural`/`blackout` üçün 750 ms-dir. Adi testdə hədd 250 ms olaraq qalır.
* `competitive` testində «hərəkət yenidən işləyir» yoxlaması sabit 0,4 s gözləyirdi və `badwifi`-da (RTT ~140 ms + itki) uğursuz
  olurdu. Test indi hərəkət görünənə qədər (ən çoxu 3 s) gözləyir; ölçülən ilk hərəkət 235–500 ms.
