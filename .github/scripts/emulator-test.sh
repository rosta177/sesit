#!/usr/bin/env bash
# Spustí APK v emulátoru: nejdřív sestavení 15 s daty, pak aktualizace na
# nové sestavení, a uloží logcat a stav. Pád se pozná podle chybějícího
# procesu a výpisu „FATAL“/„Fatal signal“ v logu.
set -x
PKG=cz.rosta177.zapisnik
OUT=emulator-vysledky
mkdir -p $OUT
adb logcat -c

start_app() {
  adb shell monkey -p $PKG -c android.intent.category.LAUNCHER 1
  sleep 25
  adb shell pidof $PKG > $OUT/pid-$1.txt || echo "NEBEZI" > $OUT/pid-$1.txt
  adb exec-out screencap -p > $OUT/obrazovka-$1.png
}

if [ -f stare/zapisnik.apk ]; then
  adb install -r stare/zapisnik.apk
  start_app 1-sestaveni15
  # Klepnutí doprostřed a pár tahů, ať aplikace něco uloží.
  adb shell input tap 600 400
  sleep 5
  adb shell input swipe 300 600 700 700 400
  sleep 5
  adb shell am force-stop $PKG
fi

adb install -r nove/*.apk
start_app 2-nove
adb shell am force-stop $PKG
start_app 3-nove-znovu

# Otevřít uvítací sešit a perem (stylus) napsat pár tahů, pak počkat na
# stažení modelu a převod rukopisu. Výsledek je v logu pod značkou flutter.
tap_text() {
  adb shell uiautomator dump /sdcard/ui.xml >/dev/null
  adb shell cat /sdcard/ui.xml > $OUT/ui-$2.xml
  b=$(grep -o "[^>]*$1[^>]*" $OUT/ui-$2.xml | grep -o 'bounds="[^"]*"' | head -1 | grep -oE '[0-9]+')
  set -- $b
  [ -n "$4" ] || return 1
  adb shell input tap $(( ($1 + $3) / 2 )) $(( ($2 + $4) / 2 ))
}
adb shell wm size
# Seznam se někdy načítá déle: zkusit to několikrát.
for i in 1 2 3 4 5 6; do
  tap_text "Vítejte" seznam && break
  # Do logu vypsat, co je na obrazovce.
  grep -oE '(text|content-desc)="[^"]+"' $OUT/ui-seznam.xml | head -30 || true
  adb shell dumpsys activity activities | grep -E "mResumedActivity|topResumed" || true
  sleep 5
done
sleep 5
adb exec-out screencap -p > $OUT/obrazovka-4-sesit.png
W=$(adb shell wm size | grep -oE '[0-9]+x[0-9]+' | tail -1 | cut -dx -f1)
H=$(adb shell wm size | grep -oE '[0-9]+x[0-9]+' | tail -1 | cut -dx -f2)
Y=$(( H / 2 ))
X=$(( W / 4 ))
# Písmena „ahoj“ zhruba: několik tahů vedle sebe.
adb shell input stylus swipe $X $Y $((X+40)) $((Y+80)) 300
adb shell input stylus swipe $((X+60)) $Y $((X+60)) $((Y+80)) 300
adb shell input stylus swipe $((X+100)) $((Y+40)) $((X+140)) $((Y+80)) 300
adb shell input stylus swipe $((X+180)) $((Y+40)) $((X+180)) $((Y+120)) 300
sleep 90
adb exec-out screencap -p > $OUT/obrazovka-5-rukopis.png
adb shell pidof $PKG > $OUT/pid-4-rukopis.txt || echo "NEBEZI" > $OUT/pid-4-rukopis.txt

# Zavřít a znovu otevřít: napsaný zápis musí zůstat uložený.
sleep 3
adb shell am force-stop $PKG
start_app 5-po-zavreni

adb logcat -d > $OUT/logcat.txt
grep -nE "FATAL|Fatal signal|AndroidRuntime|libc  |DEBUG   |crash|Abort" $OUT/logcat.txt | head -200 > $OUT/pady.txt || true
cat $OUT/pid-*.txt
grep -E " I flutter|E flutter" $OUT/logcat.txt | tail -40
grep -nE -A25 "Error registering plugin" $OUT/logcat.txt | head -120
grep -nE "MlKit|mlkit|DigitalInk" $OUT/logcat.txt | head -40
cat $OUT/pady.txt | head -120
if grep -q "Error registering plugin" $OUT/logcat.txt; then
  echo "::error::Některý plugin se nezaregistroval"
  exit 1
fi
grep "I flutter : Data:" $OUT/logcat.txt
if ! grep "I flutter : Data:" $OUT/logcat.txt | tail -1 | grep -qE "([2-9]|[1-9][0-9]+) bloků"; then
  echo "::error::Po zavření a otevření chybí uložený zápis"
  exit 1
fi
if ! grep -q "Rukopis: rozpoznáno" $OUT/logcat.txt; then
  echo "::error::Přepis rukopisu v emulátoru nefunguje"
  exit 1
fi
if grep -q NEBEZI $OUT/pid-2-nove.txt $OUT/pid-3-nove-znovu.txt $OUT/pid-4-rukopis.txt $OUT/pid-5-po-zavreni.txt; then
  echo "::error::Nové sestavení v emulátoru neběží"
  exit 1
fi
exit 0
