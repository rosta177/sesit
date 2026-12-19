# Zápisník – návrh architektury

_Verze z 19. 12. 2026, doplněno o PDF dokumenty, sdílení do aplikace a Google Kalendář (kap. 14–16). Vychází ze [specifikace](specifikace.md) a [zadání](zadani.md). Stav technologií ověřen na webu k tomuto datu, zdroje jsou na konci._

## 1. Shrnutí rozhodnutí

| Oblast | Doporučení | Hlavní důvod | Zvažované alternativy |
| --- | --- | --- | --- |
| Framework | **Flutter 3.50 / Dart 3.14**, jeden kód pro Android a web | Stabilní web i Android, vlastní vykreslování (kresba vypadá všude stejně), oficiální Firebase knihovny | Compose Multiplatform (web jen Beta), React + Capacitor, nativní Android + zvlášť web |
| Přihlášení | **Firebase Authentication** s Google účtem; na Androidu přes `google_sign_in` 7 (Credential Manager), na webu `signInWithPopup` | Žádný vlastní server, jeden uživatelský identifikátor (uid) pro databázi i pravidla | Vlastní OAuth, Supabase Auth |
| Databáze a synchronizace | **Cloud Firestore** s offline cache, jeden dokument na blok | Synchronizace i offline fronta zápisů „zadarmo“, realtime na všech zařízeních | Vlastní SQLite (Drift) + vlastní synchronizace, PowerSync + Postgres/Supabase |
| Pořadí bloků | **Frakční indexy** (řetězcový klíč mezi sousedy) | Vložení bloku = zápis jednoho dokumentu, bez přečíslování | Celočíselné pořadí, pole ID v sešitu |
| Kresba | **Vlastní vektorový engine** (CustomPainter), tahy a tvary v čistém Dartu | Tlak pera, kóty, přichytávání a geometrie jsou specifické, žádná knihovna je nemá dohromady | Hotové kreslicí balíčky (scribble, flutter_drawing_board), Jetpack Ink API přes nativní pohled |
| Textový editor | **Vlastní seznam bloků**, uvnitř textového bloku hotový editor; vítěz z prototypu mezi `flutter_quill` a `appflowy_editor` | Bloky musí být samostatné kvůli synchronizaci a přehledu; editor řeší jen formátování | Celý sešit jako jeden dokument v `super_editor`/`appflowy_editor` |
| Fotky | **Originál na Google Disku** (rozsah `drive.file`), náhled ve Firebase Storage | Provozovatel neplatí za fotky, rozsah `drive.file` nepotřebuje bezpečnostní audit | Vše ve Firebase Storage, odkaz do Google Fotek |
| Vyhledávání | **Na zařízení** nad offline cache, předpočítaný `searchText` u každého bloku | Data jednoho uživatele jsou malá, nic nestojí, funguje offline | Algolia / Typesense přes rozšíření Firebase |
| Stav aplikace | **Riverpod** | Testovatelné, dobře snáší streamy z Firestore | Bloc, Provider |
| PDF | **pdfrx** (PDFium, Android i web přes WebAssembly) pro zobrazení, text a sestavení podepsaného PDF | Jedna knihovna na obou platformách, MIT licence, umí i úpravy stránek a vložení obrázku | Syncfusion PDF (komerční licence), nativní PdfRenderer jen na Androidu, pdf.js jen na webu |
| Sdílení do aplikace | **receive_sharing_intent** na Androidu; na webu přetažení a schránka, sdílení do nainstalované webové aplikace jako doplněk | Udržovaný balíček, text, odkazy i libovolné soubory | Vlastní kód v Kotlinu (záloha), jiné balíčky |
| Kalendář | **Předvyplněná událost** v Google Kalendáři (Android: systémový záměr pro vložení události, web: odkaz na šablonu události) | Bez dalšího oprávnění a bez ověření aplikace Googlem, pár řádků kódu | Přímý zápis přes Google Calendar API (citlivé oprávnění, ověření Googlem) |
| Rukopis | **ML Kit Digital Ink** na Androidu, čeština (`cs`) je podporovaná | Běží v zařízení, zdarma, pracuje přímo s tahy | Cloudové OCR (placené, horší pro tahy) |
| Sestavení | **GitHub Actions** → APK + web na Firebase Hosting | Podle specifikace | Codemagic |

Jediná volba s reálným rizikem je kreslení perem ve Flutteru (odezva na Androidu a tlak v prohlížeči). Proto je v etapě 2 hned na začátku krátký test na tabletu a v prohlížeči a pro případ neúspěchu je připravená záložní cesta (kap. 7.5).

## 2. Celkový obraz

```mermaid
flowchart LR
  subgraph Klient["Aplikace Flutter (Android + web)"]
    UI["UI: seznam sešitů, sešit, přehled, hledání"]
    ST["Stav (Riverpod)"]
    DOM["Doména v čistém Dartu:<br/>model bloků, geometrie, vzorce, export"]
    REPO["Repozitáře (rozhraní)"]
    UI --> ST --> REPO
    ST --> DOM
  end
  REPO -->|"Firestore SDK + offline cache"| FS[("Cloud Firestore")]
  REPO -->|"Drive REST, rozsah drive.file"| GD[("Google Disk uživatele")]
  REPO -->|"náhledy"| FST[("Firebase Storage")]
  REPO -->|"jen Android"| MLK["ML Kit Digital Ink"]
  AUTH["Firebase Auth + Google"] --- Klient
  HOST["Firebase Hosting"] -. "webová verze" .- Klient
  AI["Později: konektor pro AI asistenty<br/>(Cloud Run / Functions)"] -.-> FS
```

Aplikace nemá vlastní server. Vše, co potřebuje, zajistí Firebase a Google Disk přímo z klienta. Serverová část přibude až s přímým propojením na AI asistenty.

## 3. Multiplatformní framework

### Doporučení: Flutter

| Kritérium | Flutter | Compose Multiplatform | React (PWA) + Capacitor | Nativní Android + web zvlášť |
| --- | --- | --- | --- | --- |
| Web | Stabilní; od 3.50 volitelně WebAssembly i v Safari a Firefoxu | **Beta** (Kotlin/Wasm) | Nejlepší, nativní DOM | Nejlepší, ale druhý kód |
| Android a pero | Dobré, tlak i typ zařízení (pero/prst/guma) v událostech | Nejlepší (přístup k Jetpack Ink) | WebView, horší odezva pera | Nejlepší |
| Firebase | Oficiální FlutterFire | Komunitní knihovny | Oficiální JS SDK | Oficiální |
| Jeden kód | Ano | Ano | Ano | **Ne, dvě aplikace** |
| Kreslení vypadá všude stejně | Ano, vlastní vykreslování | Ano | Ano (canvas) | Ne |
| Ověřeno podobnou aplikací | Saber (ruční poznámky ve Flutteru, Android/iOS/desktop) | – | Excalidraw, tldraw (jen web) | – |

**Proč ne Compose Multiplatform:** pro Android by byl ideální, ale webový cíl je podle JetBrains stále Beta. Pro hlavní platformu „web na počítači“ je to zbytečné riziko.

**Proč ne React + Capacitor:** web by byl nejlepší, ale na tabletu by kreslení běželo ve WebView. To je přesně ta část, na které aplikace stojí, a tam by byla odezva pera nejhorší.

**Slabiny Flutteru, se kterými se počítá:**

- Webová verze se vykresluje do canvasu, první načtení je větší (CanvasKit kolem 3,7–5,5 MB) a text se nechová úplně jako na běžné webové stránce. U osobní aplikace, která se otevírá z oblíbených, to nevadí.
- Flutter nemá přístup k nízkolatenčnímu vykreslování Androidu (front-buffer), které používá Jetpack Ink. Odezva pera bude o snímek až dva horší než v nativních aplikacích. Řešení je predikce bodů a případně záložní cesta (kap. 7.5).
- WebAssembly je ve Flutteru 3.50 stále volitelné. Začne se s výchozím JS buildem a Wasm se zapne, až se ověří, že funguje i s Firebase pluginy.

## 4. Vrstvy a struktura kódu

```
zapisnik/
  app/                    Flutter aplikace (UI, stav, platformní kód)
    lib/
      features/           notebooks, notebook, timeline, search, settings
      blocks/             widget pro každý typ bloku (text, kresba, fotka, tabulka, dvousloupec, formulář)
      ink/                kreslicí plocha, nástroje, vykreslování
      data/               implementace repozitářů: Firestore, Drive, Storage, ML Kit
  packages/
    core/                 čistý Dart bez Flutteru: model, serializace, geometrie, kóty, vzorce, frakční indexy
    export/               PDF a DOCX nad modelem z core
  firebase/               pravidla Firestore a Storage, indexy, konfigurace Hostingu
  docs/                   specifikace, architektura, STAV.md (aktuální stav a další krok)
  .github/workflows/      sestavení APK, nasazení webu, testy
```

Pravidla:

- `core` nezná Flutter ani Firebase. Dá se testovat rychle a samostatně a později použít i na serveru (konektor pro AI asistenty, export).
- UI mluví jen s **repozitáři** (`NotebookRepository`, `BlockRepository`, `MediaRepository`, `SearchIndex`). Firestore a Disk jsou za nimi schované. Tím je splněný požadavek specifikace, že úložiště půjde vyměnit.
- Každý blok má verzi schématu (`schema`), aby šlo formát dat rozšiřovat bez rozbití starších záznamů.

## 5. Přihlášení a oprávnění

| Platforma | Postup |
| --- | --- |
| Android | `google_sign_in` 7 (`authenticate()` přes Credential Manager) vrátí ID token, ten se předá `FirebaseAuth.signInWithCredential`. |
| Web | `FirebaseAuth.signInWithPopup(GoogleAuthProvider())`. Plugin `google_sign_in` 7 na webu už neumí klasické `signIn()` a vyžaduje vlastní tlačítko od Googlu, Firebase popup je jednodušší. |

**Přístup k Disku se žádá až při první fotce**, ne při přihlášení (postupná autorizace). Rozsah je jen `https://www.googleapis.com/auth/drive.file`: aplikace vidí jen soubory, které sama vytvořila nebo které uživatel vybral ve výběru souborů. Tento rozsah Google řadí mezi necitlivé, takže pro prodej na Google Play nebude potřeba drahý bezpečnostní audit. Přístupový token k Disku se získá přes `authorizationClient` z `google_sign_in` (na webu přes Google Identity Services) a drží se jen v paměti.

Identita v databázi je vždy Firebase `uid`. Na něm stojí struktura dat i bezpečnostní pravidla.

## 6. Datový model

### 6.1 Struktura ve Firestore

```
users/{uid}
  profile:  displayName, settings (výchozí papír, tloušťky pera…), deviceIds,
            signatures[] (uložené podpisy jako vektorové tahy)

users/{uid}/notebooks/{notebookId}
  title, color, background, paper: "plain" | "grid" | "lined"
  order (frakční index), createdAt, updatedAt, deleted

users/{uid}/blocks/{blockId}
  uid, notebookId                 // pro dotazy přes všechny sešity a pro pravidla
  type: text | drawing | photo | pdf | attachment | table | twoColumn | form
  order                           // frakční index v rámci sešitu
  createdAt, updatedAt            // čas zařízení při úpravě (pro zobrazení a přehled)
  serverUpdatedAt                 // serverTimestamp, pro synchronizaci a řešení konfliktů
  updatedBy (deviceId), schema, deleted
  source: "user" | "ai" | "share" // původ bloku; bloky od AI asistenta jsou označené
  events[]                        // události v kalendáři vytvořené z bloku: {title, date, allDay}
  searchText                      // normalizovaný prostý text pro hledání
  data: { … podle typu, viz 6.3 }

users/{uid}/blocks/{blockId}/ink/{chunkId}     // tahy pera, jen u kresby a fotky
  strokes: [ … ], createdAt

users/{uid}/formTemplates/{templateId}
  name, fields, version
```

**Bloky jsou v jedné kolekci na uživatele, ne pod sešitem.** Přesun bloku do jiného sešitu je pak změna jednoho pole a chronologický přehled je obyčejný dotaz v jedné kolekci (`orderBy createdAt desc`, stránkovaně po dnech). Sešit se načte dotazem `where notebookId == X orderBy order`. Oba dotazy potřebují složený index, který bude v `firebase/firestore.indexes.json`.

**Mazání je měkké** (`deleted: true`). Ostatní zařízení se o smazání dozví synchronizací a smazaný blok jde obnovit. Fyzicky se mazané záznamy čistí po 30 dnech.

### 6.2 Pořadí bloků

Pole `order` je řetězec, který se lexikograficky řadí (frakční index, např. `a0`, `a0V`, `a1`). Nový blok mezi dva sousedy dostane klíč „mezi nimi“, takže se zapíše jen on. Při souběžném vložení na stejné místo ze dvou zařízení se ke klíči přidá krátký identifikátor zařízení, aby pořadí bylo jednoznačné.

### 6.3 Obsah bloků

| Typ | `data` |
| --- | --- |
| Text | Formátovaný text ve vlastním neutrálním formátu: odstavce se značkami (nadpis, seznam, kód) a úseky textu se styly (tučné, kurzíva, kód, odkaz). Převod z/do formátu editoru je v aplikaci, aby výměna editoru neznamenala migraci dat. |
| Kresba | `height`, `paper` (lze přepsat oproti sešitu), `shapes[]` (geometrické tvary a kóty), `recognizedText` (převod rukopisu, ručně opravitelný). Tahy pera v podkolekci `ink`. |
| Fotka | `driveFileId`, `thumbPath` (Storage), `width`, `height`, `caption`, `shapes[]`. Tahy v podkolekci `ink`, souřadnice relativně k fotce. |
| Tabulka | `columns[]` (šířky), `rows[]`, buňky jako mapa `"B3": {v: "=SUM(B1:B2)"}`. Vypočtené hodnoty se neukládají, počítají se při zobrazení. |
| PDF dokument | `driveFileId` (originál), `fileName`, `pages[]` (pro každou stránku: index v originálu, šířka, výška, `thumbPath` náhledu), `textByPage[]` pro hledání. Tahy v podkolekci `ink` s číslem stránky, souřadnice relativně ke stránce. |
| Příloha | `driveFileId`, `fileName`, `mimeType`, `size`. |
| Dvousloupec | `left`, `right`: každý je text ve stejném formátu jako textový blok, `ratio` (poměr šířek). |
| Formulář | `templateId`, `templateSnapshot` (kopie definice polí v době vložení, takže změna šablony nemění vyplněné formuláře), `values`. |

### 6.4 Tahy pera

Každý tah je jeden záznam:

```
{ id, tool: pen | highlighter, color, width, points: Bytes }
```

Body jsou zakódované kompaktně: x a y jako 16bitové rozdíly od předchozího bodu, tlak 8 bitů, čas 16 bitů. Jeden bod tak zabere asi 7 bajtů místo 60–80 v JSON. Hustě popsaná stránka rukopisu (kolem 400 tahů po 80 bodech) má zhruba 220 KB.

Tahy se ukládají do dokumentů `ink/{chunkId}` po skupinách do ~200 KB. Firestore má limit 1 MiB na dokument, takže kresba s rozdělením na části nemá praktický strop. Nové tahy se jen přidávají, guma tah označí jako smazaný a při překročení velikosti se části přepíšou („zhuštění“).

Souřadnice jsou v logických jednotkách bloku: šířka bloku je vždy 1000 jednotek. Kresba z tabletu tak na úzkém telefonu i širokém monitoru vypadá stejně, jen se zmenší nebo zvětší.

### 6.5 Konflikty

Specifikace říká „při úpravě stejného bloku na dvou zařízeních vyhrává novější verze“. Konkrétně:

- **Text, tabulka, formulář, vlastnosti sešitu:** celý blok, poslední zápis vyhrává. Firestore to dělá sám. Protože ale offline zařízení může poslat starou úpravu až po hodinách, při zápisu se porovná `updatedAt` a starší úprava zastaralou verzi nepřepíše, jen se uloží jako „konfliktní kopie“ do historie bloku. Pro jednoho uživatele je to dostatečné a jednoduché.
- **Kresby:** tahy a tvary jsou samostatné prvky, takže se kresby ze dvou zařízení **sloučí**, ne přepíšou. To je pro tablet + počítač nejčastější situace.
- Plné slučování textu po znacích (CRDT, např. Yjs/Automerge) se nedělá. Kdyby se později ukázalo jako nutné, rozhraní repozitářů to umožní bez změny UI.

## 7. Kreslení

### 7.1 Model

- **Tah (stroke):** volná ruka nebo zvýrazňovač, body s tlakem.
- **Tvar (shape):** `line`, `polyline`, `polygon`, `rect`, `circle`, `arc`, `arrow`, `text`, `dimLinear`, `dimRadius`, `dimDiameter`. Ukládají se parametry (body, střed, poloměr, úhly, text kóty), ne body čáry, takže jdou dodatečně upravit za úchyty.

Kóta má vlastní parametry: dva body (nebo odkaz na kružnici), odsazení kótovací čáry, ručně zadanou hodnotu a předponu (R, ⌀). Vykreslení (vynášecí čáry, šipky, text nad čarou) je čistá geometrie v balíčku `core`.

### 7.2 Vykreslování

- Hotové tahy a tvary se vykreslí jednou do mezivrstvy (Picture / obrázek) a překreslují se jen při změně. Aktuální tah se kreslí v samostatné vrstvě nad nimi. Plynulost tak nezávisí na tom, kolik je v kresbě obsahu.
- Proměnná tloušťka podle tlaku: obrys tahu se počítá algoritmem typu perfect-freehand (existuje port do Dartu), výsledek je vyplněný mnohoúhelník.
- Bloky mimo obrazovku se nevykreslují (seznam bloků je líný `SliverList`), dlouhý sešit proto nezpomaluje.
- Papír (čtverečky, linky) se kreslí jako pozadí podle nastavení sešitu, nikdy se neukládá do kresby.

### 7.3 Vstup

- Flutter rozlišuje pero, prst a gumu na peru (`PointerDeviceKind.stylus`, `invertedStylus`) a předává tlak.
- **Odmítnutí dlaně:** jakmile aplikace zaznamená pero, prst v kresbě jen posouvá stránku a nekreslí. Kreslení prstem se zapíná přepínačem.
- **Přichytávání:** na mřížku papíru a na úhly po 15°, při podržení se dočasně vypne.
- **Predikce:** k aktuálnímu tahu se dokreslí 1–2 odhadnuté body, které zmenší pocit zpoždění.

### 7.4 Web

Prohlížeče předávají tlak pera v `PointerEvent.pressure`. V Chromu a Edgi na Windows to funguje. Ve Firefoxu jsou u některých per a systémů dlouhodobé chyby a Safari na Macu tlak z tabletu nepředává. Pro webovou verzi se tedy počítá s Chromem nebo Edgem. Bez tlaku se kreslí konstantní tloušťkou, aplikace se nerozbije.

### 7.5 Záložní cesta

Když test v etapě 2 ukáže nepoužitelnou odezvu:

- **Android:** kreslicí plocha bloku jako nativní pohled (platform view) postavený na Jetpack Ink API s nízkolatenčním vykreslováním. Model tahů zůstává stejný, mění se jen vstup a živé vykreslení.
- **Web:** kreslicí plocha jako HTML `<canvas>` vložený přes `HtmlElementView`, s `getCoalescedEvents()` pro hustší body.

Díky tomu, že model a geometrie jsou v `core`, je záložní cesta výměna jednoho widgetu, ne přepis aplikace.

## 8. Offline a synchronizace

| | Android | Web |
| --- | --- | --- |
| Offline cache Firestore | Zapnutá výchozí | Zapne se explicitně: trvalá cache v IndexedDB, správce pro **více záložek** |
| Velikost cache | Nastaví se na neomezenou, aby se nic nevyhazovalo | Stejně |
| Zápisy bez připojení | Uloží se a odešlou po připojení | Stejně, i po zavření prohlížeče |

Celá data uživatele se drží v cache (u osobního zápisníku jde o jednotky až desítky MB). Díky tomu funguje offline i chronologický přehled a hledání.

**Co Firestore neřeší a dělá se zvlášť:** fotky. Při vložení offline se fotka uloží do zařízení, blok se hned vytvoří s místním náhledem a stavem „čeká na nahrání“. Fronta nahrávání (na Androidu přes WorkManager, na webu při příštím spuštění) ji pošle na Disk a vytvoří náhled ve Storage.

**Proč ne vlastní databáze v zařízení:** Drift (SQLite) nebo PowerSync by dávaly plnou kontrolu a lepší dotazy offline, ale znamenaly by napsat a udržovat synchronizaci, nebo provozovat další službu (PowerSync s Postgresem). Pro první verze je Firestore výrazně méně práce. Vrstva repozitářů umožní přechod, kdyby se to ukázalo jako nutné.

## 9. Fotky a soubory

1. Uživatel vybere fotku (galerie, fotoaparát, soubor) nebo soubor z Disku přes výběr souborů Googlu.
2. Nová fotka se nahraje na Disk do složky „Zápisník“, kterou aplikace vytvoří. Existující soubor se jen odkáže (díky výběru ho rozsah `drive.file` zpřístupní).
3. Aplikace vytvoří náhled (delší strana ~1200 px, WebP/JPEG, kolem 100 KB) a uloží ho do Firebase Storage `users/{uid}/thumbs/{blockId}`.
4. Sešit zobrazuje náhled. Originál se stahuje z Disku jen při přiblížení nebo exportu.

**Google Fotky:** od 31. 3. 2025 aplikace nevidí knihovnu Google Fotek, jen to, co samy nahrály. Zůstává Picker API, kde uživatel vybere fotky. Výsledek se tedy zkopíruje na Disk a dál se pracuje stejně jako s nahranou fotkou. Přímý odkaz do Fotek se nedělá.

**Pozor na tarif:** Firebase Storage už není v bezplatném tarifu Spark, je jen v tarifu Blaze (platba za použití, s bezplatnými limity). Doporučuji Blaze od začátku s rozpočtovým upozorněním na nízkou částku. Pro jednoho uživatele zůstanou náklady prakticky nulové a Blaze bude stejně potřeba pro serverovou část AI konektoru.

## 10. Chronologický přehled a hledání

**Přehled:** dotaz na kolekci `blocks` řazený podle `createdAt` sestupně, stránkovaný po 50 záznamech, v UI seskupený po dnech. Filtr na sešity je podmínka `notebookId in […]`, filtr na období je rozsah `createdAt`. U každého záznamu se zobrazí zkrácený obsah (náhled kresby, první řádky textu) a barva a název sešitu z místně načteného seznamu sešitů. Klepnutí otevře sešit s parametrem `blockId` a seznam se na blok posune.

Pro přehled se použije čas vzniku. Upravený starší blok se tak „nepřestěhuje“ do dneška, ale v přehledu dostane značku „upraveno“ s datem. Pokud se ukáže, že lepší je řazení podle úpravy, je to jen změna pole v dotazu.

**Hledání:** Firestore fulltext neumí. Každý blok proto při uložení dostane `searchText` (prostý text bez diakritiky a malými písmeny: text, buňky tabulky, popisky v kresbě, převedený rukopis, pole formuláře). Hledá se v zařízení nad daty z cache. Pro tisíce bloků je to okamžité a funguje offline. Pokud by objem dat jednou přerostl možnosti zařízení, nabízí se rozšíření Firebase pro Algolii nebo Typesense.

## 11. Rozpoznávání rukopisu

- ML Kit Digital Ink Recognition na Androidu, model `cs` (čeština je v seznamu podporovaných jazyků). Model se stáhne jednou, kolem 20 MB, a pak běží offline.
- Rozpoznávají se nové nebo změněné tahy na pozadí, výsledek jde do `recognizedText` a `searchText`.
- Kresby vytvořené na webu mají příznak „čeká na převod“ a převede je Android při dalším otevření, jak říká specifikace.
- ML Kit má i rozpoznávání tvarů (obdélník, trojúhelník, šipka, elipsa). Jde o možné pozdější vylepšení: nakreslený tvar od ruky převést na přesný geometrický tvar.

## 12. Tabulky, vzorce, formuláře

Vlastní malý vyhodnocovač vzorců v balíčku `core`: čísla, `+ − * /`, závorky, odkazy na buňky a rozsahy, funkce `SUMA/SUM`, `PRŮMĚR/AVERAGE`, `MIN`, `MAX`, `POČET/COUNT`. Výpočet podle grafu závislostí, s detekcí cyklů. Stejný vyhodnocovač používají počítaná pole formulářů. Hotové knihovny pro vzorce v Dartu buď neumí odkazy na buňky, nebo jsou zbytečně velké; vlastní řešení má pár set řádků a je plně pod testy.

Import ze schránky rozpozná tabulku z Excelu a Google Tabulek (text oddělený tabulátory, případně HTML tabulka) a CSV.

## 13. Export

- **PDF:** balíček `pdf` (funguje na Androidu i na webu). Kresby se převádějí na vektorové cesty PDF, takže zůstanou ostré. Papír se vykreslí jako pozadí.
- **Word (.docx):** vlastní jednoduchý generátor OOXML (formát je ZIP s XML soubory). Text a tabulky upravitelné, kresby a fotky jako obrázky vykreslené z modelu.

Oba exporty stojí nad modelem z `core`, takže je později půjde spouštět i na serveru.

## 14. PDF dokumenty

**Vložení:**

1. PDF přijde ze sdílení, výběru souboru nebo přetažením.
2. Originál se nahraje na Disk (stejná cesta jako fotky, rozsah `drive.file`).
3. pdfrx (PDFium) stránky vykreslí. Náhled každé stránky (kolem 150 DPI, WebP) jde do Firebase Storage, aby se sešit a přehled zobrazily rychle i na zařízení, kde originál ještě není stažený.
4. Z každé stránky se vytáhne text do `textByPage` a `searchText`.
5. U dokumentu nad 20 stránek se nabídne výběr stránek.

**Zobrazení a kreslení:** blok PDF je svislý sled stránek. Každá stránka je stejná kreslicí plocha jako fotka (kap. 7), jen s náhledem stránky jako pozadím. Při přiblížení se stránka vykreslí z originálu ostře. Vykreslují se jen stránky na obrazovce.

**Podpis:** v nastavení se podpis nakreslí jednou a uloží jako vektorové tahy v profilu. Nástroj Podpis ho vloží do stránky jako skupinu tahů, kterou jde posunout a zvětšit. Je to tedy běžná kresba, žádný nový formát.

**Export a odeslání:**

- **Varianta 1 (výchozí):** nové PDF, kde je každá stránka originálu vložená jako stránka a nad ní se doplní tahy. pdfrx umí sestavit dokument ze stránek originálu a vložit obrázek, takže text originálu zůstane ostrý a vyhledatelný. Kresba se vloží jako průhledný obrázek ve vysokém rozlišení.
- **Varianta 2 (záloha, kdyby varianta 1 narazila):** stránky se vykreslí jako obrázky i s kresbou a balíček `pdf` z nich sestaví nové PDF. Funguje vždy, ale text v PDF už nejde označit.
- Hotové PDF se na Androidu předá do systémové nabídky Sdílet (`share_plus`), odkud jde rovnou do Gmailu jako příloha. Na webu se použije sdílení prohlížeče (Chrome a Edge umí sdílet soubory), jinak stažení.

**Word, Excel a další dokumenty:** soubor se nahraje na Disk s převodem na dokument Google a ten se exportuje do PDF (Drive API umí obojí). Soubory vytvořené aplikací pokrývá rozsah `drive.file`. Pokud převod selže nebo formát nejde převést, vznikne blok Příloha.

**Náročnost:** střední až vyšší, srovnatelná s etapou fotek. Většinu práce dělá knihovna, nové je hlavně vícestránkové zobrazení a export. Hlavní neznámá je chování pdfrx ve webové verzi (velikost a rychlost), ověří se na začátku etapy.

## 15. Sdílení do aplikace

**Android:** v manifestu se zaregistrují filtry pro `ACTION_SEND` a `ACTION_SEND_MULTIPLE` s typy `text/*`, `image/*`, `application/pdf` a `*/*`. Balíček `receive_sharing_intent` předá aplikaci text i soubory. Sdílení otevře samostatnou malou obrazovku „Uložit do sešitu“ (výběr sešitu, náhled, Uložit), ne celou aplikaci.

Zpracování podle obsahu:

| Obsah | Zpracování |
| --- | --- |
| Text | Textový blok. Rozpozná se export chatu WhatsApp (řádky `datum, čas - jméno: zpráva`) a zachová se jako odstavce. |
| Odkaz | Textový blok s odkazem. Název stránky se později dá doplnit. |
| Obrázky | Bloky fotek, stejná cesta jako v kap. 9 včetně fronty pro offline |
| PDF | Blok PDF (kap. 14) |
| Ostatní soubory | Převod přes Disk na PDF, jinak příloha |
| ZIP z exportu chatu WhatsApp | Rozbalí se: text jako textový blok, obrázky jako bloky fotek |

Sdílené soubory se hned zkopírují do úložiště aplikace, protože oprávnění ke čtení od jiné aplikace je dočasné. Nahrání na Disk pak proběhne frontou, i když je zařízení offline.

**Web:** přetažení souborů do sešitu a vložení ze schránky (obrázky, text, tabulky). Webová verze bude splňovat podmínky instalovatelné aplikace (PWA) s položkou `share_target` v manifestu. Po instalaci v Chromu se objeví v systémovém sdílení (na Androidu od Chromu 76, na počítači od Chromu 89). Protože na Androidu je k dispozici plnohodnotná aplikace, je to jen doplněk.

**Náročnost:** nízká až střední. Nejvíc práce je obrazovka pro výběr sešitu a rozpoznání různých formátů. Staví na fotkách a PDF, proto až po nich.

## 16. Událost v Google Kalendáři

**Doporučení: předvyplněná událost, kterou uživatel jedním klepnutím uloží.**

| | Předvyplněná událost | Přímý zápis přes Calendar API |
| --- | --- | --- |
| Jak funguje | Android: systémový záměr pro vložení události (`ACTION_INSERT`, `CalendarContract`), otevře se aplikace Kalendář s vyplněným názvem, datem a popisem. Web: odkaz `calendar.google.com/calendar/render?action=TEMPLATE&text=…&dates=…&details=…` v nové záložce. | Aplikace zavolá Google Calendar API a událost vytvoří bez opuštění aplikace. |
| Klepnutí navíc | Jedno (Uložit v kalendáři) | Žádné |
| Oprávnění | Žádné | Rozsah `calendar.events` nebo užší `calendar.app.created` (vlastní kalendář aplikace) |
| Ověření Googlem pro Google Play | Ne | Ano, kalendářová oprávnění vyžadují ověření aplikace (zásady, video ukázka, kontrola) |
| Offline | Na Androidu ano (kalendář si událost odešle sám) | Ne, nebo vlastní fronta |
| Úprava či smazání události z aplikace | Ne | Ano (aplikace zná ID události) |
| Kód | Desítky řádků | Stovky řádků, správa tokenů a chyb |

Pro „dodání za 12 týdnů“ je předvyplněná varianta stejně rychlá: v aplikaci se zvolí „za 12 týdnů“, otevře se kalendář s hotovou událostí, klepne se na Uložit. Přímý zápis přidá jen ušetřené jedno klepnutí a stojí oprávnění, ověření a výrazně víc kódu. Doporučuji ho až tehdy, kdyby se ukázalo, že je potřeba události z aplikace upravovat nebo hromadně vytvářet.

**Výpočet data:** v balíčku `core`, posun od dneška nebo od data vzniku bloku o dny, týdny nebo měsíce (měsíce kalendářně, 31. 1. + 1 měsíc = 28./29. 2.). Událost je celodenní, na Androidu se zadává jako začátek a konec v milisekundách, v odkazu pro web jako `YYYYMMDD/YYYYMMDD` (konec je následující den). Volba „trvá celé období“ nastaví začátek na dnešek a konec na cílové datum.

**Odkaz zpět:** do popisu události se vloží adresa `https://<doména webu>/b/<blockId>`. Na počítači otevře webovou verzi na daném bloku, na Androidu díky ověřeným odkazům aplikace (App Links) přímo aplikaci.

**Náročnost:** nízká, zhruba dva dny práce včetně odkazů zpět.

## 17. Přímé propojení s AI asistenty (výhled)

Až po formulářích. Malá služba na Cloud Run nebo v Cloud Functions, která nabízí MCP server s přihlášením OAuth (Google účet) a oprávněními podle specifikace. Zapisuje přes Admin SDK do stejné kolekce `blocks` se `source: "ai"`, pouze vytváří bloky v povolených sešitech. Model a validace bloků se sdílí z balíčku `core`. Klient na tuto část nečeká a nic v návrhu výše se kvůli ní nemění.

## 18. Bezpečnost

- **Pravidla Firestore:** uživatel čte a zapisuje jen pod `users/{svoje uid}`; pole `uid` v bloku musí odpovídat přihlášenému uživateli; kontrola typu bloku a velikosti dat.
- **Pravidla Storage:** jen `users/{uid}/…`, jen obrázky, limit velikosti.
- **Firebase App Check** (Play Integrity na Androidu, reCAPTCHA Enterprise na webu) před uvedením do prodeje.
- Žádná tajemství v kódu. Konfigurace Firebase pro klienta není tajná, ochranu dělají pravidla.

## 19. Náklady

Bezplatné limity Firestore: 1 GiB dat, 50 000 čtení, 20 000 zápisů a 20 000 mazání denně. Hosting: 10 GB a 360 MB přenosu denně.

Pro jednoho uživatele to znamená nulové náklady. Úspory, které platí i pro více uživatelů:

- offline cache výrazně snižuje počet čtení (při opakovaném otevření se čtou jen změny),
- psaní se ukládá s krátkým zpožděním (~1 s po poslední změně), ne po každém písmenu,
- tahy pera se ukládají po dokončení tahu a sdružují se,
- originály fotek jsou na Disku uživatele, ne na účtu provozovatele.

Hrubý odhad pro prodej: aktivní uživatel spotřebuje řádově stovky zápisů a tisíce čtení denně, tedy setiny dolaru měsíčně. Přesné číslo pro cenový model vyjde z měření v etapě 11.

## 20. Sestavení a nasazení

- **GitHub Actions** při každém pushi: `flutter analyze`, testy `core` a aplikace, sestavení APK (ke stažení jako artefakt) a webu.
- Push do hlavní větve nasadí web na Firebase Hosting, změny v pull requestu na náhledový kanál Hostingu.
- Podpisový klíč Androidu a přístup k Firebase jako tajemství v GitHubu.
- Pro Google Play později App Bundle (`.aab`) a interní testovací stopa.

## 21. Rizika a co ověří prototyp

| Riziko | Jak se ověří | Kdy | Záloha |
| --- | --- | --- | --- |
| Odezva pera na Android tabletu | Měřicí obrazovka s volnou rukou a predikcí, test na tabletu majitele | Začátek etapy 2 | Jetpack Ink přes nativní pohled |
| Tlak pera ve webové verzi | Stejná obrazovka v Chromu na počítači s tabletem | Začátek etapy 2 | Konstantní tloušťka, případně HTML canvas |
| Výkon dlouhého sešitu (stovky bloků) | Generovaný sešit s 500 bloky, posun a otevření | Etapa 2 | Stránkované načítání bloků |
| Volba textového editoru | Krátký prototyp `flutter_quill` vs `appflowy_editor` v bloku, test diktování a vkládání | Etapa 1 | Vlastní formát dat dovolí editor vyměnit |
| PDF ve webové verzi (velikost PDFium ve WebAssembly, rychlost dlouhých dokumentů) | 50stránkové PDF v Chromu, posun a přiblížení | Začátek etapy 5 | Náhledy ze Storage, ostré vykreslení jen při přiblížení |
| Export podepsaného PDF se zachováním textu originálu | Podpis do potvrzení objednávky, export, otevření v Gmailu a v Adobe Readeru | Etapa 5 | Stránky jako obrázky (varianta 2) |
| Převod Word a Excel na PDF přes Disk s rozsahem `drive.file` | Sdílení .docx a .xlsx z telefonu | Etapa 6 | Blok Příloha |
| Offline na webu ve více záložkách | Dvě záložky, vypnutá síť, úpravy, obnovení | Etapa 1 | Jedna záložka s upozorněním |
| Kvalita převodu českého rukopisu a technických poznámek | Vzorky rukopisu majitele | Etapa 9 | Ruční opravy popisku |

**Vyřešeno dohledáním:** čeština v ML Kit je podporovaná. Google Fotky se přímo odkazovat nedají, jen vybrat a zkopírovat. Rozsah `drive.file` nevyžaduje audit. Firebase Storage vyžaduje tarif Blaze.

## Zdroje

- [Flutter 3.50 release notes](https://docs.flutter.dev/release/release-notes/release-notes-3.50.0.md) a [shrnutí Flutter 3.50 / Dart 3.14](https://verygood.ventures/blog/flutter-3-50-dart-3-14.md)
- [Stabilita platforem Compose Multiplatform](https://kotlinlang.org/docs/multiplatform/supported-platforms.html)
- [ML Kit Digital Ink – podporované jazyky a modely tvarů](https://developers.google.com/ml-kit/vision/digital-ink-recognition/base-models?hl=id)
- [Firestore – offline data](https://firebase.google.com/docs/firestore/manage-data/enable-offline?hl=en)
- [Ceník Firebase](https://firebase.google.com/pricing?hl=EN)
- [Google Photos: Picker API a omezení Library API](https://developers.googleblog.com/en/google-photos-picker-api-launch-and-library-api-updates/)
- [google_sign_in na pub.dev](https://pub.dev/packages/google_sign_in)
- [Jetpack Ink API](https://android-developers.googleblog.com/2024/10/introducing-ink-api-jetpack-library.html)
- [PointerEvent.pressure (MDN)](https://developer.mozilla.org/docs/Web/API/PointerEvent/pressure) a [podpora v prohlížečích](https://caniuse.com/mdn-api_pointerevent_pressure)
- [Saber – ruční poznámky ve Flutteru](https://github.com/saber-notes/saber)
- [PowerSync pro Flutter](https://pub.dev/documentation/powersync/latest/)
- [pdfrx na pub.dev](https://pub.dev/packages/pdfrx)
- [receive_sharing_intent na pub.dev](https://pub.dev/packages/receive_sharing_intent)
- [Web Share Target API](https://developer.chrome.com/docs/capabilities/web-apis/web-share-target)
- [Google Calendar API – oprávnění](https://developers.google.com/calendar/api/auth) a [ověření citlivých oprávnění](https://developers.google.com/identity/protocols/oauth2/production-readiness/sensitive-scope-verification)
- [Parametry odkazu na šablonu události Google Kalendáře](https://github.com/InteractionDesignFoundation/add-event-to-calendar-docs/blob/master/services/google.md)
- Editory: [flutter_quill](https://pub.dev/documentation/flutter_quill/latest/), [appflowy_editor](https://pub.dev/documentation/appflowy_editor/latest/), [super_editor](https://pub.dev/documentation/super_editor/latest/)
