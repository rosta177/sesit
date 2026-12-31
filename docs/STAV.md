# Stav projektu

_Aktualizováno 19. 12. 2026._

## Hotovo

- Kostra repozitáře podle architektury: `app/` (Flutter pro Android, web a iOS)
  a `packages/core/` (čistý Dart, bez Flutteru a Firebase).
- `core`: frakční indexy pro pořadí bloků, model sešitu a bloku se
  serializací, model tahu pera, predikce hrotu, normalizace textu pro hledání.
  Vše pod testy.
- **Test pera** (obrazovka „Test pera“ v pravém horním rohu seznamu sešitů):
  měří typ vstupu, tlak a náklon pera, počet bodů za sekundu, snímky za
  sekundu, stáří bodu na začátku snímku, dobu vykreslení a odhad celkového
  zpoždění. Přepínač predikce, kreslení prstem, guma na peru, zátěžový test
  s 300 tahy a tlačítko pro zkopírování výsledku.
- Kostra aplikace: seznam sešitů s barvou, pozadím a typem papíru, sešit
  s textovými bloky a bloky kresby, přesouvání a mazání bloků, vkládání
  bloku pod jiný. Data se zatím ukládají jen v zařízení (`LocalStore`)
  za stejnými rozhraními, která později splní Firestore.
- Odmítnutí dlaně: po prvním dotyku perem prst nekreslí. V sešitu pero
  kreslí a prst roluje, kreslení prstem jde zapnout ikonou ruky.
- GitHub Actions: analýza, testy, APK (předběžné vydání `prototyp`)
  a webová verze (GitHub Pages z hlavní větve).

## Po prvním testu na tabletu (19. 12.)

Kreslení i diktování fungují. Doplněno podle zpětné vazby:

- Volba barvy (8 barev) a tloušťky pera v sešitu, tlačítko s barevným
  kolečkem vedle Text a Kresba.
- Psaní perem do textového bloku už systém nepřevádí na text. Rukopis
  patří do bloku kresby, kde zůstane.
- Převod rukopisu na text (ML Kit, čeština) běží na Androidu po krátké pauze
  v psaní. Přepis je sbalitelný popisek pod kresbou, jde ručně opravit
  a slouží pro hledání. Model češtiny (~20 MB) se stáhne při prvním psaní.

- Papír patří každé kresbě zvlášť. Změna papíru sešitu platí jen pro nové
  kresby, u existující kresby jde papír změnit pod ní.
- Nástroje kresby: pero, čára, šipka, obdélník, kružnice, guma; čára a šipka
  se přichytávají na úhly po 15°, tvary na čtverečkovaném papíře na mřížku.
  Tlačítko Zpět pod každou kresbou.

- Chronologický přehled (tlačítko Přehled na úvodní obrazovce): bloky ze
  všech sešitů podle data vzniku, seskupené po dnech, filtr na sešity
  a období, náhled kresby. Klepnutí otevře sešit a posune ho na blok.
- Hledání (lupa): ve všech sešitech, bez ohledu na diakritiku, v textu
  i v přepisu rukopisu, s prokliknutím na blok.

- Tabulka se vzorci: buňky s textem, čísly (desetinná čárka) a vzorci
  `=`, funkce SUMA, PRŮMĚR, MIN, MAX, POČET (i anglicky), odkazy a rozsahy,
  chyby `#DĚLENÍ_0`, `#CYKLUS`, `#NÁZEV`. Řádky a sloupce přes záhlaví
  (vložit, smazat), vložení tabulky ze schránky (Excel, Google Tabulky, CSV).
  Odkazy ve vzorcích se při vložení či smazání řádku zatím neposouvají.

## Sešit jako volná stránka (20. 12.)

Na přání majitele je sešit místo bloků pod sebou jedna dlouhá stránka
s pevnou šířkou 1000 jednotek (na obrazovce se zvětší na šířku okna).

- Pero, zvýrazňovač, tvary a guma fungují kdekoli na stránce, i přes text.
- Tahy se samy seskupují do „zápisů“: tah napsaný do 3 minut blízko
  předchozího patří k němu. Zápis je jeden blok kresby (`page: true`)
  s časem vzniku, takže chronologický přehled a hledání fungují dál.
- Přepis rukopisu každého zápisu je v okraji vpravo od červené čáry,
  ve výšce zápisu. Klepnutím jde opravit, ikonou v liště skrýt.
- Strojový text: nástroj T a klepnutí kamkoli, nebo tlačítko Psát (pod
  poslední zápis). Tabulka se vloží pod poslední zápis. S nástrojem T mají
  text a tabulky úchyt pro přesun a koš.
- Starší sešity (bloky pod sebou) se při otevření jednou rozmístí na stránku.
- Papír platí pro celou stránku sešitu.

## Obrázky a gesta (20. 12.)

- Tlačítko Obrázek: Vyfotit (foťák telefonu/tabletu) nebo Vybrat z galerie.
  Fotka se uloží do zařízení (`obrazky/`, na webu do prohlížeče), v bloku
  je jen odkaz `local:`/`web:`. Do cloudu půjdou až s Firebase Storage.
- Dva prsty na obrázku: zvětšení/zmenšení, po puštění se uloží velikost.
- Nástroj Výběr: obtáhnout nakreslené věci, tažením posunout, rohem nebo
  dvěma prsty zvětšit, tlačítkem koše smazat.
- Dva prsty jinde na stránce: přiblížení 0,5–4×.
- Telefon: stránka se nezmenší pod 55 %, do strany se posouvá.
  Počítač: stránka max. v původní velikosti, uprostřed okna.
- Omezení: kresba přes fotku se s fotkou nepřesouvá.

## Pád při spuštění na tabletu (27. 12.)

Sestavení 15 se na tabletu jednou zavřelo a pak už nešlo otevřít. Bez
výpisu z tabletu příčina není jistá; nejpravděpodobnější je ukládání všech
tahů pera jako dvou dlouhých řetězců do `shared_preferences` (DataStore).

- Data jsou teď ve dvou souborech `zapisnik/sesity.json` a `bloky.json`
  ve složce aplikace, zápis přes dočasný soubor a přejmenování.
- Při prvním spuštění se stará data přečtou přímo ze souboru DataStore
  (bez pluginu), uloží se kopie `zaloha-*.json` a staré záznamy zůstanou.
- Nečitelný sešit nebo blok se přeskočí, ale v souboru zůstane.
- Když se načtení nepovede, aplikace ukáže chybu s tlačítkem Zkopírovat
  hlášení. Chyby za běhu se zapisují do `chyby.log` a ukážou se při
  dalším spuštění.

Sestavení 17 padalo dál (systémové okno „pravidelně přestává fungovat“),
tedy dřív, než se ukáže obrazovka Flutteru. Sestavení 18 proto přidává
spouštěcí obrazovku bez Flutteru (`LaunchActivity`): když aplikace minule
spadla, ukáže důvod podle Androidu (`ApplicationExitInfo`, u nativního
pádu čitelné úseky z tombstone), zachycené výjimky z Javy/Kotlinu,
model tabletu, verzi a velikosti uložených dat, s tlačítkem Zkopírovat.
Verze v nastavení Androidu je teď `0.1.<číslo sestavení>`.

**Příčina nalezena v emulátoru (job „Spuštění v emulátoru“):** release
APK padalo už při startu na `Failed to create an instance of
androidx.work.impl.WorkDatabase`. WorkManager (přibalený s ML Kit) hledá
třídu Room `WorkDatabase_Impl` přes reflexi a R8 ji odstranil. Oprava:
`android/app/proguard-rules.pro`. Emulátor teď spouští každé sestavení
(čistá instalace i aktualizace ze sestavení 15) a když neběží, CI selže.

## Přepis, tabulka, obtékání, export (27. 12.)

- Přepis rukopisu nefungoval kvůli R8: plugin ML Kit se nezaregistroval
  (`ComponentRegistrar` přejmenovaný). Pravidla v `proguard-rules.pro`,
  emulátor teď píše perem a kontroluje „Rukopis: rozpoznáno“.
- Pruh nad stránkou ukáže stahování modelu nebo chybu přepisu, zápisy
  bez přepisu se při otevření zkusí převést znovu.
- Strojový text obtéká fotky a tabulky (`blocks/wrapped_text.dart`),
  při úpravě se ukáže obyčejné pole.
- Tabulka: `ScaledBox` místo `Transform.scale` (zvětšená část nebrala
  dotyk: poslední sloupec a tlačítka), pozadí v barvě papíru s volbou
  krytí (`bg`), skrytí záhlaví (`hdr`), formáty buněk (`fmt`, podržet
  buňku nebo nabídka sloupce), nápověda ke vzorcům.
- Export do PDF (vektorový rukopis, písmo Noto Sans, A4) a Wordu (.docx
  sestavený ručně: odstavce, tabulky, obrázky, přepis), sdílení přes
  systémovou nabídku.

## Vložení velké tabulky (28. 12.)

- Vložení textu bez tabulátorů dělilo každý řádek podle čárek; teď se
  středník/čárka berou jen, když jich je na všech řádcích stejně, jinak
  jeden sloupec. Počet sloupců podle nejdelšího řádku.
- Nad 50 řádků nebo 12 sloupců se aplikace zeptá, po vložení jde
  „Vrátit“ v pruhu dole.
- Buňka má pole pro psaní jen při úpravě (dřív stovky skrytých polí
  zpomalovaly stránku i psaní perem).
- Pero na záhlaví a liště tabulky klepe místo kreslení
  (`InkController.blockedAt`).
- Zápisy rukou se spojují jen v okolí ±100 vodorovně, aby se kresba
  nemíchala do přepisu textu.

## Další krok

1. **Majitel:** nainstalovat APK na tablet, projít Test pera s predikcí
   i bez ní a poslat zkopírovaný výsledek. Totéž v Chromu na počítači
   s tabletem (tlak pera ve webové verzi).
2. Podle výsledku: buď pokračovat s kreslením ve Flutteru, nebo připravit
   záložní cestu (architektura kap. 7.5).
3. Založit projekt Firebase (majitel), pak přihlášení Googlem a Firestore
   jako druhou implementaci `NotebookRepository` a `BlockRepository`.
4. Výběr textového editoru (`flutter_quill` vs `appflowy_editor`).

## Poznámky

- Tahy v bloku kresby se ukládají v logických pixelech. Před synchronizací
  mezi telefonem a tabletem je potřeba rozhodnout o měřítku (pevná šířka
  stránky, nebo poměr k šířce bloku).
- Bez tajemství `ANDROID_KEYSTORE_BASE64` a `ANDROID_KEYSTORE_PASSWORD`
  se APK podepisuje debug klíčem uloženým v cache Actions. Klíč se drží,
  dokud se cache používá; když vyprší (7 dní bez sestavení), je potřeba
  starou verzi odinstalovat. Pro Google Play bude vlastní klíč v tajemstvích.
- iOS a iPadOS: složka `app/ios` je připravená. Sestavení vyžaduje Mac
  s Xcode (nebo macOS runner v Actions) a účet Apple Developer.

## Větší úchyt a koš (28. 12.)

Úchyt pro přesun a koš byly vlevo mimo plochu bloku, takže na ně nešlo
klepnout a klepnutí založilo nové textové pole. S nástrojem T je teď nad
blokem (u horního okraje pod ním) lišta s velkým tlačítkem „Přesunout“ a
kulatým košem, obojí 44 bodů vysoké a uvnitř plochy bloku.

Akce tabulky (přidat řádek a sloupec, vložit ze schránky, záhlaví, vzorce,
pozadí) jsou v jednom rozbalovacím tlačítku „Možnosti“ pod tabulkou.
Úprava buněk dole ve velké tabulce (60 řádků) prochází testem s perem i s
nástrojem T; na tabletu ji nejspíš blokovaly fotky a texty ležící přes
tabulku (tabulka pod ně dřív zarostla).

## Vzorce klepnutím a modré pero (30. 12.)

Když buňka začíná `=`, klepnutí na jinou buňku vloží do vzorce její adresu
(další klepnutí hned potom ji nahradí, jako v Excelu). Psaní v buňce končí
až klepnutím mimo tabulku nebo Enterem. Výchozí barva pera je modrá.

## Kopírování vzorce tažením (31. 12.)

Upravovaná buňka má v pravém dolním rohu modrý čtvereček. Tažením dolů nebo
doprava zkopíruje obsah i formát do dalších buněk; adresy ve vzorci se
posunou (`=A1*B1` → `=A2*B2`), adresy se `$` (`$B$1`, `B$1`) zůstanou.
Úchyt bere i pero. Zpět kopírování vrátí.

## Kreslení prstem na telefonu, kresba v obrázku (31. 12.)

Na telefonu (kratší strana pod 600 bodů) prst kreslí a stránka se posouvá
a zvětšuje dvěma prsty; na tabletu prst dál nekreslí. Přepínač ruky v liště
to mění ručně. Kresba perem do fotky (a do rámečku náčrtku, `sketch: true`)
patří k ní: posouvá se, zvětšuje a maže s ní a nepřepisuje se na text.

## Rámeček a Laso (31. 12.)

Tlačítko „Rámeček“ v dolní liště vloží prázdný rámeček na kreslení (blok
obrázku se `sketch: true`). Nástroj Laso (dřív Výběr) kresbu zakroužkuje
volnou čarou; pod ní se ukáže nabídka Udělat obrázek (kolem kresby vznikne
rámeček a kresba k němu patří), Přepsat na text (rukopis se nahradí textovým
polem) a Smazat. Vše vrací Zpět. Synchronizace přes Firebase je odložená.
