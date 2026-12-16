# G12.4-B | Prenos na MS1

Základ 69366c7b58ab30afdb5a87cbb3e08ea4ed65858e. Príprava a kontrola prenosu PASS. Skutočná tokenizácia, fyzická kapacita a empirické endpointy sú na Core nevyhodnotené. Toto vydanie nespúšťa inferenciu. [Handoff](HANDOFF.md) vyžaduje samostatný pokyn na živý beh.

## Artefakty a zaslepenie

Do MS1 Transfer/Import/G12.4-B boli prenesené G12.4-B.zip, G12.4-B.zip.sha256 a HANDOFF.md. Všetky tri boli spätne overené. SHA-256 ZIP je `6a0993810f9ed36173abffdd724ac9e4b63a18b315b74d3678da9aa6bfb98352`. Archív obsahuje presne run.py, runner.ps1, HANDOFF.md, protocol.json, profile.json, requests.jsonl, routing.json a manifest.json. Zdrojové hodnoty potrebné na experiment sú legitímna evidencia. Žiadne správne odpovede z kľúča, anotácie, názvy trajektórií v mapovaní, súkromné súbory, skórovací program ani Git história.

Na Core zachovať G12.4-B-Core/private-map.csv mimo repo. Viaže náhodný cell_id na pôvodný riadok design.csv, režim, bunku, zdroje, SHA-256 a slot. MS1 má iba anonymné kódy, pozície, okná, hash a šesť väzieb na kompletnú históriu na kontrolu tlaku. Tieto značky sa neposielajú modelu. Kontext a prítomnosť indexu sú nevyhnutne viditeľné v samotnom vstupe. Zaslepenie nezaručuje, že z textu nemožno odhadnúť rameno.

Zachovaná celá serializácia návrhu A vrátane promptu, všetkých options, num_ctx a num_predict, formátu, streamovania, keep_alive a think. Pri príprave sa každý riadok porovnal po bajtoch s pôvodným zachyteným telom. SHA-256 celého requests.jsonl `77fb6a30f6d95fa6ce75023fdffb473705400fc71263ef23a9651ebe2a38525e`. Deduplikácia iba pri identických plných telách. Osem trajektórií × dve vrstvy × šesť buniek = 96 priradení. Zo 64 faktorových buniek vzniklo 44 unikátnych úloh, 32 SQLite kontrol pridalo šesť. Spolu 34 krátkych a 16 dlhých. Bez opakovania, prepisu existujúceho capture alebo dodatočného generovania pri chybe. Príznak inference_authorized=false vo vstupnom profile A potvrdzuje, že samotný plán nie je oprávnením.

## Kontrola na MS1

Samostatné režimy kontroly integrity, merania tokenizácie a živého zberu. Zmrazený Ollama 0.40.22 umožňuje [vykreslenie bez generovania](https://github.com/ollama/ollama/blob/v0.40.22/server/routes.go) cez [_debug_render_only](https://github.com/ollama/ollama/blob/v0.40.22/api/types.go). Kontrola požaduje presný model a digest, jediný lokálny DEV backend, jeho vlastný llama-server s jedným slotom a aktívnu veľkosť okna podľa /api/ps aj argumentu procesu. Pri inom prostredí HOLD. Nepoužíva proxy ani externú službu.

Pre každý vstup dve vykreslenia, bežné a s vypnutým orezaním. Vyžadujú sa zhodné výsledky a celý system aj user obsah práve raz v správnom poradí. Toto sú neprodukčné renderovacie dotazy, bez generovania odpovedí. Presný render sa tokenizuje na [rovnakom bežiacom tokenizeri](https://github.com/ollama/ollama/blob/v0.40.22/llm/llama_server.go) so špeciálnymi tokenmi. Uchová sa text, tokenové ID a hashe. Podmienka prijatia je počet tokenov + 256 ≤ skutočné okno. Rezerva 1024 na doplnenie zdrojov bola alokovaná pri zostavení A, nesmie sa opäť odpočítať z hotovej požiadavky.

Pre šesť skracovaných prípadov sa počet tokenov plného dlhého OFF vstupu porovná s hranicou krátkeho okna s rezervou 256 a osobitne s rezervou 256 + 1024. Fyzický nedostatok kapacity sa smie tvrdiť len pri prvom prekročení. Inak loss meria účinok rozpočtovej politiky A. Identita zdrojov v oboch vykresleniach vylučuje ďalší neplánovaný výpadok na úrovni šablóny.

Pri živom behu musí prompt_eval_count zodpovedať kontrolnému počtu vrátane rámcov, so zhodným aktívnym oknom. Nezhoda znamená technické zastavenie bez retry. Je to kontrola renderu, dĺžky a rozpočtu. Nejde o priamy záznam interných tokenových ID pri generovaní. Limit odpovede je samostatný stav invalid_response. Chybná citácia zostane zachovaná na hodnotenie E. Každý slot archivuje request.json, response.ndjson a záznam v observations.jsonl. Časové údaje zahŕňajú TTFT, čas do prvého obsahu od začiatku slotu, čas chatu a slotu, načítanie, vyhodnotenie promptu, dekódovanie, tokeny, rezidenciu pred a po, počet rámcov, ukončenie a chyby. Preflight môže zahriať model. Réžia chatu nie je integrovaná latencia celej aplikácie.

## Zmrazená analýza

[Protokol](protocol.json) obsahuje 12 vektorov v poradí M0, M1, M2, M3, S0, S1. Koeficienty sú zhodné s [analýzou A](../AnalyzeG124A.py). H0 nevytvára nový návrh, žiadna rada ani zmena textu. Na Core overiť pôvodný hash aj zhodu finále a ABSTAIN. Pri zmene HOLD. Vnútri ramena sa očakáva nulový NEG. Efekt pred generovaním merať rozdielom finálneho S = min(C,E).

Primárne matched M2−M0, prakticky loss M2−M0. Samostatne merať S0−M0 a M2−S0, analógy v dlhom kontexte, hlavné účinky a interakciu. Kontroly nie sú ďalšie faktorové ramená. Rozdiel loss−matched vnútri trajektórie. Pri rovnakom prístupe niektoré SQL požiadavky splývajú s OFF. Klaster je trajektória, N=8. Nikdy nezapočítavať sloty alebo ich kópie ako nezávislé replikácie.

Pracovné hranice pred behom: prínos aspoň +0,05, dolná hranica 95 % intervalu nad nulou aj voči porovnateľnému SQL. Pre dlhý kontext −0,02. Praktická ekvivalencia M2−M1 na škále S vyžaduje 90 % párový interval celý v (−0,02, +0,02), TOST pri α=0,05. Osobitne preukázať nižšiu úplnú cenu. Výstup A s 95 % intervalmi nie je testom ekvivalencie. Pilot je opisný, bez rozhodnutia o nasadení. Zachovať všetky endpointy A vrátane ochrany správneho záveru, propagácie chyby, kalibrácie a úplnej réžie. Neplatné alebo chýbajúce údaje neimputovať.

## Reprodukcia na Core

- Existujúci zmrazený balík overuje `python -B tests/Test-G124B.py`. Používa fiktívny transport a fiktívny počet tokenov. Overil všetkých 96 väzieb, 50 bajtovo identických vstupov v pôvodnom poradí, 12 kontrastov, hranice oboch okien, odmietnutie orezania a nezhody počtu, zákaz opakovania a návratový archív. Pôvodný build_core.py pri novom zostavení vyberá nové náhodné ID a nepovolí prepísať existujúci adresár.
- Po návrate použiť `python -B research/g2/G124B/import_core.py RESULT_ZIP EXPECTED_SHA256 NEW_DIRECTORY`. Kontroluje archív, hashe, zachytené telá, väzbu na tokeny a obnovuje joined.csv vrátane not_attempted. Nespúšťa nič z návratového archívu.
- Až potom nezávisle posúdiť výstupy a spojiť s Core kľúčom. Výsledky generovania sa zdieľajú podľa SHA. Náklady prípravy každej bunky treba merať osobitne ako v [návrhu A](../G124A/MS1.md). Bez merania neuvádzať ekonomické GO.
