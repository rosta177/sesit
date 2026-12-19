# Zápisník – specifikace projektu

_Verze z 19. 12. 2026 (doplněno: PDF s kreslením a podpisem, sdílení do aplikace, událost v Google Kalendáři), převzato z dokumentu [Zápisník – specifikace projektu](https://claude.ai/artifact/Ha7eEvwutuJjD6L6eN62W4). Původní zadání je v [zadani.md](zadani.md)._

## Cíl

Zápisník je osobní deník rozdělený do sešitů, kde každý sešit je jeden nekonečný dokument k tématu nebo projektu. Běží na Androidu (telefon, tablet s perem) a v prohlížeči na počítači, se stejnými daty všude.

Vzniká primárně pro jednoho uživatele. Pokud se osvědčí, půjde do prodeje na Google Play, proto se od začátku počítá s více uživateli a s nízkými provozními náklady.

Co chybí u dostupných aplikací:

- **Google Keep:** kartičky jsou nepřehledné a nedají se uspořádat.
- **Lenovo poznámky:** každá poznámka je jen jedna stránka, takže vzniká hromada samostatných listů.
- **Ostatní:** buď neběží na všech zařízeních, nebo jsou placené a překombinované.

## Sešity a bloky

Sešit je řada bloků pod sebou, ne jedno velké plátno. Každý blok má čas vzniku a čas poslední úpravy, což umožňuje chronologický přehled i synchronizaci po malých částech.

| Blok | Obsah |
| --- | --- |
| Text | Psaný klávesnicí nebo diktovaný, se základním formátováním (nadpis, tučné, seznam, kód) |
| Kresba | Vektorové tahy pera nebo prstu a geometrické tvary |
| Fotka | Obrázek s kreslicí vrstvou navrch |
| Tabulka | Řádky a sloupce s textem, čísly a vzorci |
| Dvousloupec | Dvě části vedle sebe, například zadání a řešení |
| PDF dokument | Stránky PDF zobrazené přímo v sešitu jako obrázky, s kreslicí vrstvou na každé stránce |
| Příloha | Soubor, který nejde zobrazit jako stránky (například archiv), s názvem a ikonou; otevře se v jiné aplikaci |

Vlastnosti sešitu:

- název a barevné označení,
- barva pozadí,
- typ papíru: čistý, čtverečkovaný, linkovaný.

Bloky jdou v sešitu přesouvat, mazat a vkládat mezi existující.

### Tabulka

Tabulka se vytváří přímo v sešitu a je jeho součástí, ne odkazem na jiný soubor.

- Buňky obsahují text, čísla nebo vzorce.
- Vzorce pokrývají běžné počítání: sčítání, odčítání, násobení, dělení, odkazy na buňky a funkce součet, průměr, minimum, maximum a počet.
- Řádky a sloupce jdou přidávat, mazat a přesouvat.
- Import z jiné aplikace: vložení ze schránky (Excel, Google Tabulky) a načtení souboru CSV. Importují se hodnoty, vzorce z původní aplikace se nepřenášejí.

Tabulka není náhrada Excelu. Grafy, formátování buněk a složité funkce do rozsahu nepatří.

### Formulář

Formulář je další typ bloku: předem připravená sada polí, která se do sešitu vloží jedním klepnutím a vyplní. Příklady jsou zakázkový list, výpočet nákladů akce nebo vyúčtování.

- Typy polí: text, číslo, datum, zaškrtávací pole, výběr z možností a počítané pole.
- Počítaná pole používají stejné vzorce jako tabulka, například součet položek, DPH nebo cena celkem.
- Formulář může obsahovat opakovaný řádek, například položky zakázky s množstvím a cenou.
- Šablony si uživatel vytváří a upravuje sám a jsou dostupné ve všech sešitech.
- Vyplněný formulář je běžný blok: objeví se v chronologickém přehledu a dá se v něm hledat.
- Změna šablony nemění formuláře, které už jsou vyplněné.

### PDF dokument

PDF se do sešitu nevkládá jako odkaz, který je potřeba otevírat. Jeho stránky jsou vidět přímo v sešitu pod sebou, jako obrázky.

- Do každé stránky jde kreslit a psát stejnými nástroji jako do fotky. Originál PDF zůstává nedotčený.
- **Podpis:** uživatel si jednou nakreslí podpis, aplikace si ho uloží a pak ho jedním klepnutím vloží do stránky, kde ho jde posunout a zmenšit.
- **Odeslání zpět:** tlačítko Sdílet u bloku vytvoří nové PDF se stránkami i vším, co je do nich nakreslené, a otevře nabídku sdílení (e-mail, WhatsApp…). Ve webové verzi se PDF stáhne nebo sdílí přes prohlížeč.
- U dlouhého dokumentu jde při vložení vybrat jen některé stránky.
- Text z PDF se použije pro vyhledávání.
- Dokumenty Word, Excel a podobné se při vložení převedou na PDF (přes Google Disk) a dál se s nimi pracuje stejně. Co převést nejde, vloží se jako příloha.

Typický případ: přijde potvrzení objednávky, uživatel ho nasdílí do sešitu, podepíše a pošle zpátky e-mailem.

## Kreslení

Všechno nakreslené se ukládá jako vektory (body, tlak pera, parametry tvaru), ne jako obrázek. Kresba je tak malá, ostrá při zvětšení a dá se dodatečně upravit.

| Nástroj | Chování |
| --- | --- |
| Volná ruka | Pero s tlakem nebo prst, volitelná barva a tloušťka |
| Rovná čára | Přichytávání na mřížku a na úhly po 15° |
| Lomená čára | Navazující úsečky, uzavřením vznikne mnohoúhelník |
| Obdélník | Tažením z rohu do rohu |
| Kružnice | Střed a poloměr |
| Oblouk | Tři body nebo střed, poloměr a úhel |
| Šipka | Čára s hrotem pro schémata |
| Kóta délková | Mezi dvěma body, s ručně zadanou hodnotou |
| Kóta poloměru a průměru | Na kružnici nebo oblouku, s předponou R nebo ⌀ |
| Text v kresbě | Popisek umístěný do schématu |
| Guma a výběr | Mazání tahů, přesun a úprava tvarů za jejich body |

Blok s fotkou a stránky PDF používají stejné nástroje, kreslí se do vrstvy nad obrázkem a originál zůstává nedotčený.

Kóty jsou popisné: hodnotu zadává uživatel, aplikace neměří skutečné rozměry.

## Rozpoznávání rukopisu a vyhledávání

Ručně psaný text zůstává hlavním obsahem, převedený text ho nenahrazuje. Převod se uloží k bloku kresby jako sbalitelný popisek pod ním a slouží hlavně pro vyhledávání.

- Převod běží na Androidu přímo v zařízení pomocí knihovny Google ML Kit, která pracuje s tahy pera.
- Popisek jde ručně opravit, když se převod splete.
- Ve webové verzi knihovna není. Rukopis napsaný v prohlížeči se převede při příštím otevření sešitu na Androidu a text se synchronizuje na všechna zařízení.

Vyhledávání prochází všechny sešity najednou: textové bloky, tabulky, popisky kreseb, převedený rukopis a text vložených PDF. Výsledek vede přímo na konkrétní blok.

## Chronologický přehled

Přehled zobrazuje bloky ze všech sešitů seřazené podle data, od nejnovějších, bez ohledu na to, kam patří.

- Záznamy jsou seskupené po dnech.
- U každého je barva a název sešitu, ze kterého pochází.
- Klepnutí otevře sešit a posune ho přesně na daný blok.
- Přehled jde zúžit na vybrané sešity nebo období.

## Sdílení do Zápisníku

Zápisník se na Androidu objeví v nabídce Sdílet všech aplikací (WhatsApp, Gmail, prohlížeč, galerie, správce souborů, AI asistenti).

| Co přijde | Co vznikne |
| --- | --- |
| Text (zpráva z WhatsAppu, výběr z e-mailu, odpověď AI asistenta) | Textový blok |
| Odkaz | Textový blok s odkazem |
| Fotka, obrázek, snímek obrazovky | Blok fotky (víc obrázků najednou = víc bloků) |
| PDF | Blok PDF dokumentu |
| Word, Excel a jiné dokumenty | Převod na PDF, jinak příloha |
| Export chatu z WhatsAppu | Text konverzace jako textový blok, přiložené fotky jako bloky fotek |

Po sdílení se otevře malé okno s výběrem sešitu (předvybraný je naposledy použitý) a tlačítkem Uložit. Blok se přidá na konec sešitu. Funguje to i bez připojení, odeslání proběhne později.

E-mail jako celek Gmail sdílet neumí. Jde sdílet vybraný text nebo přílohu, nebo e-mail vytisknout do PDF a sdílet to.

Ve webové verzi stejnou roli hraje přetažení souboru do sešitu a vložení ze schránky. Webovou verzi nainstalovanou jako aplikaci v Chromu jde také nabídnout v systémovém sdílení, to je ale jen doplněk.

## Událost v Google Kalendáři

Z libovolného bloku jde vytvořit událost v Google Kalendáři, například „dodání objednávky“ za 12 týdnů od objednání.

- Tlačítko Do kalendáře u bloku otevře malé okno: název (předvyplněný z bloku), datum a rychlé volby posunu od dneška nebo od data bloku: **za 1, 2, 4, 6, 8, 12 týdnů, za 3 a 6 měsíců**, nebo vlastní počet dní, týdnů, měsíců.
- Událost je výchozí celodenní, čas jde zapnout.
- Volitelně jde místo jednoho dne vytvořit událost trvající celé období (například 12 týdnů od dneška).
- Do popisu události se vloží odkaz zpět na blok v sešitu.
- U bloku zůstane malá značka s datem události.

První verze událost **předvyplní a otevře v Google Kalendáři**, uživatel ji jedním klepnutím uloží. Přímý zápis bez otevření kalendáře je možné pozdější rozšíření (zdůvodnění je v architektuře).

## Vkládání z AI asistentů

Obsah připravený v Claude nebo ChatGPT (tabulka, vyúčtování, shrnutí) se do sešitu dostane třemi cestami, od nejjednodušší po nejpohodlnější.

| Cesta | Jak funguje | Kdy |
| --- | --- | --- |
| Vložení ze schránky | Zkopírovaná tabulka nebo text se při vložení převede na blok tabulky nebo textu | Spolu s tabulkami, etapa 7 |
| Sdílení na Androidu | Tlačítko Sdílet v aplikaci asistenta nabídne Zápisník a obsah se uloží do vybraného sešitu | Etapa 6, spolu se sdílením ze všech aplikací |
| Přímé propojení | Asistent se připojí k Zápisníku jako konektor a zapíše blok do sešitu sám | Hned po tabulkách a formulářích |

Pravidla pro přímé propojení:

- Ve výchozím stavu je vypnuté a zapíná se v nastavení.
- Povolení se dává zvlášť pro čtení a pro zápis a jen pro vybrané sešity.
- Asistent bloky pouze přidává, existující obsah nemění ani nemaže.
- Blok vložený asistentem je označený a dá se jedním krokem odebrat.
- Propojení jde kdykoli zrušit.

Přímé propojení potřebuje malou serverovou část a zabezpečené přihlášení, proto není součástí první verze.

## Export do Wordu a PDF

Exportovat jde jeden sešit nebo chronologický přehled, u přehledu s volbou období a sešitů.

| Formát | Co obsahuje |
| --- | --- |
| PDF | Věrná podoba sešitu včetně kreseb, fotek s malováním a zvoleného papíru. Určené k tisku a posílání. |
| Word (.docx) | Text a tabulky zůstávají upravitelné, kresby a fotky jsou vložené jako obrázky, formuláře jako tabulky s vypočtenými hodnotami. |

Jednotlivý blok PDF dokumentu (například podepsaná objednávka) jde exportovat a sdílet samostatně. Tato část exportu přichází dřív, spolu s PDF dokumenty.

Ručně psaný text se exportuje jako obrázek. Volitelně se pod něj přidá převedený text.

Export funguje na Androidu i ve webové verzi.

## Ukládání a synchronizace

Přihlášení je Google účtem a data se dělí podle velikosti: malá do databáze, velká na Disk uživatele.

| Data | Kam | Důvod |
| --- | --- | --- |
| Sešity, text, tabulky, tahy pera | Firestore (databáze Google Firebase) | Okamžitá synchronizace mezi zařízeními, práce offline |
| Náhledy fotek | Firebase Storage | Malé soubory, náhled zůstane i po smazání originálu |
| Originály fotek, PDF a příloh | Google Disk uživatele | Provozovatel neplatí za cizí soubory |
| Náhledy stránek PDF | Firebase Storage | Rychlé zobrazení sešitu a přehledu |

Fotka se dá vložit dvěma způsoby: nahrát novou (uloží se na Disk uživatele do složky aplikace), nebo odkázat na soubor, který už na Disku je. V obou případech si sešit drží odkaz a vlastní náhled.

Aplikace funguje bez připojení. Změny se uloží v zařízení a odešlou se po obnovení spojení. Při úpravě stejného bloku na dvou zařízeních vyhrává novější verze.

Přístup k úložišti je v kódu oddělený vrstvou, aby šel později vyměnit bez přepisování aplikace.

## Technologie a způsob práce

Aplikace je napsaná ve Flutteru, který z jednoho kódu vytvoří verzi pro Android i pro prohlížeč.

| Oblast | Volba |
| --- | --- |
| Aplikace | Flutter (jazyk Dart) |
| Přihlášení | Firebase Authentication s Google účtem |
| Databáze | Cloud Firestore |
| Webová verze | Firebase Hosting |
| Rukopis | Google ML Kit Digital Ink Recognition |
| Kód | Soukromý repozitář na GitHubu, oddělený od RaceSetup |
| Sestavení | GitHub Actions: po každé změně vznikne APK ke stažení a nasadí se web |

Rozdělení práce:

- **Claude** píše veškerý kód, ukládá ho do repozitáře a opravuje chyby.
- **Majitel** testuje na tabletu, telefonu a počítači a říká, co vadí nebo chybí.

Projekt je vedlejší a RaceSetup má přednost. Pracuje se po malých uzavřených krocích, které jdou kdykoli přerušit a později navázat. Stav a další krok jsou vždy zapsané v repozitáři.

## Etapy vývoje

Každá etapa končí verzí, která se dá reálně používat.

1. **Základ.** Přihlášení Google účtem, seznam sešitů s barvami, textové bloky, synchronizace, automatické sestavení APK a webu.
2. **Kreslení perem.** Blok kresby s volnou rukou, gumou, barvami a čtverečkovaným papírem. Zároveň test odezvy pera na tabletu a v prohlížeči.
3. **Geometrie.** Rovná a lomená čára, obdélník, kružnice, oblouk, šipka, přichytávání na mřížku, úprava tvarů.
4. **Fotky.** Vložení fotky, uložení na Disk, náhled, malování do fotky.
5. **PDF dokumenty.** Vložení PDF jako stránek, kreslení do stránek, uložený podpis, export podepsaného PDF a jeho sdílení.
6. **Sdílení do aplikace a kalendář.** Zápisník v nabídce Sdílet na Androidu (text, odkazy, obrázky, PDF, dokumenty), přetažení souborů ve webové verzi, událost v Google Kalendáři z bloku.
7. **Tabulka se vzorci a dvousloupec.**
8. **Přehled a hledání.** Chronologický přehled napříč sešity, vyhledávání v textu.
9. **Rukopis.** Převod ručně psaného textu a jeho zapojení do vyhledávání.
10. **Kóty.** Délková kóta, poloměr, průměr.
11. **Příprava na prodej.** Zásady ochrany soukromí, účet vývojáře na Google Play, cenový model.

Formuláře a jejich šablony navazují hned na etapu 7, protože stojí na stejných vzorcích jako tabulka.

Přímé propojení s AI asistenty následuje hned po formulářích, protože jde o prioritní funkci. Export do Wordu a PDF přichází po etapě 8, kdy existuje chronologický přehled.

Etapy 5 a 6 jsou zařazené hned za fotky, protože na nich přímo stavějí (Disk, kreslicí vrstva nad obrázkem) a jsou pro každodenní použití hodně praktické. Kdyby měly přednost tabulky a formuláře, dají se obě etapy posunout za ně beze změny návrhu.

## Rizika a otevřené otázky

Tyto body nejsou ověřené a rozhodnou se prototypem nebo dohledáním v dokumentaci.

- [ ] Odezva pera ve webové verzi Flutteru. Pokud bude špatná, kreslicí část pro web se napíše zvlášť.
- [x] Podpora češtiny v rozpoznávání rukopisu ML Kit: čeština je podporovaná. Kvalitu převodu u technických poznámek ověří etapa 9.
- [ ] Výběr knihovny pro textový editor s formátováním.
- [x] Odkazování na fotky přímo v Google Fotkách: nejde, od března 2025 aplikace vidí jen to, co samy nahrály. Fotky z Google Fotek se vyberou a zkopírují na Disk.
- [x] Rozsah oprávnění k Disku: použije se jen přístup k souborům vytvořeným nebo vybraným v aplikaci, který bezpečnostní audit nepotřebuje.
- [ ] Vykreslování PDF ve webové verzi (velikost knihovny, rychlost u dlouhých dokumentů).
- [ ] Převod dokumentů Word a Excel na PDF přes Google Disk s omezeným oprávněním k Disku.
- [ ] Náklady na Firebase při více uživatelích a z toho plynoucí cenový model.
- [ ] Název aplikace a repozitáře.
