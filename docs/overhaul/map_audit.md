# Xəritə vizual audit aləti (İP-4)

Status: **IMPLEMENTED + VERIFIED-AUTO** (alət və unit testlər); tapıntılar **statik analiz namizədləridir, vizual təsdiqlənməyib**. Xəritəyə TOXUNULMAYIB (collision hash dəyişməyib).

## Necə işləyir
* `tools/map_audit/audit_probe.gd`: Citadel-i yaddaşda qurur (read-only), hər MeshInstance3D-nin dünya qutusunu, materialını, teksturunu, collision-lu olub-olmadığını çıxarır; custom mesh-lərin winding/normal yoxlaması; bütün collision shape-lərin barmaq izi; 600 sabit fizik ray-in (seed 20260101) nəticə izi.
* `tools/map_audit/map_audit.py`: təhlil (numpy). `python3 tools/map_audit/map_audit.py --godot <godot>` → `maps/citadel/audit.json`; `--check` → collision/LOS izləri commit-dəki auditlə və `baseline/invariants.json` ilə üst-üstə düşmürsə exit 1 (vizual dəyişikliklərdən sonra «collision toxunulmaz» sübutu).
* `tests/test_map_audit.py` (CI + regressiya): sintetik həndəsədə üzən obyekt, dərin kəsişmə, z-fight, flip normal, texel sıxlığı, fingerprint fail-ləri.

## Nəticələr (`maps/citadel/audit.json`)
Mesh: 3019 ({'array': 285, 'box': 2712, 'prism': 22}), oxlara paralel təhlil olunan 2929, fırlanmış (rampa və s.) atlanan 90.

| Yoxlama | Nəticə |
|---|---|
| Üzən obyekt | 18 (zəng, divar bannerləri, bazar piştaxta detalları, quyu vedrəsi) |
| Dərin kəsişmə (≥15 sm, solid–solid) | 103 çüt |
| Z-fight namizədləri (eyni müstəvi, eyni istiqamət, fərqli rəng) | 551 çüt |
| Ekstremal ölçü (<1 sm və ya xəritədən böyük) | 0 / 0 |
| Flip normal | 0 / 168 üçbucaq |
| Texel sıxlığı | 32 px tile, dünya-fəza triplanar: 8–32 px/m (`texel_density` cədvəli); UV-dan asılı (triplanar olmayan) teksturalı mesh = 0 |

Ən çox təkrarlanan z-fight ailələri:
  * `SkinWallEE × WestPil`: 24 çüt
  * `BandW × WestPil`: 24 çüt
  * `BellPar × BellPost`: 24 çüt
  * `ButtS × SkinWall`: 16 çüt
  * `ButtN × SkinWall`: 16 çüt
  * `BandS × ButtS`: 16 çüt

Ən çox təkrarlanan kəsişmə ailələri:
  * `BellPar × BellPar`: 4 çüt
  * `BellPar × BellParW`: 4 çüt
  * `ButtS × Tower`: 2 çüt
  * `ButtN × Tower`: 2 çüt
  * `CmpSEnd × GateEnd`: 2 çüt
  * `CmpNEnd × GateSeg`: 2 çüt

## Dürüst məhdudiyyətlər
* Bu **namizəd siyahısıdır**: eyni müstəvidə iki qutu fərqli tonlu olsa belə, ikisi eyni dünya-triplanar teksturanı paylaşdığı üçün real titrəmə səviyyəsi bilinmir; gözlə yoxlanılmayıb. Dekorun divara qəsdən itələnməsi (`kəsişmə`) çox vaxt nəzərdə tutulub.
* UV «tilt/uzanma» yoxlaması: triplanar olduğu üçün UV açılışı yoxdur; texel sıxlığı tile ölçüsündən hesablanır, yəni hər səthdə eynidir. Qeyri-uniform miqyaslı mesh-lərdə uzanma ölçülmür.
* Fırlanmış qutular (90) kəsişmə/z-fight təhlilindən çıxarılıb.
* LOS nümunəsi yalnız fiziki collision-u görür (kolisiyasız dekor daxil deyil); məqsəd vizual dəyişikliklərin collision-u dəyişmədiyini sübut etməkdir, oyun balansı ölçüsü deyil.
* Tapıntılar bu paketdə DÜZƏLDİLMƏYİB: düzəlişlər İP-5 (kərpic/daş/döşəmə) çərçivəsində yalnız vizual səviyyədə və hər dəfə `--check` ilə collision toxunulmazlığı sübut edilməklə aparılacaq.
