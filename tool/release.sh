#!/bin/bash
# Nieuwe Android-release op GitHub (Tanatloc/macromatrix-releases) voor Obtainium.
# Gebruik: tool/release.sh "Wat er nieuw is"   (versie komt uit pubspec.yaml; verhoog die eerst)
# Vereist de releasesleutel in ~/.config/macromatrix/key.properties.
set -euo pipefail
cd "$(dirname "$0")/.."
[ -f ~/.config/macromatrix/key.properties ] || { echo "Releasesleutel ontbreekt"; exit 1; }
v=$(grep '^version:' pubspec.yaml | sed 's/version: //; s/+.*//')
grep -q "appVersion = '$v'" lib/app_version.dart || { echo "lib/app_version.dart is niet $v: pas die eerst aan"; exit 1; }
flutter build apk --release --dart-define-from-file=supabase.json
cp build/app/outputs/flutter-apk/app-release.apk "/tmp/MacroMatrix-$v-universal.apk"
# Zonder +1000/+2000 per ABI: alle APK's en de Play-bundel delen dezelfde versiecode, zodat je tussen GitHub en Play kan wisselen.
flutter build apk --release --split-per-abi --target-platform android-arm64,android-arm -P force-version-code-ignoring-abi=true --dart-define-from-file=supabase.json
cp build/app/outputs/flutter-apk/app-arm64-v8a-release.apk "/tmp/MacroMatrix-$v-arm64-v8a.apk"
cp build/app/outputs/flutter-apk/app-armeabi-v7a-release.apk "/tmp/MacroMatrix-$v-armeabi-v7a.apk"
# Ook onder een vaste naam: de website linkt naar releases/latest/download/MacroMatrix.apk
cp "/tmp/MacroMatrix-$v-universal.apk" /tmp/MacroMatrix.apk
gh release create "v$v" "/tmp/MacroMatrix-$v-arm64-v8a.apk" "/tmp/MacroMatrix-$v-armeabi-v7a.apk" "/tmp/MacroMatrix-$v-universal.apk" /tmp/MacroMatrix.apk \
  -R Tanatloc/macromatrix-releases --title "MacroMatrix $v" --notes "${1:-Bug fixes and improvements.}"
