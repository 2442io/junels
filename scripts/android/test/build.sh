#!/bin/bash
# Kleine Prüf-App rund um JunelsHands.kt bauen (ohne Flutter): „Belvin“ mit der Bedienungshilfe und eine Ziel-App
set -e
cd "$(dirname "$0")"
OUT=${1:-/tmp/hands}; rm -rf "$OUT"; mkdir -p "$OUT"
cat > "$OUT/settings.gradle.kts" <<'P'
pluginManagement { repositories { google(); mavenCentral(); gradlePluginPortal() } }
dependencyResolutionManagement { repositories { google(); mavenCentral() } }
include(":belvin", ":ziel")
P
cat > "$OUT/build.gradle.kts" <<'P'
plugins { id("com.android.application") version "8.7.3" apply false; id("org.jetbrains.kotlin.android") version "2.0.21" apply false }
P
echo "org.gradle.jvmargs=-Xmx3g" > "$OUT/gradle.properties"
for m in belvin:io.t24.test ziel:io.t24.ziel; do
  name=${m%%:*}; pkg=${m##*:}
  mkdir -p "$OUT/$name/src/main/kotlin" "$OUT/$name/src/main/res/xml"
  cat > "$OUT/$name/build.gradle.kts" <<P
plugins { id("com.android.application"); id("org.jetbrains.kotlin.android") }
android {
  namespace = "$pkg"; compileSdk = 35
  defaultConfig { applicationId = "$pkg"; minSdk = 24; targetSdk = 35; versionCode = 1; versionName = "1" }
  compileOptions { sourceCompatibility = JavaVersion.VERSION_17; targetCompatibility = JavaVersion.VERSION_17 }
  kotlinOptions { jvmTarget = "17" }
}
P
done
cp TestApp.kt "$OUT/belvin/src/main/kotlin/"; cp Target.kt "$OUT/ziel/src/main/kotlin/"
sed 's/__PACKAGE__/io.t24.test/' ../JunelsHands.kt > "$OUT/belvin/src/main/kotlin/JunelsHands.kt"
MAIN="$OUT/belvin/src/main" python3 - x <<'P'
import sys, importlib.util, pathlib
s = importlib.util.spec_from_file_location('p', '../../patch_platforms.py'); sys.argv = ['x', '/nonexistent']
p = importlib.util.module_from_spec(s); s.loader.exec_module(p)
import os; main = pathlib.Path(os.environ["MAIN"])
p.hands_resources(main / 'res')
(main / 'AndroidManifest.xml').write_text('<manifest xmlns:android="http://schemas.android.com/apk/res/android"><uses-permission android:name="android.permission.INTERNET"/>'
  '<queries><intent><action android:name="android.intent.action.MAIN"/><category android:name="android.intent.category.LAUNCHER"/></intent></queries>'
  '<application android:label="Belvin" android:name=".TestServer" android:icon="@android:drawable/sym_def_app_icon"><activity android:name=".HomeActivity" android:exported="true"><intent-filter>'
  '<action android:name="android.intent.action.MAIN"/><category android:name="android.intent.category.LAUNCHER"/></intent-filter></activity>' + p.HANDS_SERVICE + '</application></manifest>')
P
cat > "$OUT/ziel/src/main/AndroidManifest.xml" <<'P'
<manifest xmlns:android="http://schemas.android.com/apk/res/android"><application android:label="Einkaufsliste" android:theme="@android:style/Theme.Material.Light"><activity android:name=".TargetActivity" android:exported="true"><intent-filter><action android:name="android.intent.action.MAIN"/><category android:name="android.intent.category.LAUNCHER"/></intent-filter></activity></application></manifest>
P
cd "$OUT"; gradle -q assembleDebug --no-daemon
