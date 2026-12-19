# Zápisník – původní zadání

_Úvodní zadání od majitele projektu z 19. 12. 2026, ponechané v původním znění (diktováno). Z něj vychází [specifikace](specifikace.md)._

> Chtěl bych založit nový projekt. Chtěl bych vytvořit aplikaci zápisník, která bude sdílet mezi telefonem, tabletem, počítačem, něčím. Bude tam přihlášení přes Google. Data se budou asi ukládat někam do Googleho Cloudu. Chtěl bych, aby vytvářela kontinuální dokument textový, obrázkový. Chtěl bych, aby tam šlo psát tužkou, šel by psát text standardní počítačový, třeba diktovat klávesnicí. U obrázků bych chtěl, aby byla varianta kreslení prstem nebo perem, který mám k tabletu. Šlo by tam zvolit hranatý čáry, aby šlo udělat schéma, jakoby náčrtek, šlo udělat kóty, malování do fotek a chtěl bych, aby to běželo na Androidu a webová aplikace v prohlížeči. Taková zhruba kombinace keepů, který se zdá být dobrý, ale ty kartičky jsou nepřehledný a nedají se uspořádat. Chci, aby každý založený soubor psal kontinuální dokument, kde budou teda ty texty, obrázky, tabulky. Šlo by zvolit kostičkovaný papír, případně tabulka o 2 sloupcích nebo nějakým způsobem 2 sloupce, kde bude zadání, řešení nebo něco takového, v podstatě pomůcka pro vývojáře, aby se měli kam psát poznámky. Každý sešit bude kontinuální dokument podle tématu, který člověk zrovna dělá, nebo projektu. Chci, aby šlo vygenerovat zobrazení, kde budou všechny poznámky chronologicky zobrazený podle data, nehledě na dokument, skrze všechny dokumenty, a šlo se odkázat, z tohohle souhrnu jednoduše odejít do toho konkrétního dokumentu. Samozřejmě, že by měly jít dokumenty barevně označit, měl by mít barevný pozadí, pokud si to vyberu. Kostičkovaný papír už jsem zmiňoval. V podstatě jsem na trhu nic takového nenašel, protože Keep má ty kartičky jednoduché, poznámky, které mám od Lenova, jsou vždycky jenom jedna stránka, takže nakonec je z toho taky bordel. Poznámková aplikace nebo je dobrá, ale není napříč vším, nebo je placená a je taky trochu překombinovaná. Zkus se nad tím zamyslet, uděláme si nový projekt, primárně to bude pro mě, může se stát, že když se mi to bude líbit, bude to na play na prodej.

## Kde je co ve specifikaci

| Požadavek ze zadání | Ve specifikaci |
| --- | --- |
| Telefon, tablet, počítač; Android a web | Cíl; Technologie (Flutter, Firebase Hosting) |
| Přihlášení přes Google, data v cloudu Google | Ukládání a synchronizace |
| Kontinuální dokument (sešit) podle tématu nebo projektu | Sešity a bloky |
| Texty, obrázky, tabulky v jednom dokumentu | Bloky Text, Fotka, Tabulka |
| Psaní tužkou | Kreslení (volná ruka s tlakem pera); Rozpoznávání rukopisu |
| Text z klávesnice a diktování | Blok Text |
| Kreslení prstem nebo perem | Kreslení, nástroj Volná ruka |
| Hranaté čáry, schémata, náčrtky | Kreslení: rovná a lomená čára, obdélník, šipka, přichytávání na mřížku |
| Kóty | Kreslení: kóta délková, poloměru a průměru |
| Malování do fotek | Blok Fotka s kreslicí vrstvou |
| Kostičkovaný papír | Vlastnosti sešitu: typ papíru |
| Dva sloupce (zadání a řešení) | Blok Dvousloupec |
| Chronologický přehled napříč sešity s prokliknutím do sešitu | Chronologický přehled |
| Barevné označení a barevné pozadí sešitu | Vlastnosti sešitu |
| Primárně pro sebe, možný prodej na Google Play | Cíl; Etapa 9 Příprava na prodej |

Všechny body zadání jsou ve specifikaci pokryté. Specifikace navíc obsahuje formuláře, vyhledávání, vkládání z AI asistentů a export do Wordu a PDF, které přibyly v pozdější diskusi.
