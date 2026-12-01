# Lottie-Animationen

Die Einzelbilder werden mit dem [dotLottie-Player von LottieFiles](https://github.com/LottieFiles/dotlottie-web) in Version 0.80.0 gerendert. Der unveränderte JavaScript- und WebAssembly-Player stammt aus dem [npm-Paket](https://www.npmjs.com/package/@lottiefiles/dotlottie-web/v/0.80.0). Die MIT-Lizenz liegt in `LICENSE-DotLottie.txt`.

`daylight.json` und `celebration.json` sind eigene Illustrationen für Daymark. Die JSON-Dateien können in LottieFiles geöffnet und bearbeitet werden. Die App spielt die transparenten APNGs nativ ab. Die passenden PNGs zeigen jeweils das letzte Bild und dienen als Standbilder bei reduzierter Bewegung.

Nach Änderungen an den JSON-Dateien erzeugst du die APNGs und Standbilder mit Node.js 22.2 oder neuer neu.

```sh
node scripts/render-animations.mjs
```
