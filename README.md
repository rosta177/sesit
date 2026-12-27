# Zápisník

Osobní zápisník rozdělený do sešitů. Každý sešit je jeden nekonečný dokument
z bloků pod sebou (text, kresba perem, fotky, tabulky, PDF). Běží na Androidu
(telefon, tablet s perem) a v prohlížeči, později i na iPhonu a iPadu.

Podklady: [zadání](docs/zadani.md), [specifikace](docs/specifikace.md),
[architektura](docs/architektura.md). Aktuální stav a další krok jsou v
[docs/STAV.md](docs/STAV.md).

## Struktura

```
app/              Flutter aplikace (Android, web, iOS)
  lib/
    features/     obrazovky: seznam sešitů, sešit
    blocks/       widget pro každý typ bloku
    ink/          kreslicí plocha, test pera
    data/         rozhraní úložiště a jeho implementace
packages/core/    čistý Dart bez Flutteru: model, frakční indexy, tahy pera
docs/             zadání, specifikace, architektura, stav
.github/workflows sestavení APK a webu, testy
```

## Vyzkoušení

- **Android:** poslední sestavení je na stránce
  [Releases → prototyp](../../releases/tag/prototyp), vydání „Sešit N“, soubor `sesit-N.apk` (N je číslo sestavení).
  Otevřete odkaz přímo v tabletu, stáhněte a nainstalujte (Android se zeptá
  na povolení instalace z prohlížeče).
- **Web:** po zapnutí GitHub Pages (Settings → Pages → Source: GitHub Actions)
  se hlavní větev nasadí na `https://rosta177.github.io/sesit/`. Sestavený web
  je jinak ke stažení jako artefakt v Actions.

## Vývoj

Potřeba je Flutter 3.50 (Dart 3.14). Repozitář je Dart workspace, závislosti
se stahují jednou z kořene.

```sh
flutter pub get
cd packages/core && dart test          # doména
cd app && flutter test                 # aplikace
cd app && flutter run -d chrome        # web
cd app && flutter run                  # připojený Android
```
