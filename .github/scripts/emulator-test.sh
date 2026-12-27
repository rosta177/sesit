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

adb logcat -d > $OUT/logcat.txt
grep -nE "FATAL|Fatal signal|AndroidRuntime|libc  |DEBUG   |crash|Abort" $OUT/logcat.txt | head -200 > $OUT/pady.txt || true
cat $OUT/pid-*.txt
cat $OUT/pady.txt | head -120
if grep -q NEBEZI $OUT/pid-2-nove.txt $OUT/pid-3-nove-znovu.txt; then
  echo "::error::Nové sestavení v emulátoru neběží"
  exit 1
fi
exit 0
