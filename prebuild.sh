#!/bin/bash
# SPDX-License-Identifier: AGPL-3.0-or-later
#
# Usage: ./prebuild.sh versionName versionCode
#
# Runs relan's Fennec prebuild.sh (fennecbuild/, a submodule that we do not
# change), then prepares Klar in the same source tree. As in Fennec's recipe,
# the sources are in ../srclib and the sixth digit of versionCode is the ABI
# (0 = ARMv7, 1 = x86-64, 2 = ARMv8).

set -euo pipefail

[ $# = 2 ] || { echo "Usage: $0 versionName versionCode" >&2; exit 1; }
version=$1
code=$2

here=$(dirname "$(realpath "$0")")
# shellcheck source=branding/app.conf
source "$here/branding/app.conf"

if [ -z "${SKIP_FENNEC:-}" ]; then # set only to test the part below
    "$here/fennecbuild/prebuild.sh" "$version" "$code"
fi

gecko=$(realpath ../srclib/MozFennec)
app=$gecko/mobile/android/focus-android/app

# replace FILE COUNT OLD NEW: literal text that must occur COUNT times, so that
# an upstream change stops the build here instead of being missed.
replace() {
    python3 - "$@" <<'PY'
import sys
path, count, old, new = sys.argv[1:]
text = open(path, encoding="utf-8").read()
found = text.count(old)
if found != int(count):
    sys.exit(f"{path}: expected {count} of {old!r}, found {found}")
open(path, "w", encoding="utf-8").write(text.replace(old, new))
PY
}

echo "Apply klar-liberate.patch"
patch -d "$gecko" -p1 --forward --no-backup-if-mismatch --quiet < "$here/patches/klar-liberate.patch"

gradle=$app/build.gradle
case ${code:5:1} in
    0) abi=armeabi-v7a ;;
    1) abi=x86_64 ;;
    2) abi=arm64-v8a ;;
    *) echo "Unknown target code in $code" >&2; exit 1 ;;
esac
replace "$gradle" 1 'include "armeabi-v7a", "arm64-v8a", "x86_64"' "include \"$abi\""

# Version: Mozilla's own scheme takes the code from the build time.
replace "$gradle" 1 'output.versionName.set(versionName)' "output.versionName.set('$version')"
replace "$gradle" 1 'output.versionCode.set(versionCodeOverride)' "output.versionCode.set($code)"

# Application ID and name
replace "$gradle" 1 'applicationId "org.mozilla"' "applicationId \"$APP_ID\""
replace "$gradle" 1 '            applicationIdSuffix ".klar"
' ''
replace "$app/src/klarRelease/res/xml/shortcuts.xml" 2 \
    'android:targetPackage="org.mozilla.klar"' "android:targetPackage=\"$APP_ID\""
replace "$app/src/klar/res/values/app.xml" 1 '>Firefox Klar<' ">$APP_NAME<"
replace "$app/src/klar/res/values/app.xml" 1 '>Klar<' ">$APP_NAME<"

# Icons: the klar flavor's resources take the place of those in src/main.
cp -R "$here/branding/res/." "$app/src/klar/res/"

# As fennecbuild does for Fenix (Kotlin's FUS service breaks the build).
echo "kotlin.internal.collectFUSMetrics=false" >> "$app/../local.properties"
